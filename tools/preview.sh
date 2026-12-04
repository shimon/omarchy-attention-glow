#!/usr/bin/env bash
# Render the glow over an image without touching the desktop.
#   tools/preview.sh <out.png> [background.png] [phase 0-1] [width] [height] [glow|landing]
# For landing, phase is how far through the animation (0-1).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$(realpath -m "$1")"; bg="${2:+$(realpath "$2")}"
settings=$(jq -cn --arg out "$out" --arg bg "${bg:-}" --argjson phase "${3:-1}" \
  --argjson width "${4:-1000}" --argjson height "${5:-700}" --arg effect "${6:-glow}" \
  '{out: $out, background: $bg, phase: $phase, width: $width, height: $height, effect: $effect}')
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software timeout 20 qml6 "$here/Preview.qml" -- "$settings"
[ -f "$out" ] && echo "$out"
