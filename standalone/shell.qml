//@ pragma ShellId app-grid
import Quickshell
import Quickshell.Io
import QtQuick

// The app grid as its own small Quickshell program, for desktops without
// omarchy-shell. This file plays the part Omarchy's shell plays for the
// plugin; ./app-grid starts it and opens the grid.
ShellRoot {
  id: root

  readonly property bool opened: view.item ? view.item.opened : false

  // Quickshell maps this folder to its own URL scheme and lets nothing out of
  // it by relative path, so the shared files are loaded by absolute one.
  readonly property string shared: "file://" + Quickshell.shellDir.split("/").slice(0, -1).map(encodeURIComponent).join("/")

  AppLibrary {
    id: library
    spawn: function(argv) {
      if (view.item.wm.spawn) view.item.wm.spawn(argv)
      else Quickshell.execDetached(argv)
    }
  }

  // What LauncherView.qml knows as `shell`.
  QtObject {
    id: host
    readonly property var appLibrary: library
    readonly property bool canUninstall: false
    readonly property string prefsPath:
      (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/app-grid/app-grid.json"
    function hide(id) { view.item.close() }
    // Prints the path of the picture on that monitor.
    function wallpaperCommand(monitor) { return ["noctalia", "msg", "wallpaper-get", monitor] }
  }

  Loader {
    id: view
    Component.onCompleted: {
      var props = { shell: host }
      if (Quickshell.env("NIRI_SOCKET")) props.wm = Qt.createComponent(root.shared + "/wm/NiriWm.qml").createObject(root)
      setSource(root.shared + "/LauncherView.qml", props)
    }
  }

  IpcHandler {
    target: "grid"
    function toggle(): void { if (root.opened) view.item.close(); else view.item.open("{}") }
    function open(): void { view.item.open("{}") }
    function close(): void { view.item.close() }
    function debugState(): string { return view.item ? view.item.debugState() : "not loaded" }
    function ready(): bool { return !!view.item }
  }
}
