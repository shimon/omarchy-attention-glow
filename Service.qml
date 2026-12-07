import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// Attention Glow: windows that ask for attention glow instead of stealing focus.
//
// Omarchy lets any window that asks to be activated (a terminal bell from a
// finished agent, a link handed to the browser) take keyboard focus. Once the
// user agrees (a notification asks on first run, or holdFocusRequests in
// shell.json), this service turns that off at runtime, so the request marks
// the window urgent instead. An urgent window glows until it is focused: a band of light inside
// its edges, a little deeper along the bottom, breathing between barely there
// and lit (GlowEffect.qml). Focusing it plays a short gold "you made it"
// (LandingEffect.qml), so the right window is easy to spot even after
// switching workspaces. A key (SUPER + U by default) jumps to the latest one.
// The default key is bound only if nothing else uses it; a key the user sets
// in jumpKey replaces what was there.
//
// Nothing is written to the Hyprland config. The focus setting and the key are
// applied with `hyprctl eval` when the shell starts and again after every
// config reload. Removing the plugin and running `hyprctl reload` undoes both.
// The only file the plugin writes is its own entry in shell.json, when the
// user answers the first-run question or runs `holdFocusRequests on|off`.
//
// Which windows are waiting comes from Hyprland's events (urgent, then the
// window becoming active or closing), not Quickshell's `urgent` flag, which
// stays false for windows on the workspace you are looking at. Waiting windows
// are also tagged `attention` in Hyprland, so they survive a shell restart.
//
// Settings, all optional, in ~/.config/omarchy/shell.json:
//   "plugins": [{
//     "id": "io.github.shimon.attention-glow",
//     "color": "#4ade80",          the waiting glow
//     "landingColor": "#fcd34d",   the arrival
//     "strength": 1,               scales both, 0 to 2
//     "jumpKey": "SUPER + U",      "" binds nothing; the default only if free
//     "holdFocusRequests": true,   turns Hyprland's focus_on_activate off; unset
//                                  means not decided yet, so a notification asks
//     "landOnNewWindows": true     false skips the landing for windows that just opened
//   }]
Item {
  id: root

  // Injected by omarchy-shell.
  property var shell: null

  readonly property string pluginId: "io.github.shimon.attention-glow"
  readonly property string tag: "attention"

  // --- settings --------------------------------------------------------------

  readonly property string defaultJumpKey: "SUPER + U"

  property color glowColor: "#4ade80"
  property color landingColor: "#fcd34d"
  property real strength: 1
  property string jumpKey: root.defaultJumpKey
  // True when the user set jumpKey themselves. Only then may the jump key
  // replace a binding that's already on that key.
  property bool jumpKeyChosen: false
  // What already uses the default jump key, when that kept us from binding it.
  property string jumpKeyTakenBy: ""
  // Hold focus requests: turn Hyprland's focus_on_activate off so a window
  // that asks waits and glows. Off until the user says so.
  property bool holdFocus: false
  // Whether the user has decided (holdFocusRequests is in shell.json). Until
  // then, a notification asks.
  property bool holdFocusChosen: false
  // The plugin's entry in shell.json as last read, to write the answer back.
  property var rawEntry: ({})
  // Many apps ask for attention as their window opens, and then get focus
  // anyway, so a new window plays the landing too. This turns that off.
  property bool landOnNewWindows: true
  property bool settingsLoaded: false

  // Off when the user has turned animations off: then the glow holds still
  // and the landing is skipped.
  readonly property bool animate: Style.duration(1000) > 0

  readonly property var colorPattern: /^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/
  // "MOD + MOD + KEY": letters, digits and underscores only, so a key can be
  // passed to Hyprland's Lua without any chance of escaping the string.
  readonly property var keyPattern: /^[A-Za-z0-9_]+( \+ [A-Za-z0-9_]+)*$/

  function readSettings(text) {
    // An empty read is shell.json caught mid-write (truncated, not yet
    // filled), not a file without settings: wait for the next read.
    if (String(text || "").trim() === "") return
    var next = { color: "#4ade80", landingColor: "#fcd34d", strength: 1, jumpKey: root.defaultJumpKey, jumpKeyChosen: false, holdFocus: false, holdFocusChosen: false, landOnNewWindows: true, raw: {} }
    try {
      var config = JSON.parse(String(text))
      var plugins = Array.isArray(config.plugins) ? config.plugins : []
      for (var i = 0; i < plugins.length; i++) {
        var entry = plugins[i]
        if (!entry || entry.id !== root.pluginId) continue
        next.raw = entry
        if (typeof entry.color === "string" && root.colorPattern.test(entry.color)) next.color = entry.color
        if (typeof entry.landingColor === "string" && root.colorPattern.test(entry.landingColor)) next.landingColor = entry.landingColor
        if (typeof entry.strength === "number" && isFinite(entry.strength)) next.strength = Math.max(0, Math.min(2, entry.strength))
        if (entry.jumpKey === "" || (typeof entry.jumpKey === "string" && entry.jumpKey.length <= 64 && root.keyPattern.test(entry.jumpKey))) {
          next.jumpKey = entry.jumpKey
          next.jumpKeyChosen = true
        }
        if (typeof entry.holdFocusRequests === "boolean") {
          next.holdFocus = entry.holdFocusRequests
          next.holdFocusChosen = true
        } else if (typeof entry.stealFocus === "boolean") {
          // 1.0's name for the opposite setting.
          next.holdFocus = !entry.stealFocus
          next.holdFocusChosen = true
        }
        if (typeof entry.landOnNewWindows === "boolean") next.landOnNewWindows = entry.landOnNewWindows
      }
    } catch (e) {
      // A half-written shell.json: keep what we have until it parses again.
      return
    }
    root.glowColor = next.color
    root.landingColor = next.landingColor
    root.strength = next.strength
    root.landOnNewWindows = next.landOnNewWindows
    root.rawEntry = next.raw
    root.holdFocusChosen = next.holdFocusChosen

    var hyprChanged = next.jumpKey !== root.jumpKey || next.jumpKeyChosen !== root.jumpKeyChosen || next.holdFocus !== root.holdFocus
    root.jumpKey = next.jumpKey
    root.jumpKeyChosen = next.jumpKeyChosen
    root.holdFocus = next.holdFocus
    if (!root.settingsLoaded) {
      root.settingsLoaded = true
      // The shell starts a fresh copy of this service when its settings
      // change, so the change can arrive here, as a first load. If this
      // Hyprland session still holds a different key or focus setting from
      // an earlier run, reload to clear it; the reload applies the new ones.
      if (root.staleInHyprland()) root.reloadHyprland()
      else root.applyHyprland()
    } else if (hyprChanged) {
      // A key we bound, or the focus setting we changed, can only be put back
      // by Hyprland re-reading its config; the reload then applies the new
      // settings (see configreloaded below).
      root.reloadHyprland()
    }
    if (!root.holdFocusChosen) askTimer.restart()
  }

  // A moment after startup, so the shell's notifications are up to show it.
  Timer {
    id: askTimer
    interval: 4000
    onTriggered: if (!root.holdFocusChosen) root.ask()
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readSettings(text())
    onLoadFailed: root.readSettings("{}")
  }

  // What this plugin last applied in which Hyprland session, kept in the
  // runtime dir so it lasts exactly as long as the login.
  readonly property string hyprInstance: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || ""

  FileView {
    id: appliedFile
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/" + root.pluginId + ".json"
    blockLoading: true
    printErrors: false
  }

  function appliedState() {
    return { instance: root.hyprInstance, jumpKey: root.jumpKey, jumpKeyChosen: root.jumpKeyChosen, holdFocus: root.holdFocus }
  }

  function staleInHyprland() {
    try {
      var last = JSON.parse(appliedFile.text())
      var now = root.appliedState()
      return last.instance === now.instance
        && (last.reloading === true || last.jumpKey !== now.jumpKey || last.jumpKeyChosen !== now.jumpKeyChosen || last.holdFocus !== now.holdFocus)
    } catch (e) {
      return false
    }
  }

  // A reload in flight, marked so that a fresh copy of this service, which may
  // miss the reload's event, reloads again rather than applying settings the
  // reload is about to wipe.
  function reloadHyprland() {
    appliedFile.setText(JSON.stringify({ instance: root.hyprInstance, reloading: true }))
    root.hyprctl(["reload"])
  }

  // --- the first-run question ----------------------------------------------

  // Asked once per login while the user hasn't decided. The runtime dir
  // remembers that it was asked, since the shell starts fresh copies of this
  // service. A sticky notification, so it waits to be answered; its buttons
  // run holdFocusRequests below, which saves the answer in shell.json.
  FileView {
    id: askedFile
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/" + root.pluginId + ".asked"
    blockLoading: true
    printErrors: false
  }

  function ask() {
    if (askedFile.text().trim() === root.hyprInstance) return
    askedFile.setText(root.hyprInstance)
    var target = ["omarchy-shell", "-q", root.pluginId, "holdFocusRequests"]
    Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Attention Glow", "--sticky",
      "Attention Glow: hold focus requests?",
      "Windows that ask for focus glow and wait for you, instead of taking your keyboard.",
      "--action", "Turn on"].concat(target, ["on"], ["--action", "No thanks"], target, ["off"]))
  }

  // Save the answer in the plugin's entry in shell.json. The shell then reads
  // it back like any other setting change.
  function setHoldFocus(on) {
    var entry = {}
    for (var k in root.rawEntry) if (k !== "id" && k !== "stealFocus") entry[k] = root.rawEntry[k]
    entry.holdFocusRequests = on
    var saved = root.shell && typeof root.shell.updateEntryInline === "function"
      && root.shell.updateEntryInline(root.pluginId, entry)
    if (!saved && !(root.holdFocusChosen && root.holdFocus === on))
      return "couldn't save: set \"holdFocusRequests\": " + on + " in the plugin's entry in ~/.config/omarchy/shell.json"
    Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Attention Glow",
      on ? "Attention Glow: holding focus requests" : "Attention Glow: focus requests left alone",
      "To change this later, run: omarchy-shell " + root.pluginId + " holdFocusRequests " + (on ? "off" : "on")])
    return "ok"
  }

  // --- Hyprland --------------------------------------------------------------

  function hyprctl(args) {
    Quickshell.execDetached(["hyprctl"].concat(args))
  }

  function lua(code) {
    root.hyprctl(["eval", code])
  }

  function luaString(value) {
    return "\"" + String(value).replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\""
  }

  readonly property string bindDescription: "Focus the window asking for attention"

  function applyHyprland() {
    appliedFile.setText(JSON.stringify(root.appliedState()))
    if (root.holdFocus) root.lua("hl.config({ misc = { focus_on_activate = false } })")
    root.jumpKeyTakenBy = ""
    if (root.jumpKey === "") return
    // A key the user chose replaces whatever was on it. The default key is
    // bound only if it's free: check Hyprland's bindings first.
    if (root.jumpKeyChosen) root.bindJumpKey(true)
    else root.checkDefaultKey()
  }

  // The key a running check is for, and whether another check was asked for
  // while it ran.
  property string checkingKey: ""
  property bool recheck: false

  function checkDefaultKey() {
    if (binds.running) {
      root.recheck = true
      return
    }
    root.checkingKey = root.jumpKey
    binds.running = true
  }

  function bindJumpKey(replace) {
    var key = root.luaString(root.jumpKey)
    var command = root.luaString("omarchy-shell -q " + root.pluginId + " jump")
    root.lua((replace ? "hl.unbind(" + key + ")\n" : "")
      + "hl.bind(" + key + ", function() hl.exec_cmd(" + command + ") end, { description = " + root.luaString(root.bindDescription) + " })")
  }

  // Hyprland's modifier bits, as `hyprctl binds -j` reports them in modmask.
  readonly property var modBits: ({ SHIFT: 1, CAPS: 2, CTRL: 4, CONTROL: 4, ALT: 8, MOD2: 16, MOD3: 32, SUPER: 64, WIN: 64, LOGO: 64, MOD4: 64, MOD5: 128 })

  // The binding already on the jump key in the default submap, or null.
  function existingBinding(list) {
    var parts = root.jumpKey.toUpperCase().split(" + ")
    var key = parts.pop()
    var mask = 0
    for (var i = 0; i < parts.length; i++) mask |= (root.modBits[parts[i]] || 0)
    for (var j = 0; j < list.length; j++) {
      var b = list[j]
      if (!b.mouse && b.submap === "" && b.modmask === mask && String(b.key).toUpperCase() === key) return b
    }
    return null
  }

  property string warnedKey: ""

  Process {
    id: binds
    command: ["hyprctl", "binds", "-j"]
    onExited: {
      if (!root.recheck) return
      root.recheck = false
      Qt.callLater(root.checkDefaultKey)
    }
    stdout: StdioCollector {
      onStreamFinished: {
        // Settings that changed while the check ran have been applied, or
        // will be, by a later round: this result no longer applies.
        if (root.jumpKeyChosen || root.jumpKey !== root.checkingKey) return
        var existing = null
        try { existing = root.existingBinding(JSON.parse(text)) } catch (e) {}
        if (existing === null) {
          root.bindJumpKey(false)
        } else if (existing.description !== root.bindDescription) {
          root.jumpKeyTakenBy = existing.description || existing.dispatcher || "another binding"
          if (root.warnedKey !== root.jumpKey) {
            root.warnedKey = root.jumpKey
            // Sticky, so it waits until dismissed rather than fading before
            // it's read; short enough to fit a collapsed card's three lines.
            var used = root.jumpKeyTakenBy.length > 40 ? root.jumpKeyTakenBy.slice(0, 39) + "…" : root.jumpKeyTakenBy
            Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Attention Glow", "--sticky",
              "Attention Glow: " + root.jumpKey + " is taken",
              "Kept your “" + used + "” binding, so there's no jump key. "
              + "Set jumpKey in shell.json to pick one."])
          }
        }
        // Otherwise it's our own binding from before, still in place.
      }
    }
  }

  function selector(address) {
    return "address:0x" + root.bare(address)
  }

  function setTag(address, on) {
    root.lua("hl.dispatch(hl.dsp.window.tag({ tag = " + root.luaString((on ? "+" : "-") + root.tag) + ", window = " + root.luaString(root.selector(address)) + " }))")
  }

  // Focus the window that most recently asked; with none waiting, the
  // previously focused window.
  function jump() {
    for (var i = root.waiting.length - 1; i >= 0; i--) {
      if (root.toplevelFor(root.waiting[i]) !== null) {
        root.lua("hl.dispatch(hl.dsp.focus({ window = " + root.luaString(root.selector(root.waiting[i])) + " }))")
        return "ok"
      }
    }
    root.lua("local w = hl.get_urgent_window() or hl.get_last_window()\n"
      + "if w then hl.dispatch(hl.dsp.focus({ window = \"address:\" .. w.address })) end")
    return "ok"
  }

  IpcHandler {
    target: "io.github.shimon.attention-glow"

    // omarchy-shell io.github.shimon.attention-glow jump
    function jump(): string { return root.jump() }
    // omarchy-shell io.github.shimon.attention-glow holdFocusRequests on|off
    function holdFocusRequests(value: string): string {
      var v = String(value).toLowerCase()
      if (v === "on" || v === "true") return root.setHoldFocus(true)
      if (v === "off" || v === "false") return root.setHoldFocus(false)
      return "usage: holdFocusRequests on|off"
    }
    // omarchy-shell io.github.shimon.attention-glow status
    function status(): string {
      return JSON.stringify({ waiting: root.waiting, landing: root.landing.map(function(l) { return l.address }), jumpKey: root.jumpKey, jumpKeyBound: root.jumpKey !== "" && root.jumpKeyTakenBy === "", jumpKeyTakenBy: root.jumpKeyTakenBy, holdFocusRequests: root.holdFocusChosen ? root.holdFocus : null, landOnNewWindows: root.landOnNewWindows })
    }
  }

  // --- which windows are waiting -------------------------------------------

  // Hyprland addresses as its events write them: hex, no 0x.
  property var waiting: []

  function bare(address) {
    return String(address || "").replace(/^0x/, "").toLowerCase()
  }

  function add(address) {
    var a = root.bare(address)
    if (!/^[0-9a-f]+$/.test(a)) return
    // Tag every time: Hyprland reuses the addresses of closed windows.
    root.setTag(a, true)
    // Newest last, for the jump key.
    root.waiting = root.waiting.filter(function(w) { return w !== a }).concat([a])
    Hyprland.refreshToplevels()
  }

  function remove(address, untag) {
    var a = root.bare(address)
    if (root.waiting.indexOf(a) === -1) return false
    root.waiting = root.waiting.filter(function(w) { return w !== a })
    if (untag) root.setTag(a, false)
    return true
  }

  // When each window opened, for the last few seconds: address -> ms.
  property var openedAt: ({})
  // A window focused this soon after opening counts as new.
  readonly property int newWindowGrace: 3000

  function opened(address) {
    var now = Date.now()
    var kept = {}
    for (var a in root.openedAt) {
      if (now - root.openedAt[a] < root.newWindowGrace) kept[a] = root.openedAt[a]
    }
    kept[root.bare(address)] = now
    root.openedAt = kept
  }

  function forgetOpened(address) {
    delete root.openedAt[root.bare(address)]
  }

  function isNew(address) {
    var at = root.openedAt[root.bare(address)]
    return at !== undefined && Date.now() - at < root.newWindowGrace
  }

  function toplevelFor(address) {
    var values = Hyprland.toplevels.values
    for (var i = 0; i < values.length; i++) {
      if (root.bare(values[i].address) === address) return values[i]
    }
    return null
  }

  // Geometry comes from Hyprland's client list, which Quickshell only reads
  // when asked: on the events that move windows, and every second while
  // anything glows, for the moves and resizes that send no event.
  readonly property var geometryEvents: ["movewindow", "movewindowv2", "openwindow", "changefloatingmode", "fullscreen", "workspacev2", "focusedmonv2", "moveworkspacev2", "activewindowv2"]

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = String(event ? event.name : "")
      var data = String(event ? event.data : "")
      if (name === "urgent") {
        // A terminal can ring while focused; that one needs no glow.
        var active = Hyprland.activeToplevel
        if (!active || root.bare(active.address) !== root.bare(data)) root.add(data)
      } else if (name === "activewindowv2") {
        if (root.remove(data, true) && root.animate && (root.landOnNewWindows || !root.isNew(data))) root.land(data)
      } else if (name === "openwindow") {
        // openwindow>>ADDRESS,WORKSPACE,CLASS,TITLE
        root.opened(data.split(",")[0])
      } else if (name === "closewindow") {
        root.remove(data, false)
        root.landed(data)
        root.forgetOpened(data)
      } else if (name === "configreloaded") {
        root.applyHyprland()
      }
      if ((root.waiting.length > 0 || root.landing.length > 0) && root.geometryEvents.indexOf(name) !== -1) Hyprland.refreshToplevels()
    }
  }

  Timer {
    interval: 1000
    repeat: true
    running: root.waiting.length > 0
    onTriggered: {
      // Drop windows that are gone without a closewindow we saw.
      var live = root.waiting.filter(function(a) { return root.toplevelFor(a) !== null })
      if (live.length !== root.waiting.length) root.waiting = live
      Hyprland.refreshToplevels()
    }
  }

  // After a shell restart, pick up windows still tagged as waiting.
  Process {
    id: restore
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var clients = JSON.parse(text)
          var found = []
          for (var i = 0; i < clients.length; i++) {
            var tags = clients[i].tags || []
            if (tags.indexOf(root.tag) !== -1) found.push(root.bare(clients[i].address))
          }
          if (found.length > 0) {
            root.waiting = root.waiting.concat(found.filter(function(a) { return root.waiting.indexOf(a) === -1 }))
            Hyprland.refreshToplevels()
          }
        } catch (e) {}
      }
    }
  }

  Component.onCompleted: restore.running = true

  // --- landing ---------------------------------------------------------------

  // Windows that were waiting and have just been focused, playing the
  // landing: {address, since}. The animation runs off `now` and `since`
  // rather than its own clock, so redrawing the list never restarts it.
  property var landing: []
  // Long enough for a workspace sliding in to settle before the light starts.
  readonly property int landingDelay: 180
  readonly property int landingDuration: 1200
  property real now: Date.now()

  FrameAnimation {
    running: root.landing.length > 0
    onTriggered: root.now = Date.now()
  }

  function land(address) {
    var a = root.bare(address)
    root.landing = root.landing.filter(function(l) { return l.address !== a }).concat([{ address: a, since: Date.now() }])
    Hyprland.refreshToplevels()
  }

  function landed(address) {
    var a = root.bare(address)
    root.landing = root.landing.filter(function(l) { return l.address !== a })
  }

  Timer {
    interval: 100
    repeat: true
    running: root.landing.length > 0
    onTriggered: {
      var now = Date.now()
      var end = root.landingDelay + root.landingDuration
      var kept = root.landing.filter(function(l) { return now - l.since < end })
      if (kept.length !== root.landing.length) root.landing = kept
    }
  }

  // --- motion ----------------------------------------------------------------

  // 0 to 1 and back, shared so every glow breathes together.
  property real phase: 0.7

  SequentialAnimation on phase {
    running: root.animate && root.waiting.length > 0
    loops: Animation.Infinite
    NumberAnimation { from: 0; to: 1; duration: 900; easing.type: Easing.InOutSine }
    NumberAnimation { from: 1; to: 0; duration: 900; easing.type: Easing.InOutSine }
  }

  // --- drawing ---------------------------------------------------------------

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: overlay
      required property var modelData

      readonly property var monitor: Hyprland.monitorFor(overlay.modelData)

      // Waiting windows on the workspace this monitor shows, unless another
      // window there is fullscreen and covering them.
      readonly property var glows: {
        var out = []
        var shown = overlay.monitor ? overlay.monitor.activeWorkspace : null
        if (!shown) return out
        // Read so the list updates when windows open, close or move.
        var _ = Hyprland.toplevels.values.length
        for (var i = 0; i < root.waiting.length; i++) {
          var toplevel = root.toplevelFor(root.waiting[i])
          if (!toplevel || !toplevel.workspace || toplevel.workspace.id !== shown.id) continue
          var ipc = toplevel.lastIpcObject
          if (shown.hasFullscreen && !(ipc && ipc.fullscreen)) continue
          out.push(toplevel)
        }
        return out
      }

      // Windows landing on the workspace this monitor shows.
      readonly property var landings: {
        var out = []
        var shown = overlay.monitor ? overlay.monitor.activeWorkspace : null
        if (!shown) return out
        var _ = Hyprland.toplevels.values.length
        for (var i = 0; i < root.landing.length; i++) {
          var toplevel = root.toplevelFor(root.landing[i].address)
          if (toplevel && toplevel.workspace && toplevel.workspace.id === shown.id) out.push({ toplevel: toplevel, since: root.landing[i].since })
        }
        return out
      }

      screen: overlay.modelData
      visible: overlay.glows.length > 0 || overlay.landings.length > 0
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "attention-glow"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      mask: Region {}

      Repeater {
        model: overlay.glows

        Item {
          id: glow
          required property var modelData

          readonly property var ipc: glow.modelData.lastIpcObject
          // Hyprland's `at` and `size` arrive as list-likes, not always JS arrays.
          readonly property bool placed: !!glow.ipc && !!glow.ipc.at && !!glow.ipc.size && glow.ipc.at.length === 2 && glow.ipc.size.length === 2

          x: glow.placed ? glow.ipc.at[0] - (overlay.monitor ? overlay.monitor.x : 0) : 0
          y: glow.placed ? glow.ipc.at[1] - (overlay.monitor ? overlay.monitor.y : 0) : 0
          width: glow.placed ? glow.ipc.size[0] : 0
          height: glow.placed ? glow.ipc.size[1] : 0
          visible: glow.placed && glow.width > 0 && glow.height > 0
          clip: true

          opacity: 0
          Component.onCompleted: glow.opacity = 1
          Behavior on opacity { NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic } }

          GlowEffect {
            anchors.fill: parent
            glowColor: root.glowColor
            strength: root.strength
            phase: root.phase
          }
        }
      }

      Repeater {
        model: overlay.landings

        Item {
          id: arrival
          required property var modelData

          readonly property var ipc: arrival.modelData.toplevel.lastIpcObject
          readonly property bool placed: !!arrival.ipc && !!arrival.ipc.at && !!arrival.ipc.size && arrival.ipc.at.length === 2 && arrival.ipc.size.length === 2
          // 0 to 1 through the landing; below 0 while it waits to start.
          readonly property real linear: (root.now - arrival.modelData.since - root.landingDelay) / root.landingDuration

          x: arrival.placed ? arrival.ipc.at[0] - (overlay.monitor ? overlay.monitor.x : 0) : 0
          y: arrival.placed ? arrival.ipc.at[1] - (overlay.monitor ? overlay.monitor.y : 0) : 0
          width: arrival.placed ? arrival.ipc.size[0] : 0
          height: arrival.placed ? arrival.ipc.size[1] : 0
          visible: arrival.placed && arrival.width > 0 && arrival.height > 0 && arrival.linear >= 0 && arrival.linear < 1

          LandingEffect {
            anchors.fill: parent
            glowColor: root.landingColor
            strength: root.strength
            autoplay: false
            progress: 1 - Math.pow(1 - Math.max(0, Math.min(1, arrival.linear)), 3)
          }
        }
      }
    }
  }
}
