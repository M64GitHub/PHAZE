//! Procedural SFX generator — synthesizes all the game's sound effects as
//! 16-bit mono WAV files. Chiptune-flavored (square/PWM/saw/noise + sweeps),
//! which matches the abstract neon-block look: the sounds are "made of the
//! same stuff" as the graphics. No sampled assets needed.
//!
//! Aesthetic: dark / mystic. Everything is tuned to **D minor** and grounded
//! by a shared low-D drone (`dDrone` — detuned saws + a sub octave), so the
//! whole set sits in one brooding key. Bright/melodic shapes are kept but
//! darkened (PWM instead of raw square, minor intervals, sub layers, and a
//! feedback `echo` for cavernous space on the big moments).
//!
//! Run via `smb --gen-sfx [dir]` (default dir: assets/sounds).

const std = @import("std");

const SR: f32 = 44100.0;
const TAU: f32 = std.math.tau;

// ---- D-minor note frequencies (the dark key everything is tuned to) -------
const D1: f32 = 36.71;
const D2: f32 = 73.42;
const D3: f32 = 146.83;
const D4: f32 = 293.66;
const D5: f32 = 587.33;
const D6: f32 = 1174.66;
const F2: f32 = 87.31;
const F3: f32 = 174.61;
const F4: f32 = 349.23;
const F5: f32 = 698.46;
const A2: f32 = 110.0;
const A3: f32 = 220.0;
const A4: f32 = 440.0;
const A5: f32 = 880.0;
const A6: f32 = 1760.0;
const Ab4: f32 = 415.30; // tritone above D — the "diabolus", for unease

const Wave = enum { sine, square, saw, triangle, noise };

