//! Procedural SFX generator — synthesizes all the game's sound effects as
//! 16-bit mono WAV files. Chiptune-flavored (square/saw/noise + sweeps),
//! which matches the abstract neon-block look: the sounds are "made of the
//! same stuff" as the graphics. No sampled assets needed.
//!
//! Run via `smb --gen-sfx [dir]` (default dir: assets/sounds).

const std = @import("std");

const SR: f32 = 44100.0;
const TAU: f32 = std.math.tau;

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

fn sPulse(g: *Gen) void {
    g.add(0, 0.10, 1300, 460, .square, 0.5, 0.001, 42, 0, 0);
    g.add(0, 0.04, 2600, 1800, .square, 0.15, 0.001, 60, 0, 0);
}
fn sBolt(g: *Gen) void {
    g.add(0, 0.13, 520, 150, .saw, 0.5, 0.002, 26, 0, 0);
    g.addNoise(0, 0.05, 0.18, 0.001, 40, 0.4);
}
fn sDisc(g: *Gen) void {
    g.add(0, 0.22, 320, 880, .triangle, 0.4, 0.01, 8, 18, 0.06);
    g.addNoise(0, 0.20, 0.12, 0.02, 9, 0.85);
}
fn sRail(g: *Gen) void {
    g.add(0, 0.50, 130, 42, .saw, 0.5, 0.004, 6, 0, 0); // low body
    g.add(0, 0.30, 1700, 220, .square, 0.32, 0.002, 11, 0, 0); // bright sweep
    g.addNoise(0, 0.10, 0.5, 0.001, 26, 0.2); // crack
    g.addNoise(0.02, 0.45, 0.12, 0.05, 6, 0.7); // tail hiss
}
fn sExplosion(g: *Gen) void {
    g.addNoise(0, 0.34, 0.7, 0.002, 12, 0.45);
    g.add(0, 0.22, 95, 38, .sine, 0.5, 0.004, 14, 0, 0);
}
fn sExplosionBig(g: *Gen) void {
    g.addNoise(0, 0.55, 0.8, 0.003, 7, 0.55);
    g.add(0, 0.40, 72, 28, .sine, 0.6, 0.005, 8, 0, 0);
    g.addNoise(0.0, 0.10, 0.4, 0.001, 22, 0.2); // initial crack
}
fn sJump(g: *Gen) void {
    g.add(0, 0.14, 300, 660, .square, 0.42, 0.002, 10, 0, 0);
}
fn sLand(g: *Gen) void {
    g.add(0, 0.10, 170, 70, .sine, 0.5, 0.002, 26, 0, 0);
    g.addNoise(0, 0.04, 0.18, 0.001, 50, 0.5);
}
fn sStomp(g: *Gen) void {
    g.add(0, 0.16, 420, 110, .square, 0.5, 0.002, 20, 0, 0);
    g.addNoise(0, 0.08, 0.3, 0.001, 30, 0.35);
}
fn sCube(g: *Gen) void {
    g.add(0.00, 0.06, 880, 880, .triangle, 0.45, 0.002, 22, 0, 0);
    g.add(0.05, 0.08, 1320, 1320, .triangle, 0.45, 0.002, 20, 0, 0);
}
fn sCell(g: *Gen) void {
    g.add(0.00, 0.10, 660, 660, .triangle, 0.4, 0.003, 16, 0, 0);
    g.add(0.07, 0.10, 990, 990, .triangle, 0.4, 0.003, 16, 0, 0);
    g.add(0.14, 0.18, 1320, 1320, .triangle, 0.45, 0.003, 12, 0, 0);
    g.addNoise(0.14, 0.16, 0.06, 0.02, 12, 0.9);
}
fn sCheckpoint(g: *Gen) void {
    g.add(0.00, 0.12, 523, 523, .square, 0.32, 0.004, 14, 0, 0);
    g.add(0.10, 0.12, 659, 659, .square, 0.32, 0.004, 14, 0, 0);
    g.add(0.20, 0.20, 784, 784, .square, 0.36, 0.004, 9, 0, 0);
}
fn sPortal(g: *Gen) void {
    g.add(0.0, 0.70, 220, 660, .triangle, 0.34, 0.05, 2.5, 6, 0.04);
    g.add(0.0, 0.70, 330, 990, .triangle, 0.26, 0.10, 2.5, 6, 0.04);
    g.add(0.1, 0.60, 440, 1320, .sine, 0.22, 0.10, 2.5, 9, 0.03);
    g.addNoise(0.0, 0.70, 0.08, 0.2, 2.0, 0.92);
}
fn sDeath(g: *Gen) void {
    g.add(0, 0.50, 600, 70, .saw, 0.5, 0.004, 5, 14, 0.05);
    g.add(0, 0.45, 900, 90, .square, 0.2, 0.01, 6, 0, 0);
    g.addNoise(0, 0.45, 0.18, 0.01, 6, 0.5);
}
fn sHit(g: *Gen) void {
    g.add(0, 0.05, 950, 600, .square, 0.3, 0.001, 40, 0, 0);
    g.addNoise(0, 0.03, 0.2, 0.001, 60, 0.3);
}
fn sFlip(g: *Gen) void {
    // a quick phase "whoosh": two opposing sweeps + a soft noise sweep
    g.add(0, 0.12, 300, 1200, .triangle, 0.35, 0.002, 14, 0, 0);
    g.add(0, 0.12, 1200, 300, .triangle, 0.30, 0.002, 14, 0, 0);
    g.addNoise(0, 0.10, 0.10, 0.005, 16, 0.8);
}
fn sSeeker(g: *Gen) void {
    // soft rising chirp with a little vibrato (homing dart launch)
    g.add(0, 0.10, 700, 1500, .triangle, 0.4, 0.002, 18, 40, 0.05);
    g.addNoise(0, 0.05, 0.06, 0.003, 24, 0.85);
}
fn sRoto(g: *Gen) void {
    // continuous-ish beam tick: buzzy mid tone (played ~every 10 frames)
    g.add(0, 0.10, 420, 380, .saw, 0.4, 0.003, 10, 60, 0.10);
    g.addNoise(0, 0.08, 0.10, 0.004, 12, 0.5);
}
fn sSlam(g: *Gen) void {
    // boss ground impact: deep boom + crack + debris
    g.add(0, 0.45, 110, 30, .sine, 0.7, 0.004, 7, 0, 0);
    g.addNoise(0, 0.12, 0.6, 0.001, 20, 0.25);
    g.addNoise(0, 0.40, 0.2, 0.02, 6, 0.6);
}
fn sPowerup(g: *Gen) void {
    // weapon get: bright ascending arpeggio + shimmer
    g.add(0.00, 0.10, 523, 523, .triangle, 0.4, 0.003, 16, 0, 0);
    g.add(0.07, 0.10, 784, 784, .triangle, 0.4, 0.003, 16, 0, 0);
    g.add(0.14, 0.10, 1046, 1046, .triangle, 0.4, 0.003, 14, 0, 0);
    g.add(0.21, 0.22, 1568, 1568, .triangle, 0.45, 0.003, 9, 0, 0);
    g.addNoise(0.21, 0.20, 0.06, 0.02, 10, 0.92);
}

