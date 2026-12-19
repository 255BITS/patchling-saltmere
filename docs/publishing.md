# Building the static site

The [published site](https://255bits.github.io/patchling-saltmere/) runs under a project path. It has no backend, account, model key, generation endpoint or analytics. A GitHub Pages branch carries delivery assets separately from the main source branch.

## Reproduce the release

From a shallow clone of the source, use Python 3.10+ and the [release ZIP](https://github.com/255BITS/patchling-saltmere/releases/tag/edition-2). The ZIP is also a self-contained static site. Use the edition ZIP for input to the exporter. The additional `saltmere-browser.zip` is the finished WebP, MP4 and WebM delivery copy. Its root has `index.html`, `play/`, `media/` and `replay/`.

```bash
mkdir -p downloads
curl -fL https://github.com/255BITS/patchling-saltmere/releases/download/edition-2/saltmere-edition-2.zip -o downloads/saltmere-edition-2.zip
python3 tools/build.py --media downloads/saltmere-edition-2.zip --out dist
python3 -m http.server 8000 --bind 127.0.0.1 --directory dist
```

Use an empty output directory each time. Visit **http://127.0.0.1:8000/**. Hosting the same directory below a URL prefix also works. Use HTTPS on a remote host so the replay can use Web Crypto.

The [exporter](../tools/build.py) reads a fixed list of game images and films from the archive, verifies [SHA-256 digests](../edition/media.json) and sources all executable files from the checkout. It extracts the network study template as text from `bootstrap.sh` and brings in the same rendering primitives as the preview server. It installs a small, numerical survey and rewrites local preview links for static hosting. Nothing requires the studio’s work directories.

The checkout also supplies the [cover art, portraits and flow diagram](../web/images/) and [four silent battle clips](../web/scenes/) for the redesigned landing page. The clips are cropped excerpts of Bell Bridge from the gameplay recording. They ship in both MP4 and WebM. The commander buttons preview the promotion paths in [the game](../edition/roster.odin) without accessing the player's save. The fixed release archives retain the original cover.

## Optional smaller delivery images

The edition ZIP uses the full PNG set. The public Pages deployment uses WebP for 55 sprites and landscapes and keeps `realm.png` for the game shell. The asset pipeline checks the exact alpha plane and image dimensions. RGB compression is lossy. The Wasm and weights are unchanged. To make a second build, use Node 24 and the PNGs from the first build.

```bash
npm install --no-save --package-lock=false --ignore-scripts sharp@0.35.6
node tools/webp.mjs dist/play/art art-webp
python3 tools/build.py --media dist --webp art-webp --out downloads/pages
```

## Optional WebM video

The hosted site supplies VP9 and Opus for browsers without H.264 playback. The original MP4 download links stay available. To prepare these extra files with FFmpeg built with libvpx and libopus, use a separate output directory.

```bash
python3 tools/webm.py dist/media downloads/webm
python3 tools/build.py --media dist --webp art-webp --webm downloads/webm --out downloads/portable
```

## Test the build

After `./bootstrap.sh --setup-only`, start the static server above. In another shell run the smoke test. The test uses fresh Chrome contexts at 1366 × 768 and 390 × 844. It switches commanders and classes, plays the recordings, loads the captions, checks the patch results and exercises the game and network comparisons without a provider call.

```bash
.isekai/venv/bin/python -I tools/smoke.py http://127.0.0.1:8000/
.isekai/venv/bin/python -I tools/recovery.py http://127.0.0.1:8000/
python3 tools/replay.py --compile
```

The static exporter adds a [download helper](../web/transfer.js) to the browser copies of the game, network study and patch demo. After an interrupted data or artwork request it waits 350 ms before trying again, then 1.2 seconds before the last attempt. The game and model downloads keep their integrity checks. An interrupted JavaScript import can persist in the browser's module cache, so the demo offers **Reload example** for that case.

The [recovery test](../tools/recovery.py) uses a disposable browser on a local server. It spends two Gold, cuts off selected requests and verifies that the same save comes back. It also tests a sustained outage, a paired battle and recovery of the recorded Patchling edit. Finally it drops the first video and caption requests and checks that closing the dialog cancels a pending retry. These checks leave the original game under `edition/` untouched.

For the full lab, load the release in a clean studio as described in the [README](../README.md#run-the-published-edition-locally) and run `./run.sh --check`. Keep keys, raw jobs, receipts, working copies, local saves and `.isekai/` outside the public source and deployment. Publish only the contents of the reviewed export, including `.nojekyll`.

## Footage

[Gameplay](https://255bits.github.io/patchling-saltmere/media/gameplay.mp4), [paired cameras](https://255bits.github.io/patchling-saltmere/media/director.mp4) and [a loss](https://255bits.github.io/patchling-saltmere/media/farewell.mp4) come from the final build. The [trailer](https://255bits.github.io/patchling-saltmere/media/trailer.mp4) is a short edit with a title card. The fifth media file contains the two synchronized fireball views shown in the patch demo.

The [fireball viewer](../web/compare/) reads the upper and lower halves of each frame of `media/spell.mp4` or its WebM counterpart. One camera follows both shots, preserving the changed launch point. The three rows in `matched.webp` are frames 26, 34 and 49 (counting from zero), cropped from the 1152 × 512 master per view. They appear immediately without loading a video. **Full view** uses the entire battlefield.

If you change the viewer, keep the [Patchling guide](https://github.com/255BITS/patchling-py/tree/main/docs/examples/saltmere-media) in sync. It serves the same JavaScript, CSS and stills with local copies of the film named `paired.mp4` and `paired.webm`. Check the stills, the common timeline and the patch button independently. Applying and resetting the patch must leave the selected frame alone.

To record your own campaign after it passes, run `./run.sh --record`, `./run.sh --director` and `./run.sh --farewell`. A loss recording needs an observed loss. The exporter is specific to the reviewed Saltmere snapshot. Review new media, regenerate its manifest and update captions, survey data and examples before publishing a different game.