const Gen = struct {
    buf: []f32,
    rng: std.Random,

    fn osc(wave: Wave, phase: f32, rng: std.Random) f32 {
        return switch (wave) {
            .sine => @sin(phase),
            .square => if (@sin(phase) >= 0) @as(f32, 1.0) else -1.0,
            .saw => 2.0 * (@mod(phase, TAU) / TAU) - 1.0,
            .triangle => blk: {
                const f = @mod(phase, TAU) / TAU;
                break :blk if (f < 0.5) 4.0 * f - 1.0 else 3.0 - 4.0 * f;
            },
            .noise => rng.float(f32) * 2.0 - 1.0,
        };
    }

    fn env(t: f32, atk: f32, decay: f32) f32 {
        if (t < atk) return if (atk > 0) t / atk else 1.0;
        return @exp(-decay * (t - atk));
    }

    /// Mix a swept oscillator (exponential f0->f1) with an AD envelope.
    fn add(
        self: *Gen,
        t0: f32,
        dur: f32,
        f0: f32,
        f1: f32,
        wave: Wave,
        vol: f32,
        atk: f32,
        decay: f32,
        vibrato_hz: f32,
        vibrato_amt: f32,
    ) void {
        const n0: usize = @intFromFloat(t0 * SR);
        const n: usize = @intFromFloat(dur * SR);
        var phase: f32 = 0;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const t = @as(f32, @floatFromInt(i)) / SR;
            const frac = t / dur;
            var f = f0 * std.math.pow(f32, f1 / f0, frac);
            if (vibrato_amt > 0) {
                f *= 1.0 + vibrato_amt * @sin(TAU * vibrato_hz * t);
            }
            phase += TAU * f / SR;
            const s = osc(wave, phase, self.rng);
            const idx = n0 + i;
            if (idx < self.buf.len) {
                self.buf[idx] += s * vol * env(t, atk, decay);
            }
        }
    }

    /// Mix a pulse wave whose duty cycle is swept by an LFO — the warm,
    /// hollow "PWM" voice that gives the set its retro-synth body.
    fn addPwm(
        self: *Gen,
        t0: f32,
        dur: f32,
        f0: f32,
        f1: f32,
        vol: f32,
        atk: f32,
        decay: f32,
        duty: f32,
        lfo_hz: f32,
        lfo_amt: f32,
    ) void {
        const n0: usize = @intFromFloat(t0 * SR);
        const n: usize = @intFromFloat(dur * SR);
        var phase: f32 = 0;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const t = @as(f32, @floatFromInt(i)) / SR;
            const frac = t / dur;
            const f = f0 * std.math.pow(f32, f1 / f0, frac);
            phase += TAU * f / SR;
            const d = std.math.clamp(duty + lfo_amt * @sin(TAU * lfo_hz * t), 0.05, 0.95);
            const ph = @mod(phase, TAU) / TAU;
            const s: f32 = if (ph < d) 1.0 else -1.0;
            const idx = n0 + i;
            if (idx < self.buf.len) {
                self.buf[idx] += s * vol * env(t, atk, decay);
            }
        }
    }

    /// Mix one-pole low-passed noise with an AD envelope.
    fn addNoise(
        self: *Gen,
        t0: f32,
        dur: f32,
        vol: f32,
        atk: f32,
        decay: f32,
        lp: f32, // 0..1 smoothing (higher = duller)
    ) void {
        const n0: usize = @intFromFloat(t0 * SR);
        const n: usize = @intFromFloat(dur * SR);
        var state: f32 = 0;
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const t = @as(f32, @floatFromInt(i)) / SR;
            const white = self.rng.float(f32) * 2.0 - 1.0;
            state = state * lp + white * (1.0 - lp);
            const idx = n0 + i;
            if (idx < self.buf.len) {
                self.buf[idx] += state * vol * env(t, atk, decay);
            }
        }
    }

    /// The shared dark signature: a low-D pedal (two slightly-detuned saws for
    /// a slow beating chorus + a sub octave) that grounds every SFX in the
    /// same key. Subtle by design — finalize() peak-normalizes, so keep `vol`
    /// well under the main voices and it reads as a brooding underlay.
    fn dDrone(self: *Gen, t0: f32, dur: f32, root: f32, vol: f32, decay: f32) void {
        self.add(t0, dur, root, root, .saw, vol, 0.012, decay, 0, 0);
        self.add(t0, dur, root * 1.006, root * 1.006, .saw, vol * 0.8, 0.014, decay, 0, 0);
        self.add(t0, dur, root * 0.5, root * 0.5, .sine, vol * 0.9, 0.010, decay, 0, 0);
    }

    /// In-place feedback comb — decaying echoes for cavernous, mystic space.
    /// Call LAST in a sound (it echoes whatever is already in the buffer).
    fn echo(self: *Gen, t0: f32, dur: f32, delay: f32, fb: f32) void {
        const n0: usize = @intFromFloat(t0 * SR);
        const n: usize = @intFromFloat(dur * SR);
        const d: usize = @intFromFloat(delay * SR);
        if (d == 0) return;
        var i: usize = d;
        while (i < n) : (i += 1) {
            const idx = n0 + i;
            if (idx < self.buf.len and n0 + i - d < self.buf.len) {
                self.buf[idx] += fb * self.buf[n0 + i - d];
            }
        }
    }
};

fn finalize(buf: []f32, out: []i16) void {
    // peak normalize to 0.9
    var peak: f32 = 1e-6;
    for (buf) |s| peak = @max(peak, @abs(s));
    const norm = 0.9 / peak;
    // 2ms fade in / 5ms fade out to kill clicks
    const fi: usize = @intFromFloat(0.002 * SR);
    const fo: usize = @intFromFloat(0.005 * SR);
    for (buf, 0..) |s, i| {
        var v = s * norm;
        if (i < fi) v *= @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(fi));
        if (i + fo >= buf.len) {
            const left = buf.len - i;
            v *= @as(f32, @floatFromInt(left)) / @as(f32, @floatFromInt(fo));
        }
        v = std.math.clamp(v, -1.0, 1.0);
        out[i] = @intFromFloat(v * 32767.0);
    }
}

