pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// The three colours the grid uses, from the GTK palette Noctalia writes with
// its gtk4 template. Without that file, plain dark.
QtObject {
  id: root

  property color background: "#11131a"
  property color foreground: "#e6e8ee"
  property color accent: "#7aa2f7"

  function load(css) {
    function pick(name, fallback) {
      var m = new RegExp("@define-color\\s+" + name + "\\s+(#[0-9a-fA-F]{6})\\b").exec(css)
      return m ? m[1] : fallback
    }
    root.background = pick("window_bg_color", root.background)
    root.foreground = pick("window_fg_color", root.foreground)
    root.accent = pick("accent_bg_color", root.accent)
  }

  property FileView file: FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/gtk-4.0/noctalia.css"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.load(text())
  }
}
