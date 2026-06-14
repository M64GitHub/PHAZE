# HANDOFF — read me first, then delete me

A bridge for a fresh session (the previous one ran out of context mid-flow).
Everything below is current as of commit `5cc055f` (2026-06-14). Authoritative
detail lives in `CHANGELOG.md` (per-version, with **Learned** notes), the
`IDEAZ*.md` design docs, and the code. This file is the *map*.

> Auto-loaded each session: `CLAUDE.md` + the memory index (`MEMORY.md`).
> Two memories matter most: **smb-preserve-level-content** (never re-author
> levels — transpose/insert, keep all content) and **smb-phaze-rename-direction**
> (the PHAZE rename, not yet applied — see bottom).

---

## ▶ IMMEDIATE NEXT TASK: UI polish (user chose all four; do in this order)

1. ~~**Sector title cards**~~ ✅ **DONE (v0.13.0, `card.zig`).** Pixel block-font
   banners that converge from data particles → sweep → dissolve, themed per
   sector, plus a **SECTOR CLEARED** card on the portal. Drawn into the frame
   (not tty), so they screenshot-verify. User verified & loves it. Feel knobs
   live in `card.zig` (assemble/hold/fade timing, `MAX_CELL` size) +
   `cfg.LEVEL_DONE_DWELL`. Phase-level cards ride the warmth swap (gold↔cyan on
   flip) by design — pin R==B if that ever needs to be hue-stable.
