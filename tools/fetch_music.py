#!/usr/bin/env python3
"""Download, loudness-normalise and encode the background music into assets/audio/music/.

Each style the player can pick in Settings is a folder holding one menu track (looped on the title
and setup screens) and a race playlist (played one after another, in order, through a race). The
track list below is the single record of where every file came from and under which licence;
running the script also rewrites assets/audio/music/CREDITS.md from it. Needs Python 3 and ffmpeg
with libvorbis:

    python3 tools/fetch_music.py                    # download into ~/.cache and build
    python3 tools/fetch_music.py --cache DIR        # reuse (or fill) another download folder

Every track is brought to the same loudness (-16 LUFS integrated, -1.5 dBTP) so a playlist never
jumps in volume between songs, and encoded as 44.1 kHz stereo Ogg Vorbis at quality 2 (~96 kbps).
"""

import argparse
import json
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "audio" / "music"
FILES = "https://opengameart.org/sites/default/files/"
PAGE = "https://opengameart.org/content/"
TARGET_LUFS, TARGET_TP, TARGET_LRA = -16.0, -1.5, 11.0

# style, role ("menu" or "race"), output name, OpenGameArt page slug, file name on OGA,
# title, author, licence
TRACKS = [
    ("synthwave", "menu", "midnight_drive", "midnight-drive", "midnight_drive.ogg",
     "Midnight Drive", "congusbongus", "CC0"),
    ("synthwave", "race", "fever_stadium", "fever-stadium", "fever_stadium_bpm165_0.ogg",
     "Fever Stadium", "MintoDog", "CC0"),
    ("synthwave", "race", "nightdriv3r", "nightdriv3r", "fLIP.mp3",
     "NIGHTDRIV3R", "R0B B3RY", "CC0"),
    ("synthwave", "race", "drive", "drive-0", "drive.mp3",
     "Drive", "Zane Little Music", "CC0"),
    ("synthwave", "race", "detour", "detour", "detour.mp3",
     "Detour", "Zane Little Music", "CC0"),
    ("synthwave", "race", "empty_stretch", "empty-stretch", "empty_stretch_0.mp3",
     "Empty Stretch", "Zane Little Music", "CC0"),
    ("synthwave", "race", "fever_stadium_climax", "fever-stadium", "fever_stadium_climax_bpm180_0.ogg",
     "Fever Stadium (Climax)", "MintoDog", "CC0"),

    ("funk", "menu", "wednesday_night", "wednesday-night-funk-fusion", "wednesday_night.ogg",
     "Wednesday Night [Funk Fusion]", "Zane Little Music", "CC0"),
    ("funk", "race", "raspberry_jam", "raspberry-jam", "raspberry_jam.ogg",
     "Raspberry Jam", "congusbongus", "CC0"),
    ("funk", "race", "rhythm_garden", "rhythm-garden", "rhythm_garden.ogg",
     "Rhythm Garden", "congusbongus", "CC0"),
    ("funk", "race", "rhythm_factory", "rhythm-factory", "rhythm_factory.mp3",
     "Rhythm Factory", "Zane Little Music", "CC0"),
    ("funk", "race", "funked_up", "funked-up", "Funked%20Up.mp3",
     "Funked Up", "Joth", "CC0"),
    ("funk", "race", "funky_disco_beats", "funky-disco-beats-to-boogiewoogie-to",
     "funkydiscobeatstoboogieslashwoogieto.ogg",
     "Funky Disco Beats to Boogie/Woogie to", "Fupi", "CC0"),

    ("jazz", "menu", "coffee_house_bump", "coffee-house-bump", "little_cafe_jazz.mp3",
     "Coffee House Bump", "OatCog", "CC0"),
    ("jazz", "race", "mocha_frapp", "mocha-frapp", "mocha_frapp_1.mp3",
     "Mocha Frapp", "Pro Sensory", "CC0"),
    ("jazz", "race", "jazzy_battle_theme", "jazzy-battle-theme", "jazzy_battle_theme_bpm130.ogg",
     "Jazzy Battle Theme", "MintoDog", "CC0"),
    ("jazz", "race", "giant_steps_but_smooth", "giant-steps-but-smooth", "giant_steps_but_smooth.mp3",
     "Giant Steps but smooth", "Pro Sensory", "CC0"),
    ("jazz", "race", "jazzy_blues", "jazzy-blues", "blues.mp3",
     "Jazzy blues", "LushoGames", "CC0"),
    ("jazz", "race", "jazz_chromatic", "jazz-chromatic", "Jazz%20Chromatic.mp3",
     "jazz chromatic", "Pro Sensory", "CC0"),
    ("jazz", "race", "jazz_slower", "jazz-slower", "Jazz%20Take%202.mp3",
     "Jazz Slower", "Pro Sensory", "CC0"),

    ("rock", "menu", "rock_theme_menu", "rock-theme",
     "%D0%A2%D0%B5%D0%BC%D0%B0%20%D0%B4%D0%BB%D1%8F%20%D0%BC%D0%B5%D0%BD%D1%8E.%20%28promodj.com%29.mp3",
     "Rock theme", "obscure music", "CC0"),
    ("rock", "race", "unchained_destiny", "unchained-destiny-rock", "unchained_destiny_loop.wav",
     "Unchained Destiny [Rock]", "nene", "CC0"),
    ("rock", "race", "race_of_the_wasp", "race-of-the-wasp", "Race%20of%20the%20Wasp.wav",
     "Race of the Wasp", "OwlishMedia", "CC0"),
    ("rock", "race", "jrpg_epic_rock_battle", "jrpg-epic-rock-battle-theme-1", "jrpg_battle_loop.mp3",
     "JRPG Epic Rock Battle Theme #1", "HydroGene", "CC0"),
    ("rock", "race", "fast_cheerful_punk_rock", "fast-cheerful-punk-rock-lo-fi", "fastsong.ogg",
     "Fast cheerful punk rock (lo-fi)", "annandistance", "CC0"),
    ("rock", "race", "fight_for_better_future", "fight-for-better-future-rockmetal",
     "fight_for_better_future.wav",
     "Fight for Better Future [Rock/Metal]", "nene", "CC0"),
    ("rock", "race", "action_track", "action-track", "actionTrack.mp3",
     "Action Track", "LushoGames", "CC0"),
    ("rock", "race", "heavy_battle_1", "heavy-battle-1", "heavy_battle_1_bpm190.ogg",
     "Heavy Battle 1", "MintoDog", "CC0"),
    ("rock", "race", "rock_theme", "rocktheme", "Rock_Theme.ogg",
     "Rock_Theme", "Alexandr Zhelanov", "CC-BY 4.0"),
    ("rock", "race", "heavy_battle_2", "heavy-battle-2", "heavy_battle_2_bpm185.ogg",
     "Heavy Battle 2", "MintoDog", "CC0"),

    ("chiptune", "menu", "title_screen", "8bit-title-screen", "8Bit%20Title%20Screen.mp3",
     "8Bit Title Screen", "Joth", "CC0"),
    ("chiptune", "race", "dizzy_racing", "10-free-chiptune-tracks-a-bag-of-chips", "dizzy_racing_0.mp3",
     "Dizzy Racing (A Bag of Chips)", "Zane Little Music", "CC0"),
    ("chiptune", "race", "pixel_sprinter", "pixel-sprinter", "pixel_sprinter_loop_0.ogg",
     "Pixel Sprinter (loop)", "Zane Little Music", "CC0"),
    ("chiptune", "race", "moms_workout_cd", "10-free-chiptune-tracks-a-bag-of-chips",
     "moms_workout_cd_0.mp3",
     "Mom's Workout CD (A Bag of Chips)", "Zane Little Music", "CC0"),
    ("chiptune", "race", "bossa_nova", "bossa-nova", "8bit%20Bossa.mp3",
     "Bossa Nova", "Joth", "CC0"),
    ("chiptune", "race", "free_run", "free-run-8-bitish", "Project%202%20marioish.mp3",
     "Free Run [8 bit(ish)]", "TAD", "CC0"),
    ("chiptune", "race", "winning_the_race", "winning-the-race", "S31-Winning%20the%20Race.ogg",
     "Winning the Race", "section31", "CC0"),
]

