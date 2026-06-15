#!/usr/bin/env python3
"""Generate UNDERNET-05 (LEVELS[4]) into src/leveldata.zig.

Tall (600x120) no-phase finale. A central climbable SPINE runs the full height
with the spawn in the middle; each of the four quadrants is a walled chamber
joined to the spine by exactly ONE gated opening (airtight — no bypass):

  spine TOP-LEFT  -> UL (open)        : climb, grab the ROTO
  spine TOP-RIGHT -> UR (ROTO gate)   : climb, grab the violet key
  spine BOT-RIGHT -> DR (violet door) : descend, teleport vault -> amber key
  spine BOT-LEFT  -> DL (amber door)  : descend the gauntlet -> exit portal

Verify:   python3 tools/reach.py LEVEL_5 [--map]
Re-gen:   python3 tools/gen_undernet.py   (rewrites leveldata.zig in place)
"""
import os, re, random
rng = random.Random(64)

W, H = 600, 120
g = [['.'] * W for _ in range(H)]
def rect(x0, y0, x1, y1, ch):
    for y in range(max(0, y0), min(H, y1 + 1)):
        for x in range(max(0, x0), min(W, x1 + 1)):
            g[y][x] = ch
def hl(x0, x1, y, ch='#'): rect(x0, y, x1, y, ch)
def vl(x, y0, y1, ch='#'): rect(x, y0, x, y1, ch)
def put(x, y, ch): g[y][x] = ch
def plat(cx, y, half=3): hl(cx - half, cx + half, y, '=')

movers = []

def densify(x0, y0, x1, y1, foes):
    """Scatter extra ledges + alcoves (pickups/enemies) through a chamber's empty
    space so it reads dense. Only ADDS platforms, so reachability never worsens.
    Skips cells already occupied (the switchback path, walls, rewards)."""
    for gy in range(y0 + 3, y1 - 2, 5):
        for gx in range(x0 + 7, x1 - 7, 15):
            if rng.random() > 0.6:
                continue
            cx = gx + rng.randint(-3, 3)
            cy = gy + rng.randint(-1, 1)
            half = rng.randint(1, 2)
            if any(g[cy][x] != '.' for x in range(cx - half, cx + half + 1)):
                continue
            if any(g[cy - 1][x] != '.' for x in range(cx - half, cx + half + 1)):
                continue
            plat(cx, cy, half)
            r = rng.random()
            if r < 0.22 and g[cy - 1][cx] == '.':
                put(cx, cy - 1, rng.choice(foes))
            elif r < 0.45 and g[cy - 1][cx] == '.':
                put(cx, cy - 1, rng.choice('ooe'))

def switchback(x0, x1, y_near, y_far, decorate=None):
    """Staggered platforms from (near edge, y_near) sweeping to the far side while
    moving toward y_far. Works as a climb (y_far<y_near) or descent. Consecutive
    platforms are within the jump envelope. Returns the platform centres in order."""
    up = y_far < y_near
    pts, x, y, d = [], x0 + 5, y_near, 1
    while (y >= y_far) if up else (y <= y_far):
        plat(x, y); pts.append((x, y))
        nx = x + d * 10
        if nx > x1 - 5 or nx < x0 + 5:
            d = -d; y += (-3 if up else 3)
        else:
            x = nx; y += (-2 if up else 2)
    if decorate:
        decorate(pts)
    return pts

# ---- shell
rect(0, 0, 1, H - 1, '#'); rect(W - 2, 0, W - 1, H - 1, '#')
rect(0, 0, W - 1, 1, '#'); rect(2, H - 2, W - 3, H - 1, '#')

# ============================================================ SPINE (centre)
SL, SR = 280, 320                      # spine walls (interior 282..318)
vl(SL, 2, H - 2); vl(SR, 2, H - 2)
sp = switchback(282, 318, H - 5, 5)    # climbable full height
# spawn on a mid-spine ledge
rect(295, 61, 305, 61, '#'); put(300, 60, 'P'); put(300, 60, 'P')
put(290, 60, 'C')
# guarantee a spine platform beside each of the four openings
plat(285, 9); plat(315, 9); plat(285, 109); plat(315, 109)

TOP, BOT = 8, 110                      # opening rows
ENTRY = 4                              # opening height (rows)

def open_wall(side, row):
    x = SL if side == 'L' else SR
    rect(x, row - 1, x, row + ENTRY, '.')   # punch the spine wall

# ---- TOP-LEFT opening -> UL (open)
open_wall('L', TOP)
# ---- TOP-RIGHT opening -> UR (ROTO gate); node beamable from a spine platform
open_wall('R', TOP)
rect(SR + 1, TOP - 1, SR + 2, TOP + ENTRY, 'G')   # gate just outside the opening
put(312, TOP + 7, 'Y')                            # node below-left of the gate, clear beam up
# ---- BOT-RIGHT opening -> DR (violet door)
open_wall('R', BOT)
rect(SR + 1, BOT - 1, SR + 2, BOT + ENTRY, 'V')
# ---- BOT-LEFT opening -> DL (amber door)
open_wall('L', BOT)
rect(SL - 2, BOT - 1, SL - 1, BOT + ENTRY, 'A')

