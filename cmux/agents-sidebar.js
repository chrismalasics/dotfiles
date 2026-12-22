// Installed by agent_panel.py with a private index of file names and paths.
const index = /* GENERATED INDEX */ null;
const [active, setActive] = signal(index.agents[0].name);
const [expanded, setExpanded] = signal(null);
const workspace = computed(() => (data.workspaces() || []).find(w => w.selected));
const focusedTab = computed(() => workspace()?.tabs?.find(t => t.focused));
const directory = computed(() => {
  const w = workspace();
  const raw = w?.focused_cwd || focusedTab()?.directory || w?.directory || "";
  const path = raw.replace(/^~(?=\/|$)/, () => index.home);
  if (!path.startsWith("/")) return "";
  const parts = [];
  for (const part of path.split("/")) {
    if (part === "..") parts.pop();
    else if (part && part !== ".") parts.push(part);
  }
  return "/" + parts.join("/");
});

const project = computed(() => {
  const dir = directory();
  for (let path = dir; path; path = path.slice(0, path.lastIndexOf("/"))) {
    if (path !== dir && (path === index.home || path === "/")) break;
    if (Object.prototype.hasOwnProperty.call(index.projects, path)) return path;
  }
  return "";
});

const expansionKey = () => JSON.stringify([workspace()?.id, directory(), active()]);
const rows = computed(() => {
  const agent = index.agents.find(a => a.name === active());
  const local = index.projects[project()]?.[agent.name] || {};
  const result = [];
  for (const section of agent.sections) {
    const memory = section === "Memory";
    const files = (local[section] || []).filter(f => !f.exact || project() === directory())
      .concat(agent.personal[section] || []);
    if (!files.length && !memory) continue;
    result.push({ kind: "heading", key: section, label: section, count: files.length });
    if (!files.length) {
      result.push({ kind: "note", key: "empty/" + section, label: agent.memoryHint });
    }
    const more = memory && files.length > 8;
    const all = expanded() === expansionKey();
    for (const file of more && !all ? files.slice(0, 8) : files) {
      const key = JSON.stringify([section, file.path, file.label, file.detail]);
      result.push({ ...file, kind: "file", section, key });
    }
    if (more) result.push({ kind: "more", key: "more/" + section,
      label: all ? "Show less" : "Show all " + files.length });
  }
  return result;
});

function openFile(file) {
  const w = workspace();
  if (!w) return;
  const method = /\.md$/i.test(file.path) ? "markdown.open" : "file.open";
  cmux(method, { path: file.target || file.path, workspace_id: w.id, focus: false });
}

const icons = { Memory: "book", Instructions: "doc.text", Settings: "slider.horizontal.3",
  Rules: "list.bullet", Skills: "sparkles" };

function itemView(item) {
  const label = () => item().label;
  switch (item().kind) {
    case "heading":
      return HStack({ spacing: 5 }, [
        Text(() => label().toUpperCase()).font(10).weight("semibold").color("tertiary"),
        Text(() => String(item().count)).font(10).color("tertiary"), Spacer(),
      ]).paddingHorizontal(10).paddingVertical(8);
    case "note":
      return Text(label).font(11).color("secondary").paddingHorizontal(10);
    case "more":
      return Text(label).font(11).weight("semibold").paddingHorizontal(10).paddingVertical(4)
        .hoverBackground("#7f7f7f24").cursor("pointer")
        .onTap(() => setExpanded(expanded() === expansionKey() ? null : expansionKey()));
    default:
      return HStack({ spacing: 6 }, [
        Image(() => icons[item().section] || "doc").font(11).color("tertiary"),
        Text(label).font(12).lineLimit(1).truncation("tail"),
        ...(item().detail ? [Text(() => item().detail).font(10).color("secondary")
          .lineLimit(1).truncation("middle")] : []),
        Spacer(),
      ]).paddingHorizontal(10).paddingVertical(4).cornerRadius(7)
        .frame({ maxWidth: "infinity" }).hoverBackground("#7f7f7f24").cursor("pointer")
        .onTap(() => openFile(item()))
        .contextMenu([Button("Open", () => openFile(item())),
          Button("Copy path", () => clipboard.write(item().path))]);
  }
}

function agentButton(agent) {
  const selected = () => active() === agent.name;
  return Text(agent.name).font(11).lineLimit(1)
    .weight(() => selected() ? "semibold" : "regular")
    .paddingHorizontal(8).paddingVertical(3).cornerRadius(6)
    .background(() => selected() ? "#7f7f7f3d" : "clear")
    .hoverBackground("#7f7f7f24").cursor("pointer").onTap(() => setActive(agent.name));
}

function agentSwitch() {
  const lines = [];
  for (let i = 0; i < index.agents.length; i += 2) {
    lines.push(HStack({ spacing: 4 }, index.agents.slice(i, i + 2).map(agentButton)));
  }
  return VStack({ spacing: 3 }, lines).paddingHorizontal(10);
}

sidebar(() => VStack({ spacing: 4 }, [
  VStack({ spacing: 2 }, [
    Text(() => directory().split("/").pop() || directory() || workspace()?.title || "No workspace")
      .font(15).weight("semibold").lineLimit(1).truncation("tail"),
    Text(() => focusedTab()?.branch || workspace()?.branch || "").font(11).color("secondary")
      .lineLimit(1).truncation("middle"),
  ]).paddingHorizontal(10).paddingVertical(6).frame({ maxWidth: "infinity", alignment: "leading" }),
  agentSwitch(),
  ForEach({ items: () => workspace() && !project() ? ["Not indexed yet, refresh"] : [], key: s => s },
    s => Text(s).font(11).color("secondary").paddingHorizontal(10)),
  ForEach({ items: rows, key: row => row.key }, itemView),
  Spacer(),
]).paddingHorizontal(6), { surface: "glass" });
