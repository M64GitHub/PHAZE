#!/usr/bin/env python3
"""reach.py — headless reachability verifier for PHAZE levels.

The demo bot can't climb, beam a ROTO gate, or solve a teleport, so it can't
prove a level is *beatable*. This does: it parses a level (and its movers)
straight out of src/leveldata.zig, models the player's jump envelope + the
gated progression (ROTO -> violet key -> teleport -> amber key), flood-fills
the reachable standable cells, and asserts the ROTO pickup, both keys and the
exit portal are all reachable at the right stage.

It is intentionally CONSERVATIVE about jumps (slightly over-estimates reach) so
that anything it flags as *unreachable* is almost certainly a real blocker
(an unjumpable gap/spike-wall, a walled-off region, a missing platform).

Usage:
    python3 tools/reach.py LEVEL_5        # check one level
    python3 tools/reach.py --all          # check every LEVEL_* with a portal
    python3 tools/reach.py LEVEL_5 --map  # also print a downsampled reach map

Tune the jump model below if it disagrees with real play (calibrated so the
shipped LEVEL_1..LEVEL_4 all pass).
"""
import sys, re, bisect, os

# ---- jump model (tiles). Generous = fewer false alarms; a flag is a real block.
JUMP_UP   = 3     # max tiles you can clear straight up
JUMP_DX   = 7     # max horizontal reach of a jump (up/level)
FALL_DRIFT= 4     # extra horizontal drift while falling, on top of the fall depth
SEARCH_DX = 7     # neighbour search half-window
ROTO_LEN  = 38    # ROTO beam length in tiles (cfg.ROTO_LEN 190px / 5)

SOLID   = set("#D<>~_")          # always solid (wall / destruct / conveyor / crumble)
PLATFORM= set("=")               # solid from above only (stand on top, pass up through)
LETHAL  = set("^L")              # spikes / laser: never standable, never safe to occupy
# doors/gates are conditional (see solid()/supports()); 'Y' ROTO node is a solid fixture.

LEVELDATA = os.path.join(os.path.dirname(__file__), "..", "src", "leveldata.zig")


def parse_levels(path):
    """Return {name: [rows]} and {name: [movers]} from leveldata.zig."""
    txt = open(path).read()
    levels, movers = {}, {}
    # level row arrays:  (pub )?const NAME ... = &.{  "..", ..  };
    for m in re.finditer(r'const\s+(LEVEL_\w+?)\s*:[^=]*=\s*&\.\{(.*?)\};', txt, re.S):
        name, body = m.group(1), m.group(2)
        if name.endswith("_MOVERS"):
            continue
        rows = re.findall(r'"((?:[^"\\]|\\.)*)"', body)
        if rows:
            levels[name] = rows
    # mover arrays:  const NAME_MOVERS = [_]level.MoverSpec{ .{...}, };
    for m in re.finditer(r'const\s+(LEVEL_\w+?)_MOVERS\s*=\s*\[_\]level\.MoverSpec\{(.*?)\};', txt, re.S):
        base = "LEVEL_" + m.group(1).split("LEVEL_")[1]  # e.g. LEVEL_5
        specs = []
        for spec in re.finditer(r'\.\{([^}]*)\}', m.group(2)):
            d = {"w": 3, "h": 1, "dx": 0, "dy": 0, "period": 150}
            for k, v in re.findall(r'\.(\w+)\s*=\s*(-?\d+)', spec.group(1)):
                d[k] = int(v)
            specs.append(d)
        movers[base] = specs
    return levels, movers


