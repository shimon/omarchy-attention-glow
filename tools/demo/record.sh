#!/usr/bin/env bash
# Records the README demo and makes docs/demo.mp4, docs/demo.gif and the two
# screenshots from it.
#
# It takes over the focused monitor for about 15 seconds: it switches to an
# empty workspace (DEMO_WORKSPACE, default 49), opens two terminals there, and
# moves the pointer between them. The real pointer is left out of the video and
# a large arrow (pointer.png) is drawn along the same path, so it shows. Notifications are silenced meanwhile, the bar is cropped out, and
# everything is put back afterwards.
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
font=34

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

hyprctl eval "hl.exec_cmd([[ghostty --title=demo-agent --font-size=$font -e $here/agent.sh $go]])" >/dev/null
agent=$(wait_for demo-agent)
hyprctl eval "hl.exec_cmd([[ghostty --title=demo-notes --font-size=$font -e $here/notes.sh $go]])" >/dev/null
notes=$(wait_for demo-notes)
# Terminals ask for attention as they open, and the agent's may arrive after
# focus has moved on. Visit it once so it isn't already waiting, then settle
# on the notes.
sleep 0.5
hyprctl eval "hl.dispatch(hl.dsp.focus({ window = \"address:$agent\" }))" >/dev/null
sleep 0.3
hyprctl eval "hl.dispatch(hl.dsp.focus({ window = \"address:$notes\" }))" >/dev/null

center() { hyprctl clients -j | jq -r --arg a "$1" '.[] | select(.address == $a) | "\(.at[0] + .size[0] / 2 | floor) \(.at[1] + .size[1] / 2 | floor)"'; }
pointer() { hyprctl eval "hl.dispatch(hl.dsp.cursor.move({ x = $1, y = $2 }))" >/dev/null; }

# Rest the pointer in the notes window, a little below the text.
read -r nx ny < <(center "$notes")
ny=$((ny + 120))
pointer "$nx" "$ny"
sleep 2

gpu-screen-recorder -w "$monitor" -f 60 -cursor no -o "$raw" >/dev/null 2>&1 &
recorder=$!
sleep 0.6
touch "$go"

# The agent rings after about five seconds.
for _ in $(seq 200); do
  omarchy-shell "$plugin" status | jq -e --arg a "${agent#0x}" '.waiting | index($a)' >/dev/null && break
  sleep 0.1
done
rang=$(date +%s.%N)
sleep 2.8

# Glide the pointer over to the glowing window, easing in and out, to a stop
# a little inside it. Hyprland's focus follows the mouse, so the window gets
# focus the moment the pointer crosses into it; moving the pointer from a
# script doesn't trigger that, so the script focuses it at the crossing.
read -r ax ay < <(center "$agent")
edge=$(hyprctl clients -j | jq -r --arg a "$agent" '.[] | select(.address == $a) | .at[0] + .size[0]')
ax=$((edge - 240))
ay=$((ay + 60))
steps=40
focused=""
glide_from=$(date +%s.%N)
for i in $(seq 1 $steps); do
  read -r x y < <(awk -v i="$i" -v n="$steps" -v x0="$nx" -v y0="$ny" -v x1="$ax" -v y1="$ay" \
    'BEGIN { t = i / n; e = t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) ^ 3 / 2; printf "%d %d\n", x0 + (x1 - x0) * e, y0 + (y1 - y0) * e }')
  pointer "$x" "$y"
  if [ -z "$focused" ] && [ "$x" -lt "$edge" ]; then
    hyprctl eval "hl.dispatch(hl.dsp.focus({ window = \"address:$agent\" }))" >/dev/null
    focused=$(date +%s.%N)
  fi
  sleep 0.016
done
glide_to=$(date +%s.%N)
sleep 2.4
stopped=$(date +%s.%N)
kill -INT "$recorder"; wait "$recorder" 2>/dev/null || true
recorder=""

# The recorder starts a little late, so times are counted back from the end.
length=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$raw")
video_time() { awk -v t="$1" -v end="$stopped" -v len="$length" 'BEGIN { printf "%.3f", len - (end - t) }'; }
t0=$(video_time "$glide_from")
t1=$(video_time "$glide_to")

# Draw the arrow: at rest in the notes, then gliding with the same easing as
# the real pointer. Positions are in layout pixels, the video in device pixels;
# the arrow's tip sits 15,13 into pointer.png.
px() { awk -v v="$1" -v s="$scale" -v o="$2" 'BEGIN { printf "%d", v * s - o }'; }
ease="st(0,clip((t-$t0)/($t1-$t0),0,1));st(1,if(lt(ld(0),0.5),4*pow(ld(0),3),1-pow(2-2*ld(0),3)/2))"
x="$ease;$(px "$nx" 15)+($(px "$ax" 15)-$(px "$nx" 15))*ld(1)"
y="$ease;$(px "$ny" 13)+($(px "$ay" 13)-$(px "$ny" 13))*ld(1)"
crop="crop=iw:ih-$crop_top:0:$crop_top"
full="$work/full.mp4"
ffmpeg -loglevel error -y -i "$raw" -i "$here/pointer.png" \
  -filter_complex "[0:v][1:v]overlay=x='$x':y='$y':eval=frame,$crop" -c:v libx264 -crf 12 -preset fast -pix_fmt yuv420p -an "$full"

ffmpeg -loglevel error -y -i "$full" -vf "scale=1920:-2" -c:v libx264 -crf 24 -preset slow -pix_fmt yuv420p -movflags +faststart "$out/demo.mp4"
ffmpeg -loglevel error -y -i "$full" -vf "fps=10,scale=960:-2:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" "$out/demo.gif"
ffmpeg -loglevel error -y -ss "$(awk -v a="$(video_time "$rang")" 'BEGIN { print a + 2.2 }')" -i "$full" -frames:v 1 -vf "scale=1440:-2" "$out/waiting.png"
# The gold is brightest about 0.4s after the window gets focus.
ffmpeg -loglevel error -y -ss "$(awk -v a="$(video_time "$focused")" 'BEGIN { print a + 0.4 }')" -i "$full" -frames:v 1 -vf "scale=1440:-2" "$out/landing.png"
rm -f "$full"
echo "$out: demo.mp4 demo.gif waiting.png landing.png"
