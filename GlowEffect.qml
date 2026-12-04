import QtQuick
import QtQuick.Shapes

// The light drawn over one waiting window, sized to it. Pure drawing, with no
// shell imports, so it can be rendered on its own (see tools/preview.sh).
//
// Modeled on the edge glow dictation tools draw on the focused window: a band
// of light inside every edge, pooling along the bottom (and, with `corners`,
// up the lower corners), over a faint wash of the whole window, all breathing
// with `phase`.
Item {
  id: glow

  property color glowColor: "#4ade80"
  // Scales every alpha, 0 to 2.
  property real strength: 1
  // 0 to 1: the breath. The caller animates it.
  property real phase: 0.7
  // Light pooling up from the two lower corners. The waiting glow goes
  // without; the gold landing keeps them.
  property bool corners: false

  // How lit the glow is: barely there at the bottom of the breath, at most
  // `peak` at the top. Every alpha below is its value at full light, times this.
  property real floor: 0.08
  property real peak: 0.7
  readonly property real level: glow.floor + (glow.peak - glow.floor) * glow.phase

  clip: true

  function tint(alpha) {
    return Qt.rgba(glow.glowColor.r, glow.glowColor.g, glow.glowColor.b, Math.max(0, Math.min(1, alpha * glow.level * glow.strength)))
  }

  // The glow color mixed toward white, for the hottest part of the light.
  function hot(alpha) {
    var c = glow.glowColor
    return Qt.rgba(c.r + (1 - c.r) * 0.55, c.g + (1 - c.g) * 0.55, c.b + (1 - c.b) * 0.55, Math.max(0, Math.min(1, alpha * glow.level * glow.strength)))
  }

  readonly property real edge: Math.max(26, Math.min(glow.width, glow.height) * 0.06)
  readonly property real bottomDepth: Math.min(glow.height * 0.38, 320)
  readonly property real cornerRadius: Math.min(Math.max(glow.width, glow.height) * 0.45, 540)

  // A wash over the whole window.
  Rectangle {
    anchors.fill: parent
    color: glow.tint(0.18)
  }

  // A band of light inside the top and side edges.
  Rectangle {
    anchors { left: parent.left; right: parent.right; top: parent.top }
    height: glow.edge
    gradient: Gradient {
      GradientStop { position: 0; color: glow.hot(0.95) }
      GradientStop { position: 0.25; color: glow.tint(0.6) }
      GradientStop { position: 1; color: glow.tint(0) }
    }
  }
  Rectangle {
    anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
    width: glow.edge * 1.3
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: glow.hot(1) }
      GradientStop { position: 0.25; color: glow.tint(0.65) }
      GradientStop { position: 1; color: glow.tint(0) }
    }
  }
  Rectangle {
    anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
    width: glow.edge * 1.3
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0; color: glow.tint(0) }
      GradientStop { position: 0.75; color: glow.tint(0.65) }
      GradientStop { position: 1; color: glow.hot(1) }
    }
  }

  // Pooling along the bottom, hottest right at the edge.
  Rectangle {
    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
    height: glow.bottomDepth
    gradient: Gradient {
      GradientStop { position: 0; color: glow.tint(0) }
      GradientStop { position: 0.5; color: glow.tint(0.3) }
      GradientStop { position: 0.85; color: glow.tint(0.6) }
      GradientStop { position: 1; color: glow.hot(0.9) }
    }
  }

  // The lower corners.
  Shape {
    anchors.fill: parent
    visible: glow.corners

    ShapePath {
      strokeWidth: -1
      fillGradient: RadialGradient {
        centerX: 0; centerY: glow.height; centerRadius: glow.cornerRadius
        focalX: 0; focalY: glow.height
        GradientStop { position: 0; color: glow.hot(0.9) }
        GradientStop { position: 0.35; color: glow.tint(0.5) }
        GradientStop { position: 1; color: glow.tint(0) }
      }
      startX: 0; startY: 0
      PathLine { x: glow.width; y: 0 }
      PathLine { x: glow.width; y: glow.height }
      PathLine { x: 0; y: glow.height }
      PathLine { x: 0; y: 0 }
    }

    ShapePath {
      strokeWidth: -1
      fillGradient: RadialGradient {
        centerX: glow.width; centerY: glow.height; centerRadius: glow.cornerRadius
        focalX: glow.width; focalY: glow.height
        GradientStop { position: 0; color: glow.hot(0.9) }
        GradientStop { position: 0.35; color: glow.tint(0.5) }
        GradientStop { position: 1; color: glow.tint(0) }
      }
      startX: 0; startY: 0
      PathLine { x: glow.width; y: 0 }
      PathLine { x: glow.width; y: glow.height }
      PathLine { x: 0; y: glow.height }
      PathLine { x: 0; y: 0 }
    }
  }
}
