#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

# Describe a family of games. The author chooses the names, routes and stats.
exec ./run.sh --init "$@" <<BRIEF
Design a four-turn tactics game about ${THEME:-holding a bridge at dawn}.
Replace the empty object in game.json. Use this shape with three named
routes and three named formations. Invent names that fit the theme.
{"title":"...", "routes":{"Pass":["guard","guard","guard","speed"]},
 "formations":{"Shield Line":[4,2,2]}}
Each route tests one trait three times and a different trait once.
Give each route a different main trait. Each formation spends exactly
eight positive integer points across [guard, range, speed].
Score the tested trait each turn. Twelve or more points wins.
Aim for a tempting choice and a different best formation on each route.
BRIEF
