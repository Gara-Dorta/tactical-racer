#!/usr/bin/env python3
"""Checks and helps design a circuit file (maps/*.json), without starting Godot.

    python3 tools/design_circuit.py maps/cliffside.json
    python3 tools/design_circuit.py maps/cliffside.json --solve 10 12

It reports whether the road closes into a loop, how many spaces each piece has and how long they
are (about 1 map unit is right; much shorter or longer spaces look odd), suggests a space count
for pieces whose spaces are off, checks the pit lane if there is one, and warns about props too
close to the road or the pit lane. It always draws a top view with a grid in map units, the
spaces in their colours with their lane counts, the pit lane (E entry, P box, X exit), the
props and the card piles, to screenshots/<map>_layout.svg (open it in a browser).

--solve A B recomputes the lengths of straights number A and B (0-based piece indices) so the
lap closes exactly, and writes the map back. Use it after changing any other piece: pick two
straights that do not run parallel (say one heading west and one heading north), as their
lengths are what the solve can change. Space counts are not changed: fix the "spaces" and
"lanes" strings if the report suggests other counts.

The geometry matches game/track.gd: heading 0 runs along +x, 90 along +z; positive curves turn
right seen from above; offsets are to the right of travel.
"""
import argparse
import json
import math
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
ROAD_HALF = 0.65 + 0.23   # half the road plus its shoulder, in map units (BoardView, / TILE)
CLOSE_DISTANCE = 0.02     # Track.CLOSE_DISTANCE
PIT_OFFSET = 1.3          # Track.PIT_OFFSET: pit lane centre from the road's, in map units
PIT_HALF = 0.325          # half the pit lane (BoardView.PIT_WIDTH / 2 / TILE)
PIT_BOXES = 4             # Track.PIT_BOXES
GRID_SPACES = 4           # the starting grid: 8 cars, two a space, on the last spaces of the lap
SPACE_RANGE = (0.75, 1.3)  # space lengths that look right, in map units
# Props that stand on the plateau, and how far their centre must stay from the road's centre.
CLEARANCE = {"grandstand": 1.4, "garage": 1.2, "giant_dice": 1.6, "lighthouse": 1.6, "silbo_whistler": 2.4}
DEFAULT_CLEARANCE = 1.05
FLOATING = {"seagull", "dune", "rubber_duck", "volcano"}  # in the air or off the plateau
PILES_CLEARANCE = 2.1
COLORS = {"Y": "#e39a1e", "R": "#d9483b", "B": "#1a3f8f"}


def piece_length(p):
    if "curve" in p:
        return abs(math.radians(p["curve"])) * p["radius"]
    return p["straight"]


def walk(data, overrides=None):
    """Each piece's start (x, z, heading), and where the road ends."""
    start = data.get("start", {})
    x, z = float(start.get("x", 0)), float(start.get("z", 0))
    h = math.radians(float(start.get("heading", 0)))
    out = []
    for i, p in enumerate(data["pieces"]):
        p = dict(p)
        if overrides and i in overrides:
            p["straight"] = overrides[i]
        out.append((p, x, z, h))
        x, z = point(p, x, z, h, piece_length(p))
        h = heading(p, h, piece_length(p))
    return out, (x, z, h), (float(start.get("x", 0)), float(start.get("z", 0)),
                            math.radians(float(start.get("heading", 0))))


def heading(p, h, s):
    if "curve" in p:
        return h + math.copysign(1, p["curve"]) * s / p["radius"]
    return h


def point(p, x, z, h, s, offset=0.0):
    """The point `s` along a piece starting at (x, z) heading h, `offset` right of centre."""
    hh = heading(p, h, s)
    if "curve" in p:
        side = math.copysign(1, p["curve"]); r = p["radius"]
        cx, cz = x - side * r * math.sin(h), z + side * r * math.cos(h)
        px, pz = cx + side * r * math.sin(hh), cz - side * r * math.cos(hh)
    else:
        px, pz = x + s * math.cos(h), z + s * math.sin(h)
    return px - offset * math.sin(hh), pz + offset * math.cos(hh)