STYLE_NAMES = {"synthwave": "Synthwave", "funk": "Funk", "jazz": "Jazz", "rock": "Rock",
               "chiptune": "Chiptune"}

LICENCE_URLS = {
    "CC0": "https://creativecommons.org/publicdomain/zero/1.0/",
    "CC-BY 4.0": "https://creativecommons.org/licenses/by/4.0/",
}


def local_name(oga_file):
    return urllib.parse.unquote(oga_file).replace(" ", "_")


def download(url, dest):
    """Downloads `url` to `dest`, unless an earlier run already did."""
    if dest.exists() and dest.stat().st_size > 0:
        return dest
    print(f"  downloading {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "tactical-racer-build"})
    with urllib.request.urlopen(req, timeout=300) as r, open(dest, "wb") as f:
        f.write(r.read())
    return dest


def measure(src):
    """First loudnorm pass: returns the measured values for the linear second pass."""
    af = f"loudnorm=I={TARGET_LUFS}:TP={TARGET_TP}:LRA={TARGET_LRA}:print_format=json"
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(src), "-af", af, "-f", "null", "-"],
                       capture_output=True, text=True, check=True)
    blob = p.stderr[p.stderr.rindex("{"):p.stderr.rindex("}") + 1]
    return json.loads(blob)


def encode(src, dest):
    m = measure(src)
    af = (f"loudnorm=I={TARGET_LUFS}:TP={TARGET_TP}:LRA={TARGET_LRA}"
          f":measured_I={m['input_i']}:measured_TP={m['input_tp']}:measured_LRA={m['input_lra']}"
          f":measured_thresh={m['input_thresh']}:offset={m['target_offset']}:linear=true,"
          "aresample=44100")
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(src), "-map_metadata", "-1",
                    "-vn", "-af", af, "-ac", "2", "-ar", "44100", "-c:a", "libvorbis", "-q:a", "2", str(dest)],
                   check=True)