fn writeWav(
    allocator: std.mem.Allocator,
    path: []const u8,
    samples: []const i16,
) !void {
    const data_bytes: u32 = @intCast(samples.len * 2);
    var file = try std.fs.cwd().createFile(path, .{});
    defer file.close();
    var hdr: [44]u8 = undefined;
    @memcpy(hdr[0..4], "RIFF");
    std.mem.writeInt(u32, hdr[4..8], 36 + data_bytes, .little);
    @memcpy(hdr[8..12], "WAVE");
    @memcpy(hdr[12..16], "fmt ");
    std.mem.writeInt(u32, hdr[16..20], 16, .little); // fmt size
    std.mem.writeInt(u16, hdr[20..22], 1, .little); // PCM
    std.mem.writeInt(u16, hdr[22..24], 1, .little); // mono
    const sr_int: u32 = @intFromFloat(SR);
    std.mem.writeInt(u32, hdr[24..28], sr_int, .little);
    std.mem.writeInt(u32, hdr[28..32], sr_int * 2, .little); // byte rate
    std.mem.writeInt(u16, hdr[32..34], 2, .little); // block align
    std.mem.writeInt(u16, hdr[34..36], 16, .little); // bits
    @memcpy(hdr[36..40], "data");
    std.mem.writeInt(u32, hdr[40..44], data_bytes, .little);
    try file.writeAll(&hdr);

    const bytes = std.mem.sliceAsBytes(samples);
    try file.writeAll(bytes);
    _ = allocator;
}

fn make(
    allocator: std.mem.Allocator,
    rng: std.Random,
    dir: []const u8,
    name: []const u8,
    dur: f32,
    comptime build_fn: fn (*Gen) void,
) !void {
    const n: usize = @intFromFloat(dur * SR);
    const buf = try allocator.alloc(f32, n);
    defer allocator.free(buf);
    @memset(buf, 0);
    const out = try allocator.alloc(i16, n);
    defer allocator.free(out);

    var g = Gen{ .buf = buf, .rng = rng };
    build_fn(&g);
    finalize(buf, out);

    const path = try std.fmt.allocPrint(allocator, "{s}/{s}.wav", .{ dir, name });
    defer allocator.free(path);
    try writeWav(allocator, path, out);
}

// ----------------------------------------------------------- the sounds
// Tuned to D minor; each is grounded by a low-D voice (full dDrone on the
// meaty ones, a faint sub sine on the rapid-fire ones so sustained fire
// doesn't turn to mud).

