# Changelog

All notable changes to S.M.B. — SUPER MEGA BLASTER. The **Learned**
sections are the point: findings worth more than the code.

## [1.1.0] — UNRELEASED (draft)

**The world gets big.** The sectors of 1.0.0 were samplers. They keep every room
they had, and grow around them: new districts, new secrets, all 19 tunes.

### Added
- **TRANSIT-01, extended:** 1372 x 63 tiles (was 130 x 24), seven districts
  between the original rooms, 29 checkpoints, two new secrets.
- **FIREWALL-02, extended:** 2066 x 60 tiles (was 240 x 14), 41 checkpoints. The Phaze
  Bridge, and a door at the back that somebody left open.
- **QUEST-03, extended:** 1639 x 88 tiles (was 400 x 24), 63 checkpoints. A vault built like
  the inside of a disk drive, with a wheel in the middle that you cross four times. A flip
  turns everything round by one notch. Keys, doors, a night train, a getaway truck.
- **CORE-04, extended:** 2008 x 93 tiles (was 130 x 30), 50 checkpoints. Up through the
  tower, out onto the roof and into the night, and somewhere under the moon a room with
  a maker's mark.
- **UNDERNET-05, furnished:** the same 600 x 120 labyrinth, but now it is the memory of a
  computer that is still switched on: a sound chip cut open, 10 PRINT in big letters and the
  maze they print, a turbo tape, the whole keyboard, and READY. Every pickup can be reached
  (54 of 89 could not), 92 enemies that all have room to walk, 18 checkpoints.
- **DUALITY-CORE has a way in, HEARTBEAT:** 392 x 60 tiles (was 130 x 14). The ground is the
  ECG of the machine, five beats remember the five sectors, a heart beats with every flip,
  and the arena of 1.0 waits below, tile by tile the same.
- **Music zones:** a district can have its own tune. It fades in when you stay
  there, and a tune you come back to goes on where it was. In level files:
  `zone: tx ty w h assets/music/<tune>.mp3`. Packs without zones play as before;
  the editor keeps zones, it cannot edit them yet.
- **The night sky:** a CORE sector can lead out into the open: stars in three depths,
  shooting stars, moons that shine (`sky:` and `glow:` in level files).
- **READY.** A part of a sector can be the C64's power-up screen: light blue on blue, with
  the border, and the portal is the cursor (`boot:` in level files).
- **The boss sleeps** until you come in, a cloud of blocks that breathes, and stays in its arena
  (`arena:` in level files; without the line it is awake from the start, as before). Stand above
  it and the camera looks down.
- **All 19 tunes** of the soundtrack are in the game (was 7).
- **Room for big sectors:** 768 pickups, 240 enemies, 96 checkpoints, 32 pads,
  64 movers, 512 crumble tiles. `Level.dropped` counts what still does not fit.
- The title screen's last line takes turns: movy, the makers, the motto, the keyboard.

### Changed
- **DUALITY-CORE has three times the health.** With the DISC fixed, a good player still beat it in
  10 seconds; at the end of a long way the fight should last about as long as its tune.

### Fixed
- **UNDERNET-05 was missing 43 of its 75 enemies.** Only 32 fitted, the rest
  never spawned: everything below row 38 was empty.
- **Fast lifts lost their riders.** Who stood still on a lift going up sank into it, a fraction of
  a pixel per frame, and fell through after about ten; on a diagonal ride one slid off to the side.
  A rider now stands exactly on the deck, and a shoulder under a ledge is pushed aside.