2. ~~**HUD glow-up**~~ ✅ **DONE (v0.14.0).** `renderHud` is now a two-tier deck
   (tty text top row / glowing pixel widgets bottom row — they can't collide).
   Distinct hard-edged weapon hues (`pal.HUD_*`), active pip pulses to white +
   inactive dimmed/desaturated, neon baseline, `SHIELD` label over its bar
   (`cfg.HUD_SHIELD_RX`). Rail-cells widget removed. Plus a **reward/info toast
   feed** (`card.Toast`): transient pixel lines ("+100", "RAIL +1", "SHIELD +1",
   "KEY!", "CHECKPOINT", …) that flash → white → fade, latest-cancels. Triggered
   from `game.zig` via `notify()` / `award()`. User verified & loved it.
3. **Screens pass** ← **start here.** title, difficulty select, pause, game-over,
   and a proper end-of-run **victory** screen — cohesive styling + transitions.
   (The tty GAME OVER / SYSTEM CLEAR banners in `main.zig` are still the old
   plain `tty.center` text — prime candidates for the `card.zig` pixel treatment.)
4. **Combo / style meter** — chained kills → score multiplier + an on-screen
   readout that brightens as it builds.

(These come from the "Juice / make it real" set in `NEXT-STEPS-QUESTIONS.md`.)

---

## Where the game is now

**Title:** still "S.M.B. — SUPER MEGA BLASTER" in the tree, but the user
decided to rename it **PHAZE** (subtitle **RUN · GUN · FLIP**) and open-source
it as a **movy 0.3.0** showcase — see the PHAZE memory + the recipe at the
bottom. Not applied yet.

**Progression — 5 levels (Chapter 1).** `leveldata.LEVELS`, indices:
- 0 **TRANSIT-01** — cyan, no phase, music1. Intro. Now has a **vertical leg**
  (mid-section transposed up, `=` ladders).
- 1 **FIREWALL-02** — gold, **phase**, music2. Polarity rooms. Flat (stays as-is).
- 2 **QUEST-03** — gold, **phase**, music3. The 400-wide quest (keys/doors,
  collapse bridges, mirrors, lasers). Now has a **vertical leg** too.
- 3 **CORE-04** — **magenta**, no phase, music4. The dedicated **vertical
  ascent** sector (tall level, camera scrolls up).
- 4 **DUALITY-CORE** — gold, phase, musicB. The boss (moved to the finale).

`zig build run -- --start N` jumps to level idx N (0–4). `--levelshot N F out.png`,
`--map out.png N` (now renders **full height** for tall levels).

**Shipped this session** (see CHANGELOG 0.6.0 → 0.12.0): parallax bg glow-up
(megastructure/beams/haze/fg-cables/per-theme skylines); moving platforms
(trams/elevators/**phase-trams**) + conveyor/crumble/**collapse** tiles;
**keys & colored doors** + **multi-checkpoint**; MIRROR enemy + timed laser;
the QUEST-03 redesign; the CORE magenta theme + vertical L4; **per-level +
boss music** (`LevelDef.music`); the two embedded-geometry crash fixes; and the
**true vertical legs** in L1 & L3 (transpose, content preserved).

## Hard rules / decisions to honor

- **Magenta = NO-PHASE theme, always.** Tinting a phase level pink kills the
  flip (magenta is invariant under the R↔B warmth swap). Phase levels = gold
  FIREWALL theme. (We tried pink-L2 and reverted it.)
- **Never re-author a level.** Preserve ALL existing content; transpose/insert
  only. The user edits `leveldata.zig` himself — keep tuning as data.
- **Communicate phase/danger by brightness, not hue** (the swap scrambles hue).
- **Stepped animation clocks** (`@floor(t*N)/N`) so static rows stay byte-identical
  (dirty-row output). **Commit code only — leave the user's `assets/music/` alone.**

## Roadmap beyond UI polish (from IDEAZ/IDEAZ2/IDEAZ3)

- **Chapter model:** 3 levels → boss → an upward transition → next chapter.
  Chapter 2 = three fresh levels + the (recurring, oft-seen, softened) boss +
  another ascent.
- **PHAZE rename + open-source** as a movy 0.3.0 showcase (see recipe below).
- Deeper backlog (`IDEAZ.md`): DEEP / UNDERNET sectors, more enemies
  (WALKER-HEAVY, SPLITTER, WALL-CRAWLER), weapons (MINE, CHARGE-PULSE),
  beat-reactive grid, damage vignette, teleport pads, staggered/phased lasers.

## The design docs (what each is)

- `IDEAZ.md` — the original open backlog (built items checked off).
- `IDEAZ2.md` — the "polishing push" plan (background → trams → L2), all shipped.
- `IDEAZ3.md` — the L3 "quest" sidestep + the chapter model + key/door system.
- `NEXT-STEPS-QUESTIONS.md` — the agreed 1–4 roadmap (Juice → CORE → Combat →
  finish-L2); UI polish is the "Juice" item, now in progress.

## Dev-loop reminders

- `zig build` (ReleaseFast). Screenshot-verify everything; never assume.
- `--shot`/`--levelshot`/`--map`/`--title-shot` write PNGs you can Read. Wide or
  tall maps exceed the image reader — downscale with `sips --resampleWidth 1400`.
- The **demo bot runs right + jumps; it can't climb vertical `=` ladders or beat
  bosses** — verify those via `--map` (full structure) + a long soak (no crash).
- Soak (`--shot 2500+`) before committing; watch for crashes/GPA leaks.
- Audio is unhearable headless — the per-level music mix is the user's ear.

---

## PHAZE rename recipe (apply on a branch when the user is ready)

From memory `smb-phaze-rename-direction` — tested + approved in a deleted
worktree, lives nowhere in git. In `src/title.zig` logo render unless noted:
1. Swap S/M/B 5×7 glyph bitmaps → P/H/A/Z/E; `letters = { &P,&H,&A,&Z,&E }`;
   drop the period-dot logic; `TOTAL_W = LETTER_W*5 + GAP*4`.
2. Remove the per-cell darker bottom-row `f.hline(... b*0.72)` (faux-3D banding
   the user disliked).
3. Brighter base: `0.55→0.80`; shimmer `±0.07→±0.08`; sweep `*0.45→*0.40`; idle
   glow `0.10→0.16`. Keep the shimmer + sweep motion.
4. Subtitle (`main.zig`, title state ~row 19): `tty.center` →
   `"R U N      G U N      F L I P"`.
