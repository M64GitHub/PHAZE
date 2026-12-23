#!/usr/bin/env bash
# tools/release.sh <version>   e.g.  tools/release.sh 0.9.0
#
# Cross-builds PHAZE (game + editor) for macOS and Linux from a Mac and packs
# one tarball per platform into dist/:
#
#   dist/phaze-v<ver>-<os>-<arch>.tgz   +  dist/SHA256SUMS
#
# Each tarball unpacks to phaze-v<ver>-<os>-<arch>/ with the binaries, the
# assets the game actually loads (sfx + the 19 wired music tracks), the built-in
# sectors as an editable pack (levels/), the sample packs (custom-levels/), and
# the player README / EDITOR.md / LICENSE.
#
# Targets:
#   macOS 13+   arm64 + x86_64. Needs a macOS 15.x SDK: the macOS 26 SDK's
#               .tbd stubs list only arm64e, which zig's linker won't match to
#               arm64 (see build.zig). Override with MACOS_SDK=<path>.
#   Linux       x86_64 + arm64, glibc 2.28+ (dynamic glibc, not static musl:
#               miniaudio dlopens ALSA/PulseAudio at runtime).
set -euo pipefail

VER="${1:-}"
[[ -n "$VER" ]] || { echo "usage: tools/release.sh <version>   (e.g. 0.9.0)"; exit 1; }
VER="${VER#v}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DIST="$ROOT/dist"

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    echo "warning: uncommitted changes to tracked files; the build includes them" >&2
fi

if [[ -z "${MACOS_SDK:-}" ]]; then
    SDKS="$(xcode-select -p)/SDKs"
    [[ -d "$SDKS" ]] || SDKS="/Library/Developer/CommandLineTools/SDKs"
    MACOS_SDK="$(ls -d "$SDKS"/MacOSX15*.sdk 2>/dev/null | sort -V | tail -1 || true)"
    [[ -n "$MACOS_SDK" ]] || { echo "error: no MacOSX15*.sdk found; set MACOS_SDK=<path>" >&2; exit 1; }
fi
echo "macOS SDK: $MACOS_SDK"

# name            zig target
TARGETS=(
    "macos-arm64    aarch64-macos.13.0"
    "macos-x86_64   x86_64-macos.13.0"
    "linux-x86_64   x86_64-linux-gnu.2.28"
    "linux-arm64    aarch64-linux-gnu.2.28"
)

MUSIC=(
    musicI music1 music2 music3 music4 music5 musicB
    # the tunes of the districts (music zones)
    moonbyte-ruins moonbyte-ruins-take-2 void-sprite-signal-take-2
    dungeon-flux moonlit-cartridge-take-2 midnight-disk-vault
    moonlit-bitruin-take-2 moonlit-byte-rite moonlit-byte-rite-take-2
    silver-solder-sky neon-sub-subwoofer doomware-heartbeat-take-2
)

rm -rf "$DIST"
mkdir -p "$DIST/build"

# The built-in sectors as an editable pack, exported once by a native build.
echo "== exporting built-in levels"
zig build -p "$DIST/build/native"
"$DIST/build/native/bin/phaze" --export-levels "$DIST/build/levels" >/dev/null 2>&1

# Every tune a sector names must ship (a missing one is silence, not an error).
for t in $(sed -n -E 's/^(music|zone):.*assets\/music\/([^ ]+)\.mp3.*/\2/p' "$DIST"/build/levels/level-*.txt | sort -u); do
    [[ " ${MUSIC[*]} " == *" $t "* && -f "assets/music/$t.mp3" ]] || { echo "error: tune '$t' is used by a sector but not packed" >&2; exit 1; }
done

for entry in "${TARGETS[@]}"; do
    read -r name triple <<<"$entry"
    pkg="phaze-v$VER-$name"
    out="$DIST/$pkg"
    echo "== $pkg ($triple)"

    extra=()
    [[ "$triple" == *macos* ]] && extra+=("-Dmacos-sdk=$MACOS_SDK")
    zig build -Dtarget="$triple" -Doptimize=ReleaseFast ${extra[@]+"${extra[@]}"} -p "$DIST/build/$name"

    mkdir -p "$out/assets/sounds" "$out/assets/music"
    cp "$DIST/build/$name/bin/phaze" "$DIST/build/$name/bin/phaze-edit" "$out/"
    cp assets/sounds/*.wav "$out/assets/sounds/"
    for m in "${MUSIC[@]}"; do cp "assets/music/$m.mp3" "$out/assets/music/"; done
    cp -R "$DIST/build/levels" "$out/levels"
    cp -R custom-levels "$out/custom-levels"
    cp tools/release/README.md "$out/README.md"
    cp EDITOR.md LICENSE "$out/"

    # COPYFILE_DISABLE + --no-xattrs: no AppleDouble files / macOS xattrs,
    # which GNU tar on Linux warns about on extract.
    COPYFILE_DISABLE=1 tar --no-xattrs -czf "$DIST/$pkg.tgz" -C "$DIST" "$pkg"
    rm -rf "$out"
done

rm -rf "$DIST/build"
(cd "$DIST" && shasum -a 256 ./*.tgz | sed 's| \./| |' >SHA256SUMS)

echo
ls -lh "$DIST"
