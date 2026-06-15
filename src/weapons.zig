//! Weapons + projectile pool.
//!   PULSE — rapid cyan bolts, breaks one destructible block per hit.
//!   DISC  — thrown light disc: flies out, pierces, returns to be caught.
//!   RAIL  — instant beam (handled by game: sweep), rendered here.
//! Enemy bolts share the pool.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
const camera = @import("camera.zig");
const level = @import("level.zig");
const fx = @import("fx.zig");
const particles = @import("particles.zig");

pub const WeaponKind = enum(u8) {
    pulse = 0,
    disc = 1,
    rail = 2,
    seeker = 3,
    roto = 4,

    pub const COUNT = 5;

    pub fn name(self: WeaponKind) []const u8 {
        return switch (self) {
            .pulse => "PULSE",
            .disc => "DISC",
            .rail => "RAIL",
            .seeker => "SEEKER",
            .roto => "ROTO",
        };
    }
};

pub const ProjKind = enum { pulse, disc, bolt, seeker };

pub const Proj = struct {
    active: bool = false,
    kind: ProjKind = .pulse,
    x: i32 = 0, // sub-px center
    y: i32 = 0,
    vx: i32 = 0,
    vy: i32 = 0,
    life: u16 = 0,
    travelled: i32 = 0, // px, for disc range
    returning: bool = false,
    phase: cfg.Phase = .blue, // bolts: which polarity (for absorb)
    absorbable: bool = false, // bolts: phased (FIREWALL) vs always-hurt

    pub inline fn pxX(self: *const Proj) i32 {
        return @divFloor(self.x, cfg.SUB);
    }
    pub inline fn pxY(self: *const Proj) i32 {
        return @divFloor(self.y, cfg.SUB);
    }
};

pub const Beam = struct {
    active: bool = false,
    x0: i32 = 0, // world px
    x1: i32 = 0,
    y: i32 = 0,
    age: u32 = 0,
};

pub const Deps = struct {
    lvl: *level.Level,
    fxs: *fx.Fx,
    parts: *particles.Particles,
};

