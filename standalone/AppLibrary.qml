import Quickshell
import Quickshell.Io
import QtQuick
import "AppSearch.js" as AppSearch

// The part of Omarchy's application library the grid uses.
Item {
  id: root

  property var spawn: null
  property var hiddenIds: ({})

  signal appsChanged()
  signal removalNeedsTerminal()

  function entryName(entry) { return AppSearch.entryName(entry) }

  function sortedEntries(query) {
    return AppSearch.sortedEntries(DesktopEntries.applications.values || [], query,
      function(entry) { return root.hiddenIds[String(entry.id)] === true })
  }

  function iconSource(icon) {
    var name = String(icon || "")
    if (/^(file|image):\/\//.test(name)) return name
    if (name.charAt(0) === "/") return "file://" + name.split("/").map(encodeURIComponent).join("/")
    return (name && Quickshell.iconPath(name, true)) || Quickshell.iconPath("application-x-executable", true)
  }

  function refreshIcons() {}   // Qt looks icons up itself here

  // gtk-launch resolves the entry: field codes, Terminal=true, DBus activation.
  function launch(desktopId, name) { root.spawn(["gtk-launch", "--", desktopId + ".desktop"]) }

  // Quickshell already leaves out Hidden and NoDisplay entries, but doesn't
  // read OnlyShowIn and NotShowIn.
  Process {
    id: scan
    property var found: ({})
    command: ["bash", Quickshell.shellPath("hidden-entries.sh"),
              Quickshell.env("XDG_CURRENT_DESKTOP") || ""]
    stdout: SplitParser { onRead: function(line) { scan.found[line] = true } }
    onStarted: found = ({})
    onExited: function(code) {
      if (code !== 0) return
      root.hiddenIds = found
      root.appsChanged()
    }
  }

  Timer { id: rescan; interval: 500; onTriggered: if (scan.running) restart(); else scan.running = true }

  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() { root.appsChanged(); rescan.restart() }
  }

  Component.onCompleted: scan.running = true
}
