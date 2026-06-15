# PHAZE — IDEAZ

A backlog of design ideas to pull from later. Nothing here is committed
to; it's a menu. The engine constant is **blocky neon**; the variable per
sector is **palette + background + ONE hero mechanic**. Adding a theme is
cheap (`pal.zig` + `bg.zig` + a few tile-draw tweaks); the mechanic is
where the real work and the memorability live.

★ = current favorite.

---

## Level 2 directions (pick one hero mechanic)

### ✅ A. Polarity — "FIREWALL" (BUILT 0.2.0; expanded 0.3.0 + 0.8.0)
Shipped: phase flip + full-screen palette swap, phased gate tiles
(ghost/solid), phased turret bolts (absorb-on-match charges rail),
multi-level progression; the **polarity boss** (DUALITY-CORE, 0.3.0); and the
**MIRROR enemy**, **phase-tram**, a timed **laser** hazard + the whole L2
room-sequence redesign (0.8.0). STILL TODO from this direction: phased *thin
one-way* platforms (current gates are full blocks) and a truly *phased*
laser. Notes below kept for reference.

### A. Polarity — "FIREWALL" (original notes)
The deferred 2nd design pillar; the most *Tron* idea we have.

- **Mechanic:** one key flips your phase **BLUE ↔ RED**.
  - Same-colored enemy bullets pass *through* you harmlessly — and could
    feed the rail charge (reuses the shard→cell economy: absorbing your
    color charges cells).
  - Platforms & barriers are phased: active phase = solid, inactive phase
    = dim **ghost wireframe** (readable, plannable — looks gorgeous and
    very Tron).
  - Phased hazards: a barb wall that only bites one phase.
- **Visual:** the flip is a full-screen **palette swap** — cool cyan world
  ↔ hot amber world, same geometry. This is exactly what the float palette
  + `tint`/`flash` grading already do, so it's a near-free spectacle.
  Background grid recolors on flip.
- **Reuses:** tile system + one new per-tile `phase` attribute; one input;
  grading we already have. Low-to-medium cost for huge payoff.
- **Enemy variant:** MIRROR drone — only damageable in the opposite phase.
- **Payoff:** cap with a **polarity boss** (see Bosses) only vulnerable in
  the opposite phase.
- **Teaching:** open with a safe room — one phased platform + one harmless
  same-color bullet stream — before stacking hazards.
- **Risk:** readability/teaching; needs careful difficulty ramp.

### B. Submerged — "THE DEEP"
A data-lake sector. Different *feel*, keeps the cool palette so friend/foe
readability is untouched.

- **Mechanic:** buoyancy physics below a waterline (floaty jumps, drag,
  slower fall), directional **currents** that push you (new region type),
  rising bubbles.
- **Visual:** rippling fluid surface line (sin animation we already have),
  everything below tinted + wavering, motes → bubbles.
- **Reuses:** tile system wholesale; a "submerged" modifier in
  `player.zig` keyed on y vs waterline; current zones as a tile/region.
- **Twist:** rail fire creates a brief steam/cavitation push; disc arcs
  differently underwater.

### C. The Core — vertical boss ascent
The pure climax option.

- **Mechanic:** camera scrolls **up**; ascend a white-gold "system core",
  rising-hazard pressure optional.
- **Payoff:** a **boss** built of destructible blocks with an exposed weak
  core (rail = the payoff weapon).
- **Cost:** most net-new code — vertical camera tuning + boss entity.
- Could be the *ending* of any of the other sectors rather than its own.

### D. Corruption — "UNDERNET"
Descent into data-rot. On-brand glitch look (we already have scanlines +
flash + tint).

- **Mechanic:** spreading corruption — infected tiles creep outward as a
  cellular automaton. The per-tile Living Grid energy field is already the
  perfect substrate. Creates move-or-die pace pressure; **rail purges**
  corrupted blocks.
- **Visual:** palette tearing, magenta / sick-green, scanline jitter,
  occasional 1-frame glitch displacement of rows.
- **Risk:** glitch FX must stay readable, not nauseating.

---

## Boss ideas
- ✅ **Polarity Construct — BUILT (0.3.0) as DUALITY-CORE.** Morphs between
  4 forms, core flips phase, damageable only when opposite, splits into two
  cores at low HP. Future polish: more forms, a third "mirror-you" phase,
  arena hazards, a proper defeat cutscene, telegraph tells before flips.
