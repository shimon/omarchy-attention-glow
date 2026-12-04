import QtQuick
import QtQuick.Window
import ".."

// Renders GlowEffect over a background image, off screen, to a PNG, then quits.
// Driven by tools/preview.sh.
Window {
  id: win

  // The last command-line argument: {"width", "height", "background", "phase", "effect", "out"}.
  // For the landing effect, phase is its progress, 0 to 1..
  readonly property var settings: JSON.parse(Qt.application.arguments[Qt.application.arguments.length - 1])

  width: settings.width
  height: settings.height
  visible: true
  color: "#1e1e2e"

  Item {
    id: canvas
    anchors.fill: parent

    Image {
      anchors.fill: parent
      source: win.settings.background ? "file://" + win.settings.background : ""
      fillMode: Image.PreserveAspectCrop
    }

    GlowEffect {
      anchors.fill: parent
      visible: win.settings.effect !== "landing"
      phase: win.settings.phase
    }

    LandingEffect {
      anchors.fill: parent
      visible: win.settings.effect === "landing"
      autoplay: false
      progress: win.settings.phase
    }
  }

  Timer {
    interval: 300
    running: true
    onTriggered: canvas.grabToImage(function(result) {
      result.saveToFile(win.settings.out)
      Qt.quit()
    })
  }

  Timer {
    interval: 10000
    running: true
    onTriggered: Qt.quit()
  }
}
