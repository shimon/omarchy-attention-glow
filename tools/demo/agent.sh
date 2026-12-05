#!/usr/bin/env bash
# The demo's "coding agent": works for a few seconds, then rings the bell.
# Waits for the file named by $1 to exist before starting, so the recording
# catches all of it.
go="$1"
printf '\e]2;agent\a'
clear
while [ ! -e "$go" ]; do sleep 0.1; done
b=$'\e[1m'; d=$'\e[2m'; g=$'\e[32m'; c=$'\e[36m'; r=$'\e[0m'
say() { printf '%s\n' "$1"; sleep "${2:-0.6}"; }
say "${d}\$${r} agent ${b}\"add retries to uploads\"${r}" 0.6
say "" 0.2
say "${c}●${r} Reading src/upload.ts" 0.5
say "${c}●${r} Editing src/upload.ts ${d}(+18 −4)${r}" 0.6
say "${c}●${r} Running tests…" 0.9
say "  ${g}✓${r} 42 passed" 0.4
say "" 0.2
say "${b}Done.${r} Retries on 5xx" 0.3
say "and timeouts." 0.3
say "Waiting for your review." 0.2
printf '\a'
sleep 600
