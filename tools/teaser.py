#!/usr/bin/env python3
"""PHAZE teaser video: scripted scenes -> one 1080p60 MP4 with sound.

    python3 tools/teaser.py render [N ...]   render all scenes (or only N) to OUT/sNN/
    python3 tools/teaser.py sheet N          contact sheet of scene N -> OUT/sheet-N.png
    python3 tools/teaser.py audio            mix OUT/teaser.wav (music bed + every SFX cue)
    python3 tools/teaser.py video            encode OUT/teaser.mp4 (1920x1080, 60 fps)
    python3 tools/teaser.py all              render + audio + video

Each scene is one `phaze --export-video` run: a sector, a spawn point, a bot
style (src/main.zig sceneBotInput) and a length. The game writes PNG frames plus
an audio.txt cue sheet (frame-stamped SFX); this script lays the scenes end to
end, mixes the SFX over a music bed, and hands both to ffmpeg.

Needs: zig-out/bin/phaze (zig build), ffmpeg. Pure Python (no numpy).
"""
import array
import math
import os
import shutil
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PHAZE = os.path.join(ROOT, "zig-out", "bin", "phaze")
OUT = os.environ.get("TEASER_OUT", os.path.join(ROOT, "teaser"))
FPS = 60
RATE = 48000
COLS = 132  # recorded terminal width -> 2508x1406 px, scaled to 1920x1080

# level: 1-based sector (0 = title only). at: spawn (world px). bot: style.
# warmup: frames simulated before recording (glow settles, action under way).
SCENES = [
    dict(name="title", level=0, frames=300),
    dict(name="transit", level=1, frames=330, bot="arsenal"),
    dict(name="firewall", level=2, frames=230, bot="phase"),
    dict(name="firewall-b", level=2, frames=190, bot="phase", at=(335, 50), nocard=True),
    dict(name="roto-swarm", level=2, frames=360, bot="roto", at=(880, 50), unlock=True, nocard=True),
    dict(name="quest", level=3, frames=420, bot="phase", at=(760, 40), warmup=20, unlock=True),
    dict(name="core", level=4, frames=360, bot="arsenal", at=(422, 30), unlock=True),
    dict(name="undernet", level=5, frames=420, bot="arsenal", at=(1735, 320), warmup=10, unlock=True),
    dict(name="boss", level=6, frames=690, bot="boss", at=(200, 40), warmup=10, unlock=True),
    dict(name="end", level=0, frames=300),
]

# The music bed: one track under the whole teaser (relative to the repo).
MUSIC = os.environ.get("TEASER_MUSIC", "assets/music/musicB.mp3")
MUSIC_VOL = 0.75
SFX_VOL = 0.9


def scene_dir(i):
    return os.path.join(OUT, f"s{i:02d}")


def render(only=None):
    for i, sc in enumerate(SCENES):
        if only and i not in only:
            continue
        d = scene_dir(i)
        shutil.rmtree(d, ignore_errors=True)
        cmd = [PHAZE, "--export-video", d, str(sc["frames"]), str(COLS)]
        if sc["level"] == 0:
            cmd += ["--title-frames", str(sc["frames"])]
        else:
            cmd += ["--title-frames", "0", "--start", str(sc["level"]), "--bot", sc.get("bot", "run")]
            if "at" in sc:
                cmd += ["--at", str(sc["at"][0]), str(sc["at"][1])]
            if sc.get("warmup"):
                cmd += ["--warmup", str(sc["warmup"])]
            if sc.get("unlock"):
                cmd += ["--unlock"]
            if sc.get("nocard"):
                cmd += ["--no-card"]
        print(f"== scene {i} {sc['name']}: {' '.join(cmd[1:])}", flush=True)
        subprocess.run(cmd, cwd=ROOT, check=True, stdout=subprocess.DEVNULL)


def sheet(i, n=12):
    sc = SCENES[i]
    step = max(1, sc["frames"] // n)
    out = os.path.join(OUT, f"sheet-{i}.png")
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-framerate", str(FPS),
        "-i", os.path.join(scene_dir(i), "frame_%06d.png"),
        "-vf", f"select='not(mod(n\\,{step}))',scale=640:-1,tile=3x4",
        "-frames:v", "1", out,
    ], check=True)
    print(out)


# ---------------------------------------------------------------- audio

_pcm_cache = {}


