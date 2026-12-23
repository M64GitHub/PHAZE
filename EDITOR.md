# PHAZE Level Editor (`phaze-edit`)

A neon, terminal-native **WYSIWYG** level editor for PHAZE, built on the same
**movy** engine as the game. The map you edit is rendered by the *actual game
renderer* (`level.Level.render`) — so what you place is exactly what you'll
play. Everything glows; cyan is friendly, orange hostile, magenta is the CORE.

```
┌─ PHAZE LEVEL EDITOR ──────────────────────────┐   TILES
│  custom-levels    3 LEVELS                     │   ▓ ERASE
│     level-1   130x24                           │   ▓ SOLID  ← brush
│   > level-2    80x20                           │   ▓ PLATFORM
│     level-3   400x24                           │   ...
│     + NEW LEVEL                                │
│   FIREWALL-02 · FIREWALL · FLIP                │
└────────────────────────────────────────────────┘
```

---

## Build & run

```sh
zig build                      # builds both phaze (game) + phaze-edit (editor)
zig-out/bin/phaze-edit         # opens the default pack: ./custom-levels
zig-out/bin/phaze-edit <dir>   # opens a level PACK (a folder of level-N.txt)
zig-out/bin/phaze-edit <file>  # opens one level file directly
zig build edit -- <args>       # same, via the build runner
```

