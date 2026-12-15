#!/usr/bin/env python3
"""Draws icon.svg: the game's blocky car on a board square, seen from the isometric camera angle.

Run from the project root: python3 tools/make_icon.py
World axes: x is along the track (the car's forward), y is across it (the car's right), z is up.
"""
import math

# Palette (art/palette.gd and the driver colours in game/race_config.gd).
INK = "#2b2118"
GRASS = "#76b453"
ASPHALT = "#4a4d52"
KERB_RED = "#d63a2f"
WHITE = "#ffffff"
SQ_YELLOW = "#e39a1e"
SQ_RED = "#d9483b"
SQ_BLUE = "#1a3f8f"
CAR = "#a855f7"
CAR_DARK = "#2b2118"
HELMET = "#f97316"
TYRE = "#1d1d1d"
SPRING = "#9cc7e8"

C, S = math.cos(math.radians(30)), 0.5
SCALE = 74.0          # pixels per world unit
OX, OY = 250.0, 288.0  # where the world origin lands on the icon


def proj(p):
    x, y, z = p
    return (OX + (x - y) * C * SCALE, OY + ((x + y) * S - z) * SCALE)


def shade(hex_color, k):
    r, g, b = (int(hex_color[i:i + 2], 16) for i in (1, 3, 5))
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(v * k))) for v in (r, g, b))


def tint(hex_color, k):
    """Mixes the colour k of the way towards white."""
    r, g, b = (int(hex_color[i:i + 2], 16) for i in (1, 3, 5))
    return "#%02x%02x%02x" % tuple(round(v + (255 - v) * k) for v in (r, g, b))


out = []


def poly(points3d, fill, stroke=INK, width=6.0, extra=""):
    pts = " ".join("%.1f,%.1f" % proj(p) for p in points3d)
    s = f' stroke="{stroke}" stroke-width="{width}"' if stroke else ""
    out.append(f'<polygon points="{pts}" fill="{fill}"{s}{extra}/>')


def box(x0, x1, y0, y1, z0, z1, color, width=6.0):
    """The three faces the camera sees: the right side (+y), the front (+x) and the top."""
    poly([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], shade(color, 0.72), width=width)
    poly([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], shade(color, 0.86), width=width)
    poly([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], color, width=width)


def ring(cx, y, cz, r, n=28):
    return [(cx + r * math.cos(t), y, cz + r * math.sin(t)) for t in (2 * math.pi * i / n for i in range(n))]


def hull(points):
    pts = sorted(set(points))
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def wheel(cx, y0, y1, r):
    """A tyre on the ground, axle along y; the +y face is the one the camera sees."""
    sil = hull([proj(p) for p in ring(cx, y0, r, r) + ring(cx, y1, r, r)])
    out.append('<polygon points="%s" fill="%s" stroke="%s" stroke-width="6"/>'
               % (" ".join("%.1f,%.1f" % p for p in sil), TYRE, INK))
    poly(ring(cx, y1, r, r), "#333333", width=4)
    poly(ring(cx, y1, r, r * 0.45, 20), "#a7a7a7", width=4)
    a, b = proj((cx, y1, r - r * 0.32)), proj((cx, y1, r + r * 0.32))
    out.append(f'<line x1="{a[0]:.1f}" y1="{a[1]:.1f}" x2="{b[0]:.1f}" y2="{b[1]:.1f}" '
               f'stroke="{INK}" stroke-width="4" stroke-linecap="round"/>')


def ground_rect(x0, x1, y0, y1, fill, stroke=None, width=0.0, extra=""):
    poly([(x0, y0, 0), (x1, y0, 0), (x1, y1, 0), (x0, y1, 0)], fill, stroke, width, extra)


# --- Board ---------------------------------------------------------------------------------
out.append(f'<rect width="512" height="512" fill="{GRASS}"/>')
FAR = 14.0
ground_rect(-FAR, FAR, -1.95, 1.95, WHITE)                       # kerb base
for i in range(-20, 20):                                          # red kerb stripes
    x = i * 0.9
    ground_rect(x, x + 0.45, -1.95, -1.68, KERB_RED)
    ground_rect(x + 0.45, x + 0.9, 1.68, 1.95, KERB_RED)