- **The Compiler:** assembles attack walls out of falling blocks you must
  gap-run; rail the keystone block to collapse a wave.
- **Mirror-You:** a red anti-program that mimics your moves on a delay —
  dueling your own kit.
- General boss tech: destructible-block body (we have derez), telegraphed
  patterns (we have telegraph states), exposed weak point, multi-phase
  health gates with palette shifts between phases.

---

## New enemies
- ✅ **MIRROR** — phase-locked, only hurtable in the opposite phase. BUILT 0.8.0.
- **WALKER-HEAVY** — armored strider, needs 2 stomps or rail; sheds blocks.
- **SEEKER** — slow homing data-wisp, weaves through terrain, low HP.
- **SPLITTER** — on death, derez shards reassemble into 2 small enemies
  unless you collect the shards fast (ties shards to risk/reward).
- **WALL-CRAWLER** — patrols any surface incl. ceilings.

## New weapons / weapon tweaks
- **MINE / NODE** — drop a proximity energy node; chains with the grid.
- **CHARGE PULSE** — hold to overcharge pulse into a piercing lance.
- **DISC tweaks** — underwater arc; bounces off phase walls.
- Variable rail width if charged from absorbed bullets (dir A synergy).

## New hazards / tiles
- ✅ **MOVING PLATFORMS / trams** — BUILT 0.7.0, including **phase-trams**
  (solid only in the opposite phase) and vertical elevators.
- ✅ **CRUMBLE tiles** — BUILT 0.7.0 (shake → drop → respawn).
- ✅ **CONVEYOR ribbons** — BUILT 0.7.0 (also the "current" base for DEEP).
- ✅ **LASER GATES** — BUILT 0.8.0 (timed/telegraphed blink). TODO: a *phased*
  variant, and *staggered* beams (currently one global clock).
- **TELEPORT pads** — paired portals within a level. (still open)
- **Vertical shafts** — now cheap: the camera already clamps Y and trams
  exist, so a CORE-style vertical ascent is mostly level data + camera tuning.

---

## Juice / polish (engine already supports most)
- **Phase-flip afterimage** ★ — ghost echoes trailing the player, but ONLY while
  phase-flipped (red / "yellow"), so it reads as a *reward for flipping* rather
  than constant motion noise. (m64's idea; deferred from the 0.27 eye-candy batch.)
- **Variable jump height** — now that kitty gives real key-release, cut
  ascent on early release (true Mario feel). ~5 lines in `player.zig`,
  kitty-only path. (Deferred so as not to change legacy-input feel.)
- **Beat-reactive grid** — drive Living-Grid pulses from music amplitude
  (GR1D had energy-based beat detection; miniaudio can expose a level
  meter). Grid breathes to the track.
- **Music ducking** — dip music volume briefly on rail/boss hits.
- **Combo / style meter** — reward fast chained kills with score multi +
  brighter palette.
- **Screen-edge damage vignette** — red pulse from the hit direction.
- **Per-sector title cards** — the logo-assembly effect, themed per level.

---

## Engine / tech notes for later
- **Theme = data:** new palette block in `pal.zig`, new `bg.zig` variant,
  optional per-tile render tweak. Selecting a theme could be a field on
  the level (Level struct gains a `theme` enum → palette/bg switch).
- **Palette swap (dir A):** lerp the whole `tint` between two palettes over
  ~6 frames on flip; we already grade per-frame.
- **Vertical camera (dir C):** `camera.zig` already clamps Y; needs a
  vertical lookahead mode + a level taller than the view.
- **Corruption CA (dir D):** runs on the existing per-tile `energy`/state
  arrays in `level.zig`; step it every N frames.
- **Multiple levels:** `leveldata.zig` → array of levels + a `theme` per
  level; `game.zig` advances to the next on portal instead of returning to
  title. Level-select / progression screen optional.

## Loose ends (not level-2, but pending)
- Switch smb's `termout.zig` over to `movy.DiffOutput` and delete the
  duplicate, once DiffOutput is proven.
- Commit the movy changes (DiffOutput, detectKittyKeyboard) in the movy
  repo — currently uncommitted there.
