pragma Singleton
import QtQuick

// Omarchy's spacing and type scale, a notch larger: it is drawn for scaled
// laptop panels.
QtObject {
  id: root
  readonly property real scale: 1.15
  function space(px) { return px > 0 ? Math.max(1, Math.round(px * root.scale)) : 0 }

  readonly property QtObject font: QtObject {
    readonly property string family: Qt.application.font.family
    readonly property int caption: Math.round(10 * root.scale)
    readonly property int body: Math.round(12 * root.scale)
    readonly property int subtitle: Math.round(13 * root.scale)
    readonly property int heading: Math.round(16 * root.scale)
  }
}
