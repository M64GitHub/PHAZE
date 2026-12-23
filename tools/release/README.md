# PHAZE — RUN · GUN · FLIP

A neon block run'n'gun for the terminal. Six big sectors, a polarity-flip combat
mechanic, a duality-core boss, 19 tunes, and a WYSIWYG level editor.

https://github.com/M64GitHub/PHAZE

## Play

```sh
./phaze                  # play (terminal of at least 110x38 cells)
./phaze -d hard          # difficulty: easy | normal | hard (also on the title)
./phaze --start 3        # jump to a sector (1-6)
```

You can start it from any directory; it finds `assets/` next to the binary.
Keep the folder together.

Best in a terminal that speaks the kitty keyboard protocol (kitty, ghostty,
wezterm, foot, recent iTerm2): real key press/release, tighter platforming.
It's autodetected.

### macOS: "cannot be verified" / "unidentified developer"

The binaries are not notarized by Apple. After unpacking, run once:

```sh
xattr -dr com.apple.quarantine .
```

(inside the unpacked folder), then `./phaze` starts normally.

No way on? Flip (`F`) and look again. Violet blocks with a dot are crates: shoot them.

## Controls

| action  | keys                            |
| ------- | ------------------------------- |
| move    | arrow left/right, `A` `D`       |
| jump    | arrow up, `W`, `K`              |
| fire    | `SPACE`, `J`                    |
| weapon  | `1`-`5`, `TAB`                  |
| flip    | `F` (polarity)                  |
| shield  | arrow down, `S`                 |
| pause   | `P`                             |
| restart | `R`                             |
| music   | `M`                             |
| sfx     | `X`                             |
| quit    | `ESC`, `Q`                      |

## Make your own levels

```sh
./phaze-edit                    # editor on ./custom-levels (T = playtest)
./phaze-edit levels             # open the shipped sectors to remix
./phaze --levels custom-levels  # play a folder of level-N.txt files
```

- `levels/` holds the six built-in sectors as an editable pack.
- `custom-levels/` holds two samples to start from.
- Full editor guide: `EDITOR.md`.

## No sound?

```sh
./phaze --audio-test
```

prints where it looks for the assets and whether the files are found.

## Credits & license

Direction, design and playtesting by m64. Code by Claude (Claude Code), engine
[movy](https://github.com/M64GitHub/movy). Sound effects synthesized in-engine.

Code: MIT (see `LICENSE`).
Music: © 2026 m64 (m64_overdrive), made with Suno. Not covered by the MIT license.
