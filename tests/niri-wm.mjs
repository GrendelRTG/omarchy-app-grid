// node tests/niri-wm.mjs
// Runs the real function bodies of wm/NiriWm.qml on events as niri sends them.
import { readFileSync } from "node:fs"
import assert from "node:assert/strict"

const qml = readFileSync(new URL("../wm/NiriWm.qml", import.meta.url), "utf8")
const root = { windows: [], workspaces: [], sent: [] }
const windowType = { createObject: (_, props) => ({ ...props, workspace: null, layout: null, destroy() { this.dead = true } }) }
for (const [, name] of qml.matchAll(/^  function (\w+)\(/gm)) {
  const at = qml.indexOf(`  function ${name}(`)
  let depth = 0, end = qml.indexOf("{", at)
  do { if (qml[end] === "{") depth++; else if (qml[end] === "}") depth--; end++ } while (depth)
  root[name] = new Function("root", "windowType", "console", `return ${qml.slice(at + 2, end)}`)(root, windowType, console)
}
root.action = (name, args) => root.sent.push([name, args])
const send = event => root.handleEvent(JSON.stringify(event))

const screen = { name: "DP-4", width: 1920, height: 1080 }
const ws = (id, idx, output, more = {}) =>
  ({ id, idx, name: null, output, is_active: false, is_focused: false, ...more })
const win = (id, workspace_id, col, row, w, h, more = {}) => ({
  id, title: "t" + id, app_id: "app" + id, workspace_id, is_floating: false, focus_timestamp: { secs: id, nanos: 0 },
  layout: { pos_in_scrolling_layout: [col, row], tile_size: [w, h], tile_pos_in_workspace_view: null }, ...more })
const ids = list => list.map(w => w.address)

send({ WorkspacesChanged: { workspaces: [ws(7, 2, "DP-4"), ws(3, 1, "DP-5", { is_active: true }),
  ws(1, 1, "DP-4", { is_active: true, is_focused: true }), ws(9, 3, "DP-4", { name: "mail" })] } })
send({ WindowsChanged: { windows: [win(4, 1, 2, 1, 960, 1000), win(5, 1, 1, 1, 1920, 1000), win(6, 3, 1, 1, 500, 500)] } })

// Workspaces: this monitor's only, in order; nth is a position, not an id.
assert.deepEqual(root.workspaceIds(screen), [1, 7, 9])
assert.deepEqual([1, 7, 9].map(root.workspaceLabel), ["1", "2", "mail"])
assert.deepEqual([1, 2, 3, 4].map(n => root.nthWorkspace(screen, n)), [1, 7, 9, 0])

// Activating one moves the focus, and leaves other monitors' active ones alone.
send({ WorkspaceActivated: { id: 7, focused: true } })
assert.deepEqual(root.workspaces.filter(w => w.is_focused).map(w => w.id), [7])
assert.deepEqual(root.workspaces.filter(w => w.is_active).map(w => w.id).sort(), [3, 7])
send({ WorkspaceActivated: { id: 99, focused: true } })
assert.deepEqual(root.workspaces.filter(w => w.is_focused).map(w => w.id), [7], "unknown workspace ignored")

// Windows: column order; a title change keeps both the object and the list.
assert.deepEqual(ids(root.workspaceWindows(1)), ["5", "4"])
const [list, first] = [root.windows, root.windows[0]]
send({ WindowOpenedOrChanged: { window: win(4, 1, 2, 1, 960, 1000, { title: "new" }) } })
assert.equal(root.windows, list, "a title change must not rebuild the cards")
assert.equal(first.title, "new")

// Cards: 1920 + 960 wide shrinks to fit the 1920 screen, columns side by side.
const [a, b] = root.workspaceWindows(1).map(w => root.geometry(w, screen))
const near = (x, y) => assert.ok(Math.abs(x - y) < 0.01, `${x} != ${y}`)
near(a.x, 0); near(a.width, 1280); near(b.x, 1280); near(b.width, 640); near(a.height, 1000 * 2 / 3)
near(a.y, (1080 - 1000 * 2 / 3) / 2)
// Two in a column stack.
send({ WindowLayoutsChanged: { changes: [[4, win(4, 1, 1, 2, 1920, 400).layout], [5, win(5, 1, 1, 1, 1920, 600).layout]] } })
const [top, bottom] = root.workspaceWindows(1).map(w => root.geometry(w, screen))
near(bottom.y, top.y + top.height); near(top.x, bottom.x)
// Floating sits on top, where niri says it is.
send({ WindowOpenedOrChanged: { window: win(8, 1, 0, 0, 300, 200, { is_floating: true,
  layout: { pos_in_scrolling_layout: null, tile_size: [300, 200], tile_pos_in_workspace_view: [10, 20] } }) } })
assert.deepEqual(ids(root.workspaceWindows(1)), ["5", "4", "8"])
assert.deepEqual(root.geometry(root.byId(8), screen), { x: 10, y: 20, width: 300, height: 200 })

// Most recently focused sorts first.
send({ WindowFocusTimestampChanged: { id: 5, focus_timestamp: { secs: 100, nanos: 5 } } })
assert.equal([...root.windows].sort((x, y) => root.recency(x) - root.recency(y))[0].address, "5")

// Moving between workspaces, and closing.
send({ WindowOpenedOrChanged: { window: win(5, 7, 1, 1, 1920, 1000) } })
assert.deepEqual(ids(root.workspaceWindows(7)), ["5"])
send({ WindowClosed: { id: 4 } })
assert.ok(first.dead && !root.byId(4))
send({ WindowsChanged: { windows: [win(5, 7, 1, 1, 1920, 1000)] } })
assert.deepEqual(ids(root.windows), ["5"], "a full list replaces what we had")
root.handleEvent("not json"); send({ SomethingNew: {} })

// Commands name windows and workspaces by id; a move doesn't take the focus.
root.focusWindow(root.byId(5)); root.moveWindow(root.byId(5), 9); root.closeWindow(root.byId(5)); root.focusWorkspace(9, screen)
assert.deepEqual(root.sent, [["FocusWindow", { id: 5 }],
  ["MoveWindowToWorkspace", { window_id: 5, reference: { Id: 9 }, focus: false }],
  ["CloseWindow", { id: 5 }], ["FocusWorkspace", { reference: { Id: 9 }, skip_animation: false }]])

// Both adapters offer the grid the same things.
const api = file => new Set([...readFileSync(new URL("../wm/" + file, import.meta.url), "utf8")
  .matchAll(/^  (?:function|signal|(?:readonly )?property \w+) (\w+)/gm)].map(m => m[1]))
const view = readFileSync(new URL("../LauncherView.qml", import.meta.url), "utf8")
const optional = ["currentBlocks", "workspaceBlocks"]   // debugState only
for (const [, name] of view.matchAll(/root\.wm\.(\w+)/g))
  for (const file of ["HyprlandWm.qml", "NiriWm.qml"])
    if (!optional.includes(name)) assert.ok(api(file).has(name), `${file} lacks ${name}`)
console.log("ok niri-wm")
