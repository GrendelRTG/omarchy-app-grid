pragma Singleton
import QtQuick

QtObject {
  function alpha(c, opacity) { return Qt.rgba(c.r, c.g, c.b, opacity) }
  function fileUrl(path) { return path ? "file://" + String(path).split("/").map(encodeURIComponent).join("/") : "" }
}