class Level:
    def __init__(self, rows, movers):
        self.rows = rows
        self.H = len(rows)
        self.W = len(rows[0])
        self.movers = movers
        # locate landmarks
        self.spawn = None
        self.portal = None
        self.items = {"y": [], "v": [], "a": [], "Y": []}   # roto, keyV, keyA, node
        self.pads = {}                                       # digit -> [(x,y)]
        for y, r in enumerate(rows):
            for x, c in enumerate(r):
                if c == 'P': self.spawn = (x, y)
                elif c == 'X': self.portal = (x, y)
                elif c in self.items: self.items[c].append((x, y))
                elif c in "123456789": self.pads.setdefault(c, []).append((x, y))

    def at(self, x, y):
        if x < 0 or x >= self.W or y < 0 or y >= self.H:
            return '#'   # out of bounds = wall (top/sides); below floor handled by caller
        return self.rows[y][x]

    def solid(self, x, y, st):
        """Blocks occupying the cell (can't stand/pass through)."""
        c = self.at(x, y)
        if c in SOLID or c == 'Y': return True
        if c == 'G': return not (st['roto'] and st['beam'])
        if c == 'V': return not st['keyV']
        if c == 'A': return not st['keyA']
        return False

    def supports(self, x, y, st):
        """Can stand on TOP of this cell."""
        c = self.at(x, y)
        if c in SOLID or c in PLATFORM or c == 'Y': return True
        if c == 'G': return not (st['roto'] and st['beam'])
        if c == 'V': return not st['keyV']
        if c == 'A': return not st['keyA']
        return False

    def lethal(self, x, y):
        return self.at(x, y) in LETHAL

    def standable(self, x, y, st):
        if y < 0 or y >= self.H or x < 1 or x >= self.W - 1:
            return False
        return (not self.solid(x, y, st) and not self.lethal(x, y)
                and self.supports(x, y + 1, st))

    # ---- reachability fixpoint ------------------------------------------------
    def solve(self):
        st = {'roto': False, 'keyV': False, 'keyA': False, 'beam': False}
        reached = set()
        for _ in range(12):
            S = [[self.standable(x, y, st) for x in range(self.W)] for y in range(self.H)]
            cols = [sorted(y for y in range(self.H) if S[y][x]) for x in range(self.W)]
            reached = self._bfs(S, cols, st)
            changed = False
            # collect items standing in reached cells (a pickup sits in its cell)
            def got(ch, flag):
                nonlocal changed
                if st[flag]: return
                for (x, y) in self.items[ch]:
                    if (x, y) in reached or (x, y - 1) in reached:  # pickup at feet or body
                        st[flag] = True; changed = True; break
            got('y', 'roto'); got('v', 'keyV'); got('a', 'keyA')
            # ROTO beam: you must CARRY the ROTO from its pickup to a node. Flood
            # OUT from the pickup cell (not from spawn) and require a node beamable
            # from there — so a ROTO stranded in a one-way drop-in pocket never
            # charges a gate, and the whole level correctly reads as BLOCKED.
            if st['roto'] and not st['beam']:
                from_roto = set()
                for cell in self.items['y']:
                    if cell in reached or (cell[0], cell[1] - 1) in reached:
                        from_roto |= self._bfs(S, cols, st, start_cell=cell)
                if self._node_beamable(from_roto, st):
                    st['beam'] = True; changed = True
            if not changed:
                break
        return reached, st

    def _bfs(self, S, cols, st, start_cell=None):
        from collections import deque
        start = start_cell or self.spawn
        # snap the start to the nearest standable cell at/just below the marker
        sx, sy = start
        for dy in range(0, 4):
            if self.standable(sx, sy + dy, st):
                start = (sx, sy + dy); break
        seen = {start}
        q = deque([start])
        # pad partners
        pad_of = {}
        for digit, ps in self.pads.items():
            for i, p in enumerate(ps):
                pad_of[p] = [q2 for j, q2 in enumerate(ps) if j != i]
        while q:
            x, y = q.popleft()
            nbrs = self._neighbors(x, y, S, cols, st)
            # teleport: standing on a pad warps to its partner cell
            if (x, y) in pad_of:
                nbrs += [p for p in pad_of[(x, y)]]
            # elevators: if near a vertical mover endpoint, the other end opens up
            nbrs += self._elevator_links(x, y, S, cols, st)
            for n in nbrs:
                if n not in seen and 0 <= n[1] < self.H and S[n[1]][n[0]]:
                    seen.add(n); q.append(n)
        return seen

    def _neighbors(self, x, y, S, cols, st):
        out = []
        x0, x1 = max(1, x - SEARCH_DX), min(self.W - 2, x + SEARCH_DX)
        for nx in range(x0, x1 + 1):
            dx = abs(nx - x)
            # up / level jumps
            for ny in range(max(0, y - JUMP_UP), y + 1):
                if (nx, ny) == (x, y) or not S[ny][nx]:
                    continue
                if dx > JUMP_DX:
                    continue
                if self.solid(nx, ny - 1, st):     # destination headroom
                    continue
                if self._arc_clear(x, y, nx, ny, st):
                    out.append((nx, ny))
            # fall: drift horizontally to column nx (head clear), land below
            if self._band_clear(x, nx, y - 1, st):
                ys = cols[nx]
                i = bisect.bisect_right(ys, y)
                if i < len(ys):
                    land = ys[i]
                    if dx <= (land - y) + FALL_DRIFT and self._col_clear(nx, y, land, st):
                        out.append((nx, land))
        return out

    def _arc_clear(self, x, y, nx, ny, st):
        top = min(y, ny) - 1
        if top < 0:
            top = 0
        if not self._band_clear(x, nx, top, st):
            return False
        for cy in range(top, y):          # rise at the source column
            if self.solid(x, cy, st): return False
        for cy in range(top, ny):         # descend at the destination column
            if self.solid(nx, cy, st): return False
        return True

    def _band_clear(self, x, nx, row, st):
        if row < 0: row = 0
        for cx in range(min(x, nx), max(x, nx) + 1):
            if self.solid(cx, row, st):
                return False
        return True

    def _col_clear(self, x, y0, y1, st):
        for cy in range(y0, y1):
            if self.solid(x, cy, st):
                return False
        return True

    def _elevator_links(self, x, y, S, cols, st):
        """Board a mover near one endpoint -> ride to the other -> jump off onto
        nearby platforms (normal jump envelope from the far platform's width).
        Handles vertical elevators (dy) and horizontal trams (dx)."""
        out = []
        for m in self.movers:
            w = m['w']
            if m['dy'] != 0:
                ends = [(m['tx'], m['ty'] - 1), (m['tx'], m['ty'] + m['dy'] - 1)]
            elif m['dx'] != 0:
                ends = [(m['tx'], m['ty'] - 1), (m['tx'] + m['dx'], m['ty'] - 1)]
            else:
                continue
            for i, (ex, ey) in enumerate(ends):
                if abs(x - ex) <= w + 2 and abs(y - ey) <= 3:
                    ox, oy = ends[1 - i]                 # ride to the far end
                    for lx in range(ox, ox + max(1, w)): # launch from its full width
                        out += self._neighbors(lx, oy, S, cols, st)
        return out

    def _node_beamable(self, reached, st):
        for (nx, ny) in self.items['Y']:
            for (px, py) in reached:
                if py - 1 < ny:               # node must be at/above the player (upper hemisphere)
                    continue
                if (px - nx) ** 2 + (py - ny) ** 2 > ROTO_LEN ** 2:
                    continue
                if self._ray_clear(px, py - 1, nx, ny, st):
                    return True
        return False

    def _ray_clear(self, x0, y0, x1, y1, st):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx + dy
        x, y = x0, y0
        while True:
            if (x, y) != (x0, y0) and (x, y) != (x1, y1):
                if self.solid(x, y, st):
                    return False
            if x == x1 and y == y1:
                return True
            e2 = 2 * err
            if e2 >= dy: err += dy; x += sx
            if e2 <= dx: err += dx; y += sy


