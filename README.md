# PHAZE — RUN · GUN · FLIP

**A neon run'n'gun for your terminal — where you fight in two phases.**

<img src="docs/img/hero-phaze-roto.jpg" alt="The ROTO beam takes three at once, right above the PHAZE letters" width="100%">





https://github.com/user-attachments/assets/bd4e1be6-84db-458b-a71d-a99c1770ccf0






**Mario's bones, Turrican's arms, Tron's skin.** Six big glowing sectors, five
weapons, a boss that splits in two, 19 tunes, and one button that flips the whole
world between **BLUE** and **RED**. Everything is made of glowing rectangles, because
in a terminal, pixels *are* rectangles. It comes with its own level editor,
too.

**[⬇ Download for macOS / Linux](https://github.com/M64GitHub/PHAZE/releases)** ·
built on the [movy](https://github.com/M64GitHub/movy) engine

🎬 **[Watch the whole soundtrack](https://youtu.be/9I5zzZZLchA)**: 51 minutes, all 19 tunes, one run from
the title screen to the boss.

---

## New in 1.1: the world gets big

The sectors of 1.0 were samplers. They are all still in there, tile by tile, and have
grown into worlds around them:

| sector | 1.0 | 1.1 |
| --- | --- | --- |
| **TRANSIT-01** | 130 x 24 tiles | **1372 x 63** |
| **FIREWALL-02** | 240 x 14 | **2066 x 60** |
| **QUEST-03** | 400 x 24 | **1639 x 88** |
| **CORE-04** | 130 x 30 | **2008 x 93** |
| **UNDERNET-05** | 600 x 120 | same size, **completely furnished** |
| **DUALITY-CORE** | 130 x 14 | **392 x 60**: the boss has a way in now |

- **All 19 tunes** of the soundtrack are in the game. Districts have their own music: it
  fades in when you stay, and goes on where it was when you come back.
- **The boss sleeps** until you arrive, and lasts about as long as its tune.
- **Bugs of 1.0 fixed:** enemies that never spawned, lifts that lost their riders, two jump
  heights, and more. Everything is in the [CHANGELOG](CHANGELOG.md).
- A handful of secrets. One of them would fit into 64 kilobytes.

<img src="docs/img/heart-flip.jpg" alt="The heart: a small blue one, and after a flip a big golden one around it" width="100%">

*On the way to the boss hangs a heart. Every flip is a beat.*

---

## Two phases — that's the name

You are always in one of two **phases**: **BLUE** or **RED**. Press **`F`** to
flip. The whole screen swaps its colors, and the world changes with it:

<img src="docs/img/phases-blue-red.jpg" alt="The same corridor in BLUE phase (left) and RED phase (right)" width="100%">

*The same corridor in FIREWALL-02: BLUE phase (left), RED phase (right). The HUD
shows your phase top-left.*

One rule governs everything:

> ### Same phase = you pass through it, it can't hurt you.
> ### Opposite phase = it's solid, and it's deadly.

What that means while you play:

- **Phase gates** of your color are ghostly outlines you walk straight
  through. Gates of the other color are solid walls, taller than your jump.
  You don't go over them, you **flip** through them.
- **Enemy bolts** of your phase pass through you harmlessly and **charge your
  RAIL**. Bolts of the other phase hurt.
- **The boss** can only be damaged while you're the **opposite** phase to its
  core, which is exactly when its bolts can hit you. So you flip constantly:
  match it to soak a barrage, flip back to strike.

Tip: read the screen by **brightness**, not by color. Bright and filled means it
interacts with you right now; dim and hollow means it doesn't. The palette swap
scrambles the hues on purpose.

Phases are in play in **FIREWALL-02**, **QUEST-03** and the **DUALITY-CORE**
boss. The other sectors (like the magenta CORE-04) have no phases.

## How to play — in 30 seconds

1. **Run and jump** to the exit **portal** in each of the six sectors. No way on? **Flip**
   and look again.
2. **Shoot** everything orange. **Stomp** the walkers by landing on them (not
   the spiky drones).
3. **Flip** (`F`) to pass phase gates and to survive bolts and the boss.
4. **Shield** (`↓`/`S`) when it gets hot: a green flare that blocks all damage.
5. **Collect** new weapons, cubes and shield charges along the way; light the
   **checkpoints** so a death doesn't send you back to the start.

Beat the boss and the system is clear:

<img src="docs/img/system-clear.jpg" alt="SYSTEM CLEAR with the final score" width="60%">

## Download & play

Grab the tarball for your system from the
**[Releases page](https://github.com/M64GitHub/PHAZE/releases)**:
`macos-arm64` (Apple Silicon), `macos-x86_64` (Intel Mac), `linux-x86_64`,
`linux-arm64`. Unpack and play:

```sh
tar xzf phaze-v*-macos-arm64.tgz
cd phaze-v*-macos-arm64
./phaze
```

The folder holds the game, the level editor (`phaze-edit`), the soundtrack and
the six sectors as an editable level pack. Needs macOS 13+ or Linux (glibc
2.28+) and a terminal of at least **110x38** cells; too small, and the game
waits with an animated resize gate until the window fits.

On macOS the binaries aren't notarized: if macOS says it "cannot be verified",
run `xattr -dr com.apple.quarantine .` once inside the unpacked folder.

**Best in a terminal with the kitty keyboard protocol** (kitty, ghostty,
wezterm, foot, recent iTerm2): it gets real key press/release events, for much
tighter platforming. Support is autodetected; the title screen shows when it's
active.

## Controls

| action           | keys                              |
| ---------------- | --------------------------------- |
| move             | `←` `→` or `A` `D`                |
| jump             | `↑` / `W` / `K`                   |
| fire             | `SPACE` / `J`                     |
| **flip phase**   | **`F`**                           |
| shield           | `↓` / `S` (toggle the energy flare) |
| pick weapon      | `1`–`5`, or `TAB` to cycle        |
| aim the ROTO     | `←` `→` while firing it           |
| pause            | `P`                               |
| restart          | `R`                               |
| music / sfx      | `M` / `X`                         |
| quit             | `ESC` / `Q`                       |

Difficulty: **EASY**, **NORMAL** or **HARD**, picked on the title screen or with
`-d hard`. EASY gives more lives and a gentler boss; HARD gives tougher enemies
and fewer lives.

## Arsenal

You start with **PULSE**, **DISC** and **RAIL**. **SEEKER** and **ROTO** are
glowing pickups out in the sectors: grab one to unlock it (it auto-equips).
Small violet blocks with a dot are **crates**: shoot them.

- **PULSE** (`1`) — rapid cyan bolts, infinite ammo. Breaks one violet block
  per hit.
- **DISC** (`2`) — a thrown light disc that pierces everything and flies back
  to your hand. Catch it to throw again.

<table>
<tr>
<td width="50%"><img src="docs/img/weapon-rail.jpg" alt="RAIL beam"></td>
<td><b>RAIL</b> (<code>3</code>) — an instant white-hot beam across the screen
that vaporizes every enemy and block in its path. Each shot uses one
<b>cell</b>: from violet diamond pickups, from soaking same-phase bolts, and
from the data shards every kill rains down.</td>
</tr>
<tr>
<td><img src="docs/img/weapon-seeker.jpg" alt="SEEKER darts"></td>
<td><b>SEEKER</b> (<code>4</code>) — homing darts that curve to the nearest target
in any direction, so they reach flying enemies and the boss. Found in
FIREWALL-02.</td>
</tr>
<tr>
<td><img src="docs/img/weapon-roto.jpg" alt="ROTO beam sweeping a swarm"></td>
<td><b>ROTO</b> (<code>5</code>) — a planted, sweeping beam. Hold fire to root in
place, steer it through the upper arc with <code>←</code> <code>→</code>. It
pierces everything on the ray, while a meter drains and recharges. You can't move
while beaming, so pick your moment. It's also the key to the <b>ROTO gates</b>.</td>
</tr>
<tr>
<td><img src="docs/img/weapon-shield.jpg" alt="Shielded player under the boss barrage"></td>
<td><b>SHIELD</b> (<code>↓</code>/<code>S</code>) — grab the bright green 2×2
blocks: each is a 10-second shield, and they stack. Raise the flare and
<b>nothing</b> hurts you (here: the boss's whole barrage). Drop it to bank the
rest. In a game where most hits kill, it's your panic button.</td>
</tr>
</table>

## Six sectors

<table>
<tr>
<td width="50%"><img src="docs/img/sector-transit.jpg" alt="TRANSIT-01: an old acquaintance made of crates"><br>
<b>TRANSIT-01</b> — the original grid, now seven districts of it: trams, belts, a
lift shaft, and an old acquaintance made of crates.</td>
<td><img src="docs/img/sector-firewall.jpg" alt="FIREWALL-02: the PHAZE BRIDGE"><br>
<b>FIREWALL-02</b> — the phase sector. Walk over the <b>PHAZE BRIDGE</b>, whose arcs
swap whenever you flip, and grab the SEEKER and the ROTO.</td>
</tr>
<tr>
<td><img src="docs/img/sector-quest.jpg" alt="QUEST-03: climbing through a floppy disk"><br>
<b>QUEST-03</b> — a vault built like the inside of a disk drive. Two keys, a wheel you
cross four times, and a floppy you climb by turning it. A flip turns everything round.</td>
<td><img src="docs/img/sector-core.jpg" alt="CORE-04: a balloon carries you into the night sky"><br>
<b>CORE-04</b> — the ascent: up through a magenta tower, out onto the roof, and then
into the night. Yes, that is a balloon.</td>
</tr>
<tr>
<td><img src="docs/img/sector-undernet.jpg" alt="UNDERNET-05: running along the keyboard"><br>
<b>UNDERNET-05</b> — the memory of a computer that is still switched on: a sound chip cut
open, the maze that <code>10 PRINT</code> prints, a turbo tape, and the whole keyboard.</td>
<td><img src="docs/img/sector-boss.jpg" alt="DUALITY-CORE"><br>
<b>DUALITY-CORE</b> — follow the heartbeat to the boss. It morphs, flips its phase, slams
the floor, and at low HP splits into a blue and a red core.</td>
</tr>
</table>

<img src="docs/img/sector-undernet-ready.jpg" alt="A blue screen that says READY." width="60%">

*Some places look like home.*

## The Living Grid

The world reacts to you. Every landing, shot, kill and pickup stamps energy into
nearby tiles and sends pulse rings through the geometry, so the grid lights up
under your feet and around your fights. Enemies and blocks **derez** into their
own pixels, and part of every kill rains down as data shards that home back to
you.

<img width="1363" height="611" alt="The Living Grid lighting up" src="https://github.com/user-attachments/assets/fbb15cd0-b75f-4f12-9278-e4bd7b49891b" />

## Enemies

- **STRIDER** — patrols platform edges. Stomp it or shoot it.
- **DRONE** — hovering diamond; blinks, then dives at you. Don't touch it.
- **TURRET** — armored cannon; glows while charging, then fires a 3-bolt volley.
- **WALL-CRAWLER** — clings to floors, ceilings and walls.
- **WALKER-HEAVY** — a wide, armored strider: two stomps (or a rail).
- **SPLITTER** — bursts into two smaller, faster minis.
- **MIRROR** — a phased sentinel: only the opposite phase can hurt it.
- **SWARM** — a cloud of dive-bombing wisps. Sweep them with the ROTO.

## Make your own levels

PHAZE ships with its own neon **WYSIWYG level editor**, `phaze-edit`. It's built
on the same engine, so the map you draw is rendered by the actual game renderer:
what you place is exactly what you play.

<img width="1311" height="614" alt="phaze-edit level browser" src="https://github.com/user-attachments/assets/d5e40c42-e04f-4804-b0d8-2fe5dc96fa2a" />

<img width="1363" height="618" alt="phaze-edit editing a level" src="https://github.com/user-attachments/assets/ee52c9cf-bae4-4a2e-aad2-c09263bf3dfc" />

```sh
./phaze-edit                       # open the editor on ./custom-levels
./phaze-edit levels                # remix the six built-in sectors
./phaze --levels custom-levels     # play a folder of level-N.txt files
```

Paint tiles, hazards, phase and ROTO gates, pickups, enemies, teleport pads and
moving platforms from a palette; set each level's theme, phase and music; then
press **`T`** to playtest right there. In a text editor a level can also get music
zones, a night sky, moons, a blue screen and a sleeping boss. Full guide: **[EDITOR.md](EDITOR.md)**.

## Build from source

Requires [zig 0.15.2](https://ziglang.org). The movy engine is fetched
automatically by `zig build` (pinned by URL + hash in `build.zig.zon`).

```sh
zig build run                    # build + play
zig build run -- --start 3       # jump straight to a sector (1-6)
zig build edit                   # build + open the level editor
zig build -Daudio=false          # no audio code, no frameworks linked
```

<details>
<summary><b>Audio</b></summary>

Music (MP3) plus synthesized sound effects, via
[miniaudio](https://miniaud.io), a single vendored public-domain header. On
macOS it uses CoreAudio, a system framework, so there's nothing to install.
`M` toggles the music, `--mute` starts silent.

All sound effects are **procedurally synthesized** (square/PWM/saw/noise and
sweeps, tuned to D minor over a shared low-D drone) into `assets/sounds/` by
`zig-out/bin/phaze --gen-sfx`. `phaze --audio-test` checks that audio works and
where the assets are found.

</details>

<details>
<summary><b>Dev tools</b></summary>

The game runs headless for development, with no tty needed:

```sh
zig-out/bin/phaze --shot 300 out.png        # demo bot plays 300 frames, screenshot
zig-out/bin/phaze --levelshot 2 250 out.png # bot plays sector index 2, frame 250
zig-out/bin/phaze --title-shot 220 out.png  # title screen
zig-out/bin/phaze --map out.png 1           # a whole level in one image
zig-out/bin/phaze --bench 1200              # sim timing (~0.08 ms/frame)
zig-out/bin/phaze --export-video DIR 1500   # record title + bot play as PNG frames
python3 tools/teaser.py all                 # render the 60 s teaser video
python3 tools/reach.py                      # quick reachability model for small levels
python3 tools/import_level.py level-3.txt   # make a level file a built-in sector
```

In-game, **`N`** skips to the next sector and **`F1`** shows the timing overlay.
Releases are built with `tools/release.sh` (see [RELEASING.md](RELEASING.md)).

</details>

<details>
<summary><b>How the renderer works</b></summary>

Two layers over a 150x74 logical framebuffer (movy half-blocks = 2 pixels per
terminal cell):

- **solid** — opaque world colors, fully repainted each frame.
- **glow** — additive light that *persists*: each frame it is blurred and
  decayed, then new emissions are added. Trails, bloom and phosphor decay fall
  out of this for free.

Composite = `clamp(solid + glow)` → vignette → scanlines → warmth (the phase
palette swap) → flash, then quantized into a movy `RenderSurface`. Palette
discipline is strict: friendly is cyan/white, hostile is orange, the world is
deep teal, so every color on screen carries gameplay information.

The simulation costs ~0.08 ms/frame; the real budget is the terminal emulator
consuming the ANSI stream. So only rows that changed are emitted, animations
run on stepped clocks (static rows stay byte-identical), and the blocking
`write()` lives on its own thread: if the terminal stalls, the game drops that
frame instead of freezing. The `F1` overlay shows it live.

</details>

## Roadmap

- ~~more and bigger sectors~~ — that's 1.1!
- a local **high score**, shown on the title and the victory screen
- **community levels** — share `level-N.txt` packs built in the editor
- more enemies, set-pieces and a recurring boss

## Credits

PHAZE is an experiment in **agentic engineering**: a game built almost entirely
by AI under human direction, and a small bet that this is a genuinely good way to
make things.

The vision, the design calls, the level-craft, the endless playtesting and every
final *"yes — that feels right"* are **m64's**. The execution (engine work, game
code, the procedural sound effects, the level editor, the release tooling and
the teaser) was written by **Claude** (Anthropic's **Opus 4.8**, **Fable 5**,
**Opus 5.5** and **Opus 5.6**, driven through **Claude Code**). The soundtrack was composed with
**[Suno](https://suno.com/)**. Every machine here worked from m64's prompts,
notes and feedback.

| role | by |
|------|----|
| **Direction · design · playtesting** | m64 |
| **Code, level editor, tooling** | Claude Code — Opus 4.8 · Fable 5 · Opus 5.5 · Opus 5.6 |
| **Music** | m64 (m64_overdrive), made with [Suno](https://suno.com/) |
| **Sound effects** | procedurally synthesized in-engine |
| **Engine** | [movy](https://github.com/M64GitHub/movy) |

## License

Code: [MIT](LICENSE) © 2026 m64.
Music: © 2026 m64 (m64_overdrive), made with Suno. Not covered by the MIT license.

---

Built with 💜, [movy](https://github.com/M64GitHub/movy) and [Zig](https://ziglang.org).
