// node tests/strip-keys.mjs
// Runs the real strip* function bodies from LauncherView.qml against a stub
// root, and the workspace functions of the Hyprland adapter against a fake
// Hyprland.
import { readFileSync } from "node:fs"
import assert from "node:assert/strict"

const read = name => readFileSync(new URL("../" + name, import.meta.url), "utf8")
const view = read("LauncherView.qml"), hypr = read("wm/HyprlandWm.qml")

function fn(name, qml = view) {
  const at = qml.indexOf(`  function ${name}(`)
  assert.ok(at >= 0, `${name} not found`)
  let depth = 0
  for (let i = qml.indexOf("{", at); i < qml.length; i++) {
    if (qml[i] === "{") depth++
    else if (qml[i] === "}" && --depth === 0) return qml.slice(at + 2, i + 1)
  }
  throw new Error(`${name}: unbalanced braces`)
}

const win = (address, ws) => ({ address, title: "t" + address, ws, get workspace() { return { id: this.ws } } })
function setup(windows, expanded = true, ids = [1, 2, 3]) {
  const log = []
  const root = {
    zone: "grid", stripWs: 0, stripWindow: "", stripMove: "", stripHint: "", stripExpanded: expanded,
    wm: { windows, focusedWorkspace: 2 },
    dragActive: false, menuEntry: null, openFolderId: "",
    workspaceIds: () => ids,
    workspaceWindows: id => windows.filter(w => w.ws === id),
    windowTitle: t => t.title, workspaceHint: id => "ws" + id,
    moveWindow: (t, id) => log.push(["move", t.address, id]),
    closeWindow: t => log.push(["close", t.address]),
    focusWindow: t => log.push(["focus", t.address]),
    focusWorkspace: id => log.push(["ws", id]),
  }
  for (const n of ["stripWindows", "stripToplevel", "stripValidate", "stripSelect", "stripEnter",
                   "stripLeave", "stripStep", "stripCycle", "stripShift", "stripClose", "stripActivate"])
    root[n] = new Function("root", `return ${fn(n)}`)(root)
  return { root, log }
}
const sel = r => [r.stripWs, r.stripWindow]