fn sPulse(g: *Gen) void {
    g.addPwm(0, 0.09, D6, A4, 0.5, 0.001, 44, 0.5, 90, 0.18); // D6->A4 PWM zap
    g.add(0, 0.03, A6, A5, .square, 0.10, 0.001, 60, 0, 0); // bright tick
    g.add(0, 0.06, D2, D2, .sine, 0.12, 0.002, 40, 0, 0); // faint D sub body
}
fn sBolt(g: *Gen) void {
    // darker, rounder enemy shot: a descending PWM "voop" + sub drop
    g.addPwm(0, 0.12, D4, A2, 0.5, 0.002, 24, 0.35, 40, 0.2);
    g.add(0, 0.12, D4 * 1.003, A2 * 1.003, .saw, 0.18, 0.002, 24, 0, 0); // detuned edge
    g.add(0, 0.10, D2, D1, .sine, 0.30, 0.002, 18, 0, 0); // sub drop
    g.addNoise(0, 0.03, 0.10, 0.001, 50, 0.6); // soft, dull transient
}
fn sDisc(g: *Gen) void {
    g.add(0, 0.22, D4, A5, .triangle, 0.4, 0.01, 8, 18, 0.06); // airy rising
    g.addNoise(0, 0.20, 0.12, 0.02, 9, 0.85);
    g.dDrone(0, 0.18, D2, 0.12, 9);
}
fn sRail(g: *Gen) void {
    g.add(0, 0.50, D3, 42, .saw, 0.5, 0.004, 6, 0, 0); // low body
    g.addPwm(0, 0.30, A6, A3, 0.3, 0.002, 11, 0.4, 25, 0.2); // bright PWM sweep
    g.addNoise(0, 0.10, 0.5, 0.001, 26, 0.2); // crack
    g.addNoise(0.02, 0.45, 0.12, 0.05, 6, 0.7); // tail hiss
    g.dDrone(0, 0.50, D1, 0.2, 4); // deep D1 drone
    g.echo(0, 0.55, 0.075, 0.28);
}
fn sExplosion(g: *Gen) void {
    g.add(0, 0.30, D2, 29, .sine, 0.6, 0.004, 10, 0, 0); // sub boom
    g.add(0, 0.18, D3, D2, .saw, 0.25, 0.003, 12, 0, 0); // body collapse
    g.addNoise(0, 0.34, 0.55, 0.002, 9, 0.6); // dark rumble (dull)
    g.addNoise(0, 0.05, 0.32, 0.001, 26, 0.35); // initial crack
    g.dDrone(0, 0.30, D1, 0.22, 7);
    g.echo(0, 0.42, 0.06, 0.3);
}
fn sExplosionBig(g: *Gen) void {
    g.add(0, 0.55, 59, 29, .sine, 0.7, 0.005, 6, 0, 0); // deep sub
    g.add(0, 0.30, D2, D1, .saw, 0.3, 0.004, 8, 0, 0); // collapse
    g.add(0, 0.30, D2 * 1.005, D1 * 1.005, .saw, 0.22, 0.004, 8, 0, 0); // detune
    g.addNoise(0, 0.60, 0.6, 0.003, 6, 0.65); // long dark rumble
    g.addNoise(0, 0.06, 0.42, 0.001, 22, 0.3); // crack
    g.dDrone(0, 0.60, D1, 0.28, 4);
    g.echo(0, 0.72, 0.08, 0.36);
}
fn sJump(g: *Gen) void {
    g.addPwm(0, 0.14, D4, A4, 0.42, 0.002, 10, 0.45, 30, 0.2); // D4->A4 hop
    g.add(0, 0.10, D2, D3, .sine, 0.14, 0.002, 12, 0, 0); // faint sub rise
}
fn sLand(g: *Gen) void {
    g.add(0, 0.10, D3, D2, .sine, 0.5, 0.002, 26, 0, 0);
    g.addNoise(0, 0.04, 0.16, 0.001, 50, 0.55);
    g.add(0, 0.08, D1, D1, .sine, 0.18, 0.003, 18, 0, 0); // sub
}
fn sStomp(g: *Gen) void {
    g.addPwm(0, 0.15, A4, A2, 0.5, 0.002, 20, 0.4, 35, 0.2); // A4->A2 thunk
    g.addNoise(0, 0.07, 0.28, 0.001, 30, 0.4);
    g.add(0, 0.12, D2, D1, .sine, 0.25, 0.002, 16, 0, 0); // sub
}
fn sCube(g: *Gen) void {
    g.add(0.00, 0.06, D5, D5, .triangle, 0.45, 0.002, 22, 0, 0);
    g.add(0.05, 0.09, A5, A5, .triangle, 0.45, 0.002, 18, 0, 0); // rising fifth
    g.dDrone(0.0, 0.10, D2, 0.12, 16);
}
fn sCell(g: *Gen) void {
    g.add(0.00, 0.10, D5, D5, .triangle, 0.4, 0.003, 16, 0, 0); // D
    g.add(0.07, 0.10, F5, F5, .triangle, 0.4, 0.003, 16, 0, 0); // F
    g.add(0.14, 0.18, A5, A5, .triangle, 0.45, 0.003, 12, 0, 0); // A (D-minor triad)
    g.addNoise(0.14, 0.16, 0.06, 0.02, 12, 0.9);
    g.dDrone(0.0, 0.30, D2, 0.14, 7);
}
fn sCheckpoint(g: *Gen) void {
    g.addPwm(0.00, 0.12, D5, D5, 0.30, 0.004, 14, 0.5, 12, 0.15);
    g.addPwm(0.10, 0.12, F5, F5, 0.30, 0.004, 14, 0.5, 12, 0.15);
    g.addPwm(0.20, 0.22, A5, A5, 0.34, 0.004, 9, 0.5, 8, 0.15);
    g.dDrone(0.0, 0.40, D2, 0.14, 6);
}
fn sPortal(g: *Gen) void {
    // the most mystic moment: rising D-minor shimmer over a sustained drone
    g.add(0.0, 0.70, D3, A4, .triangle, 0.34, 0.05, 2.5, 6, 0.04);
    g.add(0.0, 0.70, A3, F4 * 1.5, .triangle, 0.26, 0.10, 2.5, 6, 0.04); // ->~E5
    g.add(0.1, 0.60, D4, A5, .sine, 0.22, 0.10, 2.5, 9, 0.03);
    g.addNoise(0.0, 0.70, 0.08, 0.2, 2.0, 0.92);
    g.dDrone(0.0, 0.70, D2, 0.24, 2.5);
    g.echo(0.0, 0.72, 0.09, 0.34);
}
fn sDeath(g: *Gen) void {
    // dark mystic dissolve: a detuned descent through a tritone into the void
    g.addPwm(0, 0.55, D4, D1, 0.5, 0.004, 4, 0.4, 18, 0.25); // main descent
    g.add(0, 0.50, D4 * 1.004, D1 * 1.004, .saw, 0.28, 0.006, 4, 0, 0); // detune
    g.add(0, 0.45, Ab4, D2, .triangle, 0.18, 0.01, 5, 10, 0.04); // tritone wail
    g.add(0, 0.60, D1, D1, .sine, 0.4, 0.01, 3, 0, 0); // sub D1 drone
    g.addNoise(0, 0.45, 0.16, 0.01, 6, 0.6); // dark wash
    g.echo(0, 0.78, 0.085, 0.4); // long mystic tail
}
fn sHit(g: *Gen) void {
    g.addPwm(0, 0.05, A5, D5, 0.3, 0.001, 42, 0.5, 60, 0.2);
    g.addNoise(0, 0.03, 0.16, 0.001, 60, 0.35);
    g.add(0, 0.04, D2, D2, .sine, 0.12, 0.001, 40, 0, 0);
}
fn sFlip(g: *Gen) void {
    // polarity whoosh: two crossing sweeps over a D sub
    g.add(0, 0.12, D3, D5, .triangle, 0.35, 0.002, 14, 0, 0);
    g.add(0, 0.12, D5, D3, .triangle, 0.30, 0.002, 14, 0, 0);
    g.addNoise(0, 0.10, 0.10, 0.005, 16, 0.8);
    g.add(0, 0.12, D2, D2, .sine, 0.16, 0.004, 10, 0, 0);
}
fn sSeeker(g: *Gen) void {
    g.addPwm(0, 0.10, D4, A5, 0.4, 0.002, 18, 0.45, 40, 0.18); // rising chirp
    g.addNoise(0, 0.05, 0.06, 0.003, 24, 0.85);
    g.add(0, 0.08, D2, D3, .sine, 0.12, 0.003, 16, 0, 0);
}
fn sRoto(g: *Gen) void {
    // continuous-ish beam tick (played ~every 10 frames): buzzy minor
    g.addPwm(0, 0.10, A3, F3, 0.4, 0.003, 10, 0.5, 60, 0.15);
    g.addNoise(0, 0.08, 0.10, 0.004, 12, 0.5);
    g.add(0, 0.08, D2, D2, .sine, 0.12, 0.004, 10, 0, 0);
}
fn sSlam(g: *Gen) void {
    // boss ground impact: deep D boom + collapse + debris + cavern echo
    g.add(0, 0.45, D2, 29, .sine, 0.7, 0.004, 7, 0, 0);
    g.add(0, 0.20, D2, D1, .saw, 0.25, 0.004, 9, 0, 0);
    g.addNoise(0, 0.12, 0.55, 0.001, 20, 0.3);
    g.addNoise(0, 0.40, 0.18, 0.02, 6, 0.6);
    g.dDrone(0, 0.45, D1, 0.25, 5);
    g.echo(0, 0.55, 0.07, 0.3);
}
fn sPowerup(g: *Gen) void {
    // weapon get: ascending D-minor (D-A-D-A) — dark heroic — over a drone
    g.add(0.00, 0.10, D5, D5, .triangle, 0.4, 0.003, 16, 0, 0);
    g.add(0.07, 0.10, A5, A5, .triangle, 0.4, 0.003, 16, 0, 0);
    g.add(0.14, 0.10, D6, D6, .triangle, 0.4, 0.003, 14, 0, 0);
    g.add(0.21, 0.22, A6, A6, .triangle, 0.45, 0.003, 9, 0, 0);
    g.addNoise(0.21, 0.20, 0.06, 0.02, 10, 0.92);
    g.dDrone(0.0, 0.43, D2, 0.16, 5);
}
fn sShieldUp(g: *Gen) void {
    // force field engaging: a slow rising PWM swell + fifth shimmer over a
    // sustained D sub, with a cavernous tail
    g.addPwm(0, 0.34, D3, D4, 0.4, 0.04, 5, 0.4, 7, 0.25);
    g.add(0, 0.34, A3, A4, .triangle, 0.22, 0.05, 5, 6, 0.03); // fifth shimmer
    g.add(0, 0.36, D2, D2, .sine, 0.3, 0.03, 4, 0, 0); // sustained D sub swell
    g.add(0.05, 0.28, D5, A5, .sine, 0.12, 0.08, 3, 9, 0.02); // high shimmer
    g.addNoise(0, 0.34, 0.06, 0.15, 3, 0.9);
    g.echo(0, 0.40, 0.08, 0.3);
}
fn sShieldDown(g: *Gen) void {
    // field disengaging: a falling power-down counterpart
    g.addPwm(0, 0.26, D4, D3, 0.38, 0.005, 9, 0.4, 7, 0.25);
    g.add(0, 0.26, A4, A3, .triangle, 0.2, 0.006, 9, 6, 0.03);
    g.add(0, 0.24, D2, D1, .sine, 0.26, 0.004, 8, 0, 0); // sub drop
    g.addNoise(0, 0.10, 0.05, 0.01, 8, 0.7);
    g.echo(0, 0.30, 0.07, 0.25);
}

