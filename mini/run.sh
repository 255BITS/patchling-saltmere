#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d .trial.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT

if [[ ${1:-} == --init ]]; then
    shift
    [[ ! -e game.json ]] || { echo "Use a clean copy of mini to start over."; exit 1; }
    echo '{}' > "$work/game.json"
    goal=$(cat)
    example=start
else
    [[ -f game.json ]] || { echo "Start with ./bootstrap.sh"; exit 1; }
    cp game.json "$work/game.json"
    score=$(python3 lab.py score)
    if [[ $score == 3 ]]; then echo "Already at 3/3. Play it or try another brief."; exit 0; fi
    example=tune-$score
    goal="Improve game.json. Keep the title, routes and names. Reallocate
the eight positive integer points [guard, range, speed] of ONE formation.
Each turn adds its named trait. Twelve or more wins. Increase the number
of distinct formations that win a route alone. Here is the last playtest:
$(python3 lab.py report)"
    if [[ $score == 2 && ${FINISH:-} == sprint ]]; then
        example=sprint
        goal+=" Maximize the margin of victory on the new specialist's route."
    fi
fi

case "$*" in
    "")     echo "Using the included example $example.patch"
            cp "examples/$example.patch" "$work/change.patch" ;;
    --live) : "${OPENAI_API_KEY:?Export your key to request a paid proposal}"
            (cd "$work" && patchling --openai --model gpt-6.3-astra \
                --reasoning-effort xhigh --call --save-diff change.patch \
                "$goal" game.json) ;;
    *)      echo "Usage: ./bootstrap.sh [--live] or ./run.sh [--live]" >&2; exit 2 ;;
esac

(cd "$work" && patchling-apply --local-only --smart-match \
    --anchored-context change.patch)
python3 lab.py accept "$work/game.json"