{ // enter on the focused workspace; Left/Right clamp
  const { root } = setup([])
  assert.ok(root.stripEnter()); assert.deepEqual(sel(root), [2, ""])
  root.stripStep(5); assert.equal(root.stripWs, 3)
  root.stripStep(-9); assert.equal(root.stripWs, 1)
  root.menuEntry = {}; root.zone = "grid"
  assert.equal(root.stripEnter(), false, "entered with a menu open")
}
{ // Tab wraps card -> windows -> card; collapsed it steps workspaces instead
  const { root } = setup([win("a", 2), win("b", 2)])
  root.stripEnter()
  root.stripCycle(1); assert.deepEqual(sel(root), [2, "a"])
  root.stripCycle(1); root.stripCycle(1); assert.deepEqual(sel(root), [2, ""])
  root.stripCycle(-1); assert.deepEqual(sel(root), [2, "b"])
  root.stripExpanded = false; root.stripCycle(1); assert.deepEqual(sel(root), [3, ""])
}
{ // Shift+Right moves, the selection follows, a second press still works
  const { root, log } = setup([win("a", 2)])
  root.stripEnter(); root.stripCycle(1)
  root.stripShift(1); root.stripShift(-1)
  assert.deepEqual(log, [["move", "a", 3], ["move", "a", 2]])
  root.stripShift(-1); root.stripShift(-1); root.stripShift(-1)
  assert.deepEqual(sel(root), [1, "a"], "moved past the first id")
  assert.equal(root.stripWindow, "a", "pending move lost the selection")
  const card = setup([]).root; card.stripEnter(); card.stripShift(1)
  assert.equal(card.stripWs, 2, "Shift on a card moved something")
}
{ // Delete selects the neighbour before closing; the last one picks the previous
  const { root, log } = setup([win("a", 2), win("b", 2), win("c", 2)])
  root.stripEnter(); root.stripCycle(1)
  root.stripClose(); assert.deepEqual(sel(root), [2, "b"]); assert.deepEqual(log, [["close", "a"]])
  root.stripSelect(2, "c"); root.stripClose(); assert.equal(root.stripWindow, "b")
  root.stripSelect(2, "b"); root.stripClose(); root.stripSelect(2, "b")
}
{ // gone address -> card; gone workspace -> focused one; Enter; drag blocks keys
  const { root, log } = setup([win("a", 2)])
  root.stripEnter(); root.stripCycle(1)
  root.wm.windows.length = 0
  root.stripActivate(); assert.deepEqual(log, [["ws", 2]]); assert.equal(root.stripWindow, "")
  root.stripWs = 9; root.stripStep(0); assert.equal(root.stripWs, 2)
  root.dragActive = true; root.stripStep(1); assert.equal(root.stripWs, 2)
  root.stripActivate(); assert.equal(log.length, 1)
}
{ // moved from outside: selection follows the window, or drops if it left the strip
  const w = win("a", 2), { root, log } = setup([w])
  root.stripEnter(); root.stripCycle(1)
  w.ws = 3; root.stripClose(); assert.deepEqual(log, [["close", "a"]])
  assert.equal(root.stripWs, 3, "stayed on the old workspace")
  root.stripSelect(3, "a"); w.ws = 7; root.stripValidate()
  assert.equal(root.stripWindow, "", "kept a window that left the strip")
  // a pending keyboard move survives validation, and clears once it lands
  const m = win("b", 1), p = setup([m]).root
  p.stripEnter(); p.stripWs = 1; p.stripSelect(1, "b"); p.stripShift(1)
  p.stripValidate(); assert.deepEqual(sel(p), [2, "b"]); m.ws = 2; p.stripValidate()
  assert.equal(p.stripMove, "")
}
{ // move requested, strip left before it was seen landing, then reselected
  const w = win("a", 2), { root, log } = setup([w])
  root.stripEnter(); root.stripCycle(1); root.stripShift(1)
  root.stripLeave(); w.ws = 3
  root.stripEnter(); root.stripStep(1); root.stripCycle(1)
  assert.deepEqual(sel(root), [3, "a"])
  w.ws = 7; root.stripClose()
  assert.equal(log.length, 1, "closed a window that left the strip on stale protection")
}
{ // opening a menu or folder leaves the strip (real handler bodies)
  const run = name => {
    const at = view.indexOf(`  ${name}:`), end = view.indexOf("\n\n", at)
    return new Function("root", "searchInput", view.slice(at, end).replace(`${name}:`, ""))
  }
  for (const [name, set] of [["onMenuEntryChanged", r => r.menuEntry = {}], ["onOpenFolderIdChanged", r => r.openFolderId = "f"]]) {
    const { root } = setup([]); root.stripEnter()
    set(root); run(name)(root, { forceActiveFocus() {} })
    assert.equal(root.zone, "grid", `${name} left the strip open`)
  }
}
{ // the strip uses this monitor's Omarchy block of ten: ids, placeholders, labels, dispatch
  const screen = name => ({ name })
  const mon = (name, active) => ({ name, activeWorkspace: active ? { id: active } : null })
  const ws = (id, name) => ({ id, monitor: { name } })
  const Hyprland = {
    workspaces: { values: [ws(-98, "eDP-2"), ws(1, "eDP-2"), ws(4, "eDP-2"), ws(51, "DP-1"), ws(53, "DP-1")] },
    monitorFor: s => ({ "eDP-2": mon("eDP-2", 1), "DP-1": mon("DP-1", 53), "DP-3": mon("DP-3", 0) })[s.name],
  }
  const log = []
  Hyprland.dispatch = d => log.push(d)
  const make = (name, blocks = {}) => {
    const root = { workspaceBlocks: blocks }
    for (const n of ["workspaceBase", "workspaceLabel", "workspaceIds", "nthWorkspace", "focusWorkspace"])
      root[n] = new Function("root", "Hyprland", `return ${fn(n, hypr)}`)(root, Hyprland)
    return { ...root, workspaceIds: () => root.workspaceIds(screen(name)), nth: n => root.nthWorkspace(screen(name), n) }
  }
  assert.deepEqual(make("eDP-2").workspaceIds(), [1, 2, 3, 4, 5])
  assert.deepEqual(make("DP-1").workspaceIds(), [51, 52, 53, 54, 55], "fallback block from the active workspace")
  assert.deepEqual(make("DP-1", { "DP-1": 2 }).workspaceIds(), [21, 22, 23, 24, 25, 51, 53], "file's block wins; guests stay")
  assert.deepEqual(make("DP-3").workspaceIds(), [2, 3, 5], "no block known: block 0, other monitors' ids hidden")
  assert.deepEqual([1, 10, 51, 60].map(make("DP-1").workspaceLabel), ["1", "0", "1", "0"])
  assert.equal(make("DP-1").nth(3), 53, "Ctrl+3 is the third of this monitor's block")
  make("DP-1").focusWorkspace(53, screen("DP-1"))
  assert.deepEqual(log, ['hl.dsp.focus({ monitor = "DP-1" })', 'hl.dsp.focus({ workspace = "53" })'],
    "monitor first, then the workspace")
}
{ // switching waits for the grid to be gone, and is told which screen the grid was on
  const calls = []
  const root = { targetScreen: { name: "DP-1" }, afterClose: a => root.pending = a,
                 wm: { focusWorkspace: (id, s) => calls.push([id, s.name]), focusWindow: w => calls.push([w]) } }
  for (const n of ["focusWorkspace", "focusWindow"]) root[n] = new Function("root", `return ${fn(n)}`)(root)
  root.focusWorkspace(53)
  assert.deepEqual(calls, []); root.pending(); assert.deepEqual(calls, [[53, "DP-1"]])
  root.focusWindow("w"); assert.equal(calls.length, 1); root.pending(); assert.deepEqual(calls[1], ["w"])
}
{ // the block file: unplugged monitors have no connector; 4.6's path beats the stale 4.5 one
  const parse = new Function(`return ${fn("parseWorkspaceBlocks", hypr)}`)()
  assert.deepEqual(parse("0\teDP-1\tAU Optronics\n1\t\tTEST-1\n2\tDP-1\tDell\n"), { "eDP-1": 0, "DP-1": 2 })
  assert.deepEqual(parse(""), {})
  assert.match(hypr, /omarchyState \+ "\/monitors\/workspaces"[\s\S]*?onLoaded: root\.currentBlocks = /)
  assert.match(hypr, /omarchyState \+ "\/monitor-workspaces"[\s\S]*?onLoaded: root\.legacyBlocks = /)
  assert.match(hypr, /workspaceBlocks: root\.currentBlocks \|\| root\.legacyBlocks/)
}
console.log("ok strip-keys")