- **Jumps have one height.** They rose 19 or 20 px depending on the frame, so a
  4-tile wall (TRANSIT's crates) could be jumped 2 times out of 3. Now 19 px,
  3 tiles, always (`P_JUMP_V` -616 -> -611).
- **The DISC hit the boss on every frame inside it:** one throw took it from full
  health past the split. It now waits for the hit flash, as with enemies (8 HP a throw).
- **A splitter's minis never walked:** they spawned 2 px above the ground, where
  the edge check turns them around at every step.
- **QUEST-03 could lock you out:** its one-way bridge never came back, so dying between
  it and the next checkpoint left only pits ahead. Bridges stand again after a respawn.
- **UNDERNET-05 could lock you in:** who fell through the gap at the bottom of the spine
  without the violet key found a checkpoint and no way out. The gap has a violet lid now.
- Title screen: "[ ov.kitty keyboard ..." is "[ kitty keyboard ..." again.

### Learned
73. **A full pool must say so.** `if (n >= len) return` hid 43 enemies in a public
    release. Count what is dropped, and check it is 0 for every shipped sector.
74. **Standing still is not a fixed state.** Gravity kept adding sub-pixels between
    two floor hits, so the same jump had two heights. Test a jump on every frame of
    the cycle, not once.
75. **Everything that pierces needs a hit gate,** on every kind of target.
76. **Spawn walkers with their feet on the ground:** the edge check looks right
    below them, and in the air every step is an edge.
77. **A clever bot hides bugs.** It hopped whenever a lift began to swallow it, and never said so.
    The author stood still like a human, and fell. Test the lazy way, too.
78. **A good player is the best test.** All these bugs surfaced while a bot learned to
    clear the game honestly and a designer built rooms for it.

## [1.0.0] — 2026-12-12 — PUBLIC RELEASE

**PHAZE v1.0.0** — the first public release: six sectors, five weapons, the
polarity flip, the DUALITY-CORE boss, the phaze-edit level editor, downloads
for macOS (arm64/x86_64) and Linux (x86_64/arm64), and a 60 s teaser.

- README reworked (two phases up front, 30-second how-to, arsenal + sector
  galleries, the teaser embedded); `build.zig.zon` version 1.0.0.
- From here, release tags (`v1.0.0`, ...) are the public version numbers; the
  `[0.x.0]` entries below are the development log that led here.

## [0.34.0] — 2026-12-12

**Teaser video.** A 60 s 1080p60 trailer, rendered by the game itself.

### Added
- **`tools/teaser.py`** — scenes (sector, spawn, bot style, length) rendered by
  `--export-video`, laid end to end; the SFX cue sheets mixed over one music bed
  (musicB) in pure Python with a soft limiter; ffmpeg -> `teaser/teaser.mp4`.
  `sheet N` makes a 3x4 contact sheet of a scene for quick review.
- **`--export-video` scene flags:** `--at X Y`, `--bot run|phase|arsenal|roto|boss`,
  `--warmup N`, `--unlock`. The bots (`sceneBotInput`) plant + sweep the ROTO,
  flip on a beat, cycle the arsenal with rail kept charged, and fight the boss
  (starts at 35 %, fragile cores, flips whenever a live core is immune) so the
  kill + SYSTEM CLEAR land inside the scene.
- **The bot looks before it leaps** (`smartMove`): it copies the player and
  simulates "run a bit, then brake" and "jump now / in k frames" ~1.2 s ahead,
  only commits to a plan that avoids hazards and pits and lands on ground, steers
  in the air to land on the platform, and uses coyote frames. No more pit-dives.
  (Moving platforms aren't simulated: scenes cut around mover gaps.)
- **Boss scene:** shield flare kept up, the planted ROTO beam tracks the boss and
  its split cores, flipping phase whenever the target is immune; seeker strafes
  between bursts. `--no-card` hides the sector card on repeat shots; a spawn
  snaps the camera (no pan from the level start).

### Learned
70. **The view is only ~26 tiles wide.** A scene spawn must put the action
    within ~13 tiles of the player, or it happens (and dies) off-camera.
72. **Plan only the next move.** A lookahead that keeps running after landing
    rejects every jump because some later pit kills it; the bot froze at the
    spawn. Each plan lets go after its run or landing. Coyote time is part of
    the plan too: the sim may "jump" a frame after the edge, so the airborne
    branch must be allowed to jump.
71. **Warmup eats set-pieces:** a swarm that engages at once is dead before
    recording starts. Warm up only where nothing is waiting for the player.

## [0.33.0] — 2026-12-12

**Release packaging.** PHAZE ships as downloadable tarballs for macOS and Linux.
First release build: **v0.9.0** (GitHub pre-release; `build.zig.zon` version 0.9.0).
Release tags use their own numbering; these CHANGELOG versions stay the dev log.

### Added
- **`tools/release.sh <version>`** — cross-builds game + editor from a Mac for
  macOS 13+ (arm64, x86_64) and Linux glibc 2.28+ (x86_64, arm64) and packs
  `dist/phaze-v<ver>-<os>-<arch>.tgz` + `SHA256SUMS`. Each holds the binaries,
  the sfx + the 7 wired music tracks, the built-in sectors as an editable pack
  (`levels/`, exported fresh), `custom-levels/`, a player README
  (`tools/release/README.md`), EDITOR.md and LICENSE.
- **Assets resolve next to the binary.** When the cwd has no `assets/sounds`
  but the executable's dir does, audio roots every relative asset path there
  (`audio.zig` `findAssetRoot`/`resolve`), so `~/phaze/phaze` has sound from
  anywhere. User paths (`--levels`, PNG outputs) stay cwd-relative: no chdir.
- `--audio-test` prints where assets resolve and whether the files open.
- `build.zig`: `-Dmacos-sdk=<path>`; explicit macOS targets get the SDK's
  framework/include/lib paths.

### Changed
- Only the 7 wired music tracks are tracked; candidate tracks and the
  `assets/music/album/` dir are gitignored. `dist/` is gitignored.

### Learned
67. **A native macOS build is stamped with the host OS as its minimum**
    (`minos 26.6`): it won't start on older macOS. Release builds need an
    explicit `-Dtarget=aarch64-macos.13.0`.
68. **The macOS 26 SDK's `.tbd` stubs list only `arm64e`**, which zig 0.15's
    linker won't match to an `arm64` target (undefined CoreAudio symbols). A
    15.x SDK lists `arm64-macos` and links fine; the native build silently
    picks 15.x, which is why it never showed up there.
69. **Linux release = dynamic glibc, not static musl**: miniaudio dlopens
    ALSA/PulseAudio, which a static binary can't load.

## [0.32.0] — 2026-10-18

**Video export.** PHAZE can record itself as a frame-perfect video, for the m64
explainer "A tour of movy".

### Added
- **`phaze --export-video <dir> <frames> [cols] [--title-frames N]`** — runs the
  real game screen (pixels + the tty HUD/title text) on the fixed 60 fps clock,
  one game step per frame, and writes `dir/frame_NNNNNN.png` through
  `movy.VideoExport` (132 cols default -> 2508x1406 px). The title animates for
  N frames (default 220), then START, then the demo bot plays (god mode, the
  ` [GOD]` tag hidden). Composes with `--start N` and `-d`. The export's bot hops
  at ledges and walls, so it clears TRANSIT-01 (~frame 1386) instead of looping
  the first pit.
- **`dir/audio.txt` cue sheet** — headless there is no audio device, so
  `audio.Recorder` logs every music switch and SFX trigger with its frame,
  file, volume and pitch, for mixing in the video pipeline.

### Changed
- **movy v0.3.0 -> v0.4.0** (adds VideoExport). `b.dependency("movy", ...)` now
  passes target + optimize (v0.4.0 uses standardOptimizeOption, default Debug).
  No API breaks (the new KeyType tags fall into existing `else` arms).
- The overlay drawing moved out of `runTerminal` into `drawFrameOverlays` (pixel
  headlines) + `drawOverlays` (tty text), shared by the live game and the export.

### Learned
66. **A recording is a replay on a fixed clock, not a screen grab.** Driving the
    sim one step per exported frame makes every frame exact and the speed
    independent of PNG-encoding time; sound becomes a cue sheet of frame-stamped
    events instead of a capture.

## [0.31.0] — 2026-06-16

**Public launch + a content & juice pass.** PHAZE went public
(github.com/M64GitHub/PHAZE, MIT), the custom-level workflow got finished, and
the game gained new foes, a mini-boss set-piece, and more glow.

### Added
- **`phaze --export-levels <dir>`** — dump the built-in LEVELS to the editor's
  `level-N.txt` pack format (the export half of the loop; `--levels` + the
  editor's `T` playtest close it the other way).
- **Undocumented freeze key** (backtick `` ` ``) — halts the sim with no PAUSED
  overlay, for clean screenshots.
- **New foes seeded into L1–L4** (additive): wall-crawler / walker-heavy /
  splitter now appear before the UNDERNET finale; plus a **secret teleport nook**
  in TRANSIT-01 (a pad left of spawn → a hidden cube ledge).
- **Cube clusters** along the run/jump paths of L1–4 (the "woosh" feel).
- **ROTO SWARM** — a new enemy (a fragile dive-bombing wisp cloud) + an **L2
  set-piece**: a teleport ledge → a safe ROTO chamber → a swarm cloud guarding
  the exit. Fetch ROTO, then carve your way to L3.
- **Pickup aura** — meaningful pickups (shield / cell / keys / weapons, NOT the
  frequent cubes) spawn colour motes that orbit + trail the player and fade — a
  player-anchored Orbiter pool in `particles.zig`, riding the glow buffer.

### Fixed / Changed
- **`--start` is 1-based** (`--start 1` = level 1, `--start 6` = boss) — was a
  confusing 0-based index; ripples handled (editor playtest, docs).
- **CLI says "phaze"** not "smb" (USAGE + every usage hint).
- **Black terminal margins** — wipe movy's default dark-gray `Screen.init` clear
  (it stamped a gray viewport-sized block at the terminal's top-left) so the
  margins around the centered viewport are true black (game + editor).
- README overhauled for launch: full sectors + enemies, how-to-play up top,
  screenshots, Credits (Suno AI + the human↔AI collaboration), MIT, 💜 footer.

### Learned
62. **Free particles can't orbit a moving anchor — give them their own pool.**
    The aura motes track the live player centre each frame (recomputed in update)
    so they FOLLOW + spin; world particles (absolute pos + velocity) can't.
63. **Juice tied to a FREQUENT event becomes noise.** The aura felt great on a
    shield, awful on cubes (confetti soup). Gate cosmetic flourishes to the
    *meaningful* triggers, not every pickup.
64. **Edit levels with a guarded python script, not by hand.** A finder that
    asserts each target cell is empty + has floor below caught every mis-counted
    column on the 400-wide levels — width never drifted, reach.py stayed green.
65. **"Optional, but committed once you opt in" needs the reward PAST the
    threat.** v1 buried ROTO behind the chamber swarm → you got piled on before
    arming up. Fix: chamber = safe grab; the swarm guards the *exit*.

## [0.30.0] — 2026-06-15

**The level editor comes home — `phaze-edit` adopted into the game tree, the
edit → play loop closed.** A standalone WYSIWYG editor built on a separate
branch is now a second executable in this repo, caught up to the current
content, and wired both ways: the game plays custom packs and the editor
launches the game on the level you're editing.

### Added
- **`phaze-edit`** — the WYSIWYG level editor, brought in checkout-not-merge
  (its three sources + EDITOR.md are all new files; build.zig gains one additive
  block, no audio). It reuses `level.Level.init`/`render`, so the map you edit
  IS the game renderer. `zig build edit -- <args>` / `zig-out/bin/phaze-edit`.
- **`phaze --levels <dir>`** — play a custom pack (a directory of `level-N.txt`
  in the editor's on-disk format) instead of the baked-in LEVELS, no rebuild.
  Parsed via `levelfile.loadPack` into a run-lifetime arena; composes with
  `--start <N>`.
- **In-editor playtest (`T`)** — saves, hands the terminal to a spawned
  `phaze --levels <thisPack> --start <thisLevel>`, and returns on exit. The
  edit → play → edit loop, closed.

### Changed
- **Editor caught up to current content** — palette / legend / colours now cover
  the ROTO gate (`Y` node / `G` gate), the three newer enemies (`w` crawler /
  `W` heavy / `z` splitter), and the `undernet` theme (green grade in-editor +
  metadata cycle + parser + `music5`). It had forked at `a5d9b80`, before all of
  these landed.
- **`leveldata.active`** — game progression (names, music, count, last-level,
  load) now reads this pointer, not `LEVELS`, so a custom pack is a drop-in set.
  `game.loadLevel` clamps the index against the active set's length.

### Learned
59. **A clean fork adopts by checkout, not merge — and the scary part (API
    drift) often isn't.** Three brand-new files + one additive build.zig block
    meant zero auto-merge into the evolved game source; the editor just
    recompiled against today's `level.zig`. The only breakage was two
    non-exhaustive `switch`es (a new enum variant the compiler points straight
    at) — the load/render *signatures* the editor actually calls hadn't moved at
    all. Check the call sites before bracing for a rewrite.
60. **Runtime data needs an arena with a run-long lifetime + an indirection the
    consumers already flow through.** Custom levels parse into owned memory that
    must outlive the whole game loop: one `ArenaAllocator` freed at exit beats
    per-object frees (and dodges GPA leak reports). And swapping
    `leveldata.LEVELS` → a `pub var active` slice made the cutover ~7 one-line
    edits, not a thread-it-through-every-call refactor.
61. **A TUI that shells out to another TUI must fully release the terminal
    first.** Leave the alternate screen + raw mode (let the child own the tty),
    spawn with inherited stdio and wait, then re-acquire in the SAME order the
    editor starts in, drain buffered input, and force a full repaint — terminal
    modes are global process state, so the handoff has to be symmetric.

## [0.29.0] — 2026-06-15

**UNDERNET-05 soft-lock fix + reach.py round-trip hardening.** A playtest caught
a dead end: after grabbing the ROTO you couldn't climb back to the spine.

### Fixed
- **UL one-way pocket** (`tools/gen_undernet.py`) — UL is entered from the spine
  on the RIGHT, but its switchback climbs to the far top-LEFT, so you'd drop in,
  grab the ROTO at the bottom and be stranded (the highest you could reach on the
  right was the floor, 49 rows below the entry). Fix: a short **return ladder up
  the right margin** (floor → entry). Purely ADDITIVE — clear of the switchback +
  densify and perturbs no RNG, so UR/DR/DL stay byte-identical. All existing
  content preserved. Re-gen: `python3 tools/gen_undernet.py`.

### Changed
- **`tools/reach.py` now models *carrying* the ROTO** — the gate only opens if a
  node is beamable from a cell reachable FROM the ROTO pickup, not just from
  spawn. A stranded ROTO now cascades to BLOCKED. Verified both ways (BLOCKED
  without the ladder, BEATABLE with it); all six levels still pass.

### Learned
58. **Monotonic flood-fill reachability misses one-way pickup pockets.** reach.py
    floods from spawn and flips a pickup to a global flag the instant its cell is
    reached — so a chamber you can drop INTO but not climb OUT of still "passed":
    the flood entered from the spine side and the flag never demanded a return
    trip. Any pickup that must be CARRIED to a use-site (ROTO→node, key→door) needs
    a round-trip check — flood OUT from the pickup and confirm it re-reaches the
    use-site. The tell is a verifier that only ever asks "can I get TO this cell?",
    never "…and back?".

## [0.28.0] — 2026-06-15

**Soundtrack — a dedicated intro theme + a track for the epic level.** The
title screen finally has its own music, and UNDERNET-05 stops sharing CORE-04's.

### Added
- **Intro/title track** (`musicI.mp3`, via a named `TITLE_MUSIC`) — the title
  now boots on its own theme instead of silently borrowing TRANSIT-01's track.
  START hands off to the level's music; ending a run restores the intro on the
  way back to the title.
- **UNDERNET-05 → `music5.mp3`** — the finale level gets a dedicated track
  (it had been doubling up on CORE-04's `music4.mp3`).
- The seven **used** tracks (`musicI`, `music1`–`music5`, `musicB`) are now
  committed to the repo; the legacy single `music.mp3` is dropped.

### Learned
57. **The "title music" was TRANSIT-01's track by accident.** Boot played
    `game.currentMusic()` (= `LEVELS[0].music`), so the title and level 1 were
    the same file with no one having chosen that. A named `TITLE_MUSIC` + an
    explicit restore on return-to-title makes the intro its own beat. Safe to
    re-issue `music_play` per transition: tracks stream (`MA_SOUND_FLAG_STREAM`)
    and the shim uninits the prior sound first, so the one-frame double-play
    when bouncing back to the title leaks nothing.

## [0.27.0] — 2026-06-15

**Eye-candy batch.** More of the invisible-layer juice that makes it "just feel fun."

### Added
- **Projectile glow-trails** — pulse / disc / seeker / enemy-bolt each leave a short
  neon streak (extrapolated from velocity; ~4 glow px, no per-shot history).
- **Juicier enemy deaths** — a white-hot flash + a second white shockwave ring +
  **spinning shrapnel** (reuses the pickup `ringBurst`) on every kill.
- **Chromatic split** (`game.applyChroma`) — a brief R/B channel offset on big hits
  & phase flips, decaying over ~12 frames.

(A tempo-throb "beat grid" was tried and **cut** — a non-amplitude pulse wasn't
worth the clutter. True audio-reactivity stays a possible follow-up.)

### Learned
56. **You can add a post-fx the engine lacks without forking it.** movy v0.3.0 has
    no chroma field and is a *fetched, read-only* package — but its `solid` layer is
    a `pub []V3`, so the game shifts R/B channels itself, in a per-row scratch,
    right before `composite()` runs. Check for buffer access before forking a dep.
    (Wide `--map` frames exceed the row-scratch width, but chroma is 0 there — still
    guarded explicitly.)

(Deferred: a **phase-flip-only afterimage trail** — m64's idea, logged in IDEAZ.)

## [0.26.0] — 2026-06-15

**Pickup spin.** Leaning into the ROTO-pickup love — every special pickup now
*rotates*, and the spin climaxes when you grab it.

### Added
- **Orbiting particles on pickups** (`level.drawOrbit`) — energy points circle
  the SEEKER, shield and key pickups (gently breathing radius, 18 fps stepped
  spin). The **ROTO pickup is amped** with **two counter-rotating rings + comet
  trails**.
- **Rotating flare ring on collect** (`particles.ringBurst`) — the pickup pop now
  seeds a ring of sparks with TANGENTIAL velocity, so the spin peaks as the
  pickup vacuums in.

### Learned
55. **A "rotating ring" is cheapest as particles with tangential velocity**, not a
    new effect type — seed them on a circle, give each a perpendicular push, and
    the existing spark decay does the spiral. Steady orbits (the on-pickup spin)
    use a stepped angle clock (`@floor(t*18)/18`): the points genuinely move so
    their rows re-send every step — that's correct, and stepping caps the rate.

## [0.25.0] — 2026-06-15

**UNDERNET-05 redesigned — tall, vertical, dense — + a reachability verifier.**
Playtest feedback on the first pass (too flat & sparse; a spike-wall actually
blocked the climb) → went bigger and *up*, and built a tool so "is it beatable?"
is no longer a guess.

### Added
- **`tools/reach.py`** — a headless level reachability verifier. Parses
  `leveldata.zig`, models the jump envelope + the gated chain (ROTO → keys →
  teleport), and asserts the exit **portal is reachable**. Calibrated so the
  shipped L1–L4 + boss all pass; it caught the L5 spike-wall instantly. Run it
  after any level edit (documented in CLAUDE.md).
- **`tools/gen_undernet.py`** — the (reproducible) generator for UNDERNET-05.

### Changed
- **UNDERNET-05 is now 600×120** (was 660×32) — a tall vertical labyrinth: a
  central climbable **spine** (spawn in the middle) with four **walled** quadrants,
  each joined by exactly ONE gated opening (airtight — no bypass). L4-style
  **switchback stair-climbs** + a density pass fill every quadrant, so there's far
  more going on. **Verified beatable by `reach.py`** (ROTO → violet key → teleport
  vault → amber key → exit, in order). *Feel/balance (enemy density, difficulty)
  is the playtest.*

### Learned
54. **A reachability verifier turns blind level-authoring into a loop.** Without
    play, the first L5 shipped an unjumpable 11-wide spike wall; the verifier
    flags exactly that class (item/portal unreachable). The structure that's
    *airtight to verify*: a central spine with **one gated chokepoint per walled
    chamber** — strays (a return-climb that bypassed the gating) surface as "key
    reached out of order / portal reachable too early."

## [0.24.0] — 2026-06-15

**UNDERNET-05 — the giant finale (first pass).** A new no-phase sector with its
own look, slotted before the boss; the largest level in the game.

### Added
- **New UNDERNET theme** — a deep green data-sprawl: its own palette + a 2D
  parallax background (a receding lattice in both axes, colossal far slabs,
  drifting fragments) + a mild green global tint. Distinct from cyan TRANSIT /
  gold FIREWALL / magenta CORE, and green stays green (the warmth swap is
  firewall-only). The sector title card + HUD inherit the green identity.
- **UNDERNET-05** (`LEVELS[4]`, before the boss) — **660×32**, the biggest level.
  A central spine with four gated quadrants composing the whole L5 toolbox:
  hub spawn → **UL** climb (get ROTO) → **UR** wall-crawler pillars behind a
  **ROTO gate** (violet key) → **DR** **teleport loop** to a sealed vault behind a
  violet door (amber key) → **DL** gauntlet behind an amber door → exit portal.
  Vertical travel is by **elevator movers** (the moving bridges); down-routes are
  doored drops. Generated by a width-exact Python script. **First pass —
  traversability/balance pending playtest.**

### Learned
53. **Author a level you can't playtest headlessly by verifying STRUCTURE, not
    traversal.** The demo bot can't climb elevators, beam a ROTO gate, or solve a
    teleport — so a `--map` whole-level render + reasoning confirms the layout
    (connected spine, sealed vault, gate/door/pickup placement, exact 660-wide
    rows), while traversability, the gate's beam angle, and balance are deferred
    to a human playtest. The **central-spine + shafts** pattern makes connectivity
    provable: up-shafts keep the spine floor solid (the elevator rides above it),
    so the only spine holes are the *doored* down-drops.

## [0.23.0] — 2026-06-15

**Three new enemies** — the threat roster for L5 (and reusable everywhere).

### Added
- **WALL-CRAWLER** (`w`) — patrols *any* surface. It clings to whichever solid
  it spawns against (floor / ceiling / either wall) and crawls along it,
  reversing at a wall ahead or where the surface drops off — so a vertical maze
  gets threats from above and the sides. (Corner-*wrapping* is a noted v2.)
- **WALKER-HEAVY** (`W`) — a wide, plated strider: **2 stomps or a rail** to
  drop, and it **sheds collectible shards** each time you chip it.
- **SPLITTER** (`z`) — on death it **breaks into two fast minis** (which don't
  re-split). *(TODO: let quick shard-collection cancel the split — the risk/
  reward version.)*
- Per-kind scores (`SCORE_CRAWLER/WALKER/SPLITTER`); minis are worth a little.

### Learned
52. **One AI generalises to every surface with an attach vector.** The
    wall-crawler is the strider with a `(gx,gy)` "down toward the surface" added:
    movement is the perpendicular, and the floor/edge probe is the *same* check
    with axes swapped by whether the attach is vertical or horizontal — so floor,
    ceiling and both walls are one function, not four. And **runtime enemy spawns
    (the splitter's minis) need no bookkeeping**: update/draw already iterate the
    whole fixed pool by the `active` flag, so dropping a new enemy into any free
    slot just works — no `count` to maintain, safe even mid-iteration.

## [0.22.0] — 2026-06-15

**ROTO gate — the beam earns its keep.** A lock only the planted ROTO beam can
open, so L5 can *require* the weapon instead of it being an optional toy.

### Added
- **ROTO node + ROTO gate** (tiles `Y` and `G`). Plant the ROTO beam on a node
  and hold it on target to charge it (fills from the bottom); at full charge the
  node activates and **all ROTO gates open permanently** — a big payoff beat
  (rings, flash, Living-Grid pulse, a `ROTO LOCK RELEASED` toast). The node is a
  solid wall fixture the beam naturally lands on; the gate is a hatched pink
  barrier nothing else can clear. Both drawn in ROTO pink (also the no-phase
  theme colour, so they sit right in L5).
- **`roto_open` SFX** — a charged surge resolving into a bright D-minor triad
  over a deep bass: the "it opened" moment.

### Learned
51. **Make a mechanic "weapon-required" structurally, not with a check.** The
    node's charge is only ever called from `rotoBeam` (the planted-beam code
    path), so *by construction* no other weapon can touch it — there's no
    `if weapon == roto` to forget or bypass. And it reuses the beam's existing
    "stops at the first solid tile" behaviour: the node is solid, so the beam
    lands on it for free; the charge hook rides on the stop. (Verified the two
    visual states headless by forcing charge/open; the aim-and-hold *feel* is the
    user's to judge, since the demo bot can't aim ROTO.)

## [0.21.0] — 2026-06-15

**Teleport pads.** Paired portals within a level — the second L5 building block,
and the verb behind the "warp out, grab the key, warp back" puzzle loop.

### Added
- **Teleport pads.** Authored in the ASCII map as a **digit `1`–`9`** (the id);
  two pads sharing an id are **linked, two-way**. Stepping onto one warps you to
  its partner: depart/arrive rings + bursts, a hard camera cut, a Living-Grid
  pulse, and the new SFX. Stored as markers like checkpoints (the cell stays
  walkable — author a floor beneath it), drawn as a glowing pad + a rising
  shimmer column, **coloured by id** so a linked pair reads as a matched set.
- **`teleport` SFX** — a D-minor warp: a descending shimmer collapsing into the
  sub, then a rising re-materialize tail, over the shared drone with a cavern echo.

### Learned
50. **A bidirectional teleporter needs a "re-arm off the pad," not a cooldown
    timer.** After a warp you're standing *on* the destination pad, so a naive
    check would instantly warp you back forever. The robust guard is a bool that
    **disarms on warp and only re-arms once you've left every pad** — no magic
    number, frame-rate independent, and it still lets you intentionally step back
    on to return. Also: **pad colours must contrast the floor** — id 1 (cyan) was
    nearly invisible on the cyan world ribbon; green/gold/pink read instantly.

## [0.20.0] — 2026-06-15

**Health system + damage vignette — the survivability layer.** First step of the
L5 (giant no-phase finale) build: the player now has a small **health pool**
instead of dying to every shot, so a big, mean level can be fair.

### Added
- **HP, scaled by difficulty: 5 / 3 / 2** (easy / normal / hard), on top of lives.
  An **enemy bolt now costs 1 HP** instead of instakilling; at 0 HP it escalates to
  a normal death (lose a life, respawn at full HP). A non-fatal hit grants **brief
  i-frames** (one bolt-stream can't drain the bar in a single frame), **hit-stop**,
  a red flash, and the new vignette + SFX — all routed through one `hurtPlayer()`.
- **Damage vignette.** A red screen-edge bloom on taking a hit, **brightest on the
  side the shot came from**, decaying over ~0.4s (drawn into the glow buffer so it
  feathers inward).
- **HUD health meter.** Rose-red HP pips in the far-right corner by the shield bar;
  the last pip pulses when you're down to 1.
- **`hurt` SFX** — a short, dark D-minor "thud-zap" (downward PWM voop + sub thump +
  faint tritone), distinct from the bright enemy-`hit`.

### Changed
- Enemy **bolts** are now survivable. **Spikes, lasers, pits, and enemy-body
  contact stay instant death** — ranged weapons get "impact"; a fall or a body-slam
  is still clean and lethal.

### Learned
49. **The headless demo bot runs in god mode** (`in.god = true`, "fearless not
    skilled"), so a change to the *damage* path can't be exercised by the bot —
    `hurtPlayer` short-circuits on `invulnerable()`. To screenshot the real path,
    temporarily drop god (or force the call). Bonus trick: a downstream visible
    effect can prove an upstream branch ran — the vignette is set only *after*
    `hp -= 1` and the `hp <= 0` check, so seeing it proves the decrement happened
    and didn't hit zero. (Also: HUD widgets are hue-swapped by the FIREWALL R↔B
    warmth, so rose-red HP reads blue in red phase — fine per "brightness not hue";
    no-phase levels keep true colour.)

## [0.19.0] — 2026-06-15

**Finished the S.M.B. → PHAZE rename.** The in-game rename (v0.15.0) now extends
to everything else: README, CLAUDE.md, the IDEAZ*/NEXT-STEPS doc titles, all
`//!` code headers, and the build — the executable is now **`zig-out/bin/phaze`**
(`build.zig` exe + `build.zig.zon` package, with a fresh compiler-suggested
fingerprint). Only the repo *directory* stays `smb`. (CHANGELOG history keeps the
old name on purpose.) Also rewrote `HANDOFF.md` as a full standalone bridge for a
fresh session.

## [0.18.0] — 2026-06-15

**End-of-run debrief, level wrap-up, and real stakes.**

### Added
- **Animated victory debrief.** Beating the boss now plays a results screen: the
  SYSTEM CLEAR headline, then a big gold **FINAL SCORE that rolls up** from zero —
  scored by a **rising tally tick** (new `tally` SFX, pitched up as the number
  climbs) and capped by the **arp** when it lands — then the run stats and
  **bonuses** (`NO-DEATH +5000`, `LIVES +200 each`) fold into that total.
- **`tally` SFX + pitched playback** (`audio.playPitched`) for the count-up roll.
- **Per-sector level wrap-up.** Clearing a sector shows a one-line recap under the
  SECTOR CLEARED card — `ENEMIES n   CUBES n   TIME m:ss` for that leg — tracked
  separately from the full-run totals (a light debrief building toward the boss).

### Changed
- **Real stakes: lives 6 / 4 / 3** (easy / normal / hard), down from leftover
  ~30 testing values. Game-over is reachable again, and the NO-DEATH bonus
  finally means something.

### Learned
48. **A rolling pixel counter needs fixed width + restrained glow.** Zero-pad the
    number (`{d:0>6}`) so its width never changes (no horizontal jiggle as digits
    tick), and cut the bloom right down — at small cell sizes the glow merges
    adjacent digits into an unreadable blob. The headline can bloom; the data can't.

## [0.17.0] — 2026-06-15

**A D-minor flourish + run-stat debrief.** Milestones now sing, and the run
keeps a tally.

### Added
- **`bonus` SFX** — a bright D-minor arpeggio (D–F–A–D) ringing out over a deep,
  prominent D bass + sub, with a cavern tail. The procedural set's first
  results/flourish voice. **Plays on every score milestone**, so each `2500!`
  lands with an arp.
- **Run-stat tracking** — enemies derez'd · cubes · shards vacuumed · deaths ·
  active-play time, reset per run. Surfaced as a debrief line on the victory and
  game-over screens (`ENEMIES n   CUBES n   SHARDS n   TIME m:ss`) — the
  foundation for the animated count-up debrief next.

### Learned
47. **Verify unhearable SFX by structure, not by ear.** Headless can't play
    audio, so a new voice is checked by measuring peak / RMS / spectral
    brightness / energy envelope against reference sounds — e.g. `bonus` reading
    brighter than bassy `cell` but darker than `powerup`, with a sustained tail,
    confirms "arp over bass" without hearing it. (And appending a *noise-free*
    SFX last leaves the shared-RNG set byte-identical, for a clean one-file diff.)

## [0.16.0] — 2026-06-15

**Juice — pickup pops + score milestones.** Every reward now *feels* like one.

### Added
- **`pickupPop` — a reusable "pickup pop."** Folds the three effects players
  already love — the rail-pickup **flare ring** (+ a hot white inner pop), the
  enemy-death **shards that home to the player** (a cube literally bursts into
  collectible bits that fly to you), and the landing **Living-Grid pulse** — into
  one helper **scaled by `weight`**. Wired into cube (0.5), rail cell / shield
  (0.9) and key (1.0) pickups; weapon pickups gain the homing-shard vacuum too.
- **Score milestones.** Every `cfg.SCORE_MILESTONE` (2500) points crossed fires a
  bigger gold pop from the *player* with a screen-shake and a flashed `2500!`
  toast — sustained scoring builds to little celebrations.

### Learned
46. **Premium juice for cheap = reuse the vocabulary the player already loves,
    dialed by a weight.** Instead of inventing effects for small pickups, the
    flare/homing-shard/world-pulse trio that sold kills and rail-cells was lifted
    into one `pickupPop(col, weight)` — a +50 cube now reads as satisfying as a
    kill for ~10 lines, and every reward speaks the same visual language.

## [0.15.0] — 2026-06-15

**UI polish, part 3 — screens pass + the PHAZE rename.** Every screen is now a
cohesive glowing-pixel surface, and the game has its real name.

### Added
- **Renamed S.M.B. → PHAZE** (subtitle **RUN · GUN · FLIP**). In-game only for
  now: the title logo (P/H/A/Z/E glyphs, brighter, no faux-3D banding), the
  subtitle, the `--help` banner and the too-small-terminal error. The repo /
  README / docs keep the old name pending a deliberate later sweep.
- **Title "power-on boot sequence."** When the logo finishes assembling: a brief
  screen flash + two expanding shockwave rings; then a **white-hot scanline races
  left→right trailing a gold "phase flush"** (a nod to the polarity flip) that
  fades back to cyan behind it; and a glowing rule draws outward under the logo,
  framing the tagline.
- **Modal screens as glowing pixel headlines.** PAUSED / GAME OVER / SYSTEM CLEAR
  are now big breathing pixel-font headlines over a dimming **scrim** (eased in
  with the state), with restyled stats + blinking prompts beneath
  (`FINAL SCORE`, `SECTOR REACHED n/5`, `- CHAPTER 1 COMPLETE -`). Driven by a
  free-running `ui_t` clock so the pause screen animates even though the sim is
  frozen. New reusable `card.drawText` / `drawCentered` primitives.
- A live **difficulty descriptor** on the title (real lives + flavour).

### Fixed
- **Pause only toggled on `P`, never `SPACE`** — the prompt advertised SPACE.
  Prompt now honestly reads `PRESS P - RESUME`.

### Learned
44. **A screen = a pixel headline (pre-composite, so it blooms + screenshots)
    over a `shadeRect` scrim, with tty stats layered after.** Splitting the modal
    into a frame layer (verifiable, glowing) and a tty layer (crisp text) gets the
    best of both, and a free-running UI clock keeps the frozen pause screen alive.
45. **The most thematic juice is the mechanic, rendered.** The title scanline
    doesn't just shimmer — it flushes each letter gold and back, *performing* the
    blue↔red phase flip the game is built on. Effects that quote the gameplay read
    as "designed," not decorative.

## [0.14.0] — 2026-06-14

**UI polish, part 2 — HUD glow-up + a reward feed.** The top bar is now a
designed deck, and points/pickups announce themselves.

### Added
- **Two-tier HUD deck.** The 4px strip is split clean: the **top terminal row**
  is the tty text lane (score / phase / weapon / shield / difficulty, grouped
  into non-overlapping lanes that hold down to a 110-wide terminal), the
  **bottom row** is a glowing pixel-widget lane (lives · keys · weapon pips ·
  shield bar) sitting on a neon baseline. Text and widgets can no longer collide.
- **Distinct weapon slots.** Each pip has its own saturated hue — cyan PULSE /
  yellow DISC / violet RAIL / green SEEKER / magenta ROTO — drawn as **hard-edged
  blocks** (no bloom). The **active** slot pulses its colour → white → back; the
  inactive slots are **dimmed and desaturated** so the current weapon pops. ROTO's
  block still doubles as its charge meter.
- **Reward / info toast feed.** A short pixel line ("+100", "RAIL +1",
  "SHIELD +1", "KEY!", "SEEKER!", "CHECKPOINT", "RAIL EMPTY!") pops up under the
  HUD on the matching event, **flashes → shifts to white → fades**, in the event's
  colour. A new event **cancels** the in-flight one (latest-only, never a queue),
  so it stays responsive under rapid fire. Reuses the sector-card font (+ new
  `+` / `!` glyphs).
- **Persistent `SECTOR n/N` readout** in the HUD top-right (gold, beside the
  difficulty), so you always know your progress mid-run — the sector *name* still
  flashes on the title card, this is the at-a-glance counter.

### Changed
- **Removed the persistent rail-cells widget** — the count lives on the `RAIL xN`
  weapon label, and gains are announced by the toast feed.
- The **"SHIELD xN" label now sits directly over its bar** (both anchored to
  `cfg.HUD_SHIELD_RX`). Per-weapon HUD hues live in `pal.HUD_*`.

### Learned
41. **In a two-row HUD, put text on the top terminal row and pixel widgets on
    the bottom — then they can't collide, whatever the columns.** The old layout
    straddled widgets across pixel-row 1 (shared with the tty text cell) and they
    fought; dropping every widget to the bottom row freed the top row for text and
    dissolved every overlap by construction — and made the widget lane fully
    screenshot-verifiable.
42. **Tiny HUD glyphs read better as hard-edged pulsing blocks than glowing
    blobs.** The bloom that makes big sprites sing rounds 4px pips into mush;
    crisp filled rects + a colour→white pulse on the active one give identity and
    life without the smear — and distinct per-slot hues beat shape alone for
    at-a-glance weapon ID.
43. **A reward feed reads best as one transient line the newest event
    overwrites.** Latest-cancels (not a queue) stays responsive under rapid kills,
    and a colour→white→fade arc makes each pop feel like a discrete reward.
    Reusing the title-card pixel font kept it consistent and PNG-verifiable.

## [0.13.0] — 2026-06-14

**UI polish, part 1 — sector title cards.** Every sector now announces itself.

### Added
- **Sector title cards (`card.zig`).** On each level start the sector name
  (TRANSIT-01 / FIREWALL-02 / QUEST-03 / CORE-04 / DUALITY-CORE) reveals as a
  neon block-font banner whose cells **converge from scattered data particles**
  (the title-logo effect), hold under a travelling energy sweep, then dissolve —
  with a faint baseline rule. Themed per sector: cyan TRANSIT, gold FIREWALL /
  QUEST / boss, magenta CORE. A clean **SECTOR CLEARED** card fires on the
  portal, then wipes as the next sector's name re-forms. Auto-sizes to fit
  110–160-wide terminals (short names big, long names smaller).
- A compact **5×7 pixel block font** (A–Z, 0–9, `-`) rendered straight into the
  framebuffer, so the cards bloom in the glow buffer and are visible in headless
  PNGs (unlike the old tty "SECTOR CLEAR" banner, now removed).

### Changed
- `LEVEL_DONE_DWELL` (80 → 110 frames) so SECTOR CLEARED reads before the next
  sector loads. The between-level "confirm → title" shortcut is now gated to the
  final level; mid-run the only path is auto-advance.

### Learned
39. **Draw UI text as frame pixels, not tty, when you want it in the dev loop.**
    The HUD/menu `putStrXY` text is invisible in headless PNGs; a pixel block-
    font banner screenshots fine *and* blooms in the glow buffer for free. The
    whole card system is verifiable by `--shot` / `--levelshot` precisely because
    it never touches the terminal text layer.
40. **Anything drawn before `composite()` rides the warmth swap.** A card drawn
    in `game.render` gets the same R↔B phase grade as the HUD and world, so a
    themed (gold) phase-level card reads gold in blue phase and cyan in red.
    Brightness still carries it (the project rule); pin R==B colours only if you
    need a hue that never flips.

## [0.12.0] — 2026-06-14

### Added
- **True vertical legs in L1 & L3 — the level scrolls up/down, content intact.**
  Each level is hard-split at flat-runway seams and its **middle segment is
  transposed up 10 rows** into a taller grid, with vertical `=` "jumping-ladder"
  bridges at the seams (climb up; drop/ladder down). **Every original tile and
  mechanic is preserved** — just lifted: L1 keeps its plateau, destructible
  wall, turret arena, hazard barbs, sky bridge and portal; L3 keeps its whole
  quest, with the laser/mirror/amber-key section (incl. the amber door) raised.
  Movers are shifted to match their segment. L2 stays flat (as requested); L4
  remains the fully-vertical sector.

### Learned
38. **A per-column uniform row-shift transposes a level segment without
    breaking it.** Lifting a contiguous range of columns by N rows preserves
    every relative gap, jump and structure inside the segment *exactly* — the
    only authored pieces are the connecting ladders (placed in asserted-empty
    airspace so they never clobber real tiles) and bumping each mover's `ty` by
    its column's offset. Re-authoring threw away the level; transposing keeps it.

## [0.11.0] — 2026-06-14

### Changed
- **Boss moved to the chapter finale.** Order is now `TRANSIT · FIREWALL ·
  QUEST · CORE-ascent · DUALITY-CORE` — you climb, *then* fight the boss.
- **CORE/magenta is a no-phase theme (rule).** A brief experiment tinted the
  phase level L2 pink; reverted — the polarity flip needs the cyan↔gold swap to
  read, and magenta is invariant under it. Magenta is now reserved for no-phase
  sectors (L4); phase levels stay gold. The hop-on "humps" added to L2/L3 were
  also reverted (they weren't true vertical scrolling — see next entry).

## [0.10.0] — 2026-06-14

**L4 — the upward ascent + per-level music.** Chapter 1 gets its finale and
the whole game gets its soundtrack wired.

### Added
- **CORE-04 — the upward ascent.** A tall (130×30) **vertical** level, the
  no-phase chapter-transition: climb bottom-left → top-right past elevators, a
  horizontal tram, a laser pair, crumble steps and enemies to a portal at the
  summit. The camera scrolls up as you climb.
- **CORE theme — a magenta/pink optic.** A new `bg` variant: a vertical reactor
  shaft (glow above, dark below, far data-columns + near rails that scroll with
  `cam_y`, rising energy motes) plus a gentle global magenta grade — distinct
  from the cyan TRANSIT and gold FIREWALL worlds while keeping friend/foe hues
  readable. (Magenta is R≈B, so it's stable under the phase swap — which is why
  it lives on the no-phase sector, exactly as planned.)
- **Per-level + boss music.** `music1-4` map to TRANSIT / FIREWALL / QUEST /
  CORE and `musicB` to DUALITY-CORE, as a `music` field on each `LevelDef`;
  `audio.playMusic` swaps the looping track on level load / restart, and the
  title starts on L1's track.
- **Tall-level map support.** `--map` now renders the *full* height of a level
  (the render window derives from the frame, not a fixed constant), so vertical
  levels can be screenshot-verified whole.

### Learned
36. **A "magenta world" is a tint + a themed bg, not a re-paletted tileset.** A
    mild global green-cut grade plus a dedicated vertical background gave the
    whole CORE sector its pink identity for almost no code, and kept the cyan
    player / orange enemies readable (they only shift hue, they don't merge).
37. **Design a vertical level so the demo bot can still climb it.** An
    up-and-to-the-right staircase means the existing "run right + jump" bot
    ascends it, so `--levelshot` follows the climb and the headless dev loop
    keeps working on a level that scrolls in a new axis.

## [0.9.0] — 2026-06-14

The **L3 "quest" sidestep** (plan in `IDEAZ3.md`): L3 becomes the centerpiece —
the longest level, a real quest — and the boss becomes a recurring chapter-end.

### Added
- **Keys & colored doors.** Collectible-gated progression: violet/amber **key**
  pickups (small pixel key glyph) and matching **door** tiles that are solid
  until you hold the key, then open. Held keys show as HUD pips and sync to the
  level like the active phase. Colours are swap-stable so they read in both
  polarity phases. Turns "run right" into "explore + fetch."
- **Collapsing one-way bridges** (`collapse` tile, `_`). Like crumble but it
  **never respawns** — crossing commits you forward (no backtrack), and reads
  hotter at rest to telegraph the commit.
- **Multiple checkpoints per level.** The single checkpoint became an array
  (touching a fresh one banks respawn there) — needed for a level this long.
- **QUEST-03 — the new L3** (400 tiles, 2× FIREWALL): five rooms remixing every
  L2 mechanic plus the new ones — a flip-gate refresher, a tram-ferry chasm +
  a one-way collapse bridge + a **vertical crumble-climb to the VIOLET key** →
  violet door, a laser/mirror gauntlet + a chasm **AMBER key** → amber door, a
  conveyor/crumble stretch, and a combined finale (phase-tram chasm with a live
  mirror, a laser dash, a crumble run, a last flip-gate) → portal.

### Changed
- **Progression reordered into the chapter model:** `TRANSIT · FIREWALL ·
  QUEST-03 · DUALITY-CORE`. The boss moved out of the early slot to *after* L3;
  it's now a **recurring chapter-end** and its base HP was softened (60 → 44)
  so the morph/split spectacle is reached more often. (Next chapter's upward
  ascent + magenta is the planned follow-on.)

### Learned
35. **Keys/doors are mostly a re-skin of systems we had.** A key is a pickup
    that sets a flag; a door is a tile whose solidity reads that flag (synced to
    the level like `active_phase`). The one-way collapse bridge is the crumble
    tick minus the respawn. The *quest feel* came from placement and ordering,
    not new engines — exactly the "compose before you code" lesson, again.

## [0.8.1] — 2026-06-14

### Fixed
- **Crumble tiles could trap the player.** Standing on a crumble dropped you
  into its divot; the tile then respawned *into* you and you were embedded —
  no move, no jump. Respawn is now **deferred while the player overlaps the
  tile** (`tickCrumbles`, which takes the player rect), so it only
  re-solidifies once you've stepped off. Verified by pinning the demo bot on a
  crumble through a full drop→respawn cycle: it rests free in the divot, the
  tile stays gone until it leaves.
- **Player spawned embedded in the floor on L2.** The `P` spawn used
  `spawn_y = ty*TILE`, which buries the player when the marker sits on the
  walk row (L2's did). It now rests on the tile below the marker
  (`(ty+1)*TILE - P_H`) — the same convention the checkpoint respawn already
  used — so `P` placement can't embed regardless of row.

### Learned
34. **"Solid geometry must never appear where the player is" is a real
    invariant, not an edge case.** Two unrelated-looking bugs (a respawning
    crumble, a mis-rowed spawn) were the same failure: geometry became solid
    inside the player's box, and the pixel-stepped collision (which only
    resolves while *moving*) can't push a standing player out. Fix at the
    source — defer the state change / compute a resting spawn — rather than
    relying on collision to dig them out.

## [0.8.0] — 2026-06-14

Polishing push, **workstream 3: Level 2 is a *world* now.** FIREWALL-02 went
from one idea repeated six times (flip-to-pass gate columns) to a sequence of
distinct polarity rooms, and polarity now lives in combat and hazards, not
just walls.

### Added
- **FIREWALL-02 redesigned + lengthened** (130 → 200 tiles) as five rooms,
  each a different read on the one phase rule:
  1. **Flip-gates** — a calm opener: an `r` wall then a `b` wall force a flip
     each (same phase = walk through, opposite = solid).
  2. **Phase-tram chasm** — a death pit crossed only by the new BLUE phase-tram:
     it's a ghost while you're blue, so you flip RED to make it solid and ride
     — and must NOT flip back mid-crossing. A checkpoint banks the crossing.
  3. **Mirror room** — hovering MIRRORs you can only kill in the opposite
     phase (SEEKER pickup provided to reach them).
  4. **Laser corridor** — four telegraphed beams; dash through on the OFF window.
  5. **Finale** — a crumble run + a conveyor toward a last flip-gate and the portal.
- **MIRROR enemy** — a phase-locked hostile: an intangible, invulnerable ghost
  while you share its phase, solid and killable only when you're OPPOSITE. It
  fires aimed phased bolts, so the moment you flip to hurt it is the moment it
  can hurt you (its bolts absorb-charge your rail when matched). Not stompable.
  Authored `m` (blue) / `M` (red); vulnerability gated at every hit path
  (shots pass through a ghost, contact/rail/beam ignore it).
- **LASER hazard** (`L`) — a telegraphed blinking beam on a global clock
  (off → warn → on); lethal only during the ON window. A timing challenge to
  complement the phase puzzles.

### Learned
31. **A mechanic becomes a *world* when every system reads it.** L2 was a
    turnstile while polarity only gated walls. Extending the one rule to a
    moving platform (phase-tram), an enemy (MIRROR), and pairing it with an
    orthogonal timing hazard (laser) turned the same flip button into
    traversal, combat, and tension — without a second mechanic to learn.
32. **Tie the cost to the benefit.** The MIRROR is only hurtable in the phase
    where its bolts also hurt you; the phase-tram only holds you in the phase
    you must commit to. Making "the moment you can act" equal "the moment
    you're exposed" is what makes a single binary toggle feel deep.
33. **Compose rooms from existing parts before adding code.** Four of the five
    rooms are pure level data over mechanics already built (gates, phase-tram,
    hazards, checkpoints); only MIRROR and the laser were new. Cadence —
    distinct beats in sequence — did more than any new system.

## [0.7.0] — 2026-06-14

Polishing push, **workstream 2: moving platforms + texture tiles** — the
first non-static geometry in the game.

### Added
- **Trams / elevators / moving platforms** (`level.MoverSpec` → runtime
  `MovingBlock`). Authored per level in tile units; each ping-pongs at
  constant speed between its start and start+(dx,dy). Sub-pixel positions
  keep slow motion smooth. A standing player is **carried** exactly: the
  rider is detected against the platform's *pre-move* position, then platform
  and player advance together (the ordering that avoids the classic
  moving-platform sink/jitter). They fold into the one shared `rectHitsBody`
  solidity predicate, so landing, side-blocking and `supported()` all work
  with the existing pixel-stepped collision for free.
- **PHASE-TRAMS.** A mover can carry a `phase`: solid only when OPPOSITE the
  active phase, an intangible ghost when matching — a gate that *moves*. Same
  one-rule polarity as the gates; reuses the gate visual language. (Built for
  the Level-2 redesign.)
- **Texture tiles:**
  - **CONVEYOR** (`<` / `>`) — a bright animated belt that shoves a grounded
    player along (data current).
  - **CRUMBLE** (`~`) — stand on it and it shakes (jittering, warming toward
    orange), drops away, then respawns after a beat. State lives in a parallel
    per-tile array ticked from a small index list (same pattern as the energy
    field).
- TRANSIT-01 now shows them off: a horizontal tram over the mid plateau, a
  vertical elevator rising from the gap, a conveyor run and a couple of
  crumble tiles in the floor.

### Learned
29. **Carry before you simulate.** A moving platform that detects its rider
    from *last frame's* rest position and moves the player by the platform's
    own per-frame delta — before the player's gravity/collision runs — glues
    them together without the sink-through or jitter you get from resolving
    after the fact. Sub-pixel platform positions are required or slow trams
    stutter a whole pixel at a time.
30. **One solidity predicate composes everything.** Folding trams into
    `rectHitsBody` (and crumble/conveyor into `solidTile`) meant zero new
    collision code in the player — landing, walls, and grounding all just
    worked, and phase-awareness is the same single `isSolid` check the gates
    use. Texture tiles that change over time only need a little parallel
    state ticked each frame.

## [0.6.0] — 2026-06-14

The **polishing push** (plan in `IDEAZ2.md`): background → trams → Level-2
redesign. This entry is workstream 1.

### Added
- **The parallax world got depth and a subject.** `bg.zig` went from "a few
  silhouette towers on a flat horizon" to a layered, mysterious machine-world:
  - a **colossal far machine** (a CPU-die / ziggurat landmark, parallax 0.10,
    cross-hatched circuit traces, an energy pulse flowing up its core) tiled so
    one always looms on the horizon — it barely moves, so it reads *enormous*;
  - slow **search-beams** sweeping up from distant emitters (recognizers);
  - a **horizon haze** glow band so far structures fade into atmosphere;
  - **data-packets** streaming along the wire-grid floor;
  - a **foreground pass** (`bg.drawFg`) of thin near "data cables" at parallax
    1.3 drawn *in front of* the play layer — the first time anything sits ahead
    of the player; kept thin + dark so they never obscure gameplay.
- **Per-sector skylines.** `bg.draw` now takes the level `theme` (not a
  `firewall: bool`). TRANSIT keeps the silhouette city; **FIREWALL** gets its
  namesake: a receding **palisade of vertical light-bars** with pulsing crowns,
  so the polarity sector and the boss arena finally look like their own place
  instead of level 1 tinted gold.

### Learned
26. **Depth needs a foreground and a subject — not more midground.** The world
    read flat because *everything* lived behind the player at similar parallax.
    Adding one very-far landmark (parallax 0.10) and one nearer-than-the-player
    occluder layer (parallax 1.3) created real depth that more towers never
    could. The midground was never the problem.
27. **Per-sector identity is a skyline swap, not just a tint.** FIREWALL stopped
    being "level 1 in gold" the moment its horizon became a wall of light-bars.
    Theme as a `bg` branch (city vs wall) is cheap and does more for place than
    any palette change — and it composes with the existing R↔B warmth swap.
28. **It's all still pure rect/line draws on stepped clocks.** Every new layer
    is the renderer the engine already had; stepping the slow animations
    (machine pulse 3 Hz, beams 8 Hz, packets/cables 10-12 Hz) keeps the
    dirty-row diff cheap when the camera is still.

## [0.5.0] — 2026-06-14

### Added
- **Difficulty levels — EASY / NORMAL / HARD.** Selectable on the title
  screen (`↑`/`↓`, current one highlighted) and from the command line
  (`-d easy|normal|hard`, or `--difficulty`). NORMAL is the original tuning
  left untouched; EASY gives more lives, a longer post-hit mercy-invuln, a
  softer boss and a bigger ROTO meter; HARD scales enemy & boss HP up,
  shortens invuln, cuts lives, and starts the boss more aggressive. All
  scaling is one table — `Difficulty.params()` in `config.zig` — read live
  from `cfg.active`; the current difficulty shows in the HUD.
- **SHIELD — picked-up, stackable energy flares.** Collect bright green
  **2×2** pickups (a new, polarity-stable hue); each is one **10-second**
  shield and they **stack** (up to 9). Tap **`↓`/`S`** to raise a glowing
  green aura that blocks ALL damage; the HUD shows the active shield's bar
  (left) plus a green **`SHIELD ×N`** count that brightens while it's up.
  When the active shield runs out the next one **auto-continues**; tap down
  again to drop the flare and bank the current shield's remainder. No passive
  regen — it's the game's only player-triggered damage mitigation (everything
  else is one-hit-kill against a lives pool).
- **Dark / mystic audio pass.** Every SFX retuned to **D minor** and grounded
  by a shared low-**D** drone (detuned saws + a sub octave), so the whole set
  broods in one key. The synth engine gained a **PWM** oscillator and a
  feedback **`echo`** (cavernous space); the harsh proof-of-concept sounds
  (death, bolt, explosions) were reworked the most. New **shield up / down**
  cues. 22 SFX total.

### Changed
- **All command-line parsing moved into `src/cli.zig`**: a `Command` union
  (run / shot / levelshot / map / bench / …) plus a `GameConfig` (difficulty
  + flags). `main()` is now just parse → switch, and there's a real
  `--help`.

### Learned
22. **Difficulty as a multiplier table over the NORMAL baseline beats
    forking constants.** Keeping NORMAL byte-identical to the existing
    `const`s (verified) means EASY/HARD are just scales in one `params()`
    switch — nothing downstream branches on difficulty, it reads `cfg.active`.
23. **A toggle action survives terminal autorepeat by gating on the hold
    timer, not the key event.** The shield's `↓` one-shot reuses the jump
    pattern (fire only when the hold timer is at 0; the FRESH window covers
    the OS repeat delay) so *holding* down doesn't rapidly re-toggle it — no
    key-release events required.
24. **Terminal-text overlays don't appear in headless PNGs.** The title
    selector and HUD difficulty label are `tty` text, not framebuffer
    pixels, so `--shot`/`--title-shot` can't verify them (those are
    play-tested). Anything pixel-drawn — the green pickup, the player flare,
    the HUD meter bar — still screenshots fine.
25. **You can't ear-test in a headless loop — so measure.** The dark-audio
    pass was steered by objective metrics captured before/after (zero-crossing
    brightness, low-band energy, a sub-bass autocorrelation pitch): death
    brightness fell 1024→344 Hz, the explosion noise-burst 5800→1598 Hz, and
    the low end locked onto D (~37 Hz, D1). Final taste is still the player's.

## [0.4.1] — 2026-06-13

### Changed
- Player is a minimal **DROID**: two rectangles (a head hovering above the
  body with a breathing gap) kept alive by a pulsing **vertical energy
  spine** (which also breaks the flat scanline banding), a small **arm** on
  the facing side, a red **LED**, and an **occasional horizontal spark**
  that sweeps across the body toward the back. No legs/tread — it floats.
  4×8 hitbox unchanged.
- Weapon pickups now use the **weapon's own colour** (ROTO pickup + HUD
  pip + meter are pink to match its beam; SEEKER stays cyan).

## [0.4.0] — 2026-06-13

### Added
- **Collectible weapons.** New weapons start locked and are unlocked by
  grabbing an animated, glowing pickup (auto-equips). Slots `1`–`5`, `TAB`
  cycles unlocked. HUD shows all five pips (locked dimmed).
- **SEEKER** — homing darts that curve to the nearest target in any
  direction; collected in FIREWALL-02. This is what makes the airborne
  boss reachable on demand.
- **ROTO-BEAM** — planted sweeping beam: hold fire to root, `←`/`→` aim
  through the upper arc, a meter drains (~4s) then recharges; hitscan ray
  damages along its length. Collected at the boss arena.
- **Boss SLAM windows.** DUALITY-CORE now telegraphs, dives to the floor,
  and sits **grounded + EXPOSED** (~2.5s, damageable in any phase) before
  rising — a guaranteed heavy-hit window (rail payoff) with shockwave,
  floor energy burst, and screen shake. This fixes the boss being
  effectively unhittable (it hovered above all horizontal weapons).
- 4 new synthesized SFX (seeker, roto, slam, powerup) — 20 total.

### Learned
20. **An airborne boss needs a way to be hit — verify reachability, not
    just liveness.** Earlier the boss soaked fine but was actually
    unbeatable: every weapon fired horizontally and it hovered above jump
    height. Two fixes in tandem: homing (SEEKER) for on-demand reach, and
    a descend/expose window (SLAM) as the heavy-damage rhythm.
21. **Repurpose a free key instead of inventing controls.** ROTO needed
    aiming; rather than new keys (a terminal has none to spare) it *roots*
    the player and reuses `←`/`→` as rotation — "can't move while beaming"
    becomes the interesting tradeoff, not a limitation.

## [0.3.0] — 2026-06-13

### Added
- **DUALITY-CORE — the polarity boss** (`src/boss.zig`), a third sector.
  A light-block construct that **morphs** between four forms (diamond,
  ring, cross, saltire), dissolving into shards and reassembling
  (convergence like the title logo). Its core flips phase on a timer;
  you can only damage it while OPPOSITE its phase — exactly when its
  same-phase bolt patterns (radial / spinning / cardinal / aimed) are
  deadly to you. At ≤25% HP it **splits into two locked cores** (one
  blue, one red) that flank you — the polarity climax. Rail = burst
  payoff. Boss bolts reuse the phased-bolt system, so absorb-to-charge
  works against it.
- FIREWALL-02 redesigned to **force** phase switching: full-height walls
  (taller than the jump) you must phase *through*, plus phase floors over
  pits (stand only in the right phase) and an absorb corridor.
- `N` debug key (skip to next sector) and `--start <idx>` /
  `--levelshot <idx>` for playtesting straight into a sector.

### Changed
- Polarity palette swap is now a clean **symmetric R↔B channel swap** (an
  involution): cool→warm AND warm→cool, so in red phase the gold world
  reads hot while threats (orange bolts) correctly become cool blue — the
  opposite of amber-you. Graded before the flash so flips stay white.

### Learned
17. **A symmetric channel swap is the right involution for two-phase
    palettes.** The first asymmetric "drain blue" version turned warm
    danger elements muddy green/black; swapping R and B symmetrically maps
    cyan↔gold and orange↔blue cleanly, so "threats are the opposite of
    your colour" holds in both phases for free.
18. **Reuse the projectile system for the boss.** Boss attacks are just
    phased bolts in the same pool, so absorb-to-charge, dodging, and
    rendering all worked with zero new bolt code — the boss is mostly
    state + a shape table + collision hooks.
19. **Verify hard-to-reach states by briefly forcing them.** The demo bot
    can't beat a boss; a one-line temporary "force split" let me
    screenshot-verify the finale renders, then revert.

## [0.2.0] — 2026-06-13

### Added
- **FIREWALL-02 — the polarity sector**, and multi-level progression
  (clearing a portal advances to the next sector; last sector = victory).
- **Phase mechanic.** The player has a phase (BLUE/RED); `F` flips it.
  One consistent rule: same phase = intangible & safe, opposite phase =
  solid & dangerous. Implemented across:
  - **Palette swap:** flipping lerps the whole frame between a cool and a
    hot grade via a channel-mix in the compositor (`gfx.warmth`) — keyed
    to your phase, so the screen colour *is* your phase readout.
  - **Phased gate tiles** (`b`/`r`): solid only when opposite your phase
    (filled + hatched), intangible ghost wireframe when matching. Phase-
    aware collision via `level.solidTile()`; an un-embed nudge stops you
    being trapped if you flip while inside a gate.
  - **Phased turret bolts:** same-phase bolts pass through and **charge
    your rail**; opposite-phase bolts damage. Rendered bright (danger) vs
    dim-hollow (safe) relative to your current phase.
  - HUD phase indicator; `flip` SFX (now 16 synthesized sounds); FIREWALL
    background variant (sweeping data-wall bars).
- Multi-level plumbing: `leveldata.LEVELS` array of `LevelDef`
  (data+theme+uses_phase); `game.loadLevel/devGoto`; `--map <png> [idx]`
  and `--levelshot <idx> <frames> <png>` dev tools; demo bot flips phase.

### Learned
15. **One rule, many systems.** Tying blocks, bolts, and hazards to a
    single "same = safe/intangible, opposite = solid/dangerous" rule keeps
    a phase mechanic learnable. Communicate state by *brightness*
    (filled = interacting now) rather than hue, because the global palette
    swap deliberately scrambles hue — so colour can't carry identity, but
    the swap itself becomes the phase readout.
16. **A palette swap is nearly free here.** The float compositor already
    grades every pixel; a per-pixel channel-mix toward warm (blue→red) is
    a few ops and yields a full-screen, lerp-able phase flip — the spectacle
    the renderer was built for.

## [0.1.4] — 2026-06-13

### Added
- **Audio** via miniaudio (single vendored public-domain header): looping
  MP3 music + a 24-voice WAV SFX mixer, behind a thin C shim
  (`src/audio/ma_shim.c`). On macOS it's pure CoreAudio — no SDL2, no
  FFmpeg, no SID, nothing to install. `M` mutes, `--mute` starts silent,
  `-Daudio=false` compiles audio out entirely (frameworks not linked).
- **15 procedurally-synthesized SFX** (`src/sfxgen.zig`, `--gen-sfx`):
  square/saw/noise oscillators + exponential sweeps + AD envelopes,
  peak-normalized 16-bit mono WAVs. Wired to every game event (fire ×3,
  jump, land, stomp, hit, explosion ×2, pickups, checkpoint, portal,
  death, enemy bolt). Per-shot pitch wobble so rapid fire isn't robotic.
- Kitty autodetection moved into movy as `movy.input.detectKittyKeyboard`
  (with a unit test); smb now calls the engine version.
- `--audio-test` dev mode.

### Learned
12. **Reuse beats re-port — but check the coupling first.** 1st-shot's
    WAV mixer looked reusable but is welded to reSID (the mixer needs a
    SID `DumpPlayer` to construct; its callback *is* the SID callback).
    GR1D's SDL2+FFmpeg path was cleaner but FFmpeg is 4 libs for one MP3.
    The actual win was a third option already on disk: miniaudio decodes
    MP3+WAV, mixes, and drives CoreAudio from one header — lighter than
    both existing stacks. Survey before adopting.
13. **Synthesized SFX fit synthesized graphics.** The game is abstract
    neon blocks; chiptune oscillator+noise SFX are "the same material as
    the visuals" and need zero sourced assets. Validate generated audio
    headlessly by peak/RMS/duration, not by ear.
14. **Keep audio a build option + runtime-safe no-op.** `-Daudio=false`
    comptime-excludes the C import and frameworks; at runtime every
    play() early-returns until `start()` succeeds, so headless tools and
    devices-without-audio never crash.

## [0.1.3] — 2026-06-13

### Added
- Kitty keyboard protocol **autodetection** — exact key events are now
  the default wherever supported. Canonical handshake: emit `CSI ? u`
  (flags query) + `CSI c` (Primary Device Attributes); every terminal
  answers DA, only kitty-protocol terminals answer the flags query, and
  they answer it first — so DA doubles as the end-of-detection marker
  (300 ms timeout as safety net). Replies are consumed before the game's
  input parser starts. `--kitty` forces on, `--no-kitty` forces legacy.

### Learned
11. **Terminal capability detection via answerback ordering.** Pair any
    capability query with a universally-answered query (DA) sent right
    after it: the guaranteed reply acts as the "not supported" signal
    and bounds the wait, no timeout guessing needed in the common case.
    Works in raw mode with a tiny CSI scanner that skips interleaved
    keystrokes.

## [0.1.2] — 2026-06-13

### Added
- Animated resize gate (`src/gate.zig`): when the terminal is too small,
  instead of exiting we show glowing, pulsing stretch-arrows (per axis;
  a satisfied axis dims), a live `current vs needed` size readout, and
  poll at ~8 fps — the game continues automatically (with a flash) the
  moment the window fits. `q`/ESC quits. Below 40x10 cells the gate
  itself can't render, so a plain-text message is printed instead.
- `--gate-shot out.png` dev preview.

## [0.1.1] — 2026-06-13

### Added
- `--kitty` flag: opt-in kitty keyboard protocol via movy's new
  `enableKittyKeyboard()` — real press/repeat/release events. Held keys
  stay held until Release (with a ~4s decay as stuck-key safety, kept
  fresh by Repeats); one-shot actions (jump edge, weapon select, pause,
  god) trigger on Press only. Title screen shows an indicator.

### Changed
- Mid-air drag without direction input: 250→238/256 — a tapped
  correction's drift dies in ~9 frames instead of ~35. Held-direction
  jumps are untouched, so normal running/jumping feels identical.
- The zigzag climb platforms widened from 2 to 3 tiles (10→15 px
  landing area) — the spot was nearly impossible with legacy input lag.

### Learned
9. **Tap precision under hold-window input.** With simulated key
   releases, a tap is a real press plus up to ~215 ms of phantom hold —
   fine for running, brutal for mid-air corrections onto small
   platforms. Three independent dials fix it without rebalancing the
   game: exact releases (kitty protocol), faster no-input air decay,
   and bigger landing targets. Design levels for the worst input mode.
10. **Kitty keyboard protocol (now in movy).** Progressive enhancement
    flags `1|2|8` pushed with `CSI > 11 u`, popped with `CSI < u`; must
    be pushed inside the alternate screen so the flags land on its
    keyboard stack. Unsupporting terminals silently ignore it, so the
    legacy hold-window path stays as fallback.

## [0.1.0] — 2026-06-13

### Added
- Complete vertical slice: level TRANSIT-01 (start → pit → striders →
  plateau → gap bridge → derez wall → checkpoint → turret arena → zigzag
  climb → sky bridge over hazard route → gauntlet → portal).
- Living Grid: per-tile energy field + traveling pulse rings; landings,
  shots, kills and pickups light up the world geometry.
- Weapons: PULSE (rapid, breaks blocks), DISC (piercing boomerang, catch
  to rethrow), RAIL (cell-powered full-width beam, derezzes terrain).
- Rail economy: enemies derez into pixel shards that home to the player;
  12 shards charge one rail cell (progress bar in HUD, red blink when
  firing empty).
- Enemies: STRIDER (edge patrol, stompable), DRONE (telegraphed dive),
  TURRET (aimed 3-bolt volleys, armored, stompable).
- Renderer: solid layer + persistent glow layer (blur+decay each frame =
  trails and bloom for free), scanlines, vignette, flash/tint grading,
  trauma-based camera shake, hit-stop.
- Title screen with logo assembled from converging data particles over
  the living level; pause; god mode (G); restart (R).
- Terminal output path (`src/termout.zig`): dirty-row diffed ANSI with
  run-length color elision + a writer thread with latest-wins mailbox —
  the game loop never blocks on the terminal.
- Headless dev tools (no tty needed): `--shot N out.png [x]` (demo bot +
  PNG screenshot), `--title-shot`, `--map` (whole level in one image),
  `--bench`, in-game F1 perf overlay (upd/gfx/enc/write/drops/rows).
- Backported to movy as `movy.DiffOutput` (generalized: transparency,
  text cells, shadow comparison; `.sync`/`.threaded`); converted
  `demos/stars.zig` and `demos/simple_game.zig`.

### Fixed
- Corner pixels on 90° light-line junctions: (1) inside corners where a
  walk-ribbon runs into a wall base, (2) underside corners where an
  exposed bottom edge runs into a wall column (sky-bridge end cap). The
  world outline now reads as continuous circuit traces.
- Viewport width adapts to the terminal (110–160 cols) instead of
  requiring exactly 150.
- Lives display capped at 6 slots (30 test lives flooded the HUD).

### Learned
1. **The tmux freeze.** Keypress-correlated 45–220 ms stalls were the
   blocking stdout `write()`, not input handling: full-frame ANSI output
   (~200 KB/frame, ~12 MB/s) saturates the pty, and tmux's
   single-threaded event loop stops draining it whenever it processes
   keystrokes. Diagnosis came from a clean experiment: standing against
   a wall (zero pixels change) and tapping a key still spiked — so it
   could not be rendering. Fix: dirty-row diffing (10–50x fewer bytes)
   plus a writer thread so a stalled terminal costs a dropped frame, not
   a frozen game. Works flawlessly inside tmux now; also makes ssh play
   feasible.
2. **Headless FPS numbers lie.** Simulation + FX cost 0.08 ms/frame; the
   real budget is the terminal emulator consuming ANSI. Measure the
   write segment separately (F1 overlay) — it is the only number the
   emulator controls.
3. **Game speed is frame-locked.** Dropping FPS 60→30 halves game speed;
   it is not a performance lever.
4. **Terminals have no key-release events.** Held keys are simulated
   with refresh-on-event hold windows — long on fresh press (~530 ms, to
   survive the OS initial autorepeat delay), short on repeats (~215 ms).
   Combined with acceleration/friction movement, coyote time and jump
   buffering, terminal input can feel like a real platformer.
5. **Hit-stop is only safe when output can't block.** Intentional impact
   freezes read as stutter when the terminal can also stall the loop;
   with the writer thread in place the original punchy values
   (2/3/4/6 frames) work as designed.
6. **Dirty-row diffing needs byte-identical static rows.** Continuous
   sin(t) animations dirty every row they touch; stepping their clocks
   (sky breath 2 Hz, window blinks 4 Hz, ribbon shimmer 20 Hz) is
   visually identical and lets the differ skip them.
7. **movy notes.** `beginRawMode` enables `?1003h` all-mouse-motion
   reporting — disable it for keyboard games or mouse moves flood stdin.
   `putStrXY` text lands on even pixel rows only (text y is in
   text-line coordinates). Consumers link lodepng through the module —
   its encoder doubles as a headless screenshot tool, which enabled the
   entire visual dev loop (Claude can see rendered frames as PNGs).
8. **Zig 0.15 gotchas met along the way:** `@min` range-narrows result
   types (u32 min comptime 12 → u4); `std.mem.eql` can't compare
   structs; `@abs` returns unsigned; `build.zig.zon` fingerprints are
   suggested by the compiler on first build.