def solve(data, a, b):
    """Lengths for straights a and b that close the loop (the end is linear in them)."""
    for i in (a, b):
        if "straight" not in data["pieces"][i]:
            raise SystemExit(f"piece {i} is not a straight")
    def end(la, lb):
        _, e, s = walk(data, {a: la, b: lb})
        return e[0] - s[0], e[1] - s[1]
    p0, pa, pb = end(0, 0), end(1, 0), end(0, 1)
    u = (pa[0] - p0[0], pa[1] - p0[1]); v = (pb[0] - p0[0], pb[1] - p0[1])
    det = u[0] * v[1] - u[1] * v[0]
    if abs(det) < 1e-9:
        raise SystemExit(f"straights {a} and {b} run parallel: pick two that do not")
    la = (-p0[0] * v[1] + p0[1] * v[0]) / det
    lb = (-u[0] * p0[1] + u[1] * p0[0]) / det
    if la <= 0 or lb <= 0:
        raise SystemExit(f"no closed loop with positive lengths ({la:.2f}, {lb:.2f}): "
                         "pick other straights or change the turns")
    return round(la, 5), round(lb, 5)


def samples(data, step=0.1):
    """Points along the centre lines of the road and of the pit lane."""
    walked, _, _ = walk(data)
    out = []
    for p, x, z, h in walked:
        n = max(1, math.ceil(piece_length(p) / step))
        out += [point(p, x, z, h, piece_length(p) * k / n) for k in range(n + 1)]
    for p, x, z, h, s0, s1, _ in pit_spaces(data):
        out += [point(p, x, z, h, s0 + (s1 - s0) * k / 8, pit_side(data) * PIT_OFFSET) for k in range(9)]
    return out


def spans(data):
    """Each road space in order: (piece, x, z, heading, along from, along to)."""
    walked, _, _ = walk(data)
    out = []
    for p, x, z, h in walked:
        n = len(p["spaces"]); L = piece_length(p)
        out += [(p, x, z, h, L * k / n, L * (k + 1) / n) for k in range(n)]
    return out


def pit_side(data):
    return -1 if data.get("pit", {}).get("side", "right") == "left" else 1


def pit_spaces(data):
    """The pit lane's spaces: the road space beside each, plus its letter (E, P or X)."""
    pit = data.get("pit")
    if not pit:
        return []
    road = spans(data)
    cuts = pit.get("cuts")
    if not cuts:
        return [road[(pit["from"] + k) % len(road)] + (code,) for k, code in enumerate(pit["spaces"])]
    # More spaces than the road beside them: each from one cut to the next, on one piece (the ends,
    # which curve into the road, only over the road space next to their cut).
    out = []
    places = [cuts[0] - 1] + cuts + [math.floor(cuts[-1]) + 1]
    for code, a, b in zip(pit["spaces"], places, places[1:]):
        p, x, z, h, s0, s1 = road[math.floor(a) % len(road)]
        at = s0 + (a - math.floor(a)) * (s1 - s0)
        out.append((p, x, z, h, at, at + (b - a) * (s1 - s0), code))
    return out


def pit_problem(data):
    pit = data.get("pit")
    if not pit:
        return ""
    codes = pit.get("spaces", "")
    import re
    if not re.fullmatch(r"E+P+X+", codes) or codes.count("P") != PIT_BOXES:
        return f"the pit lane needs entry spaces, {PIT_BOXES} pit boxes and exit spaces (E...P...X...)"
    if not 0 <= pit.get("from", -1) < len(spans(data)) or len(codes) >= len(spans(data)):
        return "the pit lane must start on a road space and be shorter than the lap"
    return ""


