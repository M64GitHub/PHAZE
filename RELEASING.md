# Releasing PHAZE

How a PHAZE release is built and published. One repo
(github.com/M64GitHub/PHAZE): development happens on `main` and branches; a
release is a **git tag + a GitHub Release** with the platform tarballs attached.

## What a release contains

`tools/release.sh` builds four tarballs plus checksums into `dist/` (gitignored):

| file | target |
|------|--------|
| `phaze-v<ver>-macos-arm64.tgz` | macOS 13+, Apple Silicon |
| `phaze-v<ver>-macos-x86_64.tgz` | macOS 13+, Intel |
| `phaze-v<ver>-linux-x86_64.tgz` | Linux, glibc 2.28+ |
| `phaze-v<ver>-linux-arm64.tgz` | Linux, glibc 2.28+ |
| `SHA256SUMS` | sha256 of the four tarballs |

Each tarball unpacks to `phaze-v<ver>-<os>-<arch>/`:

```
phaze  phaze-edit            game + level editor
assets/sounds/*.wav          procedural sfx
assets/music/                only the 19 wired tracks (musicI, music1-5, musicB, the district tunes)
levels/                      the 6 built-in sectors as an editable pack (exported fresh)
custom-levels/               the sample packs from the repo
README.md                    player README  <- tools/release/README.md
EDITOR.md  LICENSE
```

The game finds `assets/` next to its binary when the current directory has
none, so it runs from anywhere. `phaze --audio-test` prints where assets
resolve (the "no sound?" check).

## Checklist

1. **Everything committed and on `main`.** The script warns when tracked files
   have uncommitted changes (they'd be in the build).
2. **Verify:** `zig build`, a long soak
   (`zig-out/bin/phaze --levelshot 5 2000 /tmp/soak.png`), and a real play in
   the terminal (feel, sound).
   `tools/reach.py` only knows walking, jumping and doors: it calls the big sectors of
   1.1 BLOCKED (lifts, trams, flips). They are proven by a bot that plays the real
   physics, kept outside this repo. Look for `YOUTUBE_LINK` in the README: it must be gone.
3. **Bump the version** in `build.zig.zon` (`.version = "1.0.0"`), and add a
   CHANGELOG entry that names the release.
   (The CHANGELOG's own `[0.x.0]` numbers are the dev log; release tags use
   their own numbering.)
4. **Commit and push:** `git push origin main`.
5. **Build:** `tools/release.sh 1.0.0`.
6. **Smoke-test a package:** unpack one in a scratch dir and run it from
   *another* directory:
   ```sh
   mkdir -p /tmp/rt && tar xzf dist/phaze-v1.0.0-macos-arm64.tgz -C /tmp/rt
   cd ~ && /tmp/rt/phaze-v1.0.0-macos-arm64/phaze
   ```
   For Linux, copy the linux-x86_64 tarball to bbox and do the same
   (headless check: `phaze --shot 300 /tmp/s.png`, `phaze --audio-test`).
7. **Tag:** `git tag -a v1.0.0 -m "PHAZE v1.0.0" && git push origin v1.0.0`
8. **Publish:**
   ```sh
   gh release create v1.0.0 --verify-tag --title "PHAZE v1.0.0" \
       --notes-file notes.md dist/*.tgz dist/SHA256SUMS
   ```
   Add `--prerelease` for a test or beta build (v0.9.0 was one). Start the notes
   from the previous release's (`gh release view v0.9.0`): download table,
   unpack/run lines, macOS quarantine note, what's inside, license line.
9. **Verify the upload:**
   ```sh
   gh release download v1.0.0 -p '*linux-x86_64.tgz' -p SHA256SUMS -D /tmp/dl
   (cd /tmp/dl && shasum -a 256 -c SHA256SUMS --ignore-missing)
   ```

To fix a release's files: rebuild, then `gh release upload v1.0.0 dist/* --clobber`.

## Visibility

The repo is public since v1.0.0 (2026-12-12).

## Platform notes (why the script looks the way it does)

- **macOS minimum version.** A native build is stamped with the host OS as its
  minimum (`minos 26.x`) and won't start on older macOS, so the release uses
  explicit targets `aarch64-macos.13.0` / `x86_64-macos.13.0`.
- **macOS SDK.** The macOS 26 SDK's `.tbd` stubs list only `arm64e`, which
  zig 0.15's linker won't match to `arm64` (undefined CoreAudio symbols). The
  script picks the newest installed `MacOSX15*.sdk` and passes it as
  `-Dmacos-sdk=`. Override with `MACOS_SDK=<path> tools/release.sh ...`. If a
  future Command Line Tools update removes the 15.x SDKs, this is the place
  that breaks.
- **Linux = dynamic glibc 2.28**, not static musl: miniaudio dlopens
  ALSA/PulseAudio at runtime, which a static binary can't do.
- **Not notarized.** macOS quarantines browser-downloaded files; players run
  `xattr -dr com.apple.quarantine .` once (in the README and release notes).
  Notarization needs an Apple Developer ID ($99/year).
- **Tarballs** are made with `COPYFILE_DISABLE=1 tar --no-xattrs` so Linux
  `tar` doesn't warn about macOS metadata.

## Music

All tracks are m64's (made with Suno, Pro license; m64 holds the copyright).
Code is MIT; the music is not, and the README, release notes and package README
say so. Only the 19 wired tracks ship. `assets/music/album/` (gitignored) holds
every take for a separate soundtrack release and must never go into a package.
