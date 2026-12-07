# Attention Glow

**Windows that ask for attention glow instead of stealing focus.** A plugin for
the [Omarchy](https://omarchy.org) shell.

Have you ever experienced the annoyance of an app stealing your focus?
You're happily writing, and one of your agents decides it needs your
attention... and suddenly half the word you were typing ends up in the
wrong window.

**No more!** Now you can lose that disruptive experience, but still
get a strong visual indicator that your attention is requested. You
also get a keyboard shortcut to jump to the activated window, and a
nice animation to show when you've landed there.

![A coding agent finishes while you type notes: its window glows green, then plays a gold landing when you jump to it](docs/demo.gif)

The video above: A coding agent finishes while you type notes. Its
terminal glows instead of taking your keyboard, and when you get
there, by pointer (shown) or by the jump key, it lights up
gold. ([Full-quality video](docs/demo.mp4))

## Why

By default Omarchy's Hyprland gives keyboard focus to any window that
asks for it (`misc.focus_on_activate = true`). Apps ask a lot. A
terminal rings its bell when a coding agent finishes. A link gets
handed to the browser. A chat app wants to be seen. When it happens
mid-sentence, whatever you were typing lands in the wrong window.

With Attention Glow, a window that asks is marked *urgent* and keeps waiting
until you get to it:

- **It glows.** A band of green light runs inside its edges, a little deeper
  along the bottom, over a faint wash of the whole window. It breathes between
  barely there and lit.
- **One key gets you there.** SUPER + U focuses the window that asked most
  recently, on whatever workspace it's on. With nothing waiting, the key goes
  back to the window you were in before.
- **Arriving shows you where to look.** When the window gets focus, by the key
  or any other way, the green gives way to a short gold "you made it": the
  edges flash and fade, a soft ring ripples out from the middle, and sparkles
  twinkle around the frame. It's easy to spot even right after a workspace
  switch.

| Waiting | Landing |
| --- | --- |
| ![The agent's terminal glowing green while the notes window keeps focus](docs/waiting.png) | ![The gold landing as focus reaches the agent's terminal](docs/landing.png) |

## Install

You need Omarchy with its Quickshell-based shell and the Lua Hyprland config
(`~/.config/hypr/hyprland.lua`).

```bash
omarchy plugin add https://github.com/shimon/omarchy-attention-glow --enable
```

A few seconds later, a notification asks whether to hold focus requests:

![The first-run notification: "Attention Glow: hold focus requests?", with Turn on and No thanks buttons](docs/first-run.png)

Click **Turn on**. That's all.

The plugin asks first because this changes how every window behaves, not just
how it looks. Holding focus requests turns off Hyprland's
`misc.focus_on_activate`, so a window that asks for focus doesn't get it: it
glows and waits for you instead. That's the heart of the plugin. Without it,
windows that ask take focus right away, and there's rarely anything left to
glow.

The notification stays until you answer. If you close it without choosing, it
asks again the next time you log in. Your answer is saved as
`holdFocusRequests` in the plugin's entry in `~/.config/omarchy/shell.json`;
that's the only file the plugin writes. If the notification doesn't appear,
run `omarchy restart shell`.

The plugin also binds a jump key, SUPER + U, if nothing else uses that key.
Both changes are applied at runtime and never written into your Hyprland
config (see [How it works](#how-it-works)). Removing the plugin and running
`hyprctl reload` puts everything back.

### Changing your mind

Turn holding focus requests on or off at any time:

```bash
omarchy-shell io.github.shimon.attention-glow holdFocusRequests on
omarchy-shell io.github.shimon.attention-glow holdFocusRequests off
```

Or set `"holdFocusRequests": true` or `false` in the plugin's entry in
`~/.config/omarchy/shell.json` (see [Settings](#settings)). To be asked again,
remove `holdFocusRequests` from that entry.

### Trying it

With focus requests held, run this in a terminal, run this in a terminal, then focus another window within three
seconds:

```bash
sleep 3; printf '\a'
```

The terminal glows. Press SUPER + U to jump back to it.

## Settings

Settings go in the plugin's entry in `~/.config/omarchy/shell.json`. All are
optional, and the first-run question fills in `holdFocusRequests` for you:

```json
"plugins": [
  {
    "id": "io.github.shimon.attention-glow",
    "color": "#4ade80",
    "landingColor": "#fcd34d",
    "strength": 1,
    "jumpKey": "SUPER + U",
    "holdFocusRequests": true,
    "landOnNewWindows": true
  }
]
```

| Setting | Default | |
| --- | --- | --- |
| `color` | `#4ade80` | The waiting glow. `#rrggbb` or `#aarrggbb`. |
| `landingColor` | `#fcd34d` | The landing. |
| `strength` | `1` | Scales both effects, from `0` to `2`. |
| `jumpKey` | `"SUPER + U"` | Hyprland key syntax: modifiers and a key joined by ` + `. `""` binds nothing. |
| `holdFocusRequests` | not set | `true` turns Hyprland's `focus_on_activate` off, so windows that ask glow and wait instead of taking focus. `false` leaves it alone. Not set means you haven't decided, and a notification asks. |
| `landOnNewWindows` | `true` | Many apps ask for attention as their window opens, so a new window plays the landing as it gets focus. `false` keeps the landing for windows you come back to. |

Changes apply when you save. A new `jumpKey` or `holdFocusRequests` triggers a
`hyprctl reload`, which is how Hyprland puts back what the plugin changed
before it applies the new values.

The default key, SUPER + U, is unbound in a stock Omarchy setup. If something
else already uses it, the plugin leaves that binding alone, doesn't bind a
jump key, and tells you with a notification; `status` shows it too. A key you
set yourself in `jumpKey` is different: setting it is your choice, so it
replaces whatever that key did before. If you'd rather have SUPER + W, as the
author does, note that stock Omarchy uses it to close windows.

With animations off (`omarchy toggle animations`), the glow holds still and the
landing is skipped.

### Letting one app keep stealing focus

A window rule wins over the global setting. To let a password manager prompt
take focus, for example, add this to `hyprland.lua` (`o` is Omarchy's config
helper, already in scope there):

```lua
o.window("^1Password$", { focus_on_activate = true })
```

### Command line

```bash
omarchy-shell io.github.shimon.attention-glow jump     # what the jump key runs
omarchy-shell io.github.shimon.attention-glow status   # waiting windows and settings, as JSON
```

## Bar widget

Hyprland also marks the window's workspace as urgent, and Quickshell exposes
that as `HyprlandWorkspace.urgent`, so a workspaces widget can light up the
workspace that's waiting. Quickshell only marks workspaces you can't currently
see, which is what you want in a bar.

Omarchy's stock workspaces widget doesn't show urgency.
[Advanced Workspaces](https://github.com/ehlxr/advanced-workspaces) fills
urgent workspaces with the theme's urgent color.

## Terminals and bells

Most of the time the ask comes from a terminal bell. A terminal asks for
attention on a bell only when it isn't focused:

- **Ghostty**, Omarchy's default, does it out of the box (`bell-features`
  includes `attention`).
- **Kitty** does it by default (`window_alert_on_bell yes`).
- **foot** needs `urgent=yes` in its `[bell]` section.

Many coding agents can ring the bell when they finish or need input. Claude
Code does with its notification channel set to `terminal_bell`, and Herdr
passes its panes' bells through. Check your agent's notification settings.

## How it works

The plugin is a single Omarchy shell `service`:

- **Hyprland settings.** When the shell starts, and after every Hyprland
  config reload, it runs `hyprctl eval` to bind the jump key to
  `omarchy-shell io.github.shimon.attention-glow jump` and, with
  `holdFocusRequests` on, to set `misc.focus_on_activate = false`. Before
  binding the default key it checks `hyprctl binds -j` and skips a key that's
  taken. A config reload throws both away, so the plugin applies them again on
  Hyprland's `configreloaded` event.
- **The first-run question.** While `holdFocusRequests` isn't set, the plugin
  asks once per login with a sticky notification. Its buttons run the
  `holdFocusRequests on|off` command, which saves the answer in the plugin's
  own entry in `shell.json` through the shell's settings API.
- **Which windows are waiting.** The plugin follows Hyprland's own events. A
  window is waiting from its `urgent` event until it becomes active or closes.
  Quickshell's per-window `urgent` flag isn't used, because it stays false for
  windows on the workspace you're looking at, and that's the common case: an
  agent running in a terminal right beside the one you're typing in. Waiting
  windows are also tagged `attention` in Hyprland, so they're still waiting
  after a shell restart.
- **Drawing.** Each monitor gets a transparent, click-through layer above
  windows. The glow is drawn on it over each waiting window on the workspace
  that monitor shows (`GlowEffect.qml`). The landing is drawn there too
  (`LandingEffect.qml`).

## Limitations

- The glow is drawn above windows, so a floating window over a waiting one
  gets tinted too.
- The glow hides while another window on the same workspace is fullscreen.
- An app that asks for focus some other way, without an activation request,
  isn't caught.
- Nothing glows for windows that ring while focused. They're already in front
  of you.

## Uninstall

```bash
omarchy plugin remove io.github.shimon.attention-glow
hyprctl reload
```

The reload puts `focus_on_activate` and the jump key back to what your config
says.

## Development

Plugin code is loaded once, so after editing a `.qml` file run
`omarchy restart shell`.

To tune the look without touching the desktop, render the effects off screen
over a screenshot:

```bash
tools/preview.sh out.png screenshot.png 1 1400 1000            # the glow at the top of its breath
tools/preview.sh out.png screenshot.png 0.3 1400 1000 landing  # 30% through the landing
```

The arguments are output, background, phase (or landing progress), width,
height, and effect. In `GlowEffect.qml`, `floor` and `peak` set how faint and
how bright the breath goes.

`tools/demo/record.sh` records the demo video and screenshots in `docs/`. It
takes over your focused monitor for about 15 seconds, on an empty workspace
(49 unless you set `DEMO_WORKSPACE`), silences notifications while it runs,
and puts everything back afterwards. It needs `gpu-screen-recorder`, `ffmpeg`,
`jq` and Ghostty.

## License

MIT
