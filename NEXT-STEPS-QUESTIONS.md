# S.M.B. — NEXT STEPS (agreed roadmap)

After the polishing push (background → trams → Level-2 redesign, shipped as
0.6.0–0.8.0; see `IDEAZ2.md` / `CHANGELOG.md`), we agreed to tackle the
following **in this exact order (1 → 4)**.

> **Before any of these: fixes first.** The user reviewed the shipped changes
> and flagged fixes to make before starting #1. (Capture them as they come and
> resolve before moving on.)

---

## The question asked

> *"After you've played the new Level 2, which way do you want to swing next?"*

**Answer: all of them, in order 1 → 4.**

---

## 1. Juice / make it real  ★ start here
A polish pass — highest feel-per-effort, matches the "making it real" phase:
- **Combo / style meter** — reward fast chained kills with a score multiplier
  + a brighter palette.
- **Screen-edge damage vignette** — a red pulse from the hit direction.
- **Per-sector title cards** — the logo-assembly effect, themed per level.
- **Beat-reactive grid** — drive Living-Grid pulses from music amplitude.
- **Music ducking** — dip the track briefly on rail / boss hits.
- **Variable jump height** — cut ascent on early release (kitty path).

## 2. CORE — vertical ascent sector
A new climax sector that **ascends the great machine** on phase-elevators —
turns the new parallax background *into* the level. Biggest "epic art" payoff,
and now cheap: the camera already clamps Y and trams / phase-elevators exist,
so it's mostly level data + vertical-camera tuning + a payoff at the top.

## 3. Combat depth
More enemies and weapons for variety / replay across all sectors:
- Enemies: **WALKER-HEAVY** (armored, 2 stomps / rail), **SPLITTER** (shards
  reassemble unless collected fast), **WALL-CRAWLER** (patrols any surface).
- Weapons: **MINE / NODE** (proximity node, chains with the grid),
  **CHARGE-PULSE** (hold to overcharge into a piercing lance).

## 4. Finish / tune Level 2
Playtest-driven balance + the known loose ends from the redesign:
- **Multi-checkpoint** support (engine currently allows one; L2 banks it after
  the chasm).
- **Staggered + phased lasers** (current laser is one global timed clock).
- **Teleport pads** (paired portals).
- **Phased one-way thin platforms** (current gates are full blocks).
- Balance: phase-tram timing, mirror difficulty, laser dash window, jumps.

---

See `IDEAZ.md` for the deeper backlog (DEEP / UNDERNET sectors, more bosses,
rail-width synergy, etc.) once 1–4 are done.