fn sTally(g: *Gen) void {
    // a short clean count-up blip — pleasant when fired rapidly at rising
    // pitches (the debrief tally roll). Tiny triangle + a bright sparkle.
    g.add(0, 0.045, D5, D5, .triangle, 0.5, 0.001, 45, 0, 0);
    g.add(0, 0.022, D6, D6, .sine, 0.14, 0.001, 70, 0, 0);
}

fn sBonus(g: *Gen) void {
    // results / milestone flourish: a bright D-minor arpeggio (D-F-A-D) ringing
    // out over a deep, prominent D bass + sub, with a cavernous sparkle tail.
    g.add(0.00, 0.10, D5, D5, .triangle, 0.40, 0.002, 16, 0, 0); // D
    g.add(0.07, 0.10, F5, F5, .triangle, 0.40, 0.002, 16, 0, 0); // F
    g.add(0.14, 0.10, A5, A5, .triangle, 0.42, 0.002, 14, 0, 0); // A
    g.add(0.21, 0.22, D6, D6, .triangle, 0.46, 0.002, 9, 0, 0); // D (octave)
    g.addPwm(0.21, 0.18, A5, A5, 0.16, 0.004, 9, 0.5, 9, 0.12); // warm top shimmer
    g.add(0.0, 0.42, D2, D2, .saw, 0.30, 0.004, 4, 0, 0); // prominent D bass
    g.add(0.0, 0.42, D1, D1, .sine, 0.34, 0.004, 3.5, 0, 0); // deep sub
    g.echo(0.0, 0.48, 0.085, 0.30); // cavern sparkle
}