Needs a terminal of at least **110×38** cells. A missing directory exits with an
error (it won't silently create one). The editor links **no audio** — it's lean.

---

## Quick start

1. Run `phaze-edit` → the **browser** lists your pack.
2. `↑/↓` to a level, **ENTER** to open it — or **N** to create a new one
   (you'll be asked for a **size** then a **name**).
3. **Edit:** move the cursor with the arrows, pick a tile in the palette
   (**TAB**, then `↑/↓`), and **SPACE** to place it.
4. **V** drops into **PREVIEW** — the world animates so you can watch your
   moving platforms, lasers, and conveyors. **V** again to go back.
5. **S** saves. **ESC** returns to the browser; **Q** quits.

---

## Two modes

| Mode | What it is |
|------|-----------|
| **EDIT** | Static world. Cursor + palette, place/erase, dialogs. Movers sit at their start with a ghosted **travel-envelope** so you can see where they go. |
| **PREVIEW** (`V`) | The world comes alive — movers ping-pong, lasers blink, conveyors scroll, pads/pickups shimmer. Arrows **pan the camera**. No player here — to actually *play* the level, press **`T`** (playtest). |

`ESC` steps up a level: **preview → edit → browser → quit**.

---

## Controls

### Browser
| Key | Action |
|-----|--------|
| `↑` / `↓` | select a level (or `+ NEW LEVEL`) |
| `ENTER` / `SPACE` | open the selected level |
| `N` | new level (size → name prompt) |
| `D` / `X` | delete the selected level (asks `Y`/`N`) |
| `ESC` / `Q` | quit |

### Edit
| Key | Action |
|-----|--------|
| arrows | move the cursor |
| `TAB` | focus the palette ↔ the map (in palette: `↑/↓` select, `←`/`ENTER` back) |
| `SPACE` / `ENTER` | place the selected brush — **or edit the mover under the cursor** |
| `G` | pick / eyedropper: the element under the cursor becomes your brush |
| `X` / `BKSP` / `.` | erase the tile under the cursor |
| `P` / `E` | place the player / the exit (each is a singleton — moves the existing one) |
| `R` | **resize** the level |
| `M` | edit **metadata** (name / theme / phase / music) |
| `V` | switch to **preview** |
| `T` | **playtest** — save, then launch the game on this level (`ESC`/`Q` in-game returns here) |
| `S` | save |
| `?` | toggle the help overlay |
| `ESC` | back to the browser (if unsaved: warns once, press again to discard) |
| `Q` | quit |

### Preview
| Key | Action |
|-----|--------|
| arrows | pan the camera |
| `V` / `ESC` | back to edit |
| `Q` | quit |

---

## The palette

Pick a brush with **TAB** then `↑/↓`; place with **SPACE**. The selected brush
also previews inside the cursor and shows in the status bar.

- **Terrain:** `ERASE` · `SOLID` · `PLATFORM` (thin, top-only) · `DESTRUCT`
  (shootable) · `CRUMBLE` (drops when stood on, respawns) · `COLLAPSE` (one-way)
  · `CONVEY L` / `CONVEY R` (conveyor belts)
- **Hazards:** `HAZARD` (barbs) · `LASER` (telegraphed beam)
- **Phase (FIREWALL):** `GATE BLU` / `GATE RED` (solid only in the *opposite*
  polarity)
- **Quest:** `DOOR VIO` / `DOOR AMB` + `KEY VIO` / `KEY AMB`
- **ROTO lock (UNDERNET):** `ROTO NODE` (the beam-charge target) + `ROTO GATE`
  (a barrier that opens once a node is fully charged)
- **Pickups:** `CUBE` · `CELL` · `SHIELD` · `SEEKER` · `ROTO`
- **Enemies:** `STRIDER` · `DRONE` · `TURRET` · `MIRROR B` / `MIRROR R` ·
  `CRAWLER` (clings to any surface) · `HEAVY` (armored) · `SPLITTER` (→ 2 minis) ·
  `SWARM` (drifting ROTO-bait cloud; dive-bombs, 1 HP)
- **Markers:** `CHECKPT` · `PLAYER` · `EXIT` · `BOSS`
- **Teleport pads:** `PAD 1`–`PAD 9` — pads sharing a digit are a linked pair.
- **`MOVER`:** a moving platform — see below.

`G` (pick) over a mover grabs the `MOVER` brush; over any cell it grabs that
tile's brush.

---

## Movers (moving platforms)

1. Select **`MOVER`** in the palette and **SPACE** on empty space to drop one —
   a form dialog opens.
2. Or **SPACE/ENTER on an existing mover** (any brush) to edit it — the cursor
   turns cyan and the status reads `EDIT MOVER` when you're hovering one.

In the dialog:

| Key | Action |
|-----|--------|
| `←` / `→` | select a field (TX TY W H DX DY PHASE PERIOD) |
| `↑` / `↓` | change its value |
| `ENTER` | apply · `X` delete (when editing) · `ESC` cancel |

`DX`/`DY` is the one-way travel vector (in tiles); the platform ping-pongs over
`PERIOD` frames. `PHASE` (`none`/`blue`/`red`) makes it a **phase-tram** (solid
only when you're the opposite polarity). The **travel-envelope updates live** on
the map as you tweak it, and `V` preview shows it actually moving. To put a tile
where a mover sits, delete the mover first.

---

## Resize (`R`) & Metadata (`M`)

**Resize** — `←/→` picks W or H, `↑/↓` adjusts, `ENTER` applies. It's
**top-left anchored**: the level grows/shrinks on the **right** and **bottom**,
so every existing element keeps its position.

**Metadata** — `↑/↓` picks a field, `ENTER` applies:
- `NAME` — free text (type + Backspace)
- `THEME` — `←/→` cycles `transit` / `firewall` / `core` / `undernet`
  (CORE renders magenta, UNDERNET green)
- `PHASE` — `←/→` toggles the FLIP mechanic on/off
- `MUSIC` — `←/→` cycles the standard sector tracks (`music1`–`music5`, `musicB`)

---

## Playtest (`T`)

Press **`T`** in EDIT mode to play the level you're editing without leaving the
editor. It **saves**, hands the terminal to a freshly-spawned game
(`phaze --levels <thisPack> --start <thisLevel>`), and drops you back into the
editor when the game exits (`ESC`/`Q`). Only `level-N.txt` files can be
playtested — that's the pack format the game loads. Reachability isn't
auto-verified for custom packs, so `T` is how you feel-test them.

---

## Level packs & the file format

A **pack** is a directory of `level-N.txt` files (`N` = play order). The editor
reads/writes this human-editable format:

```
name: TRANSIT-01
theme: transit          # transit | firewall | core | undernet
phase: false            # polarity (FLIP) mechanic on/off
music: assets/music/music1.mp3
mover: 30 18 6 1 6 0 120 none   # tx ty w h dx dy period phase(none|blue|red)
zone: 60 0 40 24 assets/music/dungeon-flux.mp3   # tx ty w h tune
sky: 80 0 400 60                 # tx ty w h: open night sky (core theme)
glow: 240 21 20                  # tx ty radius: a moon that shines
---
..........#####.....
...P......#...#....X
###################
```

- Header lines are `key: value`; blank lines and `#` comments are ignored.
- `mover:` may repeat (up to 64).
- `zone:` gives a part of the level its own tune (up to 32; tiles; the first one that
  holds the player wins, everywhere else `music:` plays). The tune fades in after
  about a second and goes on where it was when you come back. The file name must not
  contain spaces. The editor keeps zones when it saves; edit them in a text editor.
- `sky:` (theme `core` only) opens the reactor shaft into a starry night while the
  player is inside the zone; `glow:` makes everything around a spot shine, and the
  sky behind it. Up to 32 of each.
- `boot:` turns the world into a freshly switched-on C64 while the player is inside:
  two colours, the border around it, and the portal is the blinking cursor.
- `arena: tx ty w h` (one per level): the boss sleeps until the player stands in this rectangle, then
  stays inside it. Without it the boss is awake from the start and has the whole level.
- One level holds up to 768 pickups, 240 enemies, 96 checkpoints, 32 pads and
  512 crumble tiles.
- A line that is exactly `---` ends the header; every line after it is a grid
  row, right-padded to the widest row. Width/height come from the rows.

**Grid legend** (the raw characters — identical to `leveldata.zig`):

```
. space  empty       # solid       = platform    D destructible
^ hazard             L laser       < conveyor-L  > conveyor-R
~ crumble            _ collapse    b gate-blue   r gate-red
V door-violet        A door-amber  v key-violet  a key-amber
Y roto-node          G roto-gate
o cube   e cell      h shield      k seeker      y roto
s strider  d drone   t turret      m mirror(blue)  M mirror(red)
w wall-crawler       W walker-heavy  z splitter   Z swarm
P player   X exit    C checkpoint  B boss        1-9 teleport pads
```

This same `levelfile.zig` parser loads packs into the game: run a whole pack
with `phaze --levels <dir>` (optionally `--start <N>`), or just press **`T`** in
the editor to playtest the level you're on — the edit → play loop, closed.

---

## Headless / dev modes

The editor renders headless and writes a 6× PNG you can inspect — the same
dev-loop trick the game uses. (tty text such as the palette names and key-hint
line is *not* captured in a PNG; everything else is.)

```sh
phaze-edit --export <idx> <file>    # dump a built-in level (0..4) to the text format
phaze-edit --new <WxH> <file>       # create a blank starter level
phaze-edit --check <file>           # validate + print a level's metadata
phaze-edit --selftest <file>        # headless logic checks (place/save/mover/resize/meta…)
phaze-edit --shot <file> <out.png> [frames] [tx ty] [keywords...]
phaze-edit --browseshot <dir> <out.png> [sel] [prompt:0|1|2|3]
```

`--shot` keywords (space-separated, any order): `preview` · `mover` · `meta` ·
`resize` · `help` · `note` (unsaved warning) · `pal` (palette focus) ·
`scroll` (pan each frame). Example:

```sh
phaze-edit --shot custom-levels/level-1.txt /tmp/out.png 30 35 18 preview
```

---

## How it works (design notes)

- **WYSIWYG for free:** the map is `level.Level.init` + `Level.render` into a
  `movy.Frame`. Tiles, movers, pads, pickups, portal and checkpoints all render
  exactly as in-game; the editor only overlays the player/boss/enemy markers,
  the cursor, and the mover envelopes.
- **Hybrid chrome:** the big pixel block-font (`card.zig`) draws the status bar,
  titles and dialog fields (screenshot-verifiable, neon); dense lists (the
  palette names, key hints, help) are crisp 1-cell tty text.
- **Two buffers:** movy keeps a `solid` buffer (you repaint it every frame) and
  a *persistent* `glow` buffer (neon trails + bloom). The editor clears the
  glow on movement so navigation stays crisp but settled views still bloom;
  full-screen overlays `@memset` both buffers for a clean slate.
- **Shared format:** `levelfile.zig` is the single definition of the on-disk
  format, used by the editor today and the `--levels` game loader tomorrow.

Built in a git worktree on the `level-editor` branch. Have fun making levels! ✨
