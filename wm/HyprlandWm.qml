import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick 6.0

// The window manager as the grid sees it, for Omarchy on Hyprland. The grid
// only talks to this interface; NiriWm.qml is the same thing for niri.
//
// Windows are opaque to the grid except for `address` (a unique string),
// `title` and `workspace.id`; anything else goes through a function here.
Scope {
  id: root

  // Set by the grid while it is open.
  property bool active: false

  // Can a window be captured for a live picture?
  readonly property bool previews: true
  readonly property var windows: Hyprland.toplevels.values
  readonly property string focusedMonitor: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
  readonly property int focusedWorkspace: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 0

  // Touchpad swipe events: "up-begin", "up-at <travel> <ms>", "up-end <cancelled> <ms>", same for down.
  signal gesture(string data)

  // ---- windows ----
  //
  // A toplevel carries title and app id directly, but geometry only lives in
  // lastIpcObject, which Quickshell fills on refreshToplevels(). Refresh when
  // the grid opens and whenever Hyprland reports a window change while it's up.

  function refresh() { Hyprland.refreshToplevels() }

  Timer { id: windowRefresh; interval: 80; onTriggered: root.refresh() }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (root.active && /window|floating|fullscreen/.test(event.name)) windowRefresh.restart()
      // hypr/launcher-gesture.lua puts `omarchy-app-grid:...` on the event socket.
      if (event.name !== "custom") return
      var data = String(event.data || "")
      if (data.indexOf("omarchy-app-grid:") === 0) root.gesture(data.substring("omarchy-app-grid:".length))
    }
  }

  function appId(window) {
    if (!window) return ""
    if (window.wayland && window.wayland.appId) return String(window.wayland.appId)
    var ipc = window.lastIpcObject
    return ipc && ipc["class"] ? String(ipc["class"]) : ""
  }

  // Lower is more recent.
  function recency(window) {
    var h = window.lastIpcObject ? window.lastIpcObject.focusHistoryID : undefined
    return h === undefined ? 1e9 : h
  }

  // Where the window sits on `screen`, or null until Hyprland has said.
  function geometry(window, screen) {
    var ipc = window.lastIpcObject
    if (!ipc || !ipc.at || !ipc.size) return null
    return { x: ipc.at[0] - (screen ? screen.x : 0), y: ipc.at[1] - (screen ? screen.y : 0),
             width: ipc.size[0], height: ipc.size[1] }
  }

  function captureSource(window) { return window.wayland }

  // Tiled first, floating on top, the way they stack on screen.
  function workspaceWindows(id) {
    var workspace = root.workspaceById(id)
    if (!workspace) return []
    var values = workspace.toplevels.values.slice()
    return values.filter(function(t) { return !(t.lastIpcObject && t.lastIpcObject.floating) })
      .concat(values.filter(function(t) { return !!(t.lastIpcObject && t.lastIpcObject.floating) }))
  }

  // HyprlandToplevel.address comes without the 0x the dispatcher wants.
  function windowSelector(window) {
    var address = String((window && window.address) || "")
    if (address.length === 0) return ""
    return 'window = "address:' + (address.indexOf("0x") === 0 ? "" : "0x") + address + '"'
  }

  // Hyprland's config is Lua, so a bare "workspace 2" is parsed as Lua and
  // dies ("')' expected near '2'") -- dispatchers have to be spelled the way
  // Omarchy's bindings/tiling.lua spells them.
  function focusWindow(window) {
    var selector = root.windowSelector(window)
    if (selector) Hyprland.dispatch('hl.dsp.focus({ ' + selector + ' })')
  }

  function moveWindow(window, id) {
    var selector = root.windowSelector(window)
    if (selector) Hyprland.dispatch('hl.dsp.window.move({ ' + selector + ', workspace = "' + id + '", follow = false })')
  }

  // The polite close, so an unsaved editor still asks.
  function closeWindow(window) {
    var selector = root.windowSelector(window)
    if (selector) Hyprland.dispatch('hl.dsp.window.close({ ' + selector + ' })')
  }

  // ---- workspaces ----

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++)
      if (values[i].id === id) return values[i]
    return null
  }

  // Omarchy gives each monitor a block of ten ids (1-10, 11-20, ...) and
  // labels them 1-10; see default/hypr/monitor-workspaces.lua. The bar reads
  // connector -> block from this file, and so does the strip. Omarchy 4.6
  // moved the file and leaves the 4.5 one behind to go stale, so the old path
  // only counts while the new one can't be read.
  property var currentBlocks: null
  property var legacyBlocks: ({})
  readonly property var workspaceBlocks: root.currentBlocks || root.legacyBlocks
  readonly property string omarchyState: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy"

  FileView {
    path: root.omarchyState + "/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.currentBlocks = root.parseWorkspaceBlocks(text())
    onLoadFailed: root.currentBlocks = null
  }

  FileView {
    path: root.omarchyState + "/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.legacyBlocks = root.parseWorkspaceBlocks(text())
    onLoadFailed: root.legacyBlocks = ({})
  }

  // Lines of "block<TAB>connector<TAB>identity"; the connector is empty for a
  // monitor that isn't plugged in.
  function parseWorkspaceBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    return next
  }

  // First id of this monitor's block, less one. Until Hyprland has written
  // the file, the workspace the monitor shows is in its own block.
  function workspaceBase(screen) {
    var block = screen ? root.workspaceBlocks[screen.name] : undefined
    if (block === undefined) {
      var monitor = screen ? Hyprland.monitorFor(screen) : null
      var active = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : 0
      block = active > 0 ? Math.floor((active - 1) / 10) : 0
    }
    return block * 10
  }

  // What Omarchy's bar shows: the slot in the block, with 10 as "0".
  function workspaceLabel(id) {
    var slot = (id - 1) % 10 + 1
    return slot === 10 ? "0" : String(slot)
  }

  // The nth workspace of the screen's block, as SUPER+n is in Omarchy.
  function nthWorkspace(screen, n) { return root.workspaceBase(screen) + n }

  // The strip follows the monitor where the grid opened: a workspace
  // that lives on another monitor isn't this screen's to switch to. Ids that
  // don't exist anywhere yet stay listed -- switching to one creates it here.
  function workspaceIds(screen) {
    var monitor = screen
    var values = Hyprland.workspaces.values
    var ids = []
    var exists = ({})
    for (var i = 0; i < values.length; i++) {
      var ws = values[i]
      if (ws.id < 1) continue
      exists[ws.id] = true
      // By name: it's the one identifier confirmed to resolve on both
      // objects, and comparing two undefined ids would silently match.
      if (!monitor || !ws.monitor || ws.monitor.name === monitor.name) ids.push(ws.id)
    }
    var base = root.workspaceBase(screen)
    for (var n = base + 1; n <= base + 5; n++) if (!exists[n]) ids.push(n)
    ids.sort(function(left, right) { return left - right })
    return ids
  }

  function focusWorkspace(id, screen) {
    if (screen) Hyprland.dispatch('hl.dsp.focus({ monitor = ' + JSON.stringify(screen.name) + ' })')
    Hyprland.dispatch('hl.dsp.focus({ workspace = "' + id + '" })')
  }
}