fn sHurt(g: *Gen) void {
    // player took a hit (non-fatal): a short, dark "thud-zap" — a downward PWM
    // voop with a sub thump for body, a gritty transient, and a faint tritone
    // for unease. Distinct from the bright enemy-.hit and the long .death.
    g.addPwm(0, 0.10, F4, D3, 0.5, 0.001, 26, 0.4, 45, 0.2); // F4->D3 down voop
    g.add(0, 0.09, D3 * 1.004, D2, .saw, 0.20, 0.002, 24, 0, 0); // detuned edge
    g.add(0, 0.11, D2, D1, .sine, 0.34, 0.001, 14, 0, 0); // sub thump (impact body)
    g.addNoise(0, 0.04, 0.22, 0.001, 40, 0.4); // gritty transient
    g.add(0, 0.07, Ab4, D3, .triangle, 0.12, 0.004, 18, 0, 0); // faint tritone unease
}

fn sTeleport(g: *Gen) void {
    // warp: a descending shimmer collapsing into the sub, then a rising
    // re-materialize tail — D-minor, mystic, with a cavern echo.
    g.add(0.00, 0.16, D6, D3, .triangle, 0.34, 0.003, 7, 14, 0.05); // descend in
    g.add(0.00, 0.16, A5, A3, .triangle, 0.24, 0.003, 7, 12, 0.05); // fifth under
    g.add(0.04, 0.10, D2, D1, .sine, 0.34, 0.004, 10, 0, 0); // collapse to sub
    g.addNoise(0.02, 0.10, 0.10, 0.02, 8, 0.85); // shimmer wash
    g.add(0.16, 0.22, D4, A5, .triangle, 0.30, 0.02, 5, 10, 0.04); // rising re-form
    g.add(0.16, 0.22, A4, D6, .sine, 0.18, 0.04, 5, 9, 0.03); // shimmer up
    g.dDrone(0.0, 0.30, D2, 0.16, 5); // grounded drone
    g.echo(0.0, 0.42, 0.085, 0.32); // cavern tail
}

