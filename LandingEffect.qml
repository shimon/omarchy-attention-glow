import QtQuick
import QtQuick.Shapes

// A short "you made it" played once over a window that was waiting for you,
// when you focus it: its edges flash gold and fade, a soft gold ring ripples
// out from the middle to the edges, and sparkles twinkle around the frame.
// Pure drawing, with no shell imports, so tools/preview.sh can render it.
// Plays itself when `autoplay` is on; the shell plugin drives `progress`
// instead, from a shared clock.
Item {
  id: landing

  property color glowColor: "#fcd34d"
  property real strength: 1
  property int duration: 1200
  // 0 to 1 through the animation. Runs by itself unless `autoplay` is false.
  property real progress: 0
  property bool autoplay: true

  // Wait this long first, so a window arriving on a workspace that is still
  // sliding in has settled before the light starts.
  property int delay: 0
  property bool begun: !landing.autoplay

  signal finished()

  clip: true
  visible: landing.begun

  SequentialAnimation {
    running: landing.autoplay
    PauseAnimation { duration: landing.delay }
    ScriptAction { script: landing.begun = true }
    NumberAnimation {
      target: landing
      property: "progress"
      from: 0
      to: 1
      duration: landing.duration
      easing.type: Easing.OutCubic
    }
    ScriptAction { script: landing.finished() }
  }

  readonly property real t: landing.progress
  // From the middle to a corner.
  readonly property real reach: Math.sqrt(landing.width * landing.width + landing.height * landing.height) / 2
  // Strongest at the start, gone by the end.
  readonly property real fade: Math.pow(1 - landing.t, 2)

  function hot(alpha) {
    var c = landing.glowColor
    return Qt.rgba(c.r + (1 - c.r) * 0.6, c.g + (1 - c.g) * 0.6, c.b + (1 - c.b) * 0.6, Math.max(0, Math.min(1, alpha * landing.strength)))
  }
  function tint(alpha) {
    return Qt.rgba(landing.glowColor.r, landing.glowColor.g, landing.glowColor.b, Math.max(0, Math.min(1, alpha * landing.strength)))
  }

  // The edges flash gold, then fade.
  GlowEffect {
    anchors.fill: parent
    glowColor: landing.glowColor
    strength: landing.strength
    phase: 1
    floor: 0
    corners: true
    peak: landing.fade
  }

  // A ring of light rippling out from the middle to the edges.
  Shape {
    anchors.fill: parent

    ShapePath {
      strokeWidth: -1
      fillGradient: RadialGradient {
        centerX: landing.width / 2; centerY: landing.height / 2
        focalX: landing.width / 2; focalY: landing.height / 2
        centerRadius: Math.max(1, landing.reach * (0.12 + 0.95 * landing.t))
        GradientStop { position: 0; color: landing.tint(0) }
        GradientStop { position: 0.7; color: landing.tint(0) }
        GradientStop { position: 0.9; color: landing.hot(0.55 * (1 - landing.t)) }
        GradientStop { position: 1; color: landing.tint(0) }
      }
      startX: 0; startY: 0
      PathLine { x: landing.width; y: 0 }
      PathLine { x: landing.width; y: landing.height }
      PathLine { x: 0; y: landing.height }
      PathLine { x: 0; y: 0 }
    }
  }

  // Sparkles around the frame, each twinkling once, a little staggered.
  Repeater {
    model: 16

    Item {
      id: sparkle
      required property int index

      // Spread evenly-ish around the frame, a little inside the edge.
      readonly property real u: (0.137 + sparkle.index * 0.618034) % 1
      readonly property real inset: Math.min(landing.width, landing.height) * 0.07
      readonly property real w: landing.width - 2 * sparkle.inset
      readonly property real h: landing.height - 2 * sparkle.inset
      readonly property real along: sparkle.u * 2 * (sparkle.w + sparkle.h)
      readonly property point spot: sparkle.along < sparkle.w ? Qt.point(sparkle.inset + sparkle.along, sparkle.inset)
        : sparkle.along < sparkle.w + sparkle.h ? Qt.point(sparkle.inset + sparkle.w, sparkle.inset + sparkle.along - sparkle.w)
        : sparkle.along < 2 * sparkle.w + sparkle.h ? Qt.point(sparkle.inset + sparkle.w - (sparkle.along - sparkle.w - sparkle.h), sparkle.inset + sparkle.h)
        : Qt.point(sparkle.inset, sparkle.inset + sparkle.h - (sparkle.along - 2 * sparkle.w - sparkle.h))

      readonly property real delay: (sparkle.index % 6) * 0.07
      readonly property real life: Math.max(0, Math.min(1, (landing.t - sparkle.delay) / 0.5))
      readonly property real twinkle: Math.sin(Math.PI * sparkle.life)
      readonly property real size: 20 + (sparkle.index * 7) % 16
      readonly property real r: sparkle.size / 2

      x: sparkle.spot.x - sparkle.size / 2
      y: sparkle.spot.y - sparkle.size / 2 - 10 * sparkle.life
      width: sparkle.size
      height: sparkle.size
      opacity: sparkle.twinkle
      scale: 0.4 + 0.8 * sparkle.twinkle
      rotation: 40 * sparkle.life

      // A four-pointed star.
      Shape {
        anchors.fill: parent
        ShapePath {
          strokeWidth: -1
          fillColor: landing.hot(1)
          startX: sparkle.r; startY: 0
          PathLine { x: sparkle.r * 1.22; y: sparkle.r * 0.78 }
          PathLine { x: sparkle.r * 2; y: sparkle.r }
          PathLine { x: sparkle.r * 1.22; y: sparkle.r * 1.22 }
          PathLine { x: sparkle.r; y: sparkle.r * 2 }
          PathLine { x: sparkle.r * 0.78; y: sparkle.r * 1.22 }
          PathLine { x: 0; y: sparkle.r }
          PathLine { x: sparkle.r * 0.78; y: sparkle.r * 0.78 }
          PathLine { x: sparkle.r; y: 0 }
        }
      }
    }
  }
}
