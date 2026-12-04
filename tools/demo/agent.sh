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
say "${d}\$${r} agent ${b}\"add retries to the upload client\"${r}" 1.0
say ""
say "${c}●${r} Reading src/upload.ts" 0.8
say "${c}●${r} Reading src/http/retry.ts" 0.8
say "${c}●${r} Editing src/upload.ts ${d}(+18 −4)${r}" 1.0
say "${c}●${r} Running tests…" 1.4
say "  ${g}✓${r} 42 passed ${d}(3.1s)${r}" 0.6
say ""
say "${b}Done.${r} Retries with backoff on 5xx and timeouts."
say "Waiting for your review." 0.2
printf '\a'
sleep 600
