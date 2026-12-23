# PHAZE — RUN · GUN · FLIP — working notes for Claude

A neon, blocky run'n'gun for the terminal, built on the **movy** engine
(Zig 0.15.2). Tron aesthetic: cyan = friendly, orange = hostile, deep teal
world; everything is glowing rectangles. Read `README.md` for the player-
facing pitch, `CHANGELOG.md` for the full feature history (its **Learned**
sections are the condensed lessons), and `IDEAZ.md` / `IDEAZ2.md` / `IDEAZ3.md`
for the design backlog & plans.

**If `HANDOFF.md` exists, read it first** — it's the current cross-session
state + the immediate next task. (Game is named **PHAZE** (subtitle RUN · GUN ·
FLIP), 6 sectors: TRANSIT · FIREWALL · QUEST · CORE-ascent · UNDERNET-05 ·
DUALITY-CORE boss. **Rule: magenta = no-phase theme.**)

## Build / run

```sh
zig build                 # ReleaseFast by default
zig build run             # play (needs a >=110x38 terminal)
zig build run -- --start 6  # jump to a sector (1=transit 2=firewall 3=quest 4=core 5=undernet 6=boss)
zig build run -- -d hard    # difficulty: easy|normal|hard (also pickable on title)
zig build -Daudio=false   # compile without miniaudio (no frameworks linked)
zig build edit            # build + run the WYSIWYG level editor (phaze-edit; see EDITOR.md)
zig build run -- --levels custom-levels       # play a custom level pack (level-N.txt)
zig build run -- --levels custom-levels --start 3  # ...starting at the pack's 3rd level
```

The movy engine is now a **pinned fetched package**: `build.zig.zon` references
`github.com/M64GitHub/movy` **v0.4.0** by url+hash, so the build uses a *read-only*
copy in the zig cache (`~/.cache/zig/p/movy-0.4.0-…/`) — **you can't edit movy
in-repo.** It provides what PHAZE builds on: `movy.Frame` (glow framebuffer +
composite `vignette→scanline→warmth→flash`, with **public `solid`/`glow` `[]V3`
buffers**), `movy.color.V3`, `movy.DiffOutput` (dirty-row output + writer thread),
`movy.input.detectKittyKeyboard`. To CHANGE movy: edit the user's local movy repo,
cut a new tag, bump the url+hash here. Often you can instead work around a missing
movy effect **in-game** by touching the public framebuffer before `composite()` —
e.g. the chromatic split shifts `f.solid`'s R/B channels itself (movy has no chroma).

## Release

