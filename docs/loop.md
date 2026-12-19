# From brief to browser

[Play Saltmere](https://255bits.github.io/patchling-saltmere/play/) · [Watch the before and after](https://gptdiff.255labs.xyz/examples/saltmere/#fireball) · [Try the short scripts](../mini/) · [Build instructions](../README.md)

You can use a model to invent a game once. The more interesting part is teaching it **how to make the next edition**. Write down the design rules that should survive every run. Separately, describe how to find a weak decision, change it and tell whether the change worked. Keep those instructions and give each run the last playable version.

<picture>
  <source media="(max-width: 660px)" srcset="../web/images/loop-mobile.svg">
  <img src="../web/images/loop.svg" alt="Bootstrap a game, read the last playtest, ask Patchling for a focused patch, test a copy and feed an accepted build and its report back into the next run. Repair failures or keep the previous game.">
</picture>

The scripts carry the process. The source, blueprint, measurements and screenshots carry the history. The author receives fresh context on every request. Its weights stay fixed. Separately, Python trains [40 ParticleGAN networks](networks.md) inside the game development loop. They influence actual tactics, terrain, projectiles, camera framing and forecasts.

## Two scripts you can read in a minute

Try [the tiny game](../mini/) first. It uses real Patchling commands with small, hand-written example diffs by default. From the repository root with `patchling==0.9.9` installed, run the following without credentials.

```bash
cd mini
./bootstrap.sh          # Create the game and play all nine matchups.
./run.sh                # Improve one decision using the first report.
cp -R . ../sprint       # Save this version to try a different direction.
./run.sh                # Keep the ordinary finish.
(cd ../sprint && FINISH=sprint ./run.sh)
python3 lab.py play
```

### The first brief sets the boundaries

[mini/bootstrap.sh](../mini/bootstrap.sh) describes a game in terms of choices the player makes and rules the referee can check. This shortened version leaves out the JSON example.

```bash
exec ./run.sh --init "$@" <<BRIEF
Design a four-turn tactics game about ${THEME:-holding a bridge at dawn}.
Invent three routes. Each tests one trait three times and another once.
Invent three formations. Give each eight points in guard, range and speed.
Score the tested trait each turn. Twelve or more points wins.
BRIEF
```

Changing the theme can give you a different world and cast. Keeping the rules lets every new world use the same referee. Saltmere’s [original brief](../run.sh#L1390) defines the player’s role and the boundaries of the engine. The [generated blueprint](../edition/blueprint.json) describes one specific world that fits.

### The second brief defines how to improve

This is the feedback step from [mini/run.sh](../mini/run.sh), shortened. The actual numbers in `goal` come from the current game each time you call it.

```bash
goal="Reallocate the eight points of ONE formation.
Keep the routes and names. Increase the number of formations
that win at least one route alone. Here is the last playtest:
$(python3 lab.py report)"
```

In live mode, Patchling gets that goal and the current `game.json`. In the practice run, the script chooses a [prepared diff](../mini/examples/) instead. Both paths apply a patch in a temporary copy, then call [the same referee](../mini/lab.py). A wrong stat budget, a changed route or a score that fails to improve leaves the last game alone.

| Edition | What happened | What to try next |
| --- | --- | --- |
| First game | All three formations can take Bell Bridge. None can take Twin Mills. | Move one point from guard to range for Fire Arrows. |
| First improvement | Fire Arrows wins at the mills, 14 instead of 11. Two formations still win at the bridge. | Turn Outriders into a specialist for Gull Abbey. |
| Second improvement | Each route has one winner. The ordinary Outriders score 14 at the abbey. The sprint version scores 19 there but only 4 at the bridge. | Play both 3/3 games. Decide how punishing a poor deployment should be. |

Run again when you know what to ask of the next edition. The example stops at 3/3 to avoid spending money on a solved test. [Live generation](../mini/#grow-a-different-game) can invent new starting games and proposals. If you want a different experience, change the test along with the brief.

## Choosing a direction in Saltmere

Take a real observation from [the campaign survey](networks.md). At Twin Mills the two roads produced **64 and 26 victories on 84 starts each**. You could explore two possible next editions from this point.

- **Change the tactical problem.** Give the exposed route cover. Replay the same parties and equipment. Look for a new way to win that still rewards positioning.
- **Change what the player can see.** Keep every rule and show the first enemy volley when choosing a road. Check that the outcomes for identical deployments stay fixed. Watch players choose again.

These are proposals. A win rate alone cannot tell you which game feels better. Compare the same decision before and after the change. Keep the edition you prefer and feed its results to the next run.

## Follow one correction

[![The same instant in two builds. Before, Odo’s fireball appears beside his face. After, it leaves the tip of his staff.](../web/images/fireball-release.jpg)](https://255bits.github.io/patchling-saltmere/#patch)

Where did the shot come from? Odo holds his staff at arm’s length, but his fireball starts beside his face. A useful brief is to move the launch point to the staff while keeping the target, damage and timing fixed.

[Compare the two builds](https://255bits.github.io/patchling-saltmere/#patch). **Release** shows the new launch point. Choose **Flight** to see sparks break away from the tail. At **Impact**, look below the burst. The embers fall farther. **Play both** follows the shot at quarter speed.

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

**Apply patch** runs the same fixture through [Patchling for JavaScript](https://github.com/255BITS/patchling). It calls `planAnchored(patch, files)`, checks every hunk and hashes the resulting strings with Web Crypto. The viewer shows two precompiled builds from [one synchronized recording](../web/compare/compare.js). Only `volley_art.odin` is rolled back in the first build. The controller, cape and all other files stay the same. You can inspect either view before applying the patch.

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
