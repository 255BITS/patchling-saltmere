#!/usr/bin/env python3
"""Encode optional VP9/Opus delivery copies of the five released videos."""
import argparse
import concurrent.futures
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = json.loads((ROOT / "edition/media.json").read_text())


def encode(stem, args):
    src = args.media / (stem + ".mp4")
    if hashlib.sha256(src.read_bytes()).hexdigest() != MANIFEST["media/" + src.name]:
        raise ValueError(f"Unexpected source for {stem}")
    target = args.output / (stem + ".webm")
    subprocess.run([
        args.ffmpeg, "-nostdin", "-n", "-loglevel", "error", "-i", str(src),
        "-map", "0:v:0", "-map", "0:a?", "-map_metadata", "-1",
        "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "27" if stem != "spell" else "23",
        "-pix_fmt", "yuv420p", "-row-mt", "1", "-tile-columns", "2", "-threads", "6",
        "-deadline", "good", "-cpu-used", "4", "-g", "60", "-c:a", "libopus",
        "-b:a", "128k", "-ar", "48000", str(target),
    ], check=True)
    print(f"{target.name} {target.stat().st_size} bytes", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("media", type=Path, help="the exported site's media/ directory")
    parser.add_argument("output", type=Path, help="a new directory for the five WebM files")
    parser.add_argument("--ffmpeg", default="ffmpeg", help="FFmpeg with libvpx-vp9 and libopus")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=False)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as workers:
        list(workers.map(lambda name: encode(name, args), ["gameplay", "spell", "trailer", "director", "farewell"]))
