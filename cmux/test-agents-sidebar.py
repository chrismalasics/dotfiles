"""Offline check. All user files and generated JavaScript live in a temporary home."""
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

SOURCE = Path(__file__).resolve().parent


def check(home):
    repo = home / "Developer/main repo"
    tree = home / "linked tree"
    plain = home / "ordinary.folder"
    external = home / "active folder"
    for folder in (repo, plain, external, home / "bin"):
        folder.mkdir(parents=True)
    env = {**os.environ, "HOME": str(home), "PATH": str(home / "bin") + ":" + os.environ["PATH"],
           "GIT_CONFIG_NOSYSTEM": "1", "EXTERNAL": str(external)}
    def run(*cmd, **kw):
        return subprocess.run(cmd, cwd=repo, env=env, check=True, capture_output=True, **kw)

    def put(path, content=""):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)

    def memory(folder):
        return home / ".claude/projects" / re.sub(r"[^A-Za-z0-9]", "-", str(folder)) / "memory"

    run("git", "init", "-q")
    run("git", "worktree", "add", "-q", "--orphan", "-b", "linked", tree)
    put(home / "bin/cmux", '''#!/bin/sh
[ "$CMUX_QUIET" = 1 ] || exit 1
case "$*" in
  *list-workspaces*) echo '{"workspaces":[{"id":"w","selected":true}]}' ;;
  *sidebar-state*) printf 'cwd=/\nfocused_cwd=%s\n' "$EXTERNAL" ;;
esac
''')
    (home / "bin/cmux").chmod(0o700)
    put(repo / "CLAUDE.md")
    put(tree / "AGENTS.override.md")
    put(tree / "sub/AGENTS.md")
    put(external / "CLAUDE.md")
    put(repo / ".claude/settings.local.json", "fixture-content-must-stay-private")
    put(home / ".claude/settings.json")
    put(home / ".codex/AGENTS.md")
    put(home / ".codex/memories_1.sqlite")
    put(home / ".claude/skills/installed/SKILL.md")
    (home / ".claude/skills/linked").symlink_to(home / ".claude/skills/installed")
    (home / ".claude/skills/empty").mkdir()
    put(memory(plain) / "stand-alone.md")
    put(memory(repo) / "MEMORY.md")
    for i in range(10):
        put(memory(repo) / f"topic-{i}.md")
    (memory(repo) / "alias.md").symlink_to(home / ".codex/auth.json")
    (memory(repo) / "history.md").symlink_to(memory(repo) / "topic-0.md")

    generate = (sys.executable, "-B", str(SOURCE / "agent_panel.py"))
    run(*generate, "--refresh")
    output = home / ".config/cmux/sidebars/agents.js"
    initial = output.stat()
    assert stat.S_IMODE(initial.st_mode) == 0o600
    text = output.read_text()
    assert "fixture-content-must-stay-private" not in text
    assert all(s not in text for s in ("history.md", "alias.md", "auth.json", "/empty/SKILL.md"))
    result = run(*generate)
    assert not result.stdout and not result.stderr
    assert output.stat().st_mtime_ns == initial.st_mtime_ns
    assert output.stat().st_ino == initial.st_ino
    run("node", SOURCE / "test-agents-sidebar.js", output, home)

    put(tree / "CLAUDE.md")
    run(*generate)
    assert output.stat().st_ino != initial.st_ino
    put(home / ".codex/memories/notes/first-step.md")
    run(*generate)
    data = json.loads(output.read_text().split("const index = ", 1)[1].split(";\n", 1)[0])
    codex = next(a for a in data["agents"] if a["name"] == "Codex")
    assert codex["personal"]["Memory"][0]["label"] == "first step"
    assert str(tree / "CLAUDE.md") in output.read_text()
    subprocess.run([*generate, "--refresh"], env=env, cwd=home, check=True)
    assert output.read_text().count(str(home / ".claude/settings.json")) == 1

    output.unlink()
    output.mkdir()  # A broken install must not block a hook.
    result = run(*generate)
    assert not result.stdout and not result.stderr
    failure = subprocess.run([*generate, "--refresh"], env=env, cwd=repo, capture_output=True)
    assert failure.returncode and failure.stderr
    output.rmdir()
    output.parent.rmdir()
    output.parent.symlink_to(SOURCE)
    failure = subprocess.run([*generate, "--refresh"], env=env, cwd=repo, capture_output=True)
    assert failure.returncode and b"outside the repository" in failure.stderr


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as temp:
        check(Path(temp).resolve())
    print("Generator and reactive sidebar checks passed.")
