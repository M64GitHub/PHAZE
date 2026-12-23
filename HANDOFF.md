# HANDOFF — read me first (PHAZE)

> ## ⚡🌀 PHAZE on. 🌀⚡
> *— m64 & Claude's motto. RUN · GUN · FLIP. Bring the energy.*

A bridge for a fresh session that starts with **zero prior context**. Current as
of **v1.0.0 — the PUBLIC RELEASE** (2026-12-12, `main`). PHAZE is public at
**github.com/M64GitHub/PHAZE** with downloads for macOS + Linux and a 60 s teaser.
Authoritative detail lives in `CLAUDE.md` (auto-loaded project notes),
`CHANGELOG.md` (per-version, with **Learned** sections), `README.md` (player
pitch), **`RELEASING.md`** (the release flow), `EDITOR.md`, and `IDEAZ*.md` /
`NEXT-STEPS-QUESTIONS.md` (design backlog). This file is the *map* + the roadmap.

> Auto-loaded each session: `CLAUDE.md` + the memory index (`MEMORY.md`).
> Memories that matter most: **smb-release-plan** (v1.0.0 out, repo PUBLIC: ask
> before pushes/releases), **smb-music-rights-album** (the music is m64's own,
> Suno Pro; `assets/music/album/` is gitignored, never packaged),
> **smb-preserve-level-content** (never re-author levels — transpose/insert, keep
> all content), **brainstorm-embrace-then-filter**.

---

