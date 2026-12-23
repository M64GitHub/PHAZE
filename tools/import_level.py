#!/usr/bin/env python3
"""Make a level file a built-in sector: the way back from `phaze --export-levels`.

    python3 tools/import_level.py <level-N.txt> [N]

Replaces the grid, the movers and the music zones of sector N (default: the N of the file name)
in src/leveldata.zig. Name, theme, phase and the sector's own tune must match what is there; they
are not touched. Export the sector again afterwards and compare: it must be the same file.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "src", "leveldata.zig")


def main():
    path = sys.argv[1]
    n = int(sys.argv[2]) if len(sys.argv) > 2 else int(re.search(r"level-(\d+)\.txt$", path).group(1))
    head, grid = open(path).read().split("---\n", 1)
    rows = grid.rstrip("\n").split("\n")
    w = max(map(len, rows))
    rows = [r.ljust(w, ".") for r in rows]
    meta, movers, zones, skies, glows, boots, arenas = {}, [], [], [], [], [], []
    for line in head.splitlines():
        line = line.split("#")[0].strip()
        if not line:
            continue
        key, val = (s.strip() for s in line.split(":", 1))
        if key == "mover":
            movers.append(val.split())
        elif key == "zone":
            zones.append(val.split())
        elif key == "sky":
            skies.append(val.split())
        elif key == "boot":
            boots.append(val.split())
        elif key == "arena":
            arenas.append(val.split())
        elif key == "glow":
            glows.append(val.split())
        else:
            meta[key] = val

    src = open(DATA).read()
    table = src[src.index("pub const LEVELS = "):]
    entries = re.findall(r"^    \.\{ \.name = .*?\},$", table, re.M)
    old = entries[n - 1]
    const = re.search(r"\.data = (\w+)", old).group(1)
    for key, want in (("name", f'.name = "{meta["name"]}"'), ("theme", f'.theme = .{meta["theme"]}'),
                      ("phase", f'.uses_phase = {meta["phase"]}'), ("music", f'.music = "{meta["music"]}"')):
        assert want in old, f"{key} differs from the built-in sector {n}: {meta[key]}"

    # the grid
    a = src.index(f"pub const {const}: []const []const u8 = &.{{\n")
    a = src.index("\n", a) + 1
    b = src.index("\n};", a) + 1
    body = f"    // {w}x{len(rows)}, imported by tools/import_level.py\n" + "".join(f'    "{r}",\n' for r in rows)
    src = src[:a] + body + src[b:]

    # movers and zones: fresh constants right behind the grid
    src = re.sub(rf"(///[^\n]*\n)*const {const}_(MOVERS|ZONES|SKIES|BOOTS|ARENAS|GLOWS) = \[_\][^\n]*\{{\n.*?\n\}};\n\n?", "", src, flags=re.S)
    extra, new = "", re.sub(r"(, \.movers = &\w+)|(, \.zones = &\w+)|(, \.skies = &\w+)|(, \.boots = &\w+)|(, \.arenas = &\w+)|(, \.glows = &\w+)", "", old)
    if movers:
        extra += f"\nconst {const}_MOVERS = [_]level.MoverSpec{{\n"
        for tx, ty, mw, mh, dx, dy, period, *phase in movers:
            ph = f", .phase = .{phase[0]}" if phase and phase[0] != "none" else ""
            extra += (f"    .{{ .tx = {tx}, .ty = {ty}, .w = {mw}, .h = {mh}, .dx = {dx}, .dy = {dy}, "
                      f".period = {period}{ph} }},\n")
        extra += "};\n"
        new = new.replace(", .music", f", .movers = &{const}_MOVERS, .music")
    if zones:
        extra += f"\nconst {const}_ZONES = [_]level.MusicZone{{\n"
        for tx, ty, zw, zh, tune in zones:
            extra += f'    .{{ .tx = {tx}, .ty = {ty}, .w = {zw}, .h = {zh}, .music = "{tune}" }},\n'
        extra += "};\n"
        new = new.replace(" },", f", .zones = &{const}_ZONES }},")
    for name, field, rects in (("SKIES", "skies", skies), ("BOOTS", "boots", boots), ("ARENAS", "arenas", arenas)):
        if not rects:
            continue
        extra += f"\nconst {const}_{name} = [_]level.SkyZone{{\n"
        for tx, ty, zw, zh in rects:
            extra += f"    .{{ .tx = {tx}, .ty = {ty}, .w = {zw}, .h = {zh} }},\n"
        extra += "};\n"
        new = new.replace(" },", f", .{field} = &{const}_{name} }},")
    if glows:
        extra += f"\nconst {const}_GLOWS = [_]level.Glow{{\n"
        for tx, ty, r in glows:
            extra += f"    .{{ .tx = {tx}, .ty = {ty}, .r = {r} }},\n"
        extra += "};\n"
        new = new.replace(" },", f", .glows = &{const}_GLOWS }},")
    end = src.index("\n};\n", src.index(f"pub const {const}: ")) + 4
    src = src[:end] + extra + src[end:]
    assert src.count(old) == 1
    src = src.replace(old, new)
    open(DATA, "w").write(src)
    print(f"sector {n} {meta['name']}: {w}x{len(rows)}, {len(movers)} movers, {len(zones)} zones, {len(skies)} skies, {len(glows)} moons -> {const}")


main()