# ============================================================ UL chamber (open) -> ROTO
rect(2, 59, SL, 59, '#')               # floor splitting UL from DL
# landing just outside the opening, then a switchback sweeping left+down
plat(276, TOP + 1)
def deco_ul(pts):
    put(pts[-1][0], pts[-1][1] - 1, 'y')      # ROTO at the far end
    put(pts[-1][0] + 6, pts[-1][1] - 1, 'h')
    put(pts[len(pts)//2][0], pts[len(pts)//2][1] - 1, 'C')
    for i, (x, y) in enumerate(pts):
        if i and i % 4 == 0: put(x, y - 1, 'W' if i % 8 == 0 else 's')
        if i and i % 5 == 0: put(x + 2, y - 1, 'o')
    hl(pts[2][0]-1, pts[2][0]+2, pts[2][1], '^')   # short jumpable spikes
switchback(4, 274, TOP + 2, 56, decorate=deco_ul)
densify(6, 12, 272, 56, ['s', 'W'])
# return ladder up the RIGHT margin: the opening is on the right (spine wall) but
# the switchback tops out at the far LEFT, so without this you drop in, grab the
# ROTO and can't climb back to the spine. Additive — sits clear of the switchback
# and densify (x>=264), so it changes nothing else in the level.
_rcols, _i = (266, 272), 0
for _ry in range(TOP + 3, 57, 3):          # rungs every 3 rows, rows 11..56
    plat(_rcols[_i % 2], _ry, 2); _i += 1
plat(272, TOP + 2)                          # top rung flush below the entry (276, 9)

# ============================================================ UR chamber (ROTO gate) -> violet key
plat(324, TOP + 1)
def deco_ur(pts):
    put(pts[-1][0], pts[-1][1] - 1, 'v')      # violet key at the far end
    put(pts[len(pts)//2][0], pts[len(pts)//2][1] - 1, 'C')
    for i, (x, y) in enumerate(pts):
        if i % 3 == 0: put(x, y - 1, 'w')     # wall-crawlers love the vertical
        if i and i % 5 == 0: put(x + 2, y - 1, 'o')
switchback(326, 596, TOP + 2, 56, decorate=deco_ur)
densify(328, 12, 594, 56, ['w', 'd'])

# ============================================================ DR chamber (violet door) -> teleport vault -> amber key
rect(322, 60, W - 3, 60, '#')          # floor splitting UR from DR
plat(324, BOT + 1)
def deco_dr(pts):
    for i, (x, y) in enumerate(pts):
        if i and i % 3 == 0: put(x, y - 1, 'z')
        if i and i % 4 == 0: put(x + 2, y - 1, 't')
dr = switchback(326, 596, BOT + 2, H - 6, decorate=deco_dr)
rect(326, H - 5, W - 3, H - 4, '#')    # DR catch-floor
put(420, H - 6, 'C')
hl(450, 454, H - 6, '^')               # short spike trap
put(500, H - 6, '1')                   # teleport pad A
# sealed vault (only reachable by the pad): pad B + amber key
rect(548, H - 14, 585, H - 4, '#'); rect(550, H - 13, 583, H - 5, '.'); rect(550, H - 5, 583, H - 5, '#')
put(560, H - 6, '1'); put(570, H - 6, 'a')
densify(328, 64, 544, H - 8, ['z', 't'])

# ============================================================ DL chamber (amber door) -> exit
plat(276, BOT + 1)
def deco_dl(pts):
    for i, (x, y) in enumerate(pts):
        if i and i % 3 == 0: put(x, y - 1, 'z' if i % 2 else 'w')
        if i and i % 4 == 0: put(x + 2, y - 1, 'e')
switchback(4, 274, BOT + 2, H - 6, decorate=deco_dl)
rect(4, H - 5, SL, H - 4, '#')         # DL catch-floor
put(20, H - 6, 'X'); put(34, H - 6, 'C')   # exit portal bottom-left
densify(6, 64, 272, H - 8, ['z', 'w'])

# lifts for moving-bridge flavour (short vertical, inside the spine)
movers.append(".{ .tx = 285, .ty = 40, .w = 2, .h = 1, .dy = -12, .period = 200 }, // spine lift A")
movers.append(".{ .tx = 313, .ty = 90, .w = 2, .h = 1, .dy = -12, .period = 200 }, // spine lift B")

# ---- emit
rows = [''.join(r) for r in g]
assert all(len(r) == W for r in rows), "ragged!"
body = "pub const LEVEL_5: []const []const u8 = &.{\n"
body += "".join('    "%s",\n' % r for r in rows)
body += "};\n\nconst LEVEL_5_MOVERS = [_]level.MoverSpec{\n"
body += "".join("    %s\n" % m for m in movers)
body += "};\n"
path = os.path.join(os.path.dirname(__file__), "..", "src", "leveldata.zig")
src = open(path).read()
src = re.sub(r'pub const LEVEL_5: \[\]const \[\]const u8 = &\.\{.*?\};\s*\n\s*const LEVEL_5_MOVERS = \[_\]level\.MoverSpec\{.*?\};\n',
             body, src, flags=re.S)
open(path, 'w').write(src)
print("UNDERNET-05 regenerated: %dx%d, %d movers" % (W, H, len(movers)))
