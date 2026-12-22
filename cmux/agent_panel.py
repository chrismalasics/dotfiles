#!/usr/bin/env python3
"""Generate the private cmux sidebar. No arguments means quiet hook mode."""
import fcntl
import json
import os
import re
import runpy
import stat
import subprocess
import sys
import tempfile
import time
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from functools import lru_cache
from pathlib import Path

sys.dont_write_bytecode = True
HOME = Path.home()
SOURCE = Path(__file__).resolve().parent
PRIVATE = re.compile(r"(?:^|[^a-z0-9])(auth|credentials?|tokens?|history)(?:$|[^a-z0-9])", re.I)
PRUNE = {".git", ".claude", ".codex", ".aws", ".ssh", ".cache", ".venv",
         "node_modules", "vendor", "target", ".build", ".next", "__pycache__", "DerivedData"}


def safe(path):
    try:
        return all(s.isprintable() and not PRIVATE.search(s)
                   for s in (str(path), str(path.resolve())))
    except (OSError, RuntimeError):
        return False


def readable(path):
    return safe(path) and path.is_file() and os.access(path, os.R_OK)


def children(directory, pattern):
    return sorted(directory.glob(pattern)) if safe(directory) else []


def slug(path):
    return re.sub(r"[^A-Za-z0-9]", "-", str(path))


def matching_folders(parent, target):
    # Slashes, spaces and punctuation all look alike in a Claude project slug.
    if slug(parent) == target:
        yield parent
        return
    try:
        for child in parent.iterdir():
            prefix = slug(child)
            if (target == prefix or target.startswith(prefix + "-")) and safe(child) and child.is_dir():
                yield from matching_folders(child, target)
    except OSError:
        return


