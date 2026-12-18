#!/usr/bin/env python3
"""Seed a clean Saltmere studio with the published campaign, offline."""
import argparse
import fcntl
import json
from pathlib import Path
import re
import shutil
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build import build, EDITION, ROOT, read_json, require


def load(media):
    state = ROOT / ".isekai"
    rounds = state / "rounds"
    game = ROOT / "game"
    meta = read_json("edition.json")
    tag = meta["run"]
    require(re.fullmatch(r"\d{8}T\d{6}Z-[A-Za-z0-9_]{8}", tag), "Invalid edition id")
    require(rounds.is_dir() and (state / "venv/bin/patchling").is_file(),
            "Install the studio first with ./bootstrap.sh --setup-only")
    require(not state.is_symlink() and not rounds.is_symlink() and not (state / "lock").is_symlink(),
            "Expected unlinked studio directories")
    with (state / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        for dest in [game, state / "retry", state / "blueprint.json", rounds / tag]:
            require(not dest.exists() and not dest.is_symlink(), "Use a clean checkout. Found " + dest.name)
        with tempfile.TemporaryDirectory(dir=state) as temp:
            work = Path(temp)
            # The archive supplies only the verified art and film bytes. The
            # compiler inputs, Wasm, game shell and weights come from Git.
            build(media, work / "site")
            live = work / "site/play"
            shutil.rmtree(live / "networks")
            (live / "loading.js").unlink()
            shutil.copyfile(EDITION / "index.html", live / "index.html")
            for src in EDITION.glob("*.odin"):
                shutil.copyfile(src, live / src.name)
            folder = work / "round"
            folder.mkdir()
            (folder / "stage").write_text("Published example\n")
            (folder / "number").write_text(str(meta["round"]) + "\n")
            for name in ("report.json", "outcomes.json"):
                shutil.copyfile(EDITION / "baseline.json", folder / name)
            shutil.copyfile(EDITION / "blueprint.json", folder / "blueprint.json")
            shutil.copyfile(EDITION / "blueprint.json", work / "blueprint.json")
            require(json.loads((folder / "blueprint.json").read_text())["title"] == meta["title"],
                    "Different campaign")
            folder.rename(rounds / tag)
            (work / "blueprint.json").rename(state / "blueprint.json")
            live.rename(game)
    print("Loaded edition 2. Try ./run.sh --scan or ./run.sh --dry-run.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("media", type=Path, help="saltmere-edition-2.zip or its unpacked root")
    load(parser.parse_args().media)