def report(data):
    walked, end, start = walk(data)
    problems = 0
    total = 0
    print(f"{data.get('name', '?')}:")
    for i, (p, _, _, _) in enumerate(walked):
        n = len(p["spaces"])
        total += n
        size = piece_length(p) / n
        kind = f"curve {p['curve']:+g}° r{p['radius']:g}" if "curve" in p else f"straight {p['straight']:g}"
        note = ""
        if len(p["lanes"]) != n:
            note = "  <- \"lanes\" and \"spaces\" differ in length"; problems += 1
        elif not SPACE_RANGE[0] <= size <= SPACE_RANGE[1]:
            note = f"  <- spaces {size:.2f} long: try {max(1, round(piece_length(p)))} spaces"
        print(f"  {i:2d} {kind:28s} {n} spaces of {size:.2f}  {p['spaces']:10s} lanes {p['lanes']}{note}")
    miss = math.hypot(end[0] - start[0], end[1] - start[1])
    turn = math.degrees(end[2] - start[2])
    closes = miss <= CLOSE_DISTANCE and abs((turn + 180) % 360 - 180) < 0.6
    print(f"  {total} spaces a lap; the road ends {miss:.3f} from its start, having turned {turn:.1f}°"
          + ("" if closes else "  <- NOT A CLOSED LOOP (use --solve)"))
    problems += not closes
    if "1" in "".join(p["lanes"] for p in data["pieces"])[-GRID_SPACES:]:
        print(f"  the last {GRID_SPACES} spaces are the starting grid: they need 2 or 3 lanes")
        problems += 1
    pit = data.get("pit")
    if pit:
        problem = pit_problem(data)
        print(f"  pit lane: {pit['spaces']} beside spaces {pit['from']}.., on the {pit.get('side', 'right')}"
              + (f"  <- {problem}" if problem else ""))
        problems += bool(problem)
    road = samples(data)
    def distance(x, z):
        return min(math.hypot(x - a, z - b) for a, b in road)
    for prop in data.get("props", []):
        if prop["type"] in FLOATING:
            continue
        d = distance(prop["x"], prop["z"])
        need = CLEARANCE.get(prop["type"], DEFAULT_CLEARANCE)
        if d < need:
            print(f"  prop {prop['type']} at ({prop['x']}, {prop['z']}) is {d:.2f} from the road (needs {need})")
            problems += 1
    piles = data.get("card_piles")
    if piles:
        d = distance(piles["x"], piles["z"])
        if d < PILES_CLEARANCE:
            print(f"  card piles at ({piles['x']}, {piles['z']}) are {d:.2f} from the road (need {PILES_CLEARANCE})")
            problems += 1
    return problems


