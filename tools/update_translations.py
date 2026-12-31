#!/usr/bin/env python3
"""Collects the game's English text into locale/messages.pot and syncs every locale/*.po.

Godot's own POT generator only sees tr() calls and `text = "..."` assignments, so it misses
captions passed to the UiKit helpers. This script finds:
  - tr("...") and TranslationServer.translate("...") calls,
  - the first string argument of UiKit.button / toggle / label / paragraph / field,
  - "label": "..." and "text": "..." entries, STEP_NAMES, PAGE_NAMES, GROUP_NAMES, ROAD_NAMES, WINDOW_MODE_NAMES and DEFAULT_NAMES,
  - both strings of TitleScreen._placeholder("...", "...") and tooltip_text = "..." assignments,
  - the title of HandView._meter(parent, "...", ...),
  - circuit names from maps/*.json.

Existing translations are kept, new strings are added with an empty msgstr (fill them in),
and strings no longer found are kept as obsolete (#~) entries, so a translation is not lost if
the extractor misses a string; delete obsolete entries by hand once they are really gone. Run from the project root:
    python3 tools/update_translations.py
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
LOCALE = ROOT / "locale"

STRING = r'"(?:[^"\\]|\\.)*"'
# One or more string literals joined by +, possibly across lines.
JOINED = rf'({STRING}(?:\s*\+\s*{STRING})*)'
PATTERNS = [
    rf'\btr\(\s*{JOINED}',
    rf'\bTranslationServer\.translate\(\s*{JOINED}',
    rf'\bUiKit\.(?:button|toggle|label|paragraph|field)\(\s*{JOINED}',
    rf'"label":\s*{JOINED}',
    rf'"text":\s*{JOINED}',
    rf'\b_placeholder\(\s*{JOINED}',
    rf'\b_placeholder\(\s*{STRING}\s*,\s*{JOINED}',
    rf'tooltip_text\s*=\s*{JOINED}',
    rf'\b_meter\(\s*\w+\s*,\s*{JOINED}',
    rf'\b_sum_row\(\s*\w+\s*,\s*{JOINED}',
    rf'\btry_verdict\.text\s*=\s*{JOINED}',
    rf'\bcancel_button\.text\s*=\s*{JOINED}',
]
# Constant tables of display text: step names, tutorial topics, petrol choices, the default driver names, settings choices.
TABLES = re.compile(
    r'const (?:STEP_NAMES|PAGE_NAMES|GROUP_NAMES|ROAD_NAMES|FUEL_NAMES|DEFAULT_NAMES|WINDOW_MODE_NAMES|STYLE_NAMES|VOLUME_NAMES) := [\[{]([^\]}]*)[\]}]')


def unquote(joined: str) -> str:
    return "".join(json.loads(part) for part in re.findall(STRING, joined))


def collect() -> dict:
    """msgid -> list of 'file:line' references, in order of first appearance."""
    found: dict = {}

    def add(msgid: str, ref: str) -> None:
        if re.search(r"[A-Za-z]", msgid):
            found.setdefault(msgid, []).append(ref)

    for path in sorted(ROOT.glob("**/*.gd")):
        rel = path.relative_to(ROOT).as_posix()
        if rel.startswith((".godot/", "tests/", "tools/")):
            continue
        text = path.read_text(encoding="utf-8")
        hits = []
        for pattern in PATTERNS:
            for m in re.finditer(pattern, text):
                hits.append((m.start(), unquote(m.group(1))))
        for m in TABLES.finditer(text):
            for s in re.finditer(STRING, m.group(1)):
                hits.append((m.start() + s.start(), json.loads(s.group(0))))
        for pos, msgid in sorted(hits):
            add(msgid, f"{rel}:{text.count(chr(10), 0, pos) + 1}")
    for path in sorted((ROOT / "maps").glob("*.json")):
        add(json.loads(path.read_text(encoding="utf-8"))["name"], path.relative_to(ROOT).as_posix())
    return found


def quote(s: str) -> str:
    return json.dumps(s, ensure_ascii=False)


def read_po(path: pathlib.Path) -> tuple:
    """Returns (header block text, {msgid: msgstr})."""
    entries = {}
    header = ""
    blocks = path.read_text(encoding="utf-8").strip().split("\n\n")
    for block in blocks:
        msgid = msgstr = None
        current = None
        for line in block.splitlines():
            if line.startswith("#~ "):
                line = line[3:]
            if line.startswith("msgid "):
                msgid, current = json.loads(line[6:]), "id"
            elif line.startswith("msgstr "):
                msgstr, current = json.loads(line[7:]), "str"
            elif line.startswith('"') and current == "id":
                msgid += json.loads(line)
            elif line.startswith('"') and current == "str":
                msgstr += json.loads(line)
        if msgid == "":
            header = block
        elif msgid is not None:
            entries[msgid] = msgstr or ""
    return header, entries


def entry(msgid: str, refs: list, msgstr: str) -> str:
    lines = [f"#: {' '.join(refs)}", f"msgid {quote(msgid)}", f"msgstr {quote(msgstr)}"]
    return "\n".join(lines)


def obsolete(msgid: str, msgstr: str) -> str:
    return f"#~ msgid {quote(msgid)}\n#~ msgstr {quote(msgstr)}"


def main() -> None:
    found = collect()
    pot_header = ('msgid ""\nmsgstr ""\n"Project-Id-Version: Tactical Racer\\n"\n'
                  '"MIME-Version: 1.0\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n'
                  '"Content-Transfer-Encoding: 8-bit\\n"')
    (LOCALE / "messages.pot").write_text(
        "\n\n".join([pot_header] + [entry(m, r, "") for m, r in found.items()]) + "\n", encoding="utf-8")
    print(f"messages.pot: {len(found)} strings")
    for po in sorted(LOCALE.glob("*.po")):
        header, old = read_po(po)
        dropped = [m for m in old if m not in found]
        blocks = [header or pot_header] + [entry(m, r, old.get(m, "")) for m, r in found.items()]
        blocks += [obsolete(m, old[m]) for m in dropped]
        po.write_text("\n\n".join(blocks) + "\n", encoding="utf-8")
        missing = [m for m in found if not old.get(m)]
        print(f"{po.name}: {len(missing)} untranslated, {len(dropped)} obsolete")
        for m in missing:
            print("  untranslated:", m)
        for m in dropped:
            print("  obsolete (no longer found in the code):", m)


if __name__ == "__main__":
    main()