Full flow + checklist: **`RELEASING.md`**. `tools/release.sh 0.9.0` → `dist/phaze-v0.9.0-{macos-arm64,macos-x86_64,linux-x86_64,linux-arm64}.tgz`
+ `SHA256SUMS` (gitignored). Ships only the 19 wired tracks — never `assets/music/album/`
(the user's soundtrack-album copies, gitignored). Player README for the package:
`tools/release/README.md`. Assets resolve next to the binary (`audio.zig`
`findAssetRoot`), so any new asset loader must go through `audio.resolve`-style rooting.
Publishing = tag + GitHub Release with the tgz files attached; the repo is private
until the user says go.

## The dev loop — you can SEE the game (use this constantly)

The game runs **headless** and writes a 6x PNG you can `Read`. This is the
primary way to verify visuals without a tty. Always screenshot-verify
changes; never assume.

**A shot captures only the pixel framebuffer**, though — terminal-text
overlays (the HUD score/difficulty/`SHIELD xN` labels and the title menu,
drawn via `tty`/`putStrXY`, not into the frame) are INVISIBLE in the PNGs;
verify on-screen text by playing in a real terminal. Audio is likewise
unhearable headless: `--gen-sfx`, then sanity-check WAVs by measuring (peak /
zero-crossing brightness / low-band energy) — but the mix and feel are the
user's ear.

```sh
zig-out/bin/phaze --shot 300 out.png [x]     # demo-bot plays N frames -> PNG (opt spawn x px)
zig-out/bin/phaze --levelshot 2 250 out.png  # demo-bot on level idx, frame N -> PNG
zig-out/bin/phaze --map out.png 1            # whole level idx in one wide PNG
zig-out/bin/phaze --title-shot 220 out.png   # title screen
zig-out/bin/phaze --gate-shot out.png        # resize gate
zig-out/bin/phaze --bench 600                # timing only (HEADLESS FPS LIES — see below)
zig-out/bin/phaze --gen-sfx                  # regenerate assets/sounds/*.wav
zig-out/bin/phaze --audio-test               # init audio, play a few, exit
zig-out/bin/phaze --export-levels DIR        # dump built-in LEVELS -> editable level-N.txt pack
zig-out/bin/phaze --export-video DIR 1500 [cols] [--start N] [--title-frames N]
                                             # record title + bot play: DIR/frame_NNNNNN.png
                                             # (WITH the tty text) + DIR/audio.txt cue sheet
                                             # teaser scenes: [--at X Y] [--bot run|phase|arsenal|roto|boss]
                                             # [--warmup N] [--unlock]  (src/main.zig sceneBotInput)
python3 tools/teaser.py all                  # 60 s 1080p60 teaser -> teaser/teaser.mp4 (scenes in SCENES;
                                             # render N / sheet N / audio / video steps; teaser/ gitignored)
zig-out/bin/phaze --levels DIR               # play a custom pack (level-N.txt)
python3 tools/reach.py LEVEL_5 [--map]       # is a level beatable? (no rebuild needed)
python3 tools/reach.py --all                 # check every level
```

**Verify a level is *beatable* without playing it** (the demo bot can't climb,
beam a ROTO gate, or teleport): `tools/reach.py` parses `leveldata.zig`, models
the jump envelope + the gated chain (ROTO → keys → teleport) and asserts the exit
**portal is reachable** (which implies any item gating it is too). It's calibrated
so the shipped L1–L4 + boss all pass; it catches unjumpable gaps / spike-walls /
walled-off regions / unreachable items. **Run it after any level edit.** It's
conservative (a flag is almost always a real block); tune the jump constants at
the top of the file if it ever disagrees with real play.

The demo bot (in `main.zig botInput`) runs right / jumps / fires; it can't
play skillfully (won't clear FIREWALL's phase walls or beat the boss).
**To screenshot a hard-to-reach state, force it temporarily** (e.g. unlock
weapons + pin the bot + force a boss split), capture, then **revert the
debug edit**. The player sprite/pickups are tiny — crop+enlarge with
`sips -c H W --cropOffset Y X in.png --out c.png && sips -z 360 360 c.png ...`
(note sips offset order is **Y X**). Find the player by viewing the full
shot first; the camera centers it (clamped at level edges).

## Repo map (`src/`)

- `main.zig` — entry, terminal loop, demo bot, headless modes
- `cli.zig` — command-line parsing → `Command` (mode) + `GameConfig`
- `config.zig` — **all tuning constants** (physics, fx, weapons, boss, phase,
  shield) + `Difficulty`/`GameConfig`/`cfg.active` (difficulty scaling)
- `game.zig` — orchestrator: state machine, collisions, weapons routing, HUD, multi-level
- **rendering = `movy.Frame`** (the engine now owns it): solid + persistent glow buffers, composite (vignette/scanline/**warmth**/flash/tint), `savePng`. Set `f.warmth = phase_warm` for the polarity swap. (`gfx.zig` was removed — it lived here until it was upstreamed into movy.)
- `pal.zig` — the palette; all colors live here. The `V3` float-color type + `v3()` are re-exported from `movy.color` (`pal.toRgb`/`fromRgb` are thin wrappers).
- `level.zig` — tiles, Living Grid energy, phased gates, pickups, render; `LevelDef`
- `leveldata.zig` — ASCII levels + baked `LEVELS`; `pub var active` is the level set the game actually plays (repointed by `--levels`)
- `levelfile.zig` — the `level-N.txt` pack format (parse/serialize) + `loadPack` for `--levels` and the editor; single source of truth for the on-disk format
- `editor.zig` + `editor_main.zig` — the **phaze-edit** WYSIWYG level editor (2nd exe, no audio): reuses `Level.init`/`render`, overlays cursor/markers/mover envelopes; `T` playtests via a spawned game. See `EDITOR.md`.
- `card.zig` — the pixel block-font system (5×7 glyphs): sector title **cards**
  (converge→sweep→fade), the reward/info **toast** feed, and `drawText`/
  `drawCentered`/`textWidth` (reused by the modal screen headlines + the victory
  debrief's rolling FINAL SCORE). Anything that draws glowing pixel text routes here.
- `player.zig`, `camera.zig`, `bg.zig`, `weapons.zig`, `enemies.zig`, `boss.zig`, `particles.zig`, `fx.zig`, `title.zig`, `gate.zig`, `input.zig`
- `audio.zig` + `audio/ma_shim.c/.h` + `vendor/miniaudio` — audio (comptime-gated by `-Daudio`)
- `sfxgen.zig` — procedural SFX synthesis (`--gen-sfx`); dark/mystic, **D-minor** + shared `dDrone` bass, with PWM + `echo` helpers
- **terminal output = `movy.DiffOutput`** (`.threaded`): dirty-row encoder + non-blocking writer thread. (`termout.zig` was removed — DiffOutput is a superset; F1 perf reads use `dout.lastWriteMs()`/`droppedFrames()`/`rows_emitted`.)

## Conventions & hard-won gotchas

- **Terminal output is the real cost, not the sim** (~0.08 ms/frame sim).
  Under tmux/ssh a full-frame ANSI write blocks the loop. Output is
  dirty-row diffed on a writer thread; the render loop must **never block**
  on stdout. `--bench` excludes the terminal write, so its FPS is fiction;
  the in-game **F1** overlay shows real `upd/gfx/term` ms.
- **Animations must use stepped time clocks** (`@floor(t*N)/N`) so visually
  static rows stay byte-identical between frames — otherwise the dirty-row
  diff re-sends everything.
- **tty text (`putStrXY`) is byte-based — keep it ASCII-only.** A multi-byte
  UTF-8 char (em-dash `—`, etc.) desyncs the terminal's column count for the rest
  of that row: garbled glyph (`—`→`â`) + a dropped border cell. The pixel
  card-font handles UTF-8 fine; the raw tty stream does NOT. (Bit the editor's
  help/preview hints; headless PNGs can't catch it — it's live-stream-only.)
- **Polarity palette swap is a symmetric R↔B channel mix** (`movy.Frame.warmth`,
  graded *before* the flash). Communicate phase/danger state by
  **brightness** (filled/bright = interacting now), never hue — the swap
  scrambles hue on purpose.
- **Phase rule (FIREWALL/boss):** same phase = intangible & safe (pass
  through, absorb bolts → charge rail); opposite = solid & dangerous.
- **Scanline post-fx stripes flat fills** → small sprites look banded. Add
  internal detail / vertical elements, not bigger fills.
- **Cosmetic juice belongs on MEANINGFUL events, not frequent ones** — the
  pickup aura felt great on a shield, confetti-soup on cubes. Gate flourishes to
  rare/significant triggers. Player-anchored fx (the aura **orbiters** in
  `particles.zig`, a pool separate from world particles) must recompute from the
  live player centre each frame — world particles can't track a moving anchor.
- **Keep the player minimal & geometric**, animated via motion/color
  (spine pulse, sweep-spark, bob), NOT detail. Busy mech designs were
  rejected. Hitbox is 4×8; cosmetic overhang (arm/shoulders) is fine.
- **No terminal key-release events:** held keys use refresh-on-event
  hold-windows (long fresh press, short repeats). `--kitty` (autodetected)
  gives real press/release. Game speed is frame-locked — don't lower FPS.
- **Hit-stop stays low** (1–6 frames, `HITSTOP_*`); frame pacing is
  deadline-based so one slow frame doesn't cascade.
- **Verify reachability, not just liveness** (the boss once soaked fine but
  was unhittable — hovered above all horizontal weapons).
- **Zig 0.15 traps hit here:** `@min`/`@intFromFloat` range-narrow result
  types (cast explicitly), `@abs` returns unsigned, `std.mem.eql` can't
  compare structs, `build.zig.zon` fingerprint is compiler-suggested,
  no default fn params.

## Controls

move `←→`/`A`,`D` · jump `↑`/`W`/`K` · fire `SPACE`/`J` · weapons `1`–`5`/`TAB`
· flip polarity `F` · shield `↓`/`S` · ROTO aims with `←→` while firing (planted) · pause `P`
· music `M` (bg track) · FX `X` · restart `R` · perf `F1` · next-level (debug) `N` · freeze for screenshots (undocumented: grave/backtick — halts the sim, no PAUSED overlay) · quit `ESC`/`Q`

## Workflow norms

- After changes: `zig build`, then screenshot-verify, then a long
  `--shot`/`--levelshot` soak (no crash / GPA leak) before committing.
- Tuning goes in `config.zig`; colors in `pal.zig`.
- Commit when a feature is done + verified; end messages with the
  Co-Authored-By trailer. The user reviews feel by playing — flag what
  only they can judge (game feel, balance, audio).