def cmux(*args):
    env = {**os.environ, "CMUX_QUIET": "1"}
    window = ["--window", env["CMUX_WINDOW_ID"]] if env.get("CMUX_WINDOW_ID") else []
    for attempt in range(3):
        result = subprocess.run(["cmux", "--json", *args, *window], env=env, timeout=1,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        out = os.fsdecode(result.stdout)
        if result.returncode == 0:
            return out
        if "socket" not in out.lower() or "No live cmux socket" in out or attempt == 2:
            return ""
        time.sleep(0.1)


def workspace_folders():
    """Include live folders outside Developer. Selection in the UI uses JS signals."""
    try:
        for ws in json.loads(cmux("list-workspaces"))["workspaces"]:
            directory = ws.get("current_directory") or ws.get("cwd") or ws.get("directory")
            if ws.get("selected"):
                state = cmux("sidebar-state", "--workspace", ws.get("ref") or ws["id"])
                try:
                    state = json.loads(state)
                except ValueError:
                    state = dict(re.findall(r"(?m)^\s*(\w+)\s*[:=]\s*(/[^\n]*)", state))
                directory = state.get("focused_cwd") or state.get("cwd") or directory
            if directory:
                yield Path(directory).expanduser()
    except (OSError, subprocess.TimeoutExpired, ValueError, KeyError, TypeError, AttributeError):
        return


def git(folder, *args):
    result = subprocess.run(["git", "--no-optional-locks", "-C", folder, *args],
                            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return os.fsdecode(result.stdout) if result.returncode == 0 else ""


@lru_cache(None)
def repo_info(folder):
    lines = git(folder, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir").splitlines()
    return tuple(map(Path, lines)) if len(lines) == 2 else (None, None)


def discover(agents):
    markers = {name for agent in agents for name in agent.get("INDEX_FILES", ())}
    developer = HOME / "Developer"
    scanned = set()

    def scan(base):
        if base in (HOME, Path("/")) or not safe(base) or any(base.is_relative_to(p) for p in scanned):
            return
        scanned.add(base)
        for parent, dirs, files in os.walk(base):
            if ".git" in dirs or ".git" in files or markers.intersection(files):
                yield Path(parent)
            dirs[:] = [d for d in dirs if d not in PRUNE and d.isprintable() and not PRIVATE.search(d)]

    folders = set(scan(developer))
    for project in children(HOME / ".claude/projects", "*"):
        if safe(project / "memory") and (project / "memory").is_dir():
            folders.update(matching_folders(Path("/"), project.name))
    for path in (Path.cwd(), *workspace_folders()):
        if path.is_absolute() and safe(path) and path.is_dir():
            folders.add(path)

    # Registered worktrees can live outside Developer and share the main repo's memory.
    seen_common = set()
    pending = folders.copy()
    with ThreadPoolExecutor(max_workers=4) as pool:
        while pending:
            batch, pending = pending, set()
            for root, common in pool.map(repo_info, batch):
                if not common or common in seen_common:
                    continue
                seen_common.add(common)
                trees = {root}
                if (common / "worktrees").is_dir():
                    fields = git(root, "worktree", "list", "--porcelain", "-z").split("\0")
                    trees.update(Path(f[9:]) for f in fields if f.startswith("worktree "))
                for tree in trees:
                    if not safe(tree) or not tree.is_dir():
                        continue
                    new = {tree, *scan(tree)} - folders
                    folders.update(new)
                    pending.update(new)
    return sorted(folders)


class Items:
    def __init__(self, folder=None):
        self.folder = folder
        root, common = repo_info(folder) if folder else (None, None)
        self.root = root or folder
        self.main = common.parent if common and common.name == ".git" else None
        self.sections = defaultdict(list)
        self.memory_hint = "No memory for this folder"

    def file(self, section, path, label, detail="", exact=False):
        if readable(path):
            # Freeze safe symlink targets (notably shared skills) for later clicks.
            entry = {"label": label, "path": str(path)}
            target = path.resolve()
            if path != target:
                entry["target"] = str(target)
            if detail:
                entry["detail"] = detail
            if exact:
                entry["exact"] = True
            self.sections[section].append(entry)


def make_index():
    agents = [runpy.run_path(str(p)) for p in sorted((SOURCE / "agents").glob("*.py"))]
    index = {"home": str(HOME), "agents": [], "projects": {}}
    for agent in agents:
        panel = Items()
        agent["items"](panel)
        index["agents"].append({"name": agent["NAME"], "sections": agent["SECTIONS"],
                                "personal": panel.sections, "memoryHint": panel.memory_hint})
    for folder in discover(agents):
        project = {}
        for agent in agents:
            panel = Items(folder)
            agent["items"](panel)
            project[agent["NAME"]] = panel.sections
        index["projects"][str(folder)] = project
    return index


def generate():
    dest = HOME / ".config/cmux/sidebars/agents.js"
    if not safe(dest) or dest.parent.resolve().is_relative_to(SOURCE.parent):
        raise ValueError("The generated sidebar needs a private destination outside the repository.")
    dest.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    directory = os.open(dest.parent, os.O_RDONLY)
    try:
        # Serialize hook runs so an older snapshot cannot replace a newer one.
        fcntl.flock(directory, fcntl.LOCK_EX)
        template = (SOURCE / "agents-sidebar.js").read_text()
        marker = "/* GENERATED INDEX */ null"
        if template.count(marker) != 1:
            raise ValueError("Missing sidebar index placeholder.")
        source = template.replace(marker, json.dumps(make_index(), separators=(",", ":"))).encode()
        if dest.exists() and not dest.is_symlink():
            st = dest.stat()
            if stat.S_ISREG(st.st_mode) and st.st_nlink == 1 and dest.read_bytes() == source:
                if stat.S_IMODE(st.st_mode) != 0o600:
                    dest.chmod(0o600)
                return
        with tempfile.NamedTemporaryFile(dir=dest.parent, prefix=".agents-", delete=False) as tmp:
            try:
                os.fchmod(tmp.fileno(), 0o600)
                tmp.write(source)
                tmp.close()
                os.replace(tmp.name, dest)
            finally:
                Path(tmp.name).unlink(missing_ok=True)
    finally:
        os.close(directory)


if __name__ == "__main__":
    if sys.argv[1:] not in ([], ["--refresh"]):
        sys.exit("Usage: agent_panel.py [--refresh]")
    try:
        generate()
    except Exception as exc:
        if sys.argv[1:]:
            sys.exit(f"Sidebar refresh failed: {exc}")
