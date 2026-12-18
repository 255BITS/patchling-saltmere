#!/usr/bin/env python3
"""Replay a real Saltmere motion edit locally, with no model access."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FILES = ("flourish.odin", "volley_art.odin")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def compile_game(source, output):
    """Use the studio's pinned toolchain, filesystem layout and Odin flags."""
    tools = ROOT / ".isekai/toolchain"
    if not (tools / "odin/odin").is_file():
        raise SystemExit("Run ./bootstrap.sh --setup-only to install the Odin toolchain.")
    subprocess.run([
        "bwrap", "--die-with-parent", "--new-session", "--unshare-all", "--clearenv",
        "--ro-bind", "/usr", "/usr", "--symlink", "usr/lib", "/lib",
        "--symlink", "usr/lib64", "/lib64", "--symlink", "usr/bin", "/bin",
        "--ro-bind", str(tools), "/toolchain", "--ro-bind", str(source), "/src",
        "--bind", str(output), "/out", "--proc", "/proc", "--dev", "/dev",
        "--tmpfs", "/tmp", "--setenv", "PATH", "/toolchain:/usr/bin",
        "--setenv", "ODIN_ROOT", "/toolchain/odin", "--setenv", "HOME", "/tmp",
        "--chdir", "/tmp", "/toolchain/odin/odin", "build", "/src",
        "-target:freestanding_wasm32", "-no-entry-point", "-no-rtti",
        "-no-crt", "-o:speed", "-thread-count:4", "-error-pos-style:unix",
        "-out:/out/game.wasm",
    ], check=True, timeout=150)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--compile", action="store_true",
                        help="also build all Odin modules and verify the deployed Wasm checksum")
    args = parser.parse_args()
    cli = ROOT / ".isekai/venv/bin/patchling-apply"
    if not cli.is_file():
        cli = shutil.which("patchling-apply")
    if not cli:
        raise SystemExit("Install Patchling for Python or run ./bootstrap.sh --setup-only first.")
    edition = ROOT / "edition"
    with tempfile.TemporaryDirectory(prefix="saltmere-") as base:
        tmp = Path(base).resolve()
        work = tmp / "src"
        shutil.copytree(ROOT / "replay/before", work)
        # Nothing from the player's environment or project .env is needed.
        subprocess.run([
            str(cli), "--local-only", "--smart-match", "--anchored-context",
            "--diagnostics", str(ROOT / "replay/motion.patch"),
        ], cwd=work, env={"PATH": os.environ["PATH"], "HOME": str(tmp),
                          "LANG": "C.UTF-8"}, check=True, timeout=60)
        for name in FILES:
            if (work / name).read_bytes() != (edition / name).read_bytes():
                raise SystemExit(f"Different from the released file: {name}")
            print(f"Matched {name}  {digest(work / name)}")
        if args.compile:
            for src in edition.glob("*.odin"):
                if src.name not in FILES:
                    shutil.copyfile(src, work / src.name)
            out = tmp / "out"
            out.mkdir()
            compile_game(work, out)
            expected = json.loads((edition / "edition.json").read_text())["binary"]
            if digest(out / "game.wasm") != expected or digest(edition / "game.wasm") != expected:
                raise SystemExit("Rebuilt Wasm differs from the released edition.")
            print(f"Matched game.wasm  {expected}")


if __name__ == "__main__":
    main()
