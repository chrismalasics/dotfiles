// Retain the scene, reconcile ForEach by key, and evaluate function-valued props
// against changing host data, as the cmux JavaScript runtime does.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const [, , source, home] = process.argv;
const repo = home + "/Developer/main repo", tree = home + "/linked tree";
let scene, workspaces = [], calls = [], copied = "";
const read = x => typeof x === "function" ? x() : x;
function node(type, value, children = []) {
  const n = { type, value, children, props: {} };
  for (const prop of ["font", "weight", "color", "lineLimit", "truncation", "paddingHorizontal",
    "paddingVertical", "frame", "hoverBackground", "cursor", "onTap", "contextMenu", "cornerRadius",
    "background"]) n[prop] = arg => { n.props[prop] = arg; return n; };
  return n;
}
const api = {
  sidebar: build => { scene = build(); },
  signal: v => [() => v, next => { v = next; }], computed: fn => fn,
  data: { workspaces: () => workspaces }, cmux: (verb, args) => calls.push([verb, { ...args }]),
  clipboard: { write: value => { copied = value; } },
  HStack: (_, c) => node("stack", null, c), VStack: (_, c) => node("stack", null, c),
  Text: v => node("text", v), Image: v => node("image", v), Spacer: () => node("space"),
  Button: (label, action) => node("button", label).onTap(action),
  ForEach: ({ items, key }, build) => {
    let cache = new Map();
    return node("list", null, () => {
      const next = new Map();
      for (const value of items()) {
        const id = key(value);
        assert(!next.has(id), "duplicate row key");
        const slot = cache.get(id) || {};
        slot.value = value;
        slot.node ||= build(() => slot.value, id);
        next.set(id, slot);
      }
      cache = next;
      return [...cache.values()].map(s => s.node);
    });
  },
};
vm.runInNewContext(fs.readFileSync(source, "utf8"), api);
function nodes(n = scene) { return [n, ...read(n.children).flatMap(c => nodes(c))]; }
const texts = () => nodes().filter(n => n.type === "text").map(n => read(n.value));
const has = label => assert(texts().includes(label), "missing " + label);
const absent = label => assert(!texts().includes(label), "unexpected " + label);
function button(label) {
  const n = nodes().find(n => read(n.value) === label && n.props.onTap);
  assert(n, label);
  return n;
}
function row(label, detail) {
  const n = nodes().find(n => n.props.contextMenu && read(n.children).some(c => read(c.value) === label)
    && (!detail || read(n.children).some(c => read(c.value) === detail)));
  assert(n, label);
  return n;
}
function select(id, directory, branch = "main", tabs = []) {
  workspaces = [...workspaces.map(w => ({ ...w, selected: false })), { id, selected: true, directory, branch, tabs }];
}
select("one", repo);
has("main repo"); has("main"); has("Index"); has("installed"); absent("empty");
absent("topic 7"); has("Show all 11"); button("Show all 11").props.onTap();
has("topic 9");
row("Index").props.onTap();
assert.equal(calls.at(-1)[0], "markdown.open");
assert.equal(calls.at(-1)[1].focus, false);
assert.equal(calls.at(-1)[1].workspace_id, "one");
assert(calls.at(-1)[1].path.endsWith("/MEMORY.md"));
const local = row("Project (local)", "settings.local.json").props;
assert.equal(local.cursor, "pointer");
assert(local.hoverBackground);
local.contextMenu[0].props.onTap();
assert.deepEqual(calls.at(-1), ["file.open", { path: repo + "/.claude/settings.local.json", workspace_id: "one", focus: false }]);
local.contextMenu[1].props.onTap();
assert.equal(copied, repo + "/.claude/settings.local.json");
const skill = row("linked").props;
skill.onTap();
assert.equal(calls.at(-1)[1].path, home + "/.claude/skills/installed/SKILL.md");
skill.contextMenu[1].props.onTap();
assert.equal(copied, home + "/.claude/skills/linked/SKILL.md");

const personal = row("Personal", "settings.json");
select("two", repo, "main", [{ focused: true, directory: "~/linked tree/sub/deep", branch: "linked" }]);
has("deep"); has("linked"); has("Index"); has("Show all 11"); absent("settings.local.json");
personal.props.onTap();
assert.equal(calls.at(-1)[1].workspace_id, "two");
button("Codex").props.onTap();
assert.notEqual(read(button("Claude").props.background), read(button("Codex").props.background));
assert.notEqual(read(button("Claude").props.weight), read(button("Codex").props.weight));
has("sub/AGENTS.md"); has("AGENTS.override.md"); has("Codex memory isn't viewable here");
row("Project", "sub/AGENTS.md").props.onTap();
assert.deepEqual(calls.at(-1), ["markdown.open", { path: tree + "/sub/AGENTS.md", workspace_id: "two", focus: false }]);
select("three", repo + "-unrelated");
has("Not indexed yet, refresh"); absent("sub/AGENTS.md"); has("Personal"); absent("RULES");
button("Claude").props.onTap();
has("No memory for this folder"); absent("Index"); has("settings.json"); absent("settings.local.json");
select("four", home + "/ordinary.folder"); has("stand alone");
select("five", home + "/ordinary.folder/child"); absent("stand alone"); has("No memory for this folder");
select("six", home + "/active folder"); has("CLAUDE.md"); absent("Not indexed yet, refresh");
