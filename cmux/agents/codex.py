import os
from pathlib import Path

from agent_panel import HOME, children, readable, safe

NAME = "Codex"
SECTIONS = ["Instructions", "Settings", "Rules", "Memory"]
INDEX_FILES = ("AGENTS.override.md", "AGENTS.md")


def items(panel):
    if panel.root:
        folder = panel.root
        for part in ("", *panel.folder.resolve().relative_to(folder.resolve()).parts):
            folder = folder / part
            for name in INDEX_FILES:
                path = folder / name
                panel.file("Instructions", path, "Project", str(path.relative_to(panel.root)))
        if panel.root != HOME:
            panel.file("Settings", panel.root / ".codex/config.toml", "Project", "config.toml")
        return

    base = HOME / ".codex"
    panel.file("Instructions", base / "AGENTS.md", "Personal", "AGENTS.md")
    panel.file("Settings", base / "config.toml", "Personal", "config.toml")
    for path in children(base / "rules", "*.rules"):
        panel.file("Rules", path, path.name)
    directory = base / "memories"
    if safe(directory):
        for parent, dirs, files in os.walk(directory):
            dirs[:] = sorted(d for d in dirs if safe(Path(parent) / d))
            for name in sorted(files):
                path = Path(parent) / name
                if path.suffix.lower() in (".md", ".txt"):
                    label = "Index" if name == "MEMORY.md" else path.stem.replace("-", " ")
                    panel.file("Memory", path, label)
    panel.sections["Memory"].sort(key=lambda row: row["label"] != "Index")
    if readable(base / "memories_1.sqlite"):
        panel.memory_hint = "Codex memory isn't viewable here"
