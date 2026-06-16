//! Pooled particles.
//!   spark — weightless flash debris (impacts, muzzle)
//!   ember — gravity + bounce, fades (block/enemy debris)
//!   shard — derez fragments that fall, then HOME to the player and are
//!           collected (score trickle). The "everything is data" fantasy.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
const camera = @import("camera.zig");
const level = @import("level.zig");

pub const Kind = enum { spark, ember, shard };

const Particle = struct {
    active: bool = false,
    kind: Kind = .spark,
    x: f32 = 0,
    y: f32 = 0,
    vx: f32 = 0,
    vy: f32 = 0,
    life: f32 = 0,
    max: f32 = 1,
    col: pal.V3 = pal.WHITE,
};

/// A pickup-aura mote: rings + spins around the PLAYER (tracked live each frame
/// in update) and fades — purely cosmetic, anchored to the player, not the world.
const Orbiter = struct {
    active: bool = false,
    angle: f32 = 0,
    spin: f32 = 0,
    radius: f32 = 0,
    rad_v: f32 = 0, // radius drift (gentle expand as it fades)
    x: f32 = 0, // abs pos, recomputed from the player each frame
    y: f32 = 0,
    life: f32 = 0,
    max: f32 = 1,
    col: pal.V3 = pal.WHITE,
};