fn sRotoOpen(g: *Gen) void {
    // ROTO lock releasing: a charged surge resolving into a bright D-minor
    // triad over a deep bass — a triumphant "it opened" beat.
    g.addPwm(0.00, 0.18, A3, D5, 0.34, 0.004, 8, 0.5, 30, 0.2); // rising surge
    g.add(0.14, 0.30, D5, D5, .triangle, 0.34, 0.003, 6, 0, 0); // D
    g.add(0.16, 0.30, F5, F5, .triangle, 0.30, 0.003, 6, 0, 0); // F
    g.add(0.18, 0.34, A5, A5, .triangle, 0.34, 0.003, 5, 0, 0); // A (triad lands)
    g.add(0.0, 0.40, D2, D2, .saw, 0.26, 0.004, 4, 0, 0); // bass
    g.add(0.0, 0.40, D1, D1, .sine, 0.30, 0.004, 4, 0, 0); // sub
    g.addNoise(0.12, 0.06, 0.14, 0.001, 24, 0.3); // release click
    g.echo(0.0, 0.46, 0.08, 0.32); // cavern
}

pub fn generateAll(allocator: std.mem.Allocator, dir: []const u8) !void {
    std.fs.cwd().makePath(dir) catch {};
    var prng = std.Random.DefaultPrng.init(0xA11CE);
    const rng = prng.random();

    try make(allocator, rng, dir, "pulse", 0.10, sPulse);
    try make(allocator, rng, dir, "bolt", 0.14, sBolt);
    try make(allocator, rng, dir, "disc", 0.24, sDisc);
    try make(allocator, rng, dir, "rail", 0.58, sRail);
    try make(allocator, rng, dir, "explosion", 0.44, sExplosion);
    try make(allocator, rng, dir, "explosion_big", 0.74, sExplosionBig);
    try make(allocator, rng, dir, "jump", 0.14, sJump);
    try make(allocator, rng, dir, "land", 0.12, sLand);
    try make(allocator, rng, dir, "stomp", 0.18, sStomp);
    try make(allocator, rng, dir, "cube", 0.14, sCube);
    try make(allocator, rng, dir, "cell", 0.36, sCell);
    try make(allocator, rng, dir, "checkpoint", 0.46, sCheckpoint);
    try make(allocator, rng, dir, "portal", 0.74, sPortal);
    try make(allocator, rng, dir, "death", 0.80, sDeath);
    try make(allocator, rng, dir, "hit", 0.06, sHit);
    try make(allocator, rng, dir, "flip", 0.14, sFlip);
    try make(allocator, rng, dir, "seeker", 0.10, sSeeker);
    try make(allocator, rng, dir, "roto", 0.10, sRoto);
    try make(allocator, rng, dir, "slam", 0.56, sSlam);
    try make(allocator, rng, dir, "powerup", 0.46, sPowerup);
    try make(allocator, rng, dir, "shield_up", 0.42, sShieldUp);
    try make(allocator, rng, dir, "shield_down", 0.32, sShieldDown);
    try make(allocator, rng, dir, "bonus", 0.48, sBonus);
    try make(allocator, rng, dir, "tally", 0.06, sTally);
    // appended LAST so it doesn't shift the shared RNG for the noise-using
    // sounds above (each addNoise draws from the same prng in call order).
    try make(allocator, rng, dir, "hurt", 0.13, sHurt);
    try make(allocator, rng, dir, "teleport", 0.44, sTeleport);
    try make(allocator, rng, dir, "roto_open", 0.48, sRotoOpen);

    std.debug.print("generated 27 SFX into {s}/\n", .{dir});
}
