#!/usr/bin/env bash
# Records the README demo and makes docs/demo.mp4, docs/demo.gif and the two
# screenshots from it.
#
# It takes over the focused monitor for about 25 seconds: it switches to an
# empty workspace (DEMO_WORKSPACE, default 49), opens two terminals there, and
# moves focus between them. Notifications are silenced meanwhile, the bar is
# cropped out, and everything is put back afterwards.
#
#   tools/demo/record.sh [output-dir]
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$(realpath -m "${1:-$here/../../docs}")"
ws="${DEMO_WORKSPACE:-49}"
plugin="io.github.shimon.attention-glow"
mkdir -p "$out"

for tool in gpu-screen-recorder ffmpeg jq ghostty; do
  command -v "$tool" >/dev/null || { echo "record.sh: needs $tool" >&2; exit 1; }
done
omarchy-shell "$plugin" status >/dev/null || { echo "record.sh: the plugin is not running" >&2; exit 1; }

monitor=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')
scale=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .scale')
bar=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .reserved[1]')
crop_top=$(awk -v b="$bar" -v s="$scale" 'BEGIN { printf "%d", (b * s + 1) / 2 * 2 }')
original=$(hyprctl activeworkspace -j | jq -r '.id')

if hyprctl clients -j | jq -e --argjson ws "$ws" 'any(.[]; .workspace.id == $ws)' >/dev/null; then
  echo "record.sh: workspace $ws has windows; pick an empty one with DEMO_WORKSPACE" >&2
  exit 1
fi

work=$(mktemp -d)
go="$work/go"
raw="$work/raw.mp4"
dnd=$(omarchy-shell notifications isDnd 2>/dev/null || echo off)
recorder=""

addr_of() { hyprctl clients -j | jq -r --arg t "$1" '.[] | select(.title == $t) | .address' | head -1; }

cleanup() {
  [ -n "$recorder" ] && kill -INT "$recorder" 2>/dev/null && wait "$recorder" 2>/dev/null || true
  for title in demo-agent demo-notes; do
    a=$(addr_of "$title")
    [ -n "$a" ] && hyprctl eval "hl.dispatch(hl.dsp.window.close({ window = \"address:$a\" }))" >/dev/null
  done
  hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = \"$original\" }))" >/dev/null
  omarchy-shell -q notifications setDnd "$dnd"
  rm -f "$go" "$raw"
  rmdir "$work" 2>/dev/null || true
}
trap cleanup EXIT

omarchy-shell -q notifications setDnd on
hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = \"$ws\" }))" >/dev/null

wait_for() {
  for _ in $(seq 50); do
    a=$(addr_of "$1"); [ -n "$a" ] && { echo "$a"; return; }
    sleep 0.1
  done
  echo "record.sh: $1 did not open" >&2; exit 1
}

hyprctl eval "hl.exec_cmd([[ghostty --title=demo-agent -e $here/agent.sh $go]])" >/dev/null
agent=$(wait_for demo-agent)
hyprctl eval "hl.exec_cmd([[ghostty --title=demo-notes -e $here/notes.sh $go]])" >/dev/null
notes=$(wait_for demo-notes)
hyprctl eval "hl.dispatch(hl.dsp.focus({ window = \"address:$notes\" }))" >/dev/null
sleep 1.5

gpu-screen-recorder -w "$monitor" -f 60 -cursor no -o "$raw" >/dev/null 2>&1 &
recorder=$!
start=$(date +%s.%N)
sleep 1
touch "$go"

# The agent rings after about eight seconds.
for _ in $(seq 200); do
  omarchy-shell "$plugin" status | jq -e '.waiting | length > 0' >/dev/null && break
  sleep 0.1
done
rang=$(date +%s.%N)
sleep 4.5
jumped=$(date +%s.%N)
omarchy-shell "$plugin" jump >/dev/null
sleep 2.4
kill -INT "$recorder"; wait "$recorder" 2>/dev/null || true
recorder=""

at() { awk -v a="$1" -v b="$start" -v d="$2" 'BEGIN { printf "%.2f", a - b + d }'; }
crop="crop=iw:ih-$crop_top:0:$crop_top"

ffmpeg -loglevel error -y -i "$raw" -vf "$crop,scale=1440:-2" -c:v libx264 -crf 24 -preset slow -pix_fmt yuv420p -movflags +faststart -an "$out/demo.mp4"
ffmpeg -loglevel error -y -i "$raw" -vf "$crop,fps=12,scale=800:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" "$out/demo.gif"
ffmpeg -loglevel error -y -ss "$(at "$rang" 2.7)" -i "$raw" -frames:v 1 -vf "$crop,scale=1440:-2" "$out/waiting.png"
# The recorder starts a little late, so time the landing from the end: the jump
# is 2.4s before it, and the gold is brightest about 0.4s after the jump.
ffmpeg -loglevel error -y -sseof -2.0 -i "$raw" -frames:v 1 -vf "$crop,scale=1440:-2" "$out/landing.png"
echo "$out: demo.mp4 demo.gif waiting.png landing.png"
