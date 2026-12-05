#!/usr/bin/env bash
# The demo's other window: someone typing notes, undisturbed.
# Waits for the file named by $1 to exist before typing.
go="$1"
printf '\e]2;notes.md\a'
clear
b=$'\e[1m'; r=$'\e[0m'
printf '%s\n\n' "${b}# Release notes${r}"
while [ ! -e "$go" ]; do sleep 0.1; done
sleep 0.4
text="- Uploads now retry when the server hiccups, so big files no longer fail halfway."
# Type it word by word, wrapping at spaces to fit the terminal.
cols=$(tput cols 2>/dev/null || echo 80)
col=0
for word in $text; do
  if (( col > 0 && col + 1 + ${#word} > cols )); then printf '\n'; col=0
  elif (( col > 0 )); then printf ' '; sleep 0.07; col=$((col + 1)); fi
  for ((i = 0; i < ${#word}; i++)); do
    ch="${word:i:1}"
    printf '%s' "$ch"
    case "$ch" in
      ",") sleep 0.25 ;;
      *) sleep 0.045 ;;
    esac
  done
  col=$((col + ${#word}))
done
printf '\n'
sleep 600