def output_path(style, role, name, index):
    if role == "menu":
        return OUT / style / f"menu_{name}.ogg"
    return OUT / style / f"race_{index:02d}_{name}.ogg"


def write_credits():
    lines = [
        "# Music credits",
        "",
        "All background music comes from [OpenGameArt.org](https://opengameart.org). Every track is",
        "CC0 (public domain) except where the licence column says otherwise. The files were",
        "loudness-normalised and re-encoded by `tools/fetch_music.py`; the music itself is unchanged.",
        "",
    ]
    for style, label in STYLE_NAMES.items():
        lines += [f"## {label}", "", "| File | Title | Author | Licence |", "|---|---|---|---|"]
        index = 0
        for st, role, name, slug, _f, title, author, lic in TRACKS:
            if st != style:
                continue
            if role == "race":
                index += 1
            path = output_path(st, role, name, index).relative_to(OUT)
            lines.append(f"| `{path}` | [{title}]({PAGE}{slug}) | {author} | [{lic}]({LICENCE_URLS[lic]}) |")
        lines.append("")
    (OUT / "CREDITS.md").write_text("\n".join(lines))


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--cache", type=Path, default=Path.home() / ".cache" / "tactical-racer-music")
    args = ap.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    counters = {}
    for style, role, name, _slug, oga_file, title, _a, _l in TRACKS:
        index = 0
        if role == "race":
            counters[style] = counters.get(style, 0) + 1
            index = counters[style]
        dest = output_path(style, role, name, index)
        dest.parent.mkdir(parents=True, exist_ok=True)
        print(f"{dest.relative_to(ROOT)}  <-  {title}")
        if dest.exists():
            continue
        encode(download(FILES + oga_file, args.cache / local_name(oga_file)), dest)
    write_credits()


if __name__ == "__main__":
    sys.exit(main())