def pcm(path):
    """Decode any audio file to mono float samples at RATE (cached)."""
    if path not in _pcm_cache:
        raw = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", os.path.join(ROOT, path),
             "-f", "f32le", "-ac", "1", "-ar", str(RATE), "-"],
            check=True, capture_output=True).stdout
        a = array.array("f")
        a.frombytes(raw)
        _pcm_cache[path] = a
    return _pcm_cache[path]


def cues(i):
    """(frame, file, vol, pitch) SFX cues of scene i."""
    out = []
    path = os.path.join(scene_dir(i), "audio.txt")
    for line in open(path):
        if line.startswith("#") or not line.strip():
            continue
        f = line.split()
        if f[1] != "sfx":
            continue
        out.append((int(f[0]), f[3], float(f[5]), float(f[7])))
    return out


def audio():
    total = sum(sc["frames"] for sc in SCENES)
    n = total * RATE // FPS
    mix = array.array("f", bytes(4 * n))

    # SFX: each cue resampled by its pitch (linear interp), placed on the timeline
    t0 = 0
    for i, sc in enumerate(SCENES):
        for frame, f, vol, pitch in cues(i):
            src = pcm(f)
            start = (t0 + frame) * RATE // FPS
            g = vol * SFX_VOL
            length = int(len(src) / pitch)
            end = min(n, start + length)
            pos = 0.0
            for k in range(start, end):
                j = int(pos)
                if j + 1 >= len(src):
                    break
                fr = pos - j
                mix[k] += (src[j] * (1 - fr) + src[j + 1] * fr) * g
                pos += pitch
        t0 += sc["frames"]

    # music bed: from the start, faded in briefly and out over the end card
    bed = pcm(MUSIC)
    fade_in = RATE // 2
    fade_out = SCENES[-1]["frames"] * RATE // FPS
    for k in range(min(n, len(bed))):
        g = MUSIC_VOL
        if k < fade_in:
            g *= k / fade_in
        if k > n - fade_out:
            g *= max(0.0, (n - k) / fade_out)
        mix[k] += bed[k] * g

    # soft limiter: tanh above the knee keeps SFX pile-ups from clipping
    peak = max(abs(v) for v in mix)
    for k in range(n):
        v = mix[k]
        if abs(v) > 0.8:
            v = math.copysign(0.8 + 0.2 * math.tanh((abs(v) - 0.8) / 0.2), v)
        mix[k] = v
    print(f"mix peak before limiter: {peak:.2f}")

    raw = os.path.join(OUT, "teaser.f32")
    with open(raw, "wb") as fh:
        mix.tofile(fh)
    wav = os.path.join(OUT, "teaser.wav")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1",
                    "-i", raw, "-ac", "2", wav], check=True)
    os.remove(raw)
    print(wav)


# ---------------------------------------------------------------- video

def video():
    # one continuous frame sequence: hard cuts between scenes
    seq = os.path.join(OUT, "seq")
    shutil.rmtree(seq, ignore_errors=True)
    os.makedirs(seq)
    k = 0
    for i, sc in enumerate(SCENES):
        for f in range(sc["frames"]):
            os.symlink(os.path.join(scene_dir(i), f"frame_{f:06d}.png"),
                       os.path.join(seq, f"f{k:06d}.png"))
            k += 1
    out = os.path.join(OUT, "teaser.mp4")
    subprocess.run([
        "ffmpeg", "-v", "error", "-stats", "-y",
        "-framerate", str(FPS), "-i", os.path.join(seq, "f%06d.png"),
        "-i", os.path.join(OUT, "teaser.wav"),
        "-vf", "scale=1920:1080:flags=lanczos,format=yuv420p",
        "-c:v", "libx264", "-preset", "slow", "-crf", "16", "-tune", "animation",
        "-c:a", "aac", "-b:a", "256k", "-shortest", "-movflags", "+faststart",
        out,
    ], check=True)
    print(out)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return
    os.makedirs(OUT, exist_ok=True)
    cmd, rest = sys.argv[1], [int(a) for a in sys.argv[2:]]
    if cmd == "render":
        render(set(rest) or None)
    elif cmd == "sheet":
        for i in rest:
            sheet(i)
    elif cmd == "audio":
        audio()
    elif cmd == "video":
        video()
    elif cmd == "all":
        render()
        audio()
        video()
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
