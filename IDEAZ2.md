# S.M.B. — IDEAZ 2: the polishing push

A focused, **committed** plan (unlike `IDEAZ.md`'s open menu). Three
workstreams, in order: **background → trams → Level 2 redesign.** The thesis
tying them together: the engine already does the hard parts (parallax,
palette swap, glow/bloom); the two weak spots — a wallpaper background and a
one-note Level 2 — share one root cause and are both cheap to fix.

> **STATUS — all three shipped** (2026-06-14): background glow-up (0.6.0),
> moving platforms + texture tiles (0.7.0), Level-2 polarity-room redesign +
> MIRROR + laser (0.8.0). Remaining feel/play-test items + the next backlog
> are in `IDEAZ.md` and the recap.

★ = do first.

---

## The read

- L1 already proves the formula: a sequence of distinct **rooms**, each with
  one idea, lit reactively by the Living Grid (pit → striders → derez wall →
  turret arena → sky bridge → gauntlet → portal).
- **Background is wallpaper:** a few silhouette towers on a flat horizon, all
  *behind* the player. No landmark, no foreground, no sense of scale.
- **Level 2 is one idea ×6:** flip-to-pass gate columns on a flat floor.
  Phase only gates walls + bolt damage today, so it's a *turnstile*, not a
  world.

Constraints to respect (hard-won — see CHANGELOG **Learned**):
- Animated bg elements use **stepped time-clocks** (`@floor(t*N)/N`) so
  visually-static rows stay byte-identical for the dirty-row diff (#6).
- Communicate phase / danger by **brightness, not hue** — the R↔B polarity
  swap scrambles hue on purpose (#15).
- Design for the worst input mode (legacy hold-windows), not just kitty (#9).

---

## ★ 1. Background — give it a *subject*

Today: silhouette towers @0.5, data motes @0.25, wire-grid floor @0.7. It
reads Tron but it's static, repetitive, and entirely behind the player. Epic
backgrounds have a *there there*. Layer it into real depth + a landmark:

```
far   0.10  ▒ colossal machine / CPU-die megastructure, slow pulse        NEW
      0.15  ╱ search-beams sweeping from distant towers (recognizers)      NEW
      0.25  · data motes                                                   have
mid   0.40  ░ haze band at horizon — towers fade into it (atmosphere)      NEW
      0.50  ▮ silhouette skyline — shape varies per sector                 change
floor 0.70  # wire-grid + data-packets streaming along perspective lines   add packets
fore  1.30  ▌ dark occluder pillars / cables passing IN FRONT of player    NEW
```

Top four by impact/effort: **far megastructure** (barely moves → reads
enormous), **search-beams**, **foreground occluders** (nothing is in front of
the player today — this alone sells depth), **horizon haze**. All pure
rect/line draws.

**Per-sector skyline** (makes IDEAZ's "theme = data" real):
- TRANSIT = city of towers (current).
- FIREWALL = a towering wall of vertical light-bars receding (not the L1 city
  tinted gold).
- CORE / boss = the great machine fills the sky.

Plumbing: `bg.draw` takes a `theme` (or a small bg-config) instead of the
`firewall: bool`.

Cost: **cheap.** Pure rendering, zero gameplay risk, fully
screenshot-verifiable.

---

## 2. Trams — the keystone new system

The tile world is a static array; there is no actor for *moving* geometry, so
a **moving platform / tram** is genuinely new — and it's the biggest unlock:

- elevators, escort rides, timing gaps;
- **vertical sections** (the camera already clamps Y; levels are currently
  exactly one screen tall — just make one taller);
- the **phase-tram** (see L2): a tram solid only in your current phase.

Build: a `MovingBlock` actor list on `Level` (like `pickups`); `update()`
moves it along a path (ping-pong / loop); player physics resolves against its
AABB and **carries** the player when standing on it. Weapons/enemies can
ignore it at first.

Cheap texture tiles to add alongside (each its own small beat):
- **CONVEYOR ribbons** — push the grounded player along (data current).
- **CRUMBLE tiles** — flicker, then fall after you stand on them (move-or-die).
- **TELEPORT pads** — paired; set player pos on overlap.
- **LASER GATES** — telegraphed sweeping beams (phase-aware in L2).

Cost: **medium** — the one real new system (actor + ride/carry physics).

On length: width is free (130 → ~250 is just wider ASCII). But the goal is
**cadence, not length** — compose each sector as a sequence of setpiece
rooms, never repeating a beat.

---

## 3. Level 2 — make polarity a *world*, not a turnstile

Today phase gates only **walls** and **bolt damage**. Give *every* system a
polarity reading, so the player is constantly reading two overlaid worlds.
Room sequence (escalating):

1. **Safe room** — one phased platform + one harmless same-phase bolt stream.
   Teach "same = pass / safe," with zero death risk.
2. **Ghost bridge** — a chasm spanned by interleaved blue + red platforms;
   neither colour alone reaches → flip mid-stride to keep ground underfoot.
   Phase as *rhythm*.
3. **Phase-tram** — a moving platform solid only in your phase; ride it, flip
   to re-solidify when it ghosts, or drop onto a lower opposite-phase tram.
4. **Absorb gauntlet** — tank same-phase bolt streams to charge the rail
   (economy exists), then purge an opposite-phase destructible wall with the
   charged beam. "Absorb your colour = power."
5. **MIRROR enemy** (IDEAZ dir A) — drones only killable in the *opposite*
   phase → flipping becomes a *combat* act, not just traversal.
6. **Phased laser gates** — sweeping beams that bite only one phase; flip to
   walk through.
7. → cap into the DUALITY-CORE boss (exists).

Consumes the new FIREWALL sky (#1) and the tram (#2).

Cost: **medium** — mostly composition + two new phase-aware entities (MIRROR,
phased laser).

---

## Order & after

1. ★ **Background glow-up** — lifts all three sectors; do first so the L2 work
   lands in a richer frame.
2. **Trams + texture tiles** — the substrate the L2 redesign leans on.
3. **L2 redesign + lengthen.**

Each ships as its own verified, committed step (build → screenshot → soak).

**Then recap** and fold in `IDEAZ.md` — there's a deeper backlog to
experiment with: whole new sectors (DEEP / CORE / UNDERNET), more enemies
(WALKER-HEAVY, SEEKER-foe, SPLITTER, WALL-CRAWLER) and weapons (MINE, CHARGE
PULSE), a combo / style meter, a beat-reactive grid, per-sector title cards,
and a screen-edge damage vignette.