def draw(data, out):
    walked, _, _ = walk(data)
    road_half = 0.65
    pts = [point(p, x, z, h, piece_length(p) * k / 20, o)
           for p, x, z, h in walked for k in range(21) for o in (-road_half, road_half)]
    pts += [point(p, x, z, h, s0, pit_side(data) * (PIT_OFFSET + PIT_HALF)) for p, x, z, h, s0, _, _ in pit_spaces(data)]
    for prop in data.get("props", []):
        pts.append((prop["x"], prop["z"]))
    lo = (min(q[0] for q in pts) - 2, min(q[1] for q in pts) - 2)
    hi = (max(q[0] for q in pts) + 2, max(q[1] for q in pts) + 2)
    S = 40
    W, H = (hi[0] - lo[0]) * S, (hi[1] - lo[1]) * S
    def xy(x, z): return (x - lo[0]) * S, (z - lo[1]) * S
    g = [f'<rect width="{W:.0f}" height="{H:.0f}" fill="#9c6"/>']
    for gx in range(math.floor(lo[0]), math.ceil(hi[0]) + 1):
        X = xy(gx, 0)[0]
        g.append(f'<line x1="{X:.0f}" y1="0" x2="{X:.0f}" y2="{H:.0f}" stroke="#0002"/>'
                 f'<text x="{X + 2:.0f}" y="12" font-size="10">{gx}</text>')
    for gz in range(math.floor(lo[1]), math.ceil(hi[1]) + 1):
        Y = xy(0, gz)[1]
        g.append(f'<line x1="0" y1="{Y:.0f}" x2="{W:.0f}" y2="{Y:.0f}" stroke="#0002"/>'
                 f'<text x="2" y="{Y - 2:.0f}" font-size="10">{gz}</text>')
    index = 0
    for i, (p, x, z, h) in enumerate(walked):
        n = len(p["spaces"]); L = piece_length(p)
        for k in range(n):
            s0, s1 = L * k / n, L * (k + 1) / n
            poly = [point(p, x, z, h, s0 + (s1 - s0) * t / 6, -road_half) for t in range(7)]
            poly += [point(p, x, z, h, s1 - (s1 - s0) * t / 6, road_half) for t in range(7)]
            fill = COLORS.get(p["spaces"][k], "#888")
            g.append(f'<polygon points="{" ".join("%.1f,%.1f" % xy(*q) for q in poly)}" fill="{fill}" '
                     f'stroke="#222" stroke-width="1.5"><title>space {index}, piece {i}</title></polygon>')
            cx, cy = xy(*point(p, x, z, h, (s0 + s1) / 2))
            lanes = p["lanes"][k] if k < len(p["lanes"]) else "?"
            g.append(f'<text x="{cx:.0f}" y="{cy + 4:.0f}" font-size="11" text-anchor="middle" fill="#fff">{lanes}</text>')
            index += 1
        mx, my = xy(*point(p, x, z, h, L / 2, -road_half - 0.45))
        g.append(f'<text x="{mx:.0f}" y="{my:.0f}" font-size="12" font-weight="bold" text-anchor="middle">#{i}</text>')
    side = pit_side(data)
    for p, x, z, h, s0, s1, code in pit_spaces(data):
        poly = [point(p, x, z, h, s0 + (s1 - s0) * t / 6, side * PIT_OFFSET - PIT_HALF) for t in range(7)]
        poly += [point(p, x, z, h, s1 - (s1 - s0) * t / 6, side * PIT_OFFSET + PIT_HALF) for t in range(7)]
        fill = "#bbb" if code == "P" else "#666"
        g.append(f'<polygon points="{" ".join("%.1f,%.1f" % xy(*q) for q in poly)}" fill="{fill}" '
                 f'stroke="#222" stroke-width="1.5"><title>pit {code}</title></polygon>')
        cx, cy = xy(*point(p, x, z, h, (s0 + s1) / 2, side * PIT_OFFSET))
        g.append(f'<text x="{cx:.0f}" y="{cy + 4:.0f}" font-size="11" text-anchor="middle" fill="#fff">{code}</text>')
    sx, sy = xy(*point(walked[0][0], *walked[0][1:], 0))
    g.append(f'<circle cx="{sx:.0f}" cy="{sy:.0f}" r="7" fill="#fff" stroke="#000" stroke-width="2"/>')
    for prop in data.get("props", []):
        px, py = xy(prop["x"], prop["z"])
        g.append(f'<circle cx="{px:.0f}" cy="{py:.0f}" r="5" fill="#000"/>'
                 f'<text x="{px + 7:.0f}" y="{py + 4:.0f}" font-size="11">{prop["type"]}</text>')
    piles = data.get("card_piles")
    if piles:
        # The mat is about 2.3 by 1.6 map units, turned by "rot".
        px, py = xy(piles["x"], piles["z"])
        g.append(f'<rect x="{px - 46:.0f}" y="{py - 31:.0f}" width="92" height="62" fill="none" stroke="#fff" '
                 f'stroke-width="3" transform="rotate({piles.get("rot", 0)} {px:.0f} {py:.0f})"/>'
                 f'<text x="{px:.0f}" y="{py + 4:.0f}" font-size="11" text-anchor="middle" fill="#fff">cards</text>')
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W:.0f}" height="{H:.0f}" '
                   f'font-family="sans-serif">{"".join(g)}</svg>')
    print(f"  top view: {out}")


def write(path, data):
    """Writes the map with one piece and one prop per line, as the maps are kept."""
    lines = ["{"]
    for key in data:
        if key in ("pieces", "props"):
            continue
        lines.append(f' "{key}": {json.dumps(data[key], ensure_ascii=False)},')
    for key in ("pieces", "props"):
        if key in data:
            lines.append(f' "{key}": [')
            lines.append(",\n".join("  " + json.dumps(item, ensure_ascii=False) for item in data[key]))
            lines.append(" ],")
    lines[-1] = lines[-1].rstrip(",")
    lines.append("}")
    text = "\n".join(lines) + "\n"
    json.loads(text)
    path.write_text(text, encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("map", type=pathlib.Path, help="the circuit file, e.g. maps/cliffside.json")
    parser.add_argument("--solve", nargs=2, type=int, metavar=("A", "B"),
                        help="recompute straights A and B so the lap closes, and save the map")
    args = parser.parse_args()
    data = json.loads(args.map.read_text(encoding="utf-8"))
    if args.solve:
        a, b = args.solve
        la, lb = solve(data, a, b)
        data["pieces"][a]["straight"] = la
        data["pieces"][b]["straight"] = lb
        write(args.map, data)
        print(f"straight {a} is now {la}, straight {b} is now {lb}; saved {args.map}")
    problems = report(data)
    draw(data, ROOT / "screenshots" / f"{args.map.stem}_layout.svg")
    raise SystemExit(1 if problems else 0)


if __name__ == "__main__":
    main()
