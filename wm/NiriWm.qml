import Quickshell
import Quickshell.Io
import QtQuick 6.0

// The window manager as the grid sees it, for niri. Same interface as
// HyprlandWm.qml, fed by niri's IPC socket: one JSON value per line.
//
// Differences that show: niri has no live window capture Quickshell can use,
// so cards show icons; swipes can't be bound, so gesture() never fires; and
// workspaces come and go, with an empty one always waiting at the end.
Scope {
  id: root

  property bool active: false
  readonly property bool previews: false
  property var windows: []
  property var workspaces: []
  readonly property var focused: root.workspaces.find(function(w) { return w.is_focused }) || null
  readonly property string focusedMonitor: root.focused ? String(root.focused.output || "") : ""
  readonly property int focusedWorkspace: root.focused ? root.focused.id : 0

  signal gesture(string data)

  function refresh() {}   // the event stream keeps everything current

  // ---- events ----

  // One object per window, kept for its lifetime: the cards rebuild whenever
  // the list or a binding on it changes, and a terminal that animates its title
  // must not do that.
  Component {
    id: windowType
    QtObject {
      property string address
      property string title
      property string appId
      property var workspace: null
      property bool floating
      property var layout: null
      property real focusTime: 0
    }
  }

  function updateWindow(raw) {
    var address = String(raw.id)
    var window = root.windows.find(function(w) { return w.address === address })
    var isNew = !window
    if (isNew) window = windowType.createObject(root, { address: address })
    window.title = raw.title || ""
    window.appId = raw.app_id || ""
    window.floating = raw.is_floating === true
    if (!window.workspace || window.workspace.id !== raw.workspace_id)
      window.workspace = raw.workspace_id === null ? null : { id: raw.workspace_id }
    root.setLayout(window, raw.layout)
    root.setFocusTime(window, raw.focus_timestamp)
    return isNew ? window : null
  }

  function setLayout(window, layout) {
    if (JSON.stringify(window.layout) !== JSON.stringify(layout)) window.layout = layout
  }

  function setFocusTime(window, stamp) {
    window.focusTime = stamp ? stamp.secs + stamp.nanos / 1e9 : 0
  }

  function removeWindows(keep) {
    var gone = root.windows.filter(function(w) { return !keep(w) })
    if (gone.length === 0) return
    root.windows = root.windows.filter(keep)
    gone.forEach(function(w) { w.destroy(1000) })   // after the cards have let go
  }

  function byId(id) { return root.windows.find(function(w) { return w.address === String(id) }) }

  function handleEvent(line) {
    var event
    try { event = JSON.parse(line) } catch (e) { return }
    var e
    if ((e = event.WindowsChanged)) {
      var ids = e.windows.map(function(w) { return String(w.id) })
      root.removeWindows(function(w) { return ids.indexOf(w.address) >= 0 })
      var added = e.windows.map(root.updateWindow).filter(function(w) { return w })
      if (added.length > 0) root.windows = root.windows.concat(added)
    } else if ((e = event.WindowOpenedOrChanged)) {
      var opened = root.updateWindow(e.window)
      if (opened) root.windows = root.windows.concat([opened])
    } else if ((e = event.WindowClosed)) {
      root.removeWindows(function(w) { return w.address !== String(e.id) })
    } else if ((e = event.WindowLayoutsChanged)) {
      e.changes.forEach(function(change) {
        var window = root.byId(change[0])
        if (window) root.setLayout(window, change[1])
      })
    } else if ((e = event.WindowFocusTimestampChanged)) {
      var stamped = root.byId(e.id)
      if (stamped) root.setFocusTime(stamped, e.focus_timestamp)
    } else if ((e = event.WorkspacesChanged)) {
      root.workspaces = e.workspaces
    } else if ((e = event.WorkspaceActivated)) {
      var target = root.workspaces.find(function(w) { return w.id === e.id })
      if (!target) return
      root.workspaces = root.workspaces.map(function(w) {
        return Object.assign({}, w, {
          is_active: w.output === target.output ? w.id === e.id : w.is_active,
          is_focused: e.focused ? w.id === e.id : w.is_focused
        })
      })
    }
  }

  Socket {
    id: events
    path: Quickshell.env("NIRI_SOCKET")
    connected: true
    parser: SplitParser { onRead: function(line) { root.handleEvent(line) } }
    onConnectedChanged: {
      if (connected) { write('"EventStream"\n'); flush() }
      else retry.restart()
    }
  }

  // Requests can't share the event stream's connection.
  property var queue: []

  Socket {
    id: requests
    path: Quickshell.env("NIRI_SOCKET")
    connected: true
    parser: SplitParser {
      onRead: function(line) { if (line.indexOf('{"Err"') === 0) console.warn("app-grid: niri:", line) }
    }
    onConnectedChanged: {
      if (connected) { root.queue.forEach(function(q) { write(q) }); root.queue = []; flush() }
      else retry.restart()
    }
  }

  Timer {
    id: retry
    interval: 1000
    onTriggered: { events.connected = true; requests.connected = true }
  }

  function action(name, args) {
    var body = {}
    body[name] = args
    var line = JSON.stringify({ Action: body }) + "\n"
    if (!requests.connected) { root.queue = root.queue.concat([line]); return }
    requests.write(line)
    requests.flush()
  }

  // niri starts the program itself, in its own scope and environment, so it
  // doesn't depend on the grid staying up.
  function spawn(argv) { root.action("Spawn", { command: argv }) }

  // ---- windows ----

  function appId(window) { return window ? String(window.appId || "") : "" }
  function recency(window) { return -window.focusTime }
  function captureSource(window) { return null }

  function column(window) {
    var pos = window.layout ? window.layout.pos_in_scrolling_layout : null
    return pos || [1e6, 1]
  }

  // Tiled in reading order, floating on top.
  function workspaceWindows(id) {
    var here = root.windows.filter(function(w) { return w.workspace && w.workspace.id === id })
    here.sort(function(a, b) {
      if (a.floating !== b.floating) return a.floating ? 1 : -1
      var p = root.column(a), q = root.column(b)
      return p[0] - q[0] || p[1] - q[1]
    })
    return here
  }

  // Columns run off the side of the screen, so a card shows the whole strip,
  // shrunk until it fits, rather than whichever part is scrolled into view.
  function geometry(window, screen) {
    if (!window.layout || !screen) return null
    var size = window.layout.tile_size
    if (window.floating || !window.workspace) {
      var at = window.layout.tile_pos_in_workspace_view
        || [(screen.width - size[0]) / 2, (screen.height - size[1]) / 2]
      return { x: at[0], y: at[1], width: size[0], height: size[1] }
    }
    var mine = root.column(window)
    var widths = ({}), heights = ({}), above = 0
    root.workspaceWindows(window.workspace.id).forEach(function(w) {
      if (w.floating || !w.layout) return
      var pos = root.column(w), tile = w.layout.tile_size
      widths[pos[0]] = Math.max(widths[pos[0]] || 0, tile[0])
      heights[pos[0]] = (heights[pos[0]] || 0) + tile[1]
      if (pos[0] === mine[0] && pos[1] < mine[1]) above += tile[1]
    })
    var before = 0, total = 0, tallest = 0
    for (var c in widths) {
      if (Number(c) < mine[0]) before += widths[c]
      total += widths[c]
      tallest = Math.max(tallest, heights[c])
    }
    var scale = Math.min(1, screen.width / total, screen.height / tallest)
    return { x: (screen.width - total * scale) / 2 + before * scale,
             y: (screen.height - tallest * scale) / 2 + above * scale,
             width: size[0] * scale, height: size[1] * scale }
  }

  function focusWindow(window) { root.action("FocusWindow", { id: Number(window.address) }) }
  function closeWindow(window) { root.action("CloseWindow", { id: Number(window.address) }) }
  function moveWindow(window, id) {
    root.action("MoveWindowToWorkspace",
      { window_id: Number(window.address), reference: { Id: id }, focus: false })
  }

  // ---- workspaces ----

  function onScreen(screen) {
    return root.workspaces.filter(function(w) { return !screen || w.output === screen.name })
      .sort(function(a, b) { return a.idx - b.idx })
  }

  function workspaceIds(screen) { return root.onScreen(screen).map(function(w) { return w.id }) }

  function workspaceLabel(id) {
    var workspace = root.workspaces.find(function(w) { return w.id === id })
    return workspace ? String(workspace.name || workspace.idx) : ""
  }

  // The nth workspace on the screen, or 0 if it has fewer.
  function nthWorkspace(screen, n) {
    var workspace = root.onScreen(screen)[n - 1]
    return workspace ? workspace.id : 0
  }

  // By id, which also takes the focus to the workspace's own monitor.
  function focusWorkspace(id, screen) {
    root.action("FocusWorkspace", { reference: { Id: id }, skip_animation: false })
  }
}
