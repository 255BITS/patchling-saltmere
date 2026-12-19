# The Bells of Saltmere

[![The Bells of Saltmere · Bram, Linn, Odo and Maud at the bridge](web/images/share.jpg)](https://255bits.github.io/patchling-saltmere/)

**[Play the game](https://255bits.github.io/patchling-saltmere/play/)** · [Watch the films](https://255bits.github.io/patchling-saltmere/#films) · [Try the real patch](https://255bits.github.io/patchling-saltmere/#patch) · [Download edition 2](https://github.com/255BITS/patchling-saltmere/releases/tag/edition-2)

Four commanders have four turns to hold Bell Bridge. You decide who gets the equipment, which formation to field and when to intervene. The company does the fighting. Survivors can change class. A dead officer leaves an expensive hole in the party.

This repository contains **the build loop and the game it produced**. [Patchling](https://patchling.app/) turns a goal and a selection of source files into an inspectable diff. Two Bash scripts organize the passes, run the simulator, train networks, check the browser and feed the results into the next edition. There is no second coding agent. Play, films, model comparisons and the recorded patch need no credentials.

## Build a game that improves with each run

[Watch the example and follow the diagram](https://gptdiff.255labs.xyz/examples/saltmere/) · [Read the short scripts](mini/) · [Explore the full loop](docs/loop.md)

Write two briefs. The first tells the author what stays true across games. The second tells it how to improve a single edition using the last playtest. Keep the scripts, change the goal and you can take the same game in different directions.

The [four-turn practice game](mini/) runs without a key. [Bootstrap](mini/bootstrap.sh) gives you three routes and three formations. [Run](mini/run.sh) applies a practice patch to a copy. A [referee](mini/lab.py) plays every matchup and keeps changes that make more formations worth choosing. Try both endings from the same save. The [full game](edition/) uses Odin, browser tests and [40 trained networks](docs/networks.md) to tackle bigger questions.

## Try a decision

1. Start a new campaign on **High Road** with **Open Line**. Open **Shop → Linn → Oil Flask**.
2. Choose **Try before choosing**. Compare the two endings. This is a disposable simulation and your Gold is still yours.
3. Buy the flask, deploy and let the battle run. For a controlled comparison, defer promotions and skip interventions. Repeat in a fresh browser profile without the purchase.

In edition 2 this opening flips from Holt holding the arch to Bram holding it. For a different experiment, [replay a victory reversal](https://255bits.github.io/patchling-saltmere/play/networks/#turning-point) with one network disabled. [Run 54 boards four ways](https://255bits.github.io/patchling-saltmere/play/networks/#teams) in your browser. The published game runs Odin WebAssembly and the trained weights on your device. Saves stay in that browser.

## Replay the real edit

[![Before, the fireball appears beside Odo’s face. After, it leaves the tip of his staff.](web/images/fireball-release.jpg)](https://255bits.github.io/patchling-saltmere/#patch)

[Compare the same shot in both builds](https://255bits.github.io/patchling-saltmere/#patch). Pick **Release**, **Flight** or **Impact** to freeze both views, or play them together at quarter speed. **Apply patch** uses Patchling for JavaScript to check all 14 hunks against the original Odin source in your browser.

To run the same saved correction through the Python CLI, use a terminal with Git, Python 3.10+ and [uv](https://docs.astral.sh/uv/).

```bash
git clone --depth 1 https://github.com/255BITS/patchling-saltmere.git
cd patchling-saltmere
uv run --no-project --no-env-file --with patchling==0.9.9 python tools/replay.py
```

The first run downloads dependencies. The replay itself uses `patchling-apply --local-only` in a temporary directory. It does not call a model, read a project key or touch a working campaign. Both output files must match [the released Odin files](edition/) byte for byte. The original inputs and real diff live in [replay/](replay/).

For the full studio, use **x86-64 Linux**, Bash, Python 3, uv, curl, tar, diff, flock, timeout, sha256sum, GNU coreutils with `mv --exchange`, Bubblewrap with usable unprivileged namespaces and Chromium system dependencies. Install a working LLVM `wasm-ld` if the fallback cannot use your system LLVM. Setup fetches the pinned Odin toolchain, Python 3.13 dependencies, CPU PyTorch and Chromium if needed. Allow several GB of free space.

```bash
./run.sh --dry-run
./bootstrap.sh --setup-only
python3 tools/replay.py --compile
```

The dry run prints the prompts, file rules and pass order. Setup installs tools locally. The last command uses the edited files plus the rest of the released modules to rebuild the game and check its SHA-256. None of these commands uses paid generation. This edition used Ubuntu LLD 21.1.8. If a different LLVM linker gives different bytes, check your linker version before drawing conclusions about the patch.

## Run the published edition locally

For a ready-to-serve copy with both MP4 and WebM playback, download the [current website](https://github.com/255BITS/patchling-saltmere/archive/refs/heads/gh-pages.zip) or the [fixed browser release](https://github.com/255BITS/patchling-saltmere/releases/download/edition-2/saltmere-browser.zip). Unpack it and run `python3 -m http.server 8000 --bind 127.0.0.1` in the directory containing `index.html`. The current website adds [recovery for interrupted downloads](docs/publishing.md#test-the-build).

For the **studio and rebuild commands below**, the [edition ZIP](https://github.com/255BITS/patchling-saltmere/releases/download/edition-2/saltmere-edition-2.zip) is the complete static site with the original PNGs, films, patch replay and trained weights. No studio installation is needed to play. From the repository root on Linux or macOS, use an empty destination.

```bash
mkdir -p downloads
curl -fL https://github.com/255BITS/patchling-saltmere/releases/download/edition-2/saltmere-edition-2.zip -o downloads/saltmere.zip
python3 tools/build.py --media downloads/saltmere.zip --out dist
python3 -m http.server 8000 --bind 127.0.0.1 --directory dist
```

Open **http://127.0.0.1:8000/** in the same machine's browser. The exporter reads only the 61 named, hash-checked media files from the ZIP. The source checkout supplies the code. Alternatively unzip the complete release and serve the unpacked root directly. Opening HTML as a local file will block parts of the game.

To load this campaign into a **clean studio** after setup, keep the ZIP and run these commands instead of starting a fresh campaign.

```bash
python3 tools/load_edition.py downloads/saltmere.zip
./run.sh --report
./run.sh --dry-run
./run.sh --scan
```

The importer refuses to overwrite an existing game. It restores the original assets, blueprint, trained weights, source and selected benchmark results. No payment history, private checkpoints or service credentials are needed. A full `./run.sh --check` also replays campaigns, profiles the interface and runs a larger survey. It can take tens of minutes. `./run.sh --save-networks` followed by `./run.sh --check-networks` makes the bundle reusable in later builds.

## Build your own campaign

**Paid step.** Use a separate clean checkout for a blank campaign. Run `./bootstrap.sh --setup-only` first. Make a private `.env` from [.env.example](.env.example) and set `OPENAI_API_KEY` locally. Do not put keys in the web directory. Generation requires provider access to the configured models. Set a budget with your provider. A pass can make several requests and the loop has no dollar cap.

```bash
# Paid in a clean studio, initial edition
./bootstrap.sh
# Paid once per invocation, one improvement edition or continuation
./run.sh
```

The sample environment opts out of paid image and mesh orders. To commission art, supply a separate `NANOGPT_API_KEY`, set `ART_MODE=nanoodle` and choose `ART_MESH=off` or `paid`. Review `./run.sh --dry-run` first. With no explicit art settings an available Nano-GPT key can enable paid work. Nanoodle executes the graphs in [workflows/](workflows/). The [Nanoodle skill](.agents/skills/nanoodle/SKILL.md) covers the workflow conventions.

Use `./run.sh --status` and `./run.sh --usage` after an interruption. `./run.sh --retry` stops before the next paid stage. Inspect provider activity before an explicit paid `--resume` or `--repair`. `./bootstrap.sh --fresh` archives the active campaign and starts another paid one. `./bootstrap.sh --serve-preview` exposes the studio preview on **all interfaces**, port 8787 by default. Use the static export for public hosting.

For multiple paid editions, limit the number at the shell as well as setting provider controls. Each successful call publishes at most one edition. This example stops at the first failure.

```bash
for edition in 1 2 3; do ./run.sh || break; done
```

## Read the loop

- [From brief to browser](docs/loop.md) traces a real mismatch through the CLI, shows the selected files and covers the safety checks. Start here to adapt the loop to another game.
- [Training and measurement](docs/networks.md) explains the 40 generators, the held-out comparisons and the limits of this experiment.
- [The studio](bootstrap.sh) and [edition driver](run.sh) contain the prompts and the embedded Python lab. [edition/blueprint.json](edition/blueprint.json) is the design brief for this particular campaign. It describes the original intent. The shipped code determines the rules.
- [edition/](edition/) holds 38 game modules, the studio ABI, browser shell, Wasm, network weights and measured results. The studio writes only to its own `game/` and private work directories. The reference snapshot remains unchanged.
- [web/](web/) contains the Pages showcase, film captions and interactive replay. See [publishing and tests](docs/publishing.md) for the static build.

The two scripts and their embedded prompts are [MIT licensed](LICENSE). See [credits and media terms](NOTICE.md) for the other materials.
