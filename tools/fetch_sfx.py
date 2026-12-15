#!/usr/bin/env python3
"""Download the recorded sound effects (the ones gen_sfx.py does not synthesise) and cut them
into assets/audio/sfx/*.wav. Needs Python 3, numpy and ffmpeg:

    python3 tools/fetch_sfx.py                  # download into ~/.cache and build
    python3 tools/fetch_sfx.py --cache DIR      # reuse (or fill) another download folder
    python3 tools/fetch_sfx.py --no-import      # skip the Godot import afterwards

Each effect is a stretch of a longer recording: the loudest window of the given length (moved
back to the quiet just before it, so it starts on a swell), with a short fade in and a long fade
out. The list below records each recording's source and licence; the script also rewrites
assets/audio/sfx/CREDITS.md from it.
"""

import argparse
import subprocess
import sys
import urllib.request
import wave
import zipfile
from pathlib import Path

import numpy as np

sys.dont_write_bytecode = True  # no __pycache__ in tools/ from importing gen_sfx
sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_sfx import OUT, godot_import  # noqa: E402

RATE = 44100
PACK = "https://opengameart.org/sites/default/files/gregor_quendel_-_free_crowd_cheering_sounds_-_mp3.zip"
PACK_PAGE = "https://opengameart.org/content/free-crowd-cheering-sounds"

# name, file inside the pack, seconds to keep, fade-out seconds, peak level, what it is for
EFFECTS = [
    ("crowd_cheer", "Gregor Quendel - Crowd Cheering Sounds - 05 - Soft cheering - I.mp3", 2.5, 1.2, 0.7,
     "the grandstands cheer a car over the line"),
    ("crowd_roar", "Gregor Quendel - Crowd Cheering Sounds - 04 - Strong cheering - II - Short.mp3", 4.5, 2.0, 0.6,
     "the grandstands roar for a finish"),
]


def fetch_pack(cache):
    zip_path = cache / "crowd_cheering.zip"
    if not zip_path.exists() or zip_path.stat().st_size == 0:
        print("downloading", PACK)
        req = urllib.request.Request(PACK, headers={"User-Agent": "tactical-racer-build"})
        with urllib.request.urlopen(req, timeout=300) as r, open(zip_path, "wb") as f:
            f.write(r.read())
    out = cache / "crowd_cheering"
    out.mkdir(exist_ok=True)
    with zipfile.ZipFile(zip_path) as z:
        for info in z.infolist():
            name = Path(info.filename).name  # flatten: never write outside `out`
            if name.lower().endswith(".mp3") and not (out / name).exists():
                (out / name).write_bytes(z.read(info))
    return out


def decode(path):
    """The recording as float stereo samples, shape (n, 2)."""
    raw = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", str(path), "-f", "f32le",
                          "-ac", "2", "-ar", str(RATE), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").reshape(-1, 2).astype(float)


def best_window(x, seconds):
    """Start (in samples) of the loudest `seconds`-long stretch, moved back to the quietest
    moment in the half second before it."""
    hop = RATE // 20
    env = np.sqrt(np.mean(x[: len(x) // hop * hop].reshape(-1, hop, 2) ** 2, axis=(1, 2)))
    span = int(seconds * 20)
    sums = np.convolve(env, np.ones(span), "valid")
    start = int(np.argmax(sums))
    back = max(0, start - 10)
    start = back + int(np.argmin(env[back:start + 1]))
    return start * hop


def cut(x, seconds, fade_out, peak):
    start = best_window(x, seconds)
    y = x[start:start + int(seconds * RATE)].copy()
    n_in, n_out = int(0.03 * RATE), int(fade_out * RATE)
    y[:n_in] *= np.linspace(0, 1, n_in)[:, None]
    y[-n_out:] *= (np.linspace(1, 0, n_out) ** 2)[:, None]
    return y / (np.max(np.abs(y)) or 1.0) * peak


def write_wav(path, y):
    pcm = (np.clip(y, -1, 1) * 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def write_credits():
    lines = [
        "# Sound effect credits",
        "",
        "Most effects are synthesised by `tools/gen_sfx.py` and are under the game's asset licence,",
        "CC BY-NC-SA 4.0 (see `LICENSE-ASSETS.md`). These are cut from recordings by `tools/fetch_sfx.py`:",
        "",
        "| File | Use | Source | Author | Licence |",
        "|---|---|---|---|---|",
    ]
    for name, file, _s, _f, _p, use in EFFECTS:
        lines.append(f"| `{name}.wav` | {use} | [{Path(file).stem}]({PACK_PAGE}) | Gregor Quendel "
                     "| [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) |")
    lines.append("")
    (OUT / "CREDITS.md").write_text("\n".join(lines))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--cache", type=Path, default=Path.home() / ".cache" / "tactical-racer-sfx")
    ap.add_argument("--no-import", action="store_true")
    args = ap.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    pack = fetch_pack(args.cache)
    for name, file, seconds, fade_out, peak, _use in EFFECTS:
        write_wav(OUT / f"{name}.wav", cut(decode(pack / file), seconds, fade_out, peak))
        print(f"{name:14s} {seconds:.1f}s  <-  {file}")
    write_credits()
    if not args.no_import and not godot_import():
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