pub const Particles = struct {
    pool: [1024]Particle = [_]Particle{.{}} ** 1024,
    next: usize = 0,
    orbiters: [96]Orbiter = [_]Orbiter{.{}} ** 96,
    orb_next: usize = 0,
    prng: std.Random.DefaultPrng,

    pub fn init(seed: u64) Particles {
        return .{ .prng = std.Random.DefaultPrng.init(seed) };
    }

    fn spawn(self: *Particles, p: Particle) void {
        self.pool[self.next] = p;
        self.pool[self.next].active = true;
        self.next = (self.next + 1) % self.pool.len;
    }

    pub fn burst(
        self: *Particles,
        x: f32,
        y: f32,
        n: usize,
        col: pal.V3,
        speed: f32,
        kind: Kind,
    ) void {
        const rnd = self.prng.random();
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const a = rnd.float(f32) * std.math.tau;
            const s = speed * (0.35 + rnd.float(f32) * 0.85);
            const life: f32 = switch (kind) {
                .spark => 10 + rnd.float(f32) * 14,
                .ember => 36 + rnd.float(f32) * 30,
                .shard => 200 + rnd.float(f32) * 80,
            };
            self.spawn(.{
                .kind = kind,
                .x = x,
                .y = y,
                .vx = @cos(a) * s,
                .vy = @sin(a) * s - (if (kind != .spark) s * 0.45 else 0),
                .life = life,
                .max = life,
                .col = col,
            });
        }
    }

    /// A rotating flare ring: sparks seeded on a circle with TANGENTIAL velocity,
    /// so they spin around the centre as they fade (with a touch of outward drift).
    /// Used by pickup pops to climax the spin on collect.
    pub fn ringBurst(self: *Particles, x: f32, y: f32, n: usize, col: pal.V3, radius: f32, spin: f32) void {
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const a = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n)) * std.math.tau;
            const ca = @cos(a);
            const sa = @sin(a);
            self.spawn(.{
                .kind = .spark,
                .x = x + ca * radius,
                .y = y + sa * radius,
                .vx = -sa * spin + ca * 0.4,   // tangential (spin) + slight outward
                .vy = ca * spin + sa * 0.4,
                .life = 18,
                .max = 22,
                .col = col,
            });
        }
    }

    /// Spawn `n` aura motes that ring + spin around the PLAYER and fade — a
    /// lingering pickup glow (the flare's already fired; this *clings*). Even-
    /// spread angles + a shared spin direction = a clean rotating ring; `weight`
    /// scales how long it lasts.
    pub fn orbitBurst(self: *Particles, n: usize, col: pal.V3, weight: f32) void {
        const rnd = self.prng.random();
        const base = rnd.float(f32) * std.math.tau;
        const fn_: f32 = @floatFromInt(@max(n, 1));
        var i: usize = 0;
        while (i < n) : (i += 1) {
            const o = &self.orbiters[self.orb_next];
            self.orb_next = (self.orb_next + 1) % self.orbiters.len;
            const life: f32 = 64 + weight * 56 + rnd.float(f32) * 24; // ~1.1-2.4s
            o.* = .{
                .active = true,
                .angle = base + @as(f32, @floatFromInt(i)) / fn_ * std.math.tau,
                .spin = 0.13 + rnd.float(f32) * 0.05, // all same dir -> coherent swirl
                .radius = 9.0 + rnd.float(f32) * 3.0, // a wider, more elegant ring
                .rad_v = 0.03 + rnd.float(f32) * 0.03,
                .life = life,
                .max = life,
                .col = col,
            };
        }
    }

    /// Derez a pixel rect into particles — one per pixel, alternating colors.
    /// `shard_ratio` of them become collectible shards.
    pub fn derezRect(
        self: *Particles,
        x: i32,
        y: i32,
        w: i32,
        h: i32,
        col_a: pal.V3,
        col_b: pal.V3,
        shard_ratio: f32,
    ) void {
        const rnd = self.prng.random();
        var py: i32 = 0;
        while (py < h) : (py += 1) {
            var px: i32 = 0;
            while (px < w) : (px += 1) {
                const is_shard = rnd.float(f32) < shard_ratio;
                const col = if (@mod(px + py, 2) == 0) col_a else col_b;
                const life: f32 = if (is_shard)
                    220 + rnd.float(f32) * 60
                else
                    40 + rnd.float(f32) * 36;
                self.spawn(.{
                    .kind = if (is_shard) .shard else .ember,
                    .x = @floatFromInt(x + px),
                    .y = @floatFromInt(y + py),
                    .vx = (rnd.float(f32) - 0.5) * 1.6,
                    .vy = -0.4 - rnd.float(f32) * 1.4,
                    .life = life,
                    .max = life,
                    .col = col,
                });
            }
        }
    }

    /// Returns number of shards collected by the player this frame.
    pub fn update(
        self: *Particles,
        lvl: *const level.Level,
        player_x: f32,
        player_y: f32,
    ) u32 {
        var collected: u32 = 0;
        for (&self.pool) |*p| {
            if (!p.active) continue;
            p.life -= 1;
            if (p.life <= 0) {
                p.active = false;
                continue;
            }
            switch (p.kind) {
                .spark => {
                    p.vx *= 0.84;
                    p.vy *= 0.84;
                },
                .ember => {
                    p.vy += 0.10;
                },
                .shard => {
                    const age = 1.0 - p.life / p.max;
                    if (age > 0.22) {
                        // home toward player
                        const dx = player_x - p.x;
                        const dy = player_y - p.y;
                        const d = @max(@sqrt(dx * dx + dy * dy), 0.001);
                        if (d < 3.5) {
                            p.active = false;
                            collected += 1;
                            continue;
                        }
                        p.vx += dx / d * 0.30;
                        p.vy += dy / d * 0.30;
                        const sp = @sqrt(p.vx * p.vx + p.vy * p.vy);
                        if (sp > 2.4) {
                            p.vx = p.vx / sp * 2.4;
                            p.vy = p.vy / sp * 2.4;
                        }
                    } else {
                        p.vy += 0.08;
                    }
                },
            }

            var nx = p.x + p.vx;
            var ny = p.y + p.vy;
            if (p.kind != .spark) {
                // bounce off world geometry
                if (lvl.pointBlocksShot(
                    @intFromFloat(nx),
                    @intFromFloat(p.y),
                )) {
                    p.vx = -p.vx * 0.45;
                    nx = p.x;
                }
                if (lvl.pointBlocksShot(
                    @intFromFloat(nx),
                    @intFromFloat(ny),
                )) {
                    p.vy = -p.vy * 0.45;
                    p.vx *= 0.7;
                    ny = p.y;
                }
            }
            p.x = nx;
            p.y = ny;
        }

        // pickup-aura orbiters: ring + spin around the player, drift out, fade
        for (&self.orbiters) |*o| {
            if (!o.active) continue;
            o.life -= 1;
            if (o.life <= 0) {
                o.active = false;
                continue;
            }
            o.angle += o.spin;
            o.radius += o.rad_v;
            o.x = player_x + @cos(o.angle) * o.radius;
            o.y = player_y - 2.0 + @sin(o.angle) * o.radius * 0.55; // elliptical, upper body
        }
        return collected;
    }

    pub fn draw(
        self: *Particles,
        f: *movy.Frame,
        cam: *const camera.Camera,
    ) void {
        for (&self.pool) |*p| {
            if (!p.active) continue;
            const a = p.life / p.max;
            const sx = cam.sx(@intFromFloat(p.x));
            const sy = cam.sy(@intFromFloat(p.y));
            switch (p.kind) {
                .spark => f.gpx(sx, sy, p.col.scale(a * 0.9)),
                .ember => {
                    f.px(sx, sy, p.col.scale(a));
                    f.gpx(sx, sy, p.col.scale(a * 0.25));
                },
                .shard => {
                    f.px(sx, sy, p.col.scale(0.6 + 0.4 * a));
                    f.gpx(sx, sy, p.col.scale(0.5));
                },
            }
        }
        // pickup-aura orbiters (drawn over the world; glow -> soft rotating trail)
        for (&self.orbiters) |*o| {
            if (!o.active) continue;
            const a = o.life / o.max;
            const sx = cam.sx(@intFromFloat(o.x));
            const sy = cam.sy(@intFromFloat(o.y));
            f.px(sx, sy, o.col.scale(0.5 + 0.5 * a));
            f.gpx(sx, sy, o.col.scale(a * 0.7));
        }
    }
};
