# PHAZE — RUN · GUN · FLIP

A neon block run'n'gun for the terminal, built on the
[movy](https://github.com/M64GitHub/movy) engine.

**Mario's bones, Turrican's arms, Tron's skin** — *run, gun, flip.* Everything — the world,
the runner, the enemies, the bullets, the explosions — is made of glowing
rectangles, because in a terminal, pixels *are* rectangles. The game leans
into it.

<img width="1363" height="615" alt="image" src="https://github.com/user-attachments/assets/57c0dfd4-d11a-42cc-9931-01f8257558b9" />


> Six neon sectors (the last a duality-core boss) and a **polarity-flip** combat
> mechanic — plus its own **WYSIWYG level editor** with one-key playtest. All in
> your terminal.

## Download

Grab the tarball for your system from the
**[Releases page](https://github.com/M64GitHub/PHAZE/releases)**:
`macos-arm64` (Apple Silicon), `macos-x86_64` (Intel Mac), `linux-x86_64`,
`linux-arm64`. Unpack and play:

```sh
tar xzf phaze-v*-macos-arm64.tgz
cd phaze-v*-macos-arm64
./phaze
```

The game, the level editor (`phaze-edit`), the soundtrack and the six sectors
as an editable level pack are all in the folder. Needs macOS 13+ or Linux
(glibc 2.28+) and a terminal of at least **110x38** cells.

On macOS the binaries aren't notarized: if macOS says it "cannot be verified",
run `xattr -dr com.apple.quarantine .` once inside the unpacked folder.

## Build from source

Requires zig 0.15.2 and a terminal of at least **110x38** cells — the
viewport adapts to your terminal width (up to 160 columns). Too small?
You get an animated resize gate with pulsing stretch-arrows and a live
size readout; the game continues the moment the window fits. The
[movy](https://github.com/M64GitHub/movy) engine is fetched automatically by
`zig build` (pinned by URL + hash in `build.zig.zon`) — nothing to install.

```sh
zig build run
```

On terminals speaking the kitty keyboard protocol (kitty, ghostty,
wezterm, foot, recent iTerm2) the game gets **real key press/release
events** — noticeably more precise platforming. Support is
**autodetected at startup** (the `CSI ? u` + Device Attributes
handshake); the title screen shows an indicator when it's active.
`--kitty` forces it on, `--no-kitty` forces the legacy hold-window
input.

## Controls

| action  | keys                  |
| ------- | --------------------- |
| move    | `<-` `->` or `A` `D`  |
| jump    | `^` / `W` / `K`       |
| fire    | `SPACE` / `J`         |
| weapon  | `1`-`5` or `TAB`      |
| flip    | `F` (polarity, FIREWALL) |
| shield  | `v` / `S` (raise energy flare) |
| pause   | `P`                   |
| restart | `R`                   |
| music   | `M` (background track) |
| sfx     | `X` (sound effects)   |
| quit    | `ESC` / `Q`           |
| perf    | `F1` (timing overlay) |

Movement has coyote time and jump buffering. By default keys use
hold-windows tuned for terminal autorepeat (legacy terminals report no
key releases); with `--kitty` the game gets exact press/release events
instead.

## The Living Grid

The world is energy-reactive. Every landing, shot, kill and pickup stamps
energy into nearby tiles and launches pulse rings that travel through the
geometry — the grid literally lights up under your feet and around your
fights. Enemies and destructible blocks **derez** into their own pixels;
part of every kill rains down as data shards that home back to you.

<img width="1363" height="611" alt="Screenshot 2026-06-15 at 22 06 27" src="https://github.com/user-attachments/assets/fbb15cd0-b75f-4f12-9278-e4bd7b49891b" />

## Difficulty

Pick **EASY**, **NORMAL** or **HARD** on the title screen (`^`/`v` to
choose, `SPACE` to run), or from the command line: `--difficulty hard`
(`-d hard`). NORMAL is the tuning the game shipped with; EASY adds lives, a
longer mercy-invuln after a hit, and a gentler boss; HARD tanks up the
enemies and boss, makes the boss meaner, and leaves you fewer lives. The
current difficulty is shown in the HUD.

## Shield

A defensive pickup. Grab the bright **green 2×2** blocks — each is a
**10-second** shield and they **stack** (the HUD shows a green `SHIELD xN`
count). Tap **`v`/`S`** to raise a green energy flare that **blocks all
damage** while it's up; a bar (top-left) drains the active shield, and when
it empties the next stacked shield auto-continues. Tap down again to drop
the flare and bank the rest. In a game where almost everything is a one-hit
kill, it's your panic button.

## Arsenal

- **PULSE** — rapid cyan bolts, infinite ammo. Breaks one violet block
  per hit.
- **DISC** — thrown light disc, infinite: flies out, pierces everything,
  returns to your hand. One out at a time — catch it to throw again.
- **RAIL** — consumes one cell: an instant white-hot beam across the
  screen that vaporizes every hostile and destructible block in its path.
  Cells come from the violet diamond pickups AND from combat: every 12
  collected derez shards charge one cell (progress bar under the cell
  slots, top right). Firing with no cells blinks the slots red.
- **SEEKER** — homing darts that curve to the nearest target in *any*
  direction (so they reach airborne enemies and the boss). **Collected**
  from a glowing pickup in FIREWALL-02. Weapon slot `4`.
- **ROTO** — a planted sweeping beam (Turrican-style): hold fire to root
  in place, `←`/`→` aim the beam through the upper arc, a meter drains
  (~4s) then recharges. You can't move while beaming — pick your moment.
  **Collected** at the boss arena. Weapon slot `5`.

New weapons start **locked**; grab the animated pickup to unlock (it
auto-equips). `1`–`5` select, `TAB` cycles unlocked weapons.

Plus the classics: **stomp** orange enemies (not the spiky drones),
collect data gems, light the mid-level checkpoint, reach the portal.

<img width="1366" height="623" alt="Screenshot 2026-06-15 at 22 11 22" src="https://github.com/user-attachments/assets/ce0c74b4-1125-4ad3-b858-5104ebda7998" />

## Sectors

The game runs as a sequence of sectors; clearing a portal advances to the
next.

- **TRANSIT-01** — the original TRON grid: striders, drones, turrets,
  destructible walls, the Living Grid.
- **FIREWALL-02** — the **polarity** sector. You have a phase, **BLUE** or
  **RED**; `F` flips it, swapping the whole screen between a cool and a hot
  palette. One rule governs everything:

  > **Same phase = intangible & safe. Opposite phase = solid & dangerous.**

  So your-color blocks are passable (drawn as ghost wireframes) while
  opposite-color blocks are solid walls/platforms; opposite-color turret
  bolts hurt you, but **matching their phase lets the bolt pass through and
  charges your rail**. Read it by brightness: filled/bright = interacting
  with you now; dim/hollow = passive now. The walls here are taller than
  your jump — you *must* phase through, not over.
- **QUEST-03** — keys & locked doors: hunt the **violet** and **amber** keys to
  open the matching doors barring the route to the portal — with the polarity
  flip still in play.
- **CORE-04** — the **ascent**: a vertical climb through a magenta, no-phase
  core of moving platforms and drop-through gaps.
- **UNDERNET-05** — the deep green data-sprawl, and the biggest sector yet: a
  tall vertical **labyrinth** of walled quadrants. New mechanics land here —
  **teleport pads** (paired two-way portals), the **ROTO gate** (plant the ROTO
  beam on a node to unlock its barriers), and a **health bar** (a few hits to
  spend, not the usual one-shot death) — plus new foes (crawlers, heavies,
  splitters).
- **DUALITY-CORE** — the polarity boss: a light-block construct that
  **morphs** between forms (dissolving and reassembling), its core flipping
  phase on a timer. You can only damage the core while you're the
  **opposite** phase to it — which is exactly when its bolts are deadly. So
  you flip constantly: same-phase to soak a barrage (and charge rail),
  opposite-phase to unload. At low HP it **splits into two locked cores**,
  one blue and one red — the duality made literal. And it **slams into
  the floor** periodically (telegraph → dive → grounded), sitting exposed
  and damageable by *any* phase for ~2.5s — your big window to unload rail.
  Reach it in the air with SEEKER darts (collected in FIREWALL) or the
  planted ROTO beam (collected here in the arena).

<img width="1356" height="606" alt="Screenshot 2026-06-15 at 22 12 56" src="https://github.com/user-attachments/assets/d5755fc3-bcc0-4b85-b772-9376f61266f3" />


## Enemies

- **STRIDER** — patrols platform edges. Stomp it or shoot it.
- **DRONE** — hovering diamond; blinks angrily, then dives at you. Do not
  touch. Shoot it.
- **TURRET** — armored cannon; glows while charging, then fires an aimed
  3-bolt volley. Stomp it twice or unload on it.
- **WALL-CRAWLER** — clings to any surface — floor, ceiling or wall — and
  patrols it, reversing at the ends.
- **WALKER-HEAVY** — a wide, armored strider: takes two stomps (or a rail) and
  sheds shards when it breaks.
- **SPLITTER** — bursts into two smaller, faster minis when killed.
- **SWARM** — a cloud of fragile, dive-bombing wisps; sweep them with the planted
  ROTO beam. You meet them guarding a sector's exit. 😈

## Audio

Music (an MP3) plus synthesized sound effects, via
[miniaudio](https://miniaud.io) — a single vendored public-domain header.
On macOS it uses **CoreAudio**, a system framework, so there is **nothing
to `brew install`** (no SDL2, no FFmpeg, no SID). `M` mutes in-game,
`--mute` starts silent, and `-Daudio=false` builds with no audio code and
no frameworks linked at all (back to fully dependency-free).

All the SFX are **procedurally synthesized** (square/PWM/saw/noise + sweeps,
tuned to **D minor** and grounded by a shared low-D drone for a dark, mystic
chiptune flavor that matches the neon-dark visuals), generated into
`assets/sounds/` by:

```sh
zig-out/bin/phaze --gen-sfx            # (re)write the 22 SFX WAVs
zig-out/bin/phaze --audio-test         # init engine, play a few, exit
```

Music lives in `assets/music/`. To use your own track, drop in an MP3 and
point `MUSIC_PATH` in `src/main.zig` at it.

## Dev tools

The game runs headless for development — no tty needed:

```sh
zig-out/bin/phaze --bench 1200              # timing (0.08 ms/frame ReleaseFast)
zig-out/bin/phaze --shot 300 out.png        # demo bot plays 300 frames, screenshot
zig-out/bin/phaze --shot 120 out.png 330    # same, spawn at x=330 px
zig-out/bin/phaze --title-shot 220 out.png  # title screen
zig-out/bin/phaze --map out.png 1           # whole level in one image (index)
zig-out/bin/phaze --levelshot 2 250 out.png # bot plays level 2, frame 250
zig-out/bin/phaze --gen-sfx                 # regenerate sound effects
```

Playtest shortcuts: `zig build run -- --start 2` drops you straight into
a sector, and **`N`** skips to the next sector in-game.

Screenshots are rendered 6x nearest-neighbor from the real framebuffer.

## How the renderer works

Two layers over a 150x74 logical framebuffer (movy half-blocks = 2 pixels
per terminal cell):

- **solid** — opaque world colors, fully repainted each frame.
- **glow** — additive light that *persists*: each frame it is blurred and
  decayed, then new emissions are added. Trails, bloom and phosphor decay
  fall out of this for free.

Composite = `clamp(solid + glow)` -> vignette -> scanlines -> flash ->
tint, then quantized into a movy `RenderSurface`. Palette discipline is
strict: friendly is cyan/white, hostile is orange, the world is deep
teal — so every color on screen carries gameplay information.

All tuning constants live in `src/config.zig`.

Performance notes: the simulation + FX cost ~0.08 ms/frame; the real
budget goes to the terminal emulator consuming the ANSI stream. The
output path is built around that reality:

- **Dirty-row encoding** (movy's `DiffOutput`): only rows that changed since
  the previous frame are emitted (absolute cursor addressing per row), and
  colors already active are never re-sent. Background animations run on
  stepped clocks so visually-static rows are byte-identical.
- **Writer thread**: the blocking `write()` lives on its own thread with a
  latest-wins mailbox. If the emulator stalls (it does, e.g. while
  processing keystrokes), the game drops that terminal frame instead of
  freezing the simulation.
- Frames pace against an absolute deadline; impact hit-stops are 1–3
  frames (`HITSTOP_*` in config, 0 disables).

The `F1` overlay shows it live: `upd` (simulation), `gfx`
(render+composite), `enc` (ANSI encoding), `w` (last terminal write
duration — emulator-controlled), `dr` (terminal frames dropped), `rows`
(rows emitted last frame).

## Make your own levels

PHAZE ships with its own neon **WYSIWYG level editor**, `phaze-edit` — built on
the same engine, so the map you draw is rendered by the *actual game renderer*:
what you place is exactly what you play.

<img width="1311" height="614" alt="Screenshot 2026-06-15 at 22 36 55" src="https://github.com/user-attachments/assets/d5e40c42-e04f-4804-b0d8-2fe5dc96fa2a" />  
(load / save / delete levels)

<p></p>


<img width="1363" height="618" alt="Screenshot 2026-06-15 at 22 36 33" src="https://github.com/user-attachments/assets/ee52c9cf-bae4-4a2e-aad2-c09263bf3dfc" />  
(edit levels)

<br/>

```sh
zig build edit                             # open the editor on ./custom-levels
zig-out/bin/phaze --export-levels mypack   # dump the built-in levels to remix
zig-out/bin/phaze --levels mypack          # play a folder of level-N.txt files
```

Paint tiles, hazards, phase/ROTO gates, pickups, enemies, teleport pads and
moving platforms from a palette; set each level's theme / polarity / music; then
press **`T`** to playtest right there — it launches the game on the level you're
editing and drops you back when you're done. Full guide: **[EDITOR.md](EDITOR.md)**.

Start from a blank canvas, or **`--export-levels`** to crack open the shipped
sectors and remix them.

## Roadmap

- **Chapter 2** — new sectors, a recurring boss, a final ascent
- more enemies and set-pieces
- a **FLOW / momentum** meter for run'n'gun pacing
- **community levels** — share `level-N.txt` packs built in the editor
- a true **audio-reactive grid** (a live output-level tap)

## Credits

PHAZE is an experiment in **agentic engineering** — a game built almost entirely
by AI under human direction, and a small bet that this is a genuinely good way to
make things.

The vision, the design calls, the level-craft, the endless playtesting and every
final *"yes — that feels right"* are **m64's**. The execution — engine work, game
code, the procedural sound effects, and the in-repo level editor — was written by
**Claude** (Anthropic's **Opus 4.8**, **Fable 5** and **Opus 5.5**, driven
through **Claude Code**). The soundtrack was composed with **[Suno AI](https://suno.com/)**. Every
machine here worked from m64's prompts, notes and feedback.

It isn't "an AI made a game," and it isn't "a human typed it all by hand." It's a
real human ↔ AI collaboration: a person bringing taste, intent and judgment; the
AI bringing execution at speed — iterating screenshot by screenshot, commit by
commit, until it *felt* right. PHAZE is what came out of that loop.

| role | by |
|------|----|
| **Direction · design · playtesting** | m64 |
| **Code & level editor** | Claude Code — Opus 4.8 · Fable 5 · Opus 5.5 |
| **Music** | [Suno AI](https://suno.com/), directed by m64 |
| **Sound effects** | procedurally synthesized in-engine |
| **Engine** | [movy](https://github.com/M64GitHub/movy) |

## License

Code: [MIT](LICENSE) © 2026 m64.
Music: © 2026 m64 (m64_overdrive), made with Suno. Not covered by the MIT license.

---

Built with 💜 and [movy](https://github.com/M64GitHub/movy) and [Zig](https://ziglang.org).
