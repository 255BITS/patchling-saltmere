# From brief to browser

[Play the result](https://255bits.github.io/patchling-saltmere/play/) · [Apply the recorded patch](https://255bits.github.io/patchling-saltmere/#patch) · [Build instructions](../README.md)

![Two sides of the fight at Bell Bridge](../web/images/gameplay.webp)

A wizard shoots across a crowded screen. A player needs to see where the fireball starts, who takes the hit and when the next attacker can move. This is a useful editing goal because you can change the drawing while checking that damage, timing and the target stay the same.

## Follow one correction

In the motion pass, [the driver](../run.sh) gathered stage screenshots, measurements and 36 selected source files. Patchling proposed edits in nine files. Of 34 hunks, 30 matched existing text and two created files. Two could not be placed. A hunk is one group of changed lines and its surrounding context.

| File | What the matcher found | What the next proposal did |
| --- | --- | --- |
| [flourish.odin](../replay/before/flourish.odin) | The lines to remove did not match. | Teach the costume helper which way the commander faces. |
| [volley_art.odin](../replay/before/volley_art.odin) | Surrounding lines differed. | Fix the weapon origin and use a dedicated burning core and impact cues. |

The driver kept the accepted edits in a candidate directory. It sent the diagnostics and the updated source context back through Patchling. The correction changed two files. All 14 hunks matched locally. You can inspect [the full correction](../replay/motion.patch), including the replacement of several drawing calls with `burning_core`. The helper lives in [brilliance.odin](../edition/brilliance.odin).

Try that edit with a local Patchling CLI after setup. This example uses a scratch directory and leaves the input fixtures alone.

```bash
repo=$PWD
work=$(mktemp -d)
cp replay/before/*.odin "$work/"
(
  cd "$work" || exit
  "$repo/.isekai/venv/bin/patchling-apply" \
    --local-only --smart-match --anchored-context --diagnostics \
    "$repo/replay/motion.patch"
)
diff -u edition/volley_art.odin "$work/volley_art.odin"
diff -u edition/flourish.odin "$work/flourish.odin"
```

The two comparisons should print nothing. [tools/replay.py](../tools/replay.py) runs this test and cleans up its temporary files. With `--compile` it adds the rest of the Odin package, compiles in Bubblewrap and compares the binary with the shipped hash. The two files on their own are only part of a game.

The web example runs the same fixture through [Patchling for JavaScript](https://github.com/255BITS/patchling). It calls `planAnchored(patch, files)`, checks every hunk and hashes the resulting strings with Web Crypto. The toggle uses a separate recording of both renders. For that comparison, only `volley_art.odin` is rolled back. The controller, cape and all other files stay the same. The browser does not compile Odin.

## What the two scripts do

[bootstrap.sh](../bootstrap.sh) installs a pinned CLI and toolchain. It seeds the editable [Nanoodle graphs](../workflows/) and [project skill](../.agents/skills/nanoodle/SKILL.md). A first run requests the campaign blueprint. Nanoodle uses `Workflow.run` for the art graphs. Art service charges are separate from the Patchling requests.

[run.sh](../run.sh) advances one edition. The first edition includes the initial design, physics kernel and scene. A subsequent default edition follows these steps.

| Stage | Evidence or output |
| --- | --- |
| Plan | Read the last playthroughs, measured issues, character trees and visual examples. Set priorities for this edition. |
| Art and gameplay | Reuse or commission the required assets. Edit rules and progression. Simulate the new rules before asking for polish. |
| Review, UX and map | Compare phone and desktop screenshots. Check who acted, what the player can choose and what a route changes. |
| Performance, motion, sound and legibility | Profile map and battle frames. Check contact, recoil, cues, sound timing, menus and the return to play. |
| Training and release | Fit and compare networks. Test the candidate in Wasmtime and Chrome. Publish source, Wasm, weights and measurements together. |

The loop is deliberately split into functions you can find by name in `run.sh`. `select_sources` weighs declarations, uses, role keywords and file sizes. `commission` adds the brief and images. `APPLY_CLI` enforces model routing. `visual_stage` checks a candidate. `training` and `survey_release` produce evidence. `publish` performs the final handover.

### What Patchling receives

The effective invocation below is shortened. It illustrates one pass and **can spend credits**. Use the driver for actual generation. It sets the working directory, paths, timeouts, input list, checkpoint and environment for each pass.

```bash
patchling --openai --model gpt-6.3-astra --reasoning-effort xhigh \
  --apply --apply-json --local-first --anchored-context \
  --applymodel gpt-6-luna --apply-reasoning-effort none \
  --save-diff "$proposal" --recovery-dir "$checkpoint" \
  --repair-pending --diagnostics --diagnostic-excerpts "$mismatches" \
  --prepend "$brief" --image "$contact_sheet" "$goal" "${files[@]}"
```

The script provides explicit filenames. It runs the local selector before the CLI and rejects an empty list. It does not use a paid file filter. The CLI saves the proposal, attempts local application and returns structured diagnostics. A merge can only reconcile an existing proposal. New creative edits and corrections go through the author model. The two Saltmere editions recorded 29 proposals with usage, 26 successful local applications, 620 matched or satisfied hunks and zero model merge requests. These counts include proposed changes that did not pass later checks.

### What keeps a patch out of the game

A clean application says that text matched. The candidate still needs to compile and play. The studio limits file names and imports, protects its ABI and launcher, compiles in a restricted filesystem and runs comparisons with saved parties. A failed compiler or gameplay test can supply a new, narrower brief. Corrections have limits. An unfinished provider job requires a deliberate continuation. Inspect `--status` and `--usage` before retrying. A completed build can then seed the next edition.

## Adapt the example

1. Start with a measurable choice. For instance, can a player identify which ally a shield intercepted for? Track the intended target, actual target and HP before and after contact.
2. Run `./run.sh --dry-run`. Find the matching prompt text in the scripts. Change that goal and the corresponding check together. Keep the studio ABI stable if existing saves matter.
3. Use a focused pass list, for example `PATCHLING_PASSES=gameplay,review,performance,motion,legibility ./run.sh --dry-run`. Plan and gameplay remain part of an edition. Remove `--dry-run` only when ready to spend credits.
4. Compare identical starts before and after the change. Keep a slow-motion recording of both. An exciting strike that also changes damage needs a balance check.

A visual check can detect overlap and frame drops. It cannot tell you whether people care about Odo. Keep watching people play.