ground_rect(-FAR, FAR, -1.68, 1.68, ASPHALT)
for x0, x1, col in [(-9.0, -2.95, SQ_BLUE), (-2.75, 2.75, SQ_RED), (2.95, 9.0, SQ_YELLOW)]:
    ground_rect(x0, x1, -1.5, 1.5, col, WHITE, 5)
for x in (-6.2, -4.8, 4.1, 5.5, 6.9):                             # lane dashes
    ground_rect(x, x + 0.7, -0.07, 0.07, WHITE, extra=' opacity="0.85"')

# Shadow under the car.
cxs, cys = proj((0.1, 0.25, 0))
out.append(f'<ellipse cx="{cxs:.1f}" cy="{cys:.1f}" rx="{2.6 * SCALE:.1f}" ry="{1.2 * SCALE:.1f}" '
           f'transform="rotate(27 {cxs:.1f} {cys:.1f})" fill="{INK}" opacity="0.28"/>')

# --- Car (painter's order: what is further from the camera first) ------------------------------
wheel(-1.25, -1.15, -0.78, 0.43)   # rear left
wheel(1.35, -1.08, -0.78, 0.38)    # front left
box(-2.05, -1.6, -0.97, -0.85, 0.55, 1.22, CAR_DARK, 5)        # rear wing endplate, left
box(-1.85, -1.7, -0.36, -0.26, 0.5, 0.95, CAR_DARK, 5)         # wing pylons
box(-1.85, -1.7, 0.26, 0.36, 0.5, 0.95, CAR_DARK, 5)
box(-2.05, -1.6, -0.85, 0.85, 0.98, 1.16, CAR)                 # rear wing
box(-0.95, 0.5, -0.78, -0.35, 0.25, 0.55, CAR)                 # sidepod, left
box(-1.5, 1.6, -0.35, 0.35, 0.25, 0.62, CAR)                   # chassis
box(-1.55, -0.45, -0.28, 0.28, 0.62, 0.82, CAR)                # engine cover
box(-0.35, 0.3, -0.24, 0.24, 0.62, 0.7, CAR_DARK, 5)           # cockpit
box(2.05, 2.45, -0.98, 0.98, 0.12, 0.25, CAR)                  # front wing
box(2.05, 2.45, -1.05, -0.98, 0.08, 0.36, CAR_DARK, 5)         # front endplates
box(1.6, 2.32, -0.24, 0.24, 0.25, 0.46, CAR)                   # nose
box(2.05, 2.45, 0.98, 1.05, 0.08, 0.36, CAR_DARK, 5)
box(-0.95, 0.5, 0.35, 0.78, 0.25, 0.55, CAR)                   # sidepod, right
box(-2.05, -1.6, 0.85, 0.97, 0.55, 1.22, CAR_DARK, 5)          # rear wing endplate, right
wheel(-1.25, 0.78, 1.15, 0.43)     # rear right
wheel(1.35, 0.78, 1.08, 0.38)      # front right

# Spring and helmet, the driver bobbing above the cockpit as in the game.
HX, HZ, HR = -0.02, 1.32, 0.56
for z in (0.72, 0.8, 0.88):
    sx, sy = proj((HX, 0, z))
    out.append(f'<ellipse cx="{sx:.1f}" cy="{sy:.1f}" rx="{0.17 * SCALE:.1f}" ry="{0.09 * SCALE:.1f}" '
               f'fill="none" stroke="{INK}" stroke-width="9"/>')
    out.append(f'<ellipse cx="{sx:.1f}" cy="{sy:.1f}" rx="{0.17 * SCALE:.1f}" ry="{0.09 * SCALE:.1f}" '
               f'fill="none" stroke="{SPRING}" stroke-width="4"/>')
hx, hy = proj((HX, 0, HZ))
hr = HR * SCALE
out.append(f'<circle cx="{hx:.1f}" cy="{hy:.1f}" r="{hr:.1f}" fill="url(#helmet)"/>')
# Visor: a band round the front of the helmet, only the part facing the camera.
view = (1 / math.sqrt(3),) * 3
def on_sphere(az, el):
    d = (math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el))
    return d, (HX + HR * d[0], HR * d[1], HZ + HR * d[2])