pub const Weapons = struct {
    projs: [96]Proj = [_]Proj{.{}} ** 96,
    pulse_cd: u32 = 0,
    rail_cd: u32 = 0,
    seeker_cd: u32 = 0,
    disc_out: bool = false,
    beam: Beam = .{},

    pub fn fireSeeker(self: *Weapons, cx: i32, cy: i32, facing: i32) bool {
        if (self.seeker_cd > 0) return false;
        const p = self.alloc() orelse return false;
        p.* = .{
            .active = true,
            .kind = .seeker,
            .x = cx * cfg.SUB,
            .y = cy * cfg.SUB,
            .vx = facing * (cfg.SEEKER_SPEED / 2),
            .vy = -cfg.SEEKER_SPEED / 3,
            .life = cfg.SEEKER_LIFE,
        };
        self.seeker_cd = cfg.SEEKER_COOLDOWN;
        return true;
    }

    fn alloc(self: *Weapons) ?*Proj {
        for (&self.projs) |*p| {
            if (!p.active) return p;
        }
        return null;
    }

    pub fn firePulse(self: *Weapons, cx: i32, cy: i32, facing: i32) bool {
        if (self.pulse_cd > 0) return false;
        const p = self.alloc() orelse return false;
        p.* = .{
            .active = true,
            .kind = .pulse,
            .x = (cx + facing * 3) * cfg.SUB,
            .y = cy * cfg.SUB,
            .vx = facing * cfg.PULSE_SPEED,
            .life = 90,
        };
        self.pulse_cd = cfg.PULSE_COOLDOWN;
        return true;
    }

    pub fn fireDisc(self: *Weapons, cx: i32, cy: i32, facing: i32) bool {
        if (self.disc_out) return false;
        const p = self.alloc() orelse return false;
        p.* = .{
            .active = true,
            .kind = .disc,
            .x = (cx + facing * 3) * cfg.SUB,
            .y = cy * cfg.SUB,
            .vx = facing * cfg.DISC_SPEED,
            .life = 600,
        };
        self.disc_out = true;
        return true;
    }

    pub fn fireBolt(
        self: *Weapons,
        x: i32,
        y: i32,
        vx: i32,
        vy: i32,
        phase: cfg.Phase,
        absorbable: bool,
    ) void {
        const p = self.alloc() orelse return;
        p.* = .{
            .active = true,
            .kind = .bolt,
            .x = x * cfg.SUB,
            .y = y * cfg.SUB,
            .vx = vx,
            .vy = vy,
            .life = 240,
            .phase = phase,
            .absorbable = absorbable,
        };
    }

    pub fn startBeam(self: *Weapons, x0: i32, x1: i32, y: i32) void {
        self.beam = .{ .active = true, .x0 = x0, .x1 = x1, .y = y };
    }

    /// Shared fx for a projectile hitting a tile at pixel pos.
    pub fn tileImpact(d: Deps, hx: i32, hy: i32, col: pal.V3) void {
        d.parts.burst(
            @floatFromInt(hx),
            @floatFromInt(hy),
            5,
            col,
            1.1,
            .spark,
        );
        d.lvl.stampEnergy(hx, hy, 0.45, 1);
    }

    /// Try to derez a destructible at pixel pos; full fx. Returns true if
    /// a block was destroyed.
    pub fn tryDerez(d: Deps, hx: i32, hy: i32) bool {
        const hit = d.lvl.derezAtPx(hx, hy) orelse return false;
        const bx = hit.tx * cfg.TILE;
        const by = hit.ty * cfg.TILE;
        d.parts.derezRect(
            bx,
            by,
            cfg.TILE,
            cfg.TILE,
            pal.DESTRUCT_EDGE,
            pal.DESTRUCT_BODY.scale(2.0),
            0.18,
        );
        d.fxs.addRing(
            @floatFromInt(bx + 2),
            @floatFromInt(by + 2),
            pal.DESTRUCT_EDGE.scale(0.8),
            1.1,
            16,
        );
        d.lvl.stampEnergy(bx + 2, by + 2, 0.9, 2);
        return true;
    }

    pub fn update(self: *Weapons, d: Deps, plr_cx: i32, plr_cy: i32) void {
        self.pulse_cd -|= 1;
        self.rail_cd -|= 1;
        self.seeker_cd -|= 1;
        if (self.beam.active) {
            self.beam.age += 1;
            if (self.beam.age > 12) self.beam.active = false;
        }

        for (&self.projs) |*p| {
            if (!p.active) continue;
            p.life -|= 1;
            if (p.life == 0) {
                p.active = false;
                if (p.kind == .disc) self.disc_out = false;
                continue;
            }

            switch (p.kind) {
                .pulse => {
                    p.x += p.vx;
                    const dir: i32 = if (p.vx > 0) 1 else -1;
                    const tipx = p.pxX() + dir;
                    const tipy = p.pxY();
                    if (d.lvl.pointBlocksShot(tipx, tipy)) {
                        if (!tryDerez(d, tipx, tipy)) {
                            tileImpact(d, tipx, tipy, pal.PULSE);
                        }
                        p.active = false;
                    }
                },
                .disc => {
                    if (!p.returning) {
                        p.x += p.vx;
                        p.travelled +=
                            @divTrunc(@as(i32, @intCast(@abs(p.vx))), cfg.SUB) + 1;
                        const dir: i32 = if (p.vx > 0) 1 else -1;
                        const tipx = p.pxX() + dir * 2;
                        if (d.lvl.pointBlocksShot(tipx, p.pxY())) {
                            if (!tryDerez(d, tipx, p.pxY())) {
                                tileImpact(d, tipx, p.pxY(), pal.DISC);
                            }
                            p.returning = true;
                        } else if (p.travelled >= cfg.DISC_RANGE) {
                            p.returning = true;
                        }
                    } else {
                        // home back to player; phases through walls
                        const dx = plr_cx * cfg.SUB - p.x;
                        const dy = plr_cy * cfg.SUB - p.y;
                        const adx = @abs(dx);
                        const ady = @abs(dy);
                        if (adx < 4 * cfg.SUB and ady < 6 * cfg.SUB) {
                            p.active = false;
                            self.disc_out = false;
                            continue;
                        }
                        const sp = cfg.DISC_SPEED + 60;
                        if (adx > ady) {
                            p.x += if (dx > 0) sp else -sp;
                            p.y += std.math.clamp(
                                dy,
                                -@divTrunc(sp, 2),
                                @divTrunc(sp, 2),
                            );
                        } else {
                            p.y += if (dy > 0) sp else -sp;
                            p.x += std.math.clamp(
                                dx,
                                -@divTrunc(sp, 2),
                                @divTrunc(sp, 2),
                            );
                        }
                    }
                },
                .seeker => {
                    // homing handled by game (steerSeekers); just integrate.
                    // ignores terrain so it can reach airborne targets.
                    p.x += p.vx;
                    p.y += p.vy;
                },
                .bolt => {
                    p.x += p.vx;
                    p.y += p.vy;
                    if (d.lvl.pointBlocksShot(p.pxX(), p.pxY())) {
                        d.parts.burst(
                            @floatFromInt(p.pxX()),
                            @floatFromInt(p.pxY()),
                            4,
                            pal.BOLT,
                            0.9,
                            .spark,
                        );
                        d.lvl.stampEnergy(p.pxX(), p.pxY(), 0.3, 1);
                        p.active = false;
                    }
                },
            }
        }
    }

    /// A short neon glow-trail behind a projectile, extrapolated backward along
    /// its velocity (no per-shot history needed). Cheap: ~4 glow pixels.
    fn drawTrail(f: *movy.Frame, sx: i32, sy: i32, vx: i32, vy: i32, col: pal.V3) void {
        const fvx: f32 = @floatFromInt(vx);
        const fvy: f32 = @floatFromInt(vy);
        const m = @max(@sqrt(fvx * fvx + fvy * fvy), 1.0);
        const ux = fvx / m;
        const uy = fvy / m;
        var k: i32 = 1;
        while (k <= 4) : (k += 1) {
            const fk: f32 = @floatFromInt(k);
            const bx = sx - @as(i32, @intFromFloat(ux * fk * 1.7));
            const by = sy - @as(i32, @intFromFloat(uy * fk * 1.7));
            f.gpx(bx, by, col.scale(0.55 / fk));
        }
    }

    pub fn draw(
        self: *Weapons,
        f: *movy.Frame,
        cam: *const camera.Camera,
        player_phase: cfg.Phase,
    ) void {
        for (&self.projs) |*p| {
            if (!p.active) continue;
            const sx = cam.sx(p.pxX());
            const sy = cam.sy(p.pxY());
            switch (p.kind) {
                .pulse => {
                    drawTrail(f, sx, sy, p.vx, p.vy, pal.PULSE_GLOW.scale(1.5));
                    const dir: i32 = if (p.vx > 0) 1 else -1;
                    f.px(sx, sy, pal.WHITE);
                    f.px(sx - dir, sy, pal.PULSE.scale(0.85));
                    f.gpx(sx, sy, pal.PULSE_GLOW.scale(1.3));
                },
                .disc => {
                    drawTrail(f, sx, sy, p.vx, p.vy, pal.DISC_GLOW.scale(1.2));
                    const spin = @mod(p.life / 3, 2);
                    if (spin == 0) {
                        // diamond
                        f.px(sx, sy - 1, pal.DISC);
                        f.px(sx, sy + 1, pal.DISC);
                        f.px(sx - 1, sy, pal.DISC);
                        f.px(sx + 1, sy, pal.DISC);
                    } else {
                        // cross
                        f.px(sx - 1, sy - 1, pal.DISC.scale(0.8));
                        f.px(sx + 1, sy - 1, pal.DISC.scale(0.8));
                        f.px(sx - 1, sy + 1, pal.DISC.scale(0.8));
                        f.px(sx + 1, sy + 1, pal.DISC.scale(0.8));
                    }
                    f.px(sx, sy, pal.WHITE);
                    f.grect(sx - 1, sy - 1, 3, 3, pal.DISC_GLOW.scale(0.55));
                },
                .seeker => {
                    drawTrail(f, sx, sy, p.vx, p.vy, pal.SEEKER_GLOW.scale(1.4));
                    f.px(sx, sy, pal.WHITE);
                    f.px(sx - 1, sy, pal.SEEKER.scale(0.7));
                    f.px(sx, sy - 1, pal.SEEKER.scale(0.5));
                    f.gpx(sx, sy, pal.PULSE_GLOW.scale(0.9));
                    f.grect(sx - 1, sy - 1, 3, 3, pal.PULSE_GLOW.scale(0.3));
                },
                .bolt => {
                    const safe = p.absorbable and p.phase == player_phase;
                    if (safe) {
                        // matches your phase: harmless, drawn hollow/dim
                        f.px(sx, sy, pal.PULSE.scale(0.55));
                        f.px(sx + 1, sy, pal.PULSE.scale(0.30));
                        f.gpx(sx, sy, pal.PULSE_GLOW.scale(0.25));
                    } else {
                        // opposite phase (or neutral): dangerous, bright
                        drawTrail(f, sx, sy, p.vx, p.vy, pal.BOLT_GLOW.scale(1.1));
                        f.rect(sx, sy, 2, 2, pal.BOLT);
                        f.px(sx, sy, pal.ENEMY_CORE);
                        f.grect(sx - 1, sy - 1, 4, 4, pal.BOLT_GLOW.scale(0.4));
                    }
                },
            }
        }

        if (self.beam.active) {
            const a = 1.0 - @as(f32, @floatFromInt(self.beam.age)) / 12.0;
            const sx0 = cam.sx(self.beam.x0);
            const sx1 = cam.sx(self.beam.x1);
            const sy = cam.sy(self.beam.y);
            const x0 = @min(sx0, sx1);
            const w: i32 = @intCast(@abs(sx1 - sx0) + 1);
            f.hline(x0, sy, w, pal.RAIL_CORE.scale(a));
            f.ghline(x0, sy, w, pal.RAIL_HALO.scale(a * 1.2));
            f.ghline(x0, sy - 1, w, pal.RAIL_HALO.scale(a * 0.5));
            f.ghline(x0, sy + 1, w, pal.RAIL_HALO.scale(a * 0.5));
        }
    }
};
