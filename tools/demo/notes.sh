#!/usr/bin/env bash
# The demo's other window: someone typing notes, undisturbed.
# Waits for the file named by $1 to exist before typing.
go="$1"
printf '\e]2;notes.md\a'
clear
b=$'\e[1m'; r=$'\e[0m'
printf '%s\n\n' "${b}# Release notes${r}"
while [ ! -e "$go" ]; do sleep 0.1; done
sleep 0.8
text="- Uploads now retry with backoff when the server hiccups, so large files no longer fail halfway through a flaky connection. Nothing to configure."
for ((i = 0; i < ${#text}; i++)); do
  ch="${text:i:1}"
  printf '%s' "$ch"
  case "$ch" in
    " ") sleep 0.07 ;;
    ",") sleep 0.25 ;;
    *) sleep 0.045 ;;
  esac
done
printf '\n'
sleep 600