> ## 🌍 v1.1.0 — THE WORLD GETS BIG (branch `release-1.1.0`, December 2026)
> - **Levels:** all six sectors extended by inserting, never re-authored; the originals are in
>   there tile by tile. Built by scripts from text files, brought in with
>   `tools/import_level.py level-N.txt` (export and compare afterwards).
> - **Engine:** music zones, night sky + moons, the C64 screen, the sleeping boss (`arena:`),
>   bigger limits; header lines in `EDITOR.md`. **Fixed bugs + lessons:** CHANGELOG `1.1.0`.
> - **Proof of play:** a bot with the game's real physics clears every sector; it lives outside this
>   repo, as do the level scripts, the design notes, the soundtrack video and the X teaser
>   (m64's workspace `phaze-ost`, its README is the map). `tools/reach.py` is too simple for these sectors.
> - **Lesson of the release:** m64 stood still on a lift and fell through. The bot had hopped over that
>   bug for hours of play without a word. Let people play.
>
> ## 🚀 v1.0.0 — RELEASED & PUBLIC (2026-12-12)
> - **Release:** github.com/M64GitHub/PHAZE/releases/tag/v1.0.0 — 4 tarballs
>   (macOS arm64/x86_64 13+, Linux x86_64/arm64 glibc 2.28+), `SHA256SUMS`, and
>   `phaze-v1.0.0-teaser-1080p.mp4`. The repo is **public**: pushes to `main`
>   are visible to everyone — use branches for experiments, ask before pushing.
> - **Release flow:** `RELEASING.md` + `tools/release.sh <ver>` (cross-builds,
>   packs, checksums; the player README is `tools/release/README.md`). Assets
>   resolve next to the binary (`audio.zig findAssetRoot`).
> - **Teaser:** `python3 tools/teaser.py all` → `teaser/teaser.mp4` (gitignored).
>   Scenes in `SCENES`; bots in `main.zig sceneBotInput` (`smartMove` lookahead
>   lands its jumps; the boss bot uses shield + ROTO + phase flips).
>   `teaser/teaser-720p.mp4` (6.8 MB) is the one embedded in the README.
> - **README** reworked: two phases up front, a 30-second how-to, arsenal + sector
>   galleries (`docs/img/`), the teaser video embedded by m64 via GitHub.
> - Session detail: CHANGELOG `1.0.0`, `0.34.0` (teaser), `0.33.0` (packaging),
>   `0.32.0` (video export).
>
> ## ▶ NEXT
> 1. ~~More levels~~ — done in 1.1.0. Next: listen to players, difficulty, more secrets.
> 2. **Local HIGHSCORE**, woven into the UI: best run score on the title screen,
>    FINAL SCORE vs **BEST** + a "NEW RECORD!" flourish in the victory debrief
>    (`main.zig` SCORE_ROLL), maybe a HUD BEST. Persist locally (a small file next
>    to the binary / a config dir; handle first run + missing file). Lean on
>    `card.zig` for the glowing digits.
> 3. **The soundtrack album** — release the music separately, starting from
>    `assets/music/album/` (19 takes, named by their ID3 titles).
>
> Feel/balance still open (m64's to judge by playing): the ROTO-swarm fight, the
> L1–4 foe density, the pickup-aura radius.

## 🛠️ The level editor — how it's wired (an earlier session's work)

`phaze-edit` was built on the separate **`level-editor`** branch and **adopted**
here checkout-not-merge (3 new sources + EDITOR.md; one additive `build.zig`
block — the game source was never auto-merged). What landed, in 5 commits:

1. **Adopt** (`e4124df`) — editor compiles in-tree + `--selftest` PASS; fixed the
   only API drift since its `a5d9b80` fork (two non-exhaustive switches).
2. **Catch up** (`b3b065e`) — palette/legend/colours now cover the ROTO gate
   (`Y`/`G`), the 3 newer enemies (`w`/`W`/`z`), and the `undernet` theme.
3. **`--levels <dir>`** (`ae3f4dd`) — the game plays a runtime pack of
   `level-N.txt` (`levelfile.loadPack` → arena → `leveldata.active`).
4. **Playtest `T`** (`3582b32`) — the editor saves + spawns the game on the
   current level + returns.
5. **Docs** — EDITOR.md, CHANGELOG `0.30.0`, this file, CLAUDE.md.

- **Verified headless:** both binaries build; editor selftest + render; custom
  packs load & play in-game (theme/ROTO/enemies/music correct); OOB clamp; soak
  clean; baked game + `reach.py --all` unchanged. **Not headless-checkable:** the
  live `T` handoff (needs a tty) — your call to feel.
- `custom-levels/` ships two sample packs: `level-1.txt` (TRANSIT-01) and
  `level-2.txt` (SHOWCASE — an undernet demo of `Y/G/w/W/z`).
- A throwaway **`level-editor` branch + the `../phaze-edit` worktree** can be
  retired once this merges.

## ⚙️ Practical state — READ THIS FIRST

- **The game is named PHAZE** (subtitle **RUN · GUN · FLIP**). The binary is now
  **`zig-out/bin/phaze`** (renamed from `smb`; build.zig + build.zig.zon updated,
  new fingerprint). The repo *directory* is still `smb` and the memory slugs keep
  the `smb-` prefix — harmless, left as-is. `CHANGELOG` history keeps the old name
  (accurate for its time); the rename is logged in `0.15.0`.
- **The L5 / content chapter is MERGED to `main`** (fast-forward; tip `0289c2e`).
  Everything below is on `main`. The branches `l5-finale` and `ui-sector-title-cards`
  are obsolete (fully merged) and can be deleted. (`level-editor` is a separate
  worktree project — leave it.)
- The working tree usually shows uncommitted `assets/music/*.mp3` churn — that's
  the user's. **Never touch `assets/music/`** beyond the wired tracks. (The **7 used
  tracks** — `musicI` + `music1`–`music5` + `musicB` — ARE now committed; the user's
  many *candidate* tracks stay untracked, his to curate. The procedural
  `assets/sounds/*.wav` are ours — regenerated by `--gen-sfx`, committed.)

## 🎵 Latest — soundtrack wired + L5 soft-lock fixed (DONE, on `main`)

Two things landed this session, both verified + committed:

- **Soundtrack** (`0.28.0`, `9c075f9`) — the **title/intro** has its own track
  (`musicI.mp3`) that hands off to the level track on START and is restored on
  return-to-title; **UNDERNET-05 got its own `music5.mp3`** (was sharing CORE-04's
  `music4`). Per-sector map is in `leveldata.zig`; intro wiring in `main.zig`
  (`TITLE_MUSIC`). The **7 used tracks are committed**; *candidate* tracks remain
  the user's, untracked.
- **UNDERNET-05 soft-lock FIXED** (`0.29.0`, `9f97acd`) — UL was a one-way pocket:
  you could drop in and grab the ROTO but never climb back to the spine. Fixed with
  an **additive return ladder** up UL's right margin (re-gen `tools/gen_undernet.py`).
  **`reach.py` now models the ROTO carry-back** (round-trip), so a stranded pickup
  cascades to BLOCKED — this class of trap can't silently pass again. The L5
  ROTO → `Y` node → `G` gate flow is whole. (Remaining L5 work is pure FEEL.)

## 🆕 Last chapter — L5 / content (MERGED to `main`)

The giant finale **UNDERNET-05** + new mechanics + an eye-candy pass + a headless
reachability verifier. **L5 is `reach.py`-verified BEATABLE — the remaining work is
playtest FEEL** (density / difficulty / flow), not "is it possible".

```
0289c2e  cut the beat-reactive grid (tempo, not worth it)        <- main tip
18144fe  eye-candy: projectile trails, juicier deaths, chroma split
1a78820  pickup spin: orbiting particles + rotating flare-ring on collect
01e93d7  redesign UNDERNET-05 -> 600x120 tall/vertical/dense (verified)
60982b8  tools/reach.py — headless level reachability verifier
c14543a  UNDERNET theme + UNDERNET-05 (first pass, was 660x32 & too flat)
a595790  3 new enemies (wall-crawler, walker-heavy, splitter)
c7c3153  ROTO gate (beam-charged lock)
a5d9b80  teleport pads
9a76434  health system + damage vignette
4f93911  (juice phase — the previous chapter)
```

**New mechanics + authoring chars (all in `level.zig`):**
- **HP** — `5/3/2` (easy/normal/hard) via `hurtPlayer()`. Enemy **bolts** cost 1 HP
  (brief i-frames, red damage vignette, hurt SFX); **spikes/lasers/pits/body-contact
  stay instant death**. HUD HP pips sit right of the shield bar (`pal.HEALTH`).
- **Teleport pads** — digits **`1`–`9`** (matching digits = one linked two-way pair).
- **ROTO gate** — node **`Y`** (plant ROTO + hold the beam on it to charge) opens all
  **`G`** gates. New `roto_open` SFX.
- **Enemies** — **`w`** wall-crawler (clings to floor/ceiling/walls), **`W`**
  walker-heavy (2 stomps or rail, sheds shards), **`z`** splitter (→ 2 minis).
- **Theme `.undernet`** (green sprawl; `bg.drawUndernetBg`, `pal.UNDERNET_*`,
  `UNDERNET_TINT`). **UNDERNET-05** = `LEVELS[4]` (before the boss), **600×120** — a
  TALL vertical labyrinth: a central climbable spine (spawn mid) + 4 walled quadrants,
  one gated opening each (UL→UR→DR→DL). Regen `python3 tools/gen_undernet.py`;
  verify `python3 tools/reach.py LEVEL_5 [--map]`.
- **Eye-candy** — pickup **spin** (orbiting particles; ROTO = counter-rotating rings),
  a rotating **flare ring on collect** (`particles.ringBurst`), **projectile glow-trails**,
  **juicier deaths** (white shockwave + spinning shrapnel), and **chromatic split** on
  big hits/flips (`game.applyChroma` — in-game R/B shift of the public `solid` buffer,
  so movy needs no change). (A `--beat` tempo grid was tried and cut.)

**🛠️ Tooling (`tools/`):** `reach.py` verifies a level is beatable headless (jump
envelope + gated chain → portal reachable; calibrated so L1–L4 + boss pass).
`gen_undernet.py` regenerates UNDERNET-05. **Run `reach.py` after any level edit.**

**▶ Playtest checklist (only the user can judge — headless can't):**
- **L5 is `reach.py`-verified beatable** — so playtest is FEEL: density (too many /
  few enemies?), difficulty, length, does the spine + quadrant flow read clearly.
  Tune density via the `densify` threshold in `gen_undernet.py`, then re-verify.
- **Feel/balance:** **HP numbers** (5/3/2); the **`hurt` SFX** (a touch bright — say
  the word to darken); the **damage-vignette** intensity.
- **L5 music** = `music5.mp3` now (its own track); intro/title = `musicI.mp3`. ✅ done.
- **NEW — UL return ladder:** after grabbing the ROTO you now climb back up UL's
  right margin to the spine. Geometry is reach.py-verified; the **climb-back feel**
  (rung spacing — currently every 3 rows, staggered) is the user's to judge.

**Backlog (the merge to `main` is DONE):** refine L5 feel from playtest ·
SPLITTER shard-cancel (TODO) · wall-crawler corner-wrapping (v2) ·
**phase-flip-gated afterimage trail** (m64's idea, in IDEAZ) · **true audio-reactive
grid** (needs a miniaudio output-level tap — a careful C change to test live).

---

## 🏆 Previously — the "Juice / make it real" phase (DONE, now on `main`)

7 commits on the branch (newest first):
```
c06f855  end-of-run debrief + level wrap-up + real stakes
c578192  D-minor bonus flourish + run-stat foundation
7e0e04e  pickup pops + score milestones (juice)
784d25f  screens pass + PHAZE rename
4cd2f6d  SECTOR n/N readout
acf562e  HUD glow-up + reward toast feed
f73e0d9  sector title cards
```
What the game gained: **sector title cards** (new `card.zig` — pixel 5×7 block
font; banners converge→sweep→dissolve, themed per sector); a **two-tier HUD deck**
(tty text on the top terminal row / glowing pixel widgets on the bottom row so
they can't collide; distinct weapon hues `pal.HUD_*`; active pip pulses to white,
inactive dimmed+desaturated); a **reward/info toast feed** (`card.Toast`); a
**SECTOR n/N** HUD readout; **pickup pops** (`game.pickupPop` — flare ring +
homing shards + world pulse, scaled by `weight`) + **score milestones** (gold pop
+ arp every `cfg.SCORE_MILESTONE` 2500); the **screens pass** (PAUSED / GAME OVER
/ SYSTEM CLEAR as glowing pixel headlines over a `shadeRect` scrim, `drawScreen`)
+ the **PHAZE title boot sequence** in `title.zig` (assembly flash + 2 shockwave
rings + white-hot scanline trailing a gold "phase-flush" + a glowing rule); a
D-minor **`bonus` arp/bass SFX** and **`tally`** tick + `audio.playPitched`; an
**animated victory debrief** (FINAL SCORE rolls up on a rising tally → arp, with
NO-DEATH/LIVES bonuses folding in); a **per-sector level wrap-up**; and **real
stakes** (lives **6 / 4 / 3** easy/normal/hard, down from ~30 testing values).
`CHANGELOG 0.13.0 → 0.18.0` cover it all with **Learned** notes.

---

## 🧭 Where we stand + the roadmap — (the last status summary the user loved)

> **The "Juice / make it real" phase is done.** The original 4-item UI-polish plan:
> 1. ✅ Sector title cards · 2. ✅ HUD glow-up (+ reward toast feed) · 3. ✅ Screens
> pass (+ PHAZE rename + title boot sequence) · 4. ⏸️ **Combo / style meter —
> parked** (agreed it doesn't fit a spread-out run'n'gun; reframed as a "FLOW /
> momentum" idea, still in the bucket). Plus bonus juice: SECTOR n/N readout,
> pickup pops, score milestones, the D-minor flourish, the animated victory
> debrief, the per-sector wrap-up, real stakes. **The game feels finished.**
>
> **🪣 Still on the list (the bucket — nothing forced):**
> - **Housekeeping:** 🔀 merge the branch to `main`; 🏷️ the PHAZE rename is done
>   in-game + docs (repo *dir* still `smb`, optional).
> - **The content frontier (where the energy is now):** 👾 **new enemies** — incl.
>   the **ROTO swarm** (drifting cloud, dive-bombs, contact-death) — which unlocks
>   🌀 **ROTO in regular levels** (a mid-game pickup + a "sweep arena"). 🗺️ **new
>   levels** (user authors; I feed mechanics/foes) → **Chapter 2** (3 levels →
>   recurring boss → ascent). ⚡ a **FLOW meter** if we want the multiplier juice.
> - **Deeper backlog (`IDEAZ.md`):** DEEP / UNDERNET sectors · enemies
>   (WALKER-HEAVY, SPLITTER, WALL-CRAWLER) · weapons (MINE, CHARGE-PULSE) ·
>   beat-reactive grid · damage vignette · teleport pads · staggered/phased lasers.
>
> **My read:** the polish is solid enough that **content** is the natural next
> chapter — and **new enemies + the ROTO swarm** is the most exciting,
> self-contained start (pure code; it makes ROTO earn its keep). But it's the
> user's call — confirm before diving in.

---

## 🔒 Rules / decisions to honor

- **Magenta = NO-PHASE theme, always.** Magenta is invariant under the R↔B warmth
  swap, so it can't carry the polarity flip; phase levels stay on the gold
  FIREWALL theme.
- **Never re-author a level.** Preserve ALL existing content; transpose/insert
  only. The user edits `leveldata.zig` himself (keep tuning as data).
- **Communicate phase/danger by brightness, not hue** (the swap scrambles hue).
- **Stepped animation clocks** (`@floor(t*N)/N`) so visually static rows stay
  byte-identical (dirty-row output). Transient anims (cards/toasts/the debrief
  roll) re-send their rows while active — that's fine.
- **In brainstorming, embrace all ideas first; don't force a pick.** Reserve
  `AskUserQuestion` / forced forks for genuine blocking decisions once a direction
  is concrete. (The user declined a forced 3-way mid-ideation.)
- **Commit code only; leave `assets/music/` alone.** End commit messages with the
  Co-Authored-By trailer. Keep CHANGELOG updated; do NOT sweep its history.
- **tty text is invisible in headless PNGs; audio is unhearable headless.** The
  HUD score/labels, the screen stats/prompts, the difficulty selector are all tty;
  the SFX feel is the user's ear. Verify pixel parts via `--shot`; flag the rest.
- **A rolling pixel counter needs fixed width (`{d:0>6}`) + restrained glow** — at
  small cell sizes the bloom merges adjacent digits. Headlines can bloom; data can't.

## 🛠️ Dev-loop reminders

- Binary is **`zig-out/bin/phaze`** now (NOT `smb`). `zig build` = ReleaseFast.
- Screenshot-verify everything: `--shot N out.png [x]` / `--levelshot IDX N out.png`
  / `--map out.png IDX` / `--title-shot N out.png` write 6× PNGs you can `Read`.
  Crop/enlarge tiny things with `sips` (offset order **Y X**).
- The demo bot (`main.zig botInput`) runs right + jumps + fires; it CAN'T beat the
  boss or climb `=` ladders. **Force hard-to-reach states temporarily, then revert
  the debug edit.** `zig build run -- --start 6` jumps to the boss (for the victory
  debrief); `--start 5` drops into UNDERNET-05. `--start` is **1-based**: 1=transit
  2=firewall 3=quest 4=core 5=undernet 6=boss. (`--levelshot <idx>` stays 0-based.)
- New SFX: add a `s<Name>` fn + `make(...)` call in `sfxgen.zig` (append last so
  noise-free sounds don't shift the shared RNG) + add to `audio.Sound` enum +
  `file()` + `baseVolume()`; run `--gen-sfx`; MEASURE the WAV (peak/RMS/spectral
  brightness/envelope vs reference sounds — audio is unhearable headless).
- Soak (`--shot 2500+`) before committing; watch for crashes / GPA leaks.
- `card.zig` is the home for any glowing pixel text (`drawText` / `drawCentered`).