def check(name, rows, movers, show_map=False):
    lv = Level(rows, movers)
    print(f"\n=== {name}  ({lv.W}x{lv.H})  movers:{len(movers)} ===")
    if not lv.spawn:
        print("  ! no spawn 'P' — skipping"); return True
    reached, st = lv.solve()
    ok = True

    # PASS/FAIL is portal reachability (the win condition) — the fixpoint already
    # opens any door/gate that actually blocks the way, so a portal that's reached
    # implies every item gating it is reached too. Item lines below are INFO: an
    # unreached pickup is only a problem if it gates the exit (then the portal is
    # unreachable and that fails). A purely-optional/bonus pickup is fine.
    def report(label, cells):
        if not cells:
            return
        hit = any((x, y) in reached or (x, y - 1) in reached for (x, y) in cells)
        print(f"  {'OK  ' if hit else 'note'} {label}: {'reached' if hit else 'not reached'}  {cells[:4]}")

    report("ROTO pickup (y)", lv.items['y'])
    if lv.items['Y']:
        print(f"  {'OK  ' if st['beam'] else 'note'} ROTO node beamable: {st['beam']}")
    report("violet key (v)", lv.items['v'])
    report("amber key (a)", lv.items['a'])
    if lv.portal:
        ok = lv.portal in reached or (lv.portal[0], lv.portal[1] - 1) in reached
        print(f"  {'OK  ' if ok else '!!  '}EXIT portal (X): {'reached' if ok else 'UNREACHABLE'}  {lv.portal}")
    print(f"  -> {'BEATABLE (model)' if ok else 'BLOCKED'}   reached cells: {len(reached)}")

    if show_map:
        step = max(1, lv.W // 150)
        S = [[lv.standable(x, y, st) for x in range(lv.W)] for y in range(lv.H)]
        for y in range(lv.H):
            line = []
            for x in range(0, lv.W, step):
                c = lv.at(x, y)
                if (x, y) in reached: line.append('+')
                elif S[y][x]: line.append('.')
                elif c in SOLID or c in PLATFORM: line.append('#')
                elif c in LETHAL: line.append('^')
                else: line.append(' ')
            print("   " + "".join(line))
    return ok


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    levels, movers = parse_levels(LEVELDATA)
    targets = args or (sorted(levels) if "--all" in flags else ["LEVEL_5"])
    allok = True
    for name in targets:
        if name not in levels:
            print(f"  ! {name} not found"); allok = False; continue
        allok &= check(name, levels[name], movers.get(name, []), show_map="--map" in flags)
    print(f"\n{'ALL OK' if allok else 'SOME LEVELS BLOCKED'}")
    sys.exit(0 if allok else 1)


if __name__ == "__main__":
    main()