top, bottom = [], []
for i in range(41):
    az = math.radians(-95 + 190 * i / 40)
    for el, edge in ((math.radians(24), top), (math.radians(-4), bottom)):
        d, p = on_sphere(az, el)
        if sum(a * b for a, b in zip(d, view)) > 0.02:
            edge.append(p)
poly(top + bottom[::-1], TYRE, stroke=None, extra=' clip-path="url(#helmetclip)"')
out.append(f'<circle cx="{hx:.1f}" cy="{hy:.1f}" r="{hr:.1f}" fill="none" stroke="{INK}" stroke-width="6"/>')
out.append(f'<ellipse cx="{hx - hr * 0.42:.1f}" cy="{hy - hr * 0.5:.1f}" rx="{hr * 0.2:.1f}" ry="{hr * 0.13:.1f}" '
           f'transform="rotate(-35 {hx - hr * 0.42:.1f} {hy - hr * 0.5:.1f})" fill="{WHITE}" opacity="0.85"/>')

# --- Die in the grass, top right ---------------------------------------------------------------
DX, DY, D = -1.4, -3.5, 1.2
die_start = len(out)
box(DX, DX + D, DY, DY + D, 0, D, "#ffffff", 6)
def pips(face, spots):
    for u, v in spots:
        if face == "top":
            centre = (DX + u * D, DY + v * D, D)
            pts = [(centre[0] + 0.11 * math.cos(t), centre[1] + 0.11 * math.sin(t), D) for t in
                   (2 * math.pi * i / 16 for i in range(16))]
        elif face == "front":   # +x face
            pts = [(DX + D, DY + u * D + 0.11 * math.cos(t), (1 - v) * D + 0.11 * math.sin(t)) for t in
                   (2 * math.pi * i / 16 for i in range(16))]
        else:                    # +y face
            pts = [(DX + u * D + 0.11 * math.cos(t), DY + D, (1 - v) * D + 0.11 * math.sin(t)) for t in
                   (2 * math.pi * i / 16 for i in range(16))]
        poly(pts, SQ_RED, stroke=None)
pips("top", [(0.25, 0.25), (0.75, 0.25), (0.5, 0.5), (0.25, 0.75), (0.75, 0.75)])
pips("front", [(0.5, 0.5)])
pips("side", [(0.25, 0.25), (0.5, 0.5), (0.75, 0.75)])
# Ground shadow for the die goes under it.
s0 = proj((DX + 0.2, DY + 0.5, 0)); s1 = proj((DX + D + 0.35, DY + D + 0.1, 0))
out.insert(die_start, f'<ellipse cx="{(s0[0] + s1[0]) / 2:.1f}" cy="{(s0[1] + s1[1]) / 2 + 6:.1f}" '
                      f'rx="{0.95 * SCALE:.1f}" ry="{0.5 * SCALE:.1f}" fill="{INK}" opacity="0.28"/>')

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <!-- Generated by tools/make_icon.py; edit that and run it again rather than editing this. -->
  <defs>
    <clipPath id="tile"><rect x="8" y="8" width="496" height="496" rx="104"/></clipPath>
    <clipPath id="helmetclip"><circle cx="{hx:.1f}" cy="{hy:.1f}" r="{hr - 1:.1f}"/></clipPath>
    <radialGradient id="helmet" cx="0.38" cy="0.32" r="0.75">
      <stop offset="0" stop-color="{tint(HELMET, 0.55)}"/><stop offset="0.45" stop-color="{HELMET}"/>
      <stop offset="1" stop-color="{shade(HELMET, 0.78)}"/>
    </radialGradient>
  </defs>
  <g clip-path="url(#tile)" stroke-linejoin="round">
    {chr(10).join("    " + line for line in out).lstrip()}
  </g>
  <rect x="8" y="8" width="496" height="496" rx="104" fill="none" stroke="{INK}" stroke-width="16"/>
</svg>
'''
with open("icon.svg", "w") as f:
    f.write(svg)
