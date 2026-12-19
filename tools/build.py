#!/usr/bin/env python3
"""Build the public, keyless site without running the studio or extracting arbitrary files."""
import argparse
from contextlib import nullcontext
import hashlib
import json
from pathlib import Path
import re
import shutil
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
EDITION = ROOT / "edition"
WEB = ROOT / "web"
SOURCES = ("flourish.odin", "volley_art.odin")
FILMS = ("gameplay", "director", "farewell", "trailer", "spell")


def digest(data):
    return hashlib.sha256(data).hexdigest()


def require(test, message):
    if not test:
        raise ValueError(message)


def write_json(path, data):
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


def read_json(name):
    return json.loads((EDITION / name).read_text(encoding="utf-8"))


def between(text, start, stop):
    i = text.index(start)
    return text[i:text.index(stop, i)]


def static_loader(source, *, target):
    """Adapt only the delivery copy's asset reads, never the studio snapshot."""
    helper = (WEB / "transfer.js").read_text(encoding="utf-8")
    require("</script" not in helper.lower(), "Unsafe inline loader")
    args = {"game": "path,config", "study": "prefix+url,opts", "demo": "url"}[target]
    call = f"await fetch({args})"
    require(source.count(call) == 1, f"{target} download has changed")
    source = source.replace(call, f"await downloadFile({args})")
    if target != "demo":
        image = "prefix+path" if target == "study" else "path"
        old = f"const im=new Image();im.src={image};await im.decode();"
        require(source.count(old) == 1, "Image loader has changed")
        source = source.replace(old, f"const im=await downloadArt({image});")
    if target == "study":
        tag = '<script type="module">'
        require(source.count(tag) == 1, "Study entry point has changed")
        return source.replace(tag, tag + "\n" + helper)
    return helper + "\n" + source


def study_page(meta):
    """Port the local /networks document to relative links at /play/networks/."""
    studio = (ROOT / "bootstrap.sh").read_text(encoding="utf-8")
    marker = "NETWORK_STUDY=r" + ("'" * 3)
    page = between(studio, marker, "\n" + ("'" * 3))[len(marker):]
    js = (EDITION / "bridge.js").read_text(encoding="utf-8")
    renderer = "\n".join((
        between(js, "const decode=new TextDecoder()", "function beforeScene("),
        between(js, "function host_glow(", "function audioInit("),
        between(js, "function host_overlay(", "function text(node,value)"),
    ))
    require("</script" not in renderer.lower(), "Unsafe script fragment")
    survey = read_json("survey.json")
    require(survey["binary"] == meta["binary"] and survey["bundle"] == meta["models"],
            "Survey came from another edition")
    replacements = (
        ("/*renderer*/", renderer),
        ("/*survey*/null", json.dumps(survey, separators=(",", ":")).replace("<", "\\u003c")),
        ('id="painted" hidden', 'id="painted"'),
        ("const roster=/*playtest*/null,prefix=roster?location.pathname.slice(0,-8):'/';",
         "const roster=null,prefix='../';"),
        ('href="/live">Build progress', 'href="../../#how">How it works'),
        ('href="/', 'href="../'),
        ("camera?'/director.mp4':'/watch.mp4'", "camera?'../../media/director.mp4':'../../media/gameplay.mp4'"),
        (r"[a-z0-9-]+\.png$", r"[a-z0-9-]+\.(?:png|webp)$"),
    )
    for old, new in replacements:
        require(old in page, f"Study template changed at {old}")
        page = page.replace(old, new)
    return page.replace('</head>', '<link rel="icon" href="../../mark.svg"></head>', 1)


def copy_public_site(out):
    for single in ("index.html", "mark.svg", "saltmere.css"):
        shutil.copyfile(WEB / single, out / single)
    demo = (WEB / "saltmere.js").read_text(encoding="utf-8")
    (out / "saltmere.js").write_text(static_loader(demo, target="demo"), encoding="utf-8")
    (out / "compare").mkdir()
    for name in ("compare.css", "compare.js", "matched.webp"):
        shutil.copyfile(WEB / "compare" / name, out / "compare" / name)
    types = {
        "captions": (".vtt",), "fonts": (".woff2", ".txt"),
        "images": (".webp", ".jpg", ".svg"), "vendor/patchling": (".js",),
    }
    for directory, suffixes in types.items():
        dest = out / directory
        dest.mkdir(parents=True)
        for src in sorted((WEB / directory).iterdir()):
            if not src.name.startswith(".") and (src.suffix in suffixes or src.name == "LICENSE"):
                shutil.copyfile(src, dest / src.name)
    (out / "scenes").mkdir()
    for officer in ("bram", "linn", "odo", "maud"):
        for codec in ("mp4", "webm"):
            name = f"{officer}.{codec}"
            shutil.copyfile(WEB / "scenes" / name, out / "scenes" / name)
    (out / ".nojekyll").touch()
    (out / "replay/before").mkdir(parents=True)
    for name in SOURCES:
        shutil.copyfile(ROOT / "replay/before" / name, out / "replay/before" / name)
    shutil.copyfile(ROOT / "replay/motion.patch", out / "replay/motion.patch")
    write_json(out / "replay/expected.json", {n: digest((EDITION / n).read_bytes()) for n in SOURCES})
    for name in ("LICENSE", "NOTICE.md", "licenses/Odin.txt", "licenses/compiler-rt.txt"):
        (out / name).parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(ROOT / name, out / name)