pub fn generateAll(allocator: std.mem.Allocator, dir: []const u8) !void {
    std.fs.cwd().makePath(dir) catch {};
    var prng = std.Random.DefaultPrng.init(0xA11CE);
    const rng = prng.random();

    try make(allocator, rng, dir, "pulse", 0.10, sPulse);
    try make(allocator, rng, dir, "bolt", 0.13, sBolt);
    try make(allocator, rng, dir, "disc", 0.22, sDisc);
    try make(allocator, rng, dir, "rail", 0.50, sRail);
    try make(allocator, rng, dir, "explosion", 0.34, sExplosion);
    try make(allocator, rng, dir, "explosion_big", 0.55, sExplosionBig);
    try make(allocator, rng, dir, "jump", 0.14, sJump);
    try make(allocator, rng, dir, "land", 0.10, sLand);
    try make(allocator, rng, dir, "stomp", 0.16, sStomp);
    try make(allocator, rng, dir, "cube", 0.13, sCube);
    try make(allocator, rng, dir, "cell", 0.32, sCell);
    try make(allocator, rng, dir, "checkpoint", 0.40, sCheckpoint);
    try make(allocator, rng, dir, "portal", 0.70, sPortal);
    try make(allocator, rng, dir, "death", 0.50, sDeath);
    try make(allocator, rng, dir, "hit", 0.06, sHit);
    try make(allocator, rng, dir, "flip", 0.12, sFlip);
    try make(allocator, rng, dir, "seeker", 0.10, sSeeker);
    try make(allocator, rng, dir, "roto", 0.10, sRoto);
    try make(allocator, rng, dir, "slam", 0.45, sSlam);
    try make(allocator, rng, dir, "powerup", 0.45, sPowerup);

    std.debug.print("generated 20 SFX into {s}/\n", .{dir});
}
