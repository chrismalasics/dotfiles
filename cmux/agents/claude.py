from agent_panel import HOME, children, safe, slug

NAME = "Claude"
SECTIONS = ["Memory", "Instructions", "Settings", "Skills"]


def items(panel):
    root = panel.root
    scope = root or HOME
    label = "Project" if root else "Personal"
    if root:
        base = HOME / ".claude/projects"
        shared = base / slug(panel.main) / "memory" if panel.main else None
        exact = not (shared and safe(shared) and shared.is_dir())
        directory = base / slug(panel.folder) / "memory" if exact else shared
        paths = children(directory, "*.md")
        for path in sorted(paths, key=lambda p: p.name != "MEMORY.md"):
            title = "Index" if path.name == "MEMORY.md" else path.stem.replace("-", " ")
            panel.file("Memory", path, title, exact=exact)
        panel.file("Instructions", root / "CLAUDE.md", label, "CLAUDE.md")
        panel.file("Instructions", root / "CLAUDE.local.md", "Project (local)", "CLAUDE.local.md")
        panel.file("Settings", root / ".claude/settings.local.json", "Project (local)", "settings.local.json")
        if root == HOME:
            return  # The personal pass already includes this .claude directory.
    panel.file("Instructions", scope / ".claude/CLAUDE.md", label, ".claude/CLAUDE.md" if root else "CLAUDE.md")
    panel.file("Settings", scope / ".claude/settings.json", label, "settings.json")
    for skill in children(scope / ".claude/skills", "*"):
        panel.file("Skills", skill / "SKILL.md", skill.name, label)