def build(media, out, webp=None, webm=None):
    require(not out.exists() or not any(out.iterdir()), "Choose an empty output directory.")
    meta = read_json("edition.json")
    hashes = read_json("media.json")
    layout = read_json("networks.json")
    require(len(meta["images"]) == 56 and len(layout["models"]) == 40, "Wrong edition.")
    require(layout["sha256"] == meta["models"] == digest((EDITION / "actors.bin").read_bytes()),
            "Wrong network bundle")
    require(meta["binary"] == digest((EDITION / "game.wasm").read_bytes()), "Wrong game binary")
    require(all(re.fullmatch(r"art/[a-z0-9-]+\.png", x) for x in meta["images"].values()),
            "Invalid art paths")
    allow = {"media/" + key + ".mp4" for key in FILMS} | {"play/" + p for p in meta["images"].values()}
    require(set(hashes) == allow, "Unexpected media manifest")
    out.mkdir(exist_ok=True, parents=True)
    play = out / "play"
    (play / "networks").mkdir(parents=True)
    (play / "art").mkdir()
    (out / "media").mkdir()
    # A downloaded release or its unpacked root supplies only the approved
    # binary assets. Never copy its executable code or extract its whole tree.
    with (nullcontext() if media.is_dir() else ZipFile(media)) as archive:
        for name in sorted(allow):
            if archive:
                require(archive.getinfo(name).file_size < 60_000_000, f"Oversized file {name}")
                data = archive.read(name)
            else:
                data = (media / name).read_bytes()
            require(digest(data) == hashes[name], f"Media hash mismatch for {name}")
            if webp and name.startswith("play/art/") and name != "play/art/realm.png":
                target = (out / name).with_suffix(".webp")
                data = (webp / target.name).read_bytes()
                require(data[:4] == b"RIFF" and data[8:12] == b"WEBP", f"Invalid WebP {target.name}")
                target.write_bytes(data)
            else:
                (out / name).write_bytes(data)
    if webp:
        meta["images"] = {k: v if v == "art/realm.png" else v[:-4] + ".webp"
                          for k, v in meta["images"].items()}
        write_json(play / "edition.json", meta)
    else:
        shutil.copyfile(EDITION / "edition.json", play / "edition.json")
    for name in ("game.wasm", "actors.bin", "networks.json", "study.json", "bridge.css"):
        shutil.copyfile(EDITION / name, play / name)
    # The snapshot, compiled game, checksums and network weights stay intact.
    bridge = (EDITION / "bridge.js").read_text(encoding="utf-8")
    (play / "bridge.js").write_text(static_loader(bridge, target="game"), encoding="utf-8")
    page = (EDITION / "index.html").read_text(encoding="utf-8")
    page = page.replace("</head>", '<link rel="icon" href="../mark.svg"></head>', 1)
    page = page.replace('<script src="bridge.js"',
                        f'<script src="loading.js" data-images="{len(meta["images"])}"></script>\n'
                        '<script src="bridge.js"', 1)
    (play / "index.html").write_text(page, encoding="utf-8")
    shutil.copyfile(WEB / "loading.js", play / "loading.js")
    study = static_loader(study_page(meta), target="study")
    copy_public_site(out)
    if webm:
        for stem in FILMS:
            filename = stem + ".webm"
            data = (webm / filename).read_bytes()
            require(data.startswith(bytes.fromhex("1a45dfa3")) and len(data) < 60_000_000,
                    f"Invalid WebM {filename}")
            (out / "media" / filename).write_bytes(data)
        home = out / "index.html"
        home.write_text(home.read_text(encoding="utf-8").replace('<html lang="en">',
                        '<html lang="en" data-webm>', 1), encoding="utf-8")
        # Keep the standalone study independent of the homepage script.
        snippet = "$('clips').querySelector('video').src=film;"
        require(study.count(snippet) == 1, "Study video loader has changed")
        study = study.replace(snippet, """const player=$('clips').querySelector('video');
  const fallback=!player.canPlayType('video/mp4; codecs="avc1.640028"') && player.canPlayType('video/webm; codecs="vp9"');
  player.src=fallback?film.slice(0,-4)+'.webm':film;""")
    (play / "networks/index.html").write_text(study, encoding="utf-8")
    print(f"Wrote {len(allow)} verified media files, game, network explorer and patch replay to {out}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--media", type=Path, required=True,
                        help="saltmere-edition-2.zip or its unpacked root")
    parser.add_argument("--out", type=Path, default=ROOT / "dist")
    parser.add_argument("--webp", type=Path, help="optional delivery copies made by tools/webp.mjs")
    parser.add_argument("--webm", type=Path, help="optional VP9 copies made by tools/webm.py")
    args = parser.parse_args()
    build(args.media, args.out, args.webp, args.webm)
