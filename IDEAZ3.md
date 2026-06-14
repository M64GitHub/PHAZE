# S.M.B. — IDEAZ 3: the L3 "quest" sidestep

An intermediate brainstorm (2026-06-14), captured mid-polish. The big idea:
**L3 stops being a short boss-arena and becomes the game's centerpiece — the
longest level yet, a real *quest*** that remixes everything L2 taught and adds
*exploration*: keys, colored doors, collapsing one-way bridges, and
platforming riddles built from the trams / phase-platforms / crumble / lasers
we already have. The phase-tram was the spark ("a TOP addition") — lean into it.

★ = the standout / do-first.

---

## Progression reshuffle
Today: `L1 TRANSIT · L2 FIREWALL · L3 DUALITY-CORE (boss arena)`.

Proposed:
- **L1 TRANSIT** — intro (unchanged).
- **L2 FIREWALL** — polarity basics (current; tighten — "still not much going on").
- ★ **L3 — the QUEST** — longest level (≥2× L2 ≈ 400+ tiles); *every* L2
  mechanic + keys/doors + collapsing bridges + jump-riddles. Phase-reactive.
- **L4 — DUALITY-CORE boss** — moved out of the early slot, "after L3."
- **L5 — CORE, the upward ascent** — vertical sector; **magenta/pink** world;
  no phase mechanic. The finale.

**Why the boss is its own level (not the summit of the upward level):** the
boss is *phase-locked* (damageable only when you're opposite its phase; it
fires phased bolts). The upward level is meant to be **no-phase**, so a phase
boss can't cap it without re-introducing the mechanic. Cleanest: keep the boss
in the phase block — its own arena right after L3 — and let the magenta upward
level be the no-phase finale. (Alt later: re-theme the boss for the summit.)

Plumbing note: it's mostly the `leveldata.LEVELS` order + new level defs, but
**watch weapon-unlock placement** — SEEKER must come before the mirror rooms,
ROTO before the boss.

---

## ★ NEW system: keys & colored doors  (what makes it a "quest")
This is the headline new mechanic — it turns "run right" into "explore + fetch."
- **Key** pickup — a small pixel key icon, a distinct colour; on pickup sets
  `have[colour]` and shows in the HUD.
- **Door** tile — solid until you hold the matching key, then opens (stays
  open). Reuses the pickup + tile + solidity systems — roughly the shield's
  scope of new code.
- **Placement *is* the design:** door on the main path, key off it (up a hard
  climb, past enemies, behind a riddle) so the level *forces* the detour.
- **Colour under polarity:** the R↔B warmth swap leaves swap-stable hues alone,
  so phase-level keys/doors should be **green / violet / magenta / white**
  (read the same in both phases). Avoid amber/cyan keys in a phase level —
  they'd change colour on a flip and confuse identity.

## ★ The "commit" loop — collapsing one-way bridges
"Once the bridge is destroyed you can't go back" → use it to *build* the puzzle,
not just block it:
1. Cross a **collapsing bridge** (crumble that doesn't respawn) → it's gone, no
   backtrack. You're committed.
2. Forward is a **locked door** (or a pit) — you can't just run on.
3. The only out is a **key detour** — a side/up route, now that you're on this
   side, to the key; guarded by enemies + a platforming gauntlet.
4. Key → door opens → continue. *Commitment is the puzzle.*

Repeat 2–3× across L3 with rising difficulty.

## Riddle patterns (mostly level data — composable from existing parts)
- **Platform-to-platform jumps** mixing **solid trams**, **phase-trams** (only
  there in one phase) and static ledges — you read both worlds mid-jump.
- **Moving block through a laser corridor** — ride a tram between blinking
  beams; timing + a vehicle at once.
- **Vertical key-grab** — race UP a stack of **crumbling blocks** that vanish as
  you land, reaching a key at the top before the floor is gone (camera already
  clamps Y; crumble + trams exist).
- **Phase-gated fork** — a junction where blue opens one route, red the other;
  the key is down the harder fork.

## The magenta / pink question (the technical catch)
Magenta is **R ≈ B**, and our phase flip is a symmetric **R↔B swap** — so a
magenta *world* would look **identical in both phases**, killing the flip's
full-screen spectacle. Therefore:
- **L3 stays phase-reactive** (cyan↔gold, or a tuned variant) — the flip must
  still recolor the world there.
- **Magenta → L5** (the upward, no-phase sector) — perfect there, and
  swap-invariance is irrelevant. (Matches your own fallback.)
- Stretch option: add a **cyan↔magenta** grade to movy (an R↔G mix, not R↔B)
  so a phase level *could* be pink AND still flip — engine work, deferred.

---

## Effort / sequencing
- **Keys/doors** — medium-new (one system; reuses pickups + tiles + HUD).
- **Collapsing bridge** — cheap (a no-respawn crumble variant + a flag).
- **L3 itself** — big level-design (400+ tiles, python-built, screenshot-soaked).
- **Reorder + boss move** — small (`LEVELS` order + weapon placement).
- **Magenta L5** — a palette block + a `bg` theme variant (we already branch bg
  per theme).

My take on order: build the **keys/doors system + collapsing bridge first**
(they unlock the quest), then author **L3** around them; the upward **L5** with
magenta naturally follows as the climax. This is a **major workstream** — it
reprioritizes `NEXT-STEPS-QUESTIONS.md` (Juice → CORE → Combat → Finish L2).

## Decisions (resolved 2026-06-14)
1. **Boss = a recurring CHAPTER-END.** Not a one-off finale: a boss caps **every
   3rd level**, marks a "chapter end," and is **tuned easier than now** — the
   morph/split fight is very satisfying and we want players to hit it more
   often. After each boss, an **upward level** transitions to the next chapter.
   It stays phase-locked, so it lives in the phase block (its own arena after
   L3). → near-term order: `L1 · L2 · L3 quest · L4 boss (easier) · L5 upward`.
2. **Magenta → the upward level** (no phase there; L3 stays cyan↔gold so the
   flip keeps its spectacle). The cyan↔magenta engine grade is shelved.
3. **Building the L3 quest now** — keys/doors system + collapsing bridge first,
   then author L3, then reorder + ease the boss. (The upward/magenta level and
   the Juice pass follow.)

## Chapter model (the bigger frame)
The game becomes **chapters of 3 levels**, each: *3 themed levels → a
(recurring, satisfying, not-too-hard) boss → an upward transition level → next
chapter*. Chapter 1 = TRANSIT · FIREWALL · QUEST → DUALITY-CORE → CORE-ascent.
