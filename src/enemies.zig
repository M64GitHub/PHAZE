//! Enemies — geometric hostiles, all orange (hostile = warm, friendly = cyan).
//!   STRIDER — edge-walking patroller. Stompable.
//!   DRONE   — hovering diamond; telegraphs, then dives. NOT stompable.
//!   TURRET  — mounted cannon; telegraphed aimed volleys. Stompable (armored).
//! All of them derez into shard-rich particle bursts — enemies are the
//! main source of collectible data shards.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
const camera = @import("camera.zig");
const level = @import("level.zig");
const weapons = @import("weapons.zig");
const fx = @import("fx.zig");
const particles = @import("particles.zig");

pub const EKind = level.EnemyKind;

pub const Enemy = struct {
    active: bool = false,
    kind: EKind = .strider,
    x: i32 = 0, // sub-px top-left
    y: i32 = 0,
    vx: i32 = 0,
    vy: i32 = 0,
    w: i32 = 5,
    h: i32 = 5,
    hp: i8 = 2,
    dir: i32 = -1,
    t: u32 = 0,
    state: u8 = 0,
    anchor_x: i32 = 0, // px (drone hover / turret aim origin)
    anchor_y: i32 = 0,
    hit_flash: u8 = 0,
    phase: cfg.Phase = .blue, // turret bolt polarity (FIREWALL)
    bolts_absorbable: bool = false, // phased bolts vs always-hurt
    gx: i8 = 0, // wall-crawler attach direction (toward the clung surface)
    gy: i8 = 1,

    pub inline fn pxX(self: *const Enemy) i32 {
        return @divFloor(self.x, cfg.SUB);
    }
    pub inline fn pxY(self: *const Enemy) i32 {
        return @divFloor(self.y, cfg.SUB);
    }
    pub inline fn centerX(self: *const Enemy) i32 {
        return self.pxX() + @divTrunc(self.w, 2);
    }
    pub inline fn centerY(self: *const Enemy) i32 {
        return self.pxY() + @divTrunc(self.h, 2);
    }

    pub fn stompable(self: *const Enemy) bool {
        return self.kind != .drone and self.kind != .mirror and self.kind != .swarm;
    }
};

// drone states
const D_HOVER: u8 = 0;
const D_TELEGRAPH: u8 = 1;
const D_DIVE: u8 = 2;
const D_RETURN: u8 = 3;

// turret states
const T_IDLE: u8 = 0;
const T_CHARGE: u8 = 1;
const T_RECOVER: u8 = 2;

/// Every spawn of a sector, plus the minis that splitters leave.
const POOL = level.MAX_ENEMIES + 32;

pub const Enemies = struct {
    pool: [POOL]Enemy = [_]Enemy{.{}} ** POOL,
    count: usize = 0,

    pub fn loadFrom(self: *Enemies, lvl: *const level.Level) void {
        self.pool = [_]Enemy{.{}} ** POOL;
        self.count = 0;
        const dp = cfg.active.difficulty.params();
        for (lvl.enemy_spawns[0..lvl.enemy_spawn_count]) |sp| {
            if (self.count >= self.pool.len) break;
            var e = &self.pool[self.count];
            self.count += 1;
            e.active = true;
            e.kind = sp.kind;
            e.t = @intCast(self.count * 17); // desync timers
            // in phase levels turret bolts are phased (absorb on match);
            // alternate turret polarity by spawn order
            e.bolts_absorbable = lvl.uses_phase;
            e.phase = if ((self.count - 1) % 2 == 0) .blue else .red;
            switch (sp.kind) {
                .strider => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = sp.ty * cfg.TILE * cfg.SUB;
                    e.w = 5;
                    e.h = 5;
                    e.hp = @intCast(cfg.scaleHp(2, dp.enemy_hp_mul));
                },
                .drone => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = sp.ty * cfg.TILE * cfg.SUB;
                    e.w = 5;
                    e.h = 5;
                    e.hp = @intCast(cfg.scaleHp(2, dp.enemy_hp_mul));
                    e.anchor_x = sp.tx * cfg.TILE;
                    e.anchor_y = sp.ty * cfg.TILE;
                },
                .turret => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = (sp.ty * cfg.TILE + 1) * cfg.SUB;
                    e.w = 5;
                    e.h = 4;
                    e.hp = @intCast(cfg.scaleHp(4, dp.enemy_hp_mul));
                },
                .mirror => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = sp.ty * cfg.TILE * cfg.SUB;
                    e.w = 5;
                    e.h = 5;
                    e.hp = @intCast(cfg.scaleHp(2, dp.enemy_hp_mul));
                    e.anchor_x = sp.tx * cfg.TILE;
                    e.anchor_y = sp.ty * cfg.TILE;
                    e.phase = sp.phase; // MIRROR identity (override parity)
                    e.bolts_absorbable = true; // its bolts are always phased
                },
                .wall_crawler => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = sp.ty * cfg.TILE * cfg.SUB;
                    e.w = 5;
                    e.h = 5;
                    e.hp = @intCast(cfg.scaleHp(2, dp.enemy_hp_mul));
                    // cling to an adjacent solid surface (floor > ceiling > walls)
                    if (lvl.solidTile(sp.tx, sp.ty + 1)) {
                        e.gx = 0;
                        e.gy = 1;
                    } else if (lvl.solidTile(sp.tx, sp.ty - 1)) {
                        e.gx = 0;
                        e.gy = -1;
                    } else if (lvl.solidTile(sp.tx + 1, sp.ty)) {
                        e.gx = 1;
                        e.gy = 0;
                    } else if (lvl.solidTile(sp.tx - 1, sp.ty)) {
                        e.gx = -1;
                        e.gy = 0;
                    } else {
                        e.gx = 0;
                        e.gy = 1;
                    }
                },
                .walker_heavy => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = sp.ty * cfg.TILE * cfg.SUB;
                    e.w = 7; // wide & chunky
                    e.h = 5;
                    e.hp = @intCast(cfg.scaleHp(4, dp.enemy_hp_mul));
                },
                .splitter => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = sp.ty * cfg.TILE * cfg.SUB;
                    e.w = 5;
                    e.h = 5;
                    e.hp = @intCast(cfg.scaleHp(2, dp.enemy_hp_mul));
                    e.state = 0; // a full splitter (minis are state == 1)
                },
                .swarm => {
                    e.x = sp.tx * cfg.TILE * cfg.SUB;
                    e.y = sp.ty * cfg.TILE * cfg.SUB;
                    e.w = 4;
                    e.h = 4;
                    e.hp = 1; // fragile — one ROTO tick / shot clears it
                    e.anchor_x = sp.tx * cfg.TILE; // idle drift origin
                    e.anchor_y = sp.ty * cfg.TILE;
                },
            }
        }
    }

    /// Spawn a small splitter "mini" at a pixel position into a free pool slot
    /// (called when a full splitter dies). Minis (state == 1) never re-split.
    pub fn spawnSplitterMini(self: *Enemies, x_px: i32, y_px: i32, dir: i32) void {
        for (&self.pool) |*e| {
            if (e.active) continue;
            e.* = .{};
            e.active = true;
            e.kind = .splitter;
            e.state = 1; // mini
            e.x = x_px * cfg.SUB;
            e.y = y_px * cfg.SUB;
            e.w = 3;
            e.h = 3;
            e.hp = 1;
            e.dir = dir;
            return;
        }
    }

    /// Returns the number of turret volleys fired this frame (for SFX).
    pub fn update(
        self: *Enemies,
        lvl: *const level.Level,
        wpn: *weapons.Weapons,
        cam: *const camera.Camera,
        plr_cx: i32,
        plr_cy: i32,
    ) u8 {
        const view_min = @as(i32, @intFromFloat(cam.x)) - 40;
        const view_max = @as(i32, @intFromFloat(cam.x)) + cfg.view_w + 40;
        var volleys: u8 = 0;

        for (&self.pool) |*e| {
            if (!e.active) continue;
            e.t +%= 1;
            e.hit_flash -|= 1;

            // sleep when far off-screen
            if (e.centerX() < view_min or e.centerX() > view_max) continue;

            switch (e.kind) {
                .strider => updateStrider(e, lvl),
                .drone => updateDrone(e, plr_cx, plr_cy),
                .turret => if (updateTurret(e, wpn, plr_cx, plr_cy)) {
                    volleys +|= 1;
                },
                .mirror => if (updateMirror(e, wpn, plr_cx, plr_cy)) {
                    volleys +|= 1;
                },
                .wall_crawler => updateCrawler(e, lvl),
                .walker_heavy => updateStrider(e, lvl), // patrols like a strider
                .splitter => updateStrider(e, lvl),
                .swarm => updateSwarm(e, plr_cx, plr_cy),
            }
        }
        return volleys;
    }

    /// WALL-CRAWLER: a strider generalised to any attach surface. `gx,gy` points
    /// at the clung surface; it moves along the perpendicular and reverses at a
    /// wall ahead or an edge where the surface drops away. (Corner-WRAPPING is a
    /// future upgrade; for now it patrols its surface and turns back.)
    fn updateCrawler(e: *Enemy, lvl: *const level.Level) void {
        const speed: i32 = 64;
        const fwx: i32 = e.dir * @as(i32, e.gy); // fwd is perpendicular to attach
        const fwy: i32 = -e.dir * @as(i32, e.gx);
        e.vx = fwx * speed;
        e.vy = fwy * speed;
        const ox = e.pxX();
        const oy = e.pxY();
        e.x += e.vx;
        e.y += e.vy;
        const nx = e.pxX();
        const ny = e.pxY();
        if (nx == ox and ny == oy) return;
        // wall ahead → revert and turn back
        if (lvl.rectHitsBody(nx, ny, e.w, e.h)) {
            e.x = ox * cfg.SUB;
            e.y = oy * cfg.SUB;
            e.dir = -e.dir;
            return;
        }
        // surface gone ahead (on the attach side, at the leading edge)? turn back
        var ax: i32 = nx;
        var ay: i32 = ny;
        if (e.gy != 0) { // attach vertical: probe attach-side y at leading fwd x
            ay = if (e.gy > 0) ny + e.h else ny - 1;
            ax = if (fwx > 0) nx + e.w - 1 else nx;
        } else { // attach horizontal: probe attach-side x at leading fwd y
            ax = if (e.gx > 0) nx + e.w else nx - 1;
            ay = if (fwy > 0) ny + e.h - 1 else ny;
        }
        if (!level.Level.isBody(lvl.tileAtPx(ax, ay))) {
            e.x = ox * cfg.SUB;
            e.y = oy * cfg.SUB;
            e.dir = -e.dir;
        }
    }

    fn updateStrider(e: *Enemy, lvl: *const level.Level) void {
        const speed: i32 = 110;
        e.vx = e.dir * speed;
        const old_px = e.pxX();
        e.x += e.vx;
        const new_px = e.pxX();
        if (new_px != old_px) {
            // wall ahead?
            if (lvl.rectHitsBody(new_px, e.pxY(), e.w, e.h)) {
                e.x = old_px * cfg.SUB;
                e.dir = -e.dir;
                return;
            }
            // edge ahead? (front foot loses support)
            const front_x = if (e.dir > 0) new_px + e.w - 1 else new_px;
            const below = e.pxY() + e.h;
            if (!level.Level.isBody(lvl.tileAtPx(front_x, below))) {
                e.x = old_px * cfg.SUB;
                e.dir = -e.dir;
            }
        }
    }

    fn updateDrone(e: *Enemy, plr_cx: i32, plr_cy: i32) void {
        const tf = @as(f32, @floatFromInt(e.t));
        switch (e.state) {
            D_HOVER => {
                const hover_y = @as(f32, @floatFromInt(e.anchor_y)) +
                    @sin(tf * 0.045) * 3.5;
                const hover_x = @as(f32, @floatFromInt(e.anchor_x)) +
                    @sin(tf * 0.021) * 2.0;
                e.x = @as(i32, @intFromFloat(hover_x)) * cfg.SUB;
                e.y = @as(i32, @intFromFloat(hover_y)) * cfg.SUB;
                // spot the player?
                const dx = plr_cx - e.centerX();
                const dy = plr_cy - e.centerY();
                if (@abs(dx) < 42 and dy > -6 and dy < 50 and
                    e.t % 90 > 60)
                {
                    e.state = D_TELEGRAPH;
                    e.t = 0;
                }
            },
            D_TELEGRAPH => {
                if (e.t >= 24) {
                    // lock dive vector toward player
                    const dx = @as(f32, @floatFromInt(plr_cx - e.centerX()));
                    const dy = @as(f32, @floatFromInt(plr_cy - e.centerY()));
                    const d = @max(@sqrt(dx * dx + dy * dy), 0.001);
                    const sp = 1.55 * @as(f32, @floatFromInt(cfg.SUB));
                    e.vx = @intFromFloat(dx / d * sp);
                    e.vy = @intFromFloat(dy / d * sp);
                    e.state = D_DIVE;
                    e.t = 0;
                }
            },
            D_DIVE => {
                e.x += e.vx;
                e.y += e.vy;
                if (e.t >= 30) {
                    e.state = D_RETURN;
                    e.t = 0;
                }
            },
            D_RETURN => {
                const dx = e.anchor_x * cfg.SUB - e.x;
                const dy = e.anchor_y * cfg.SUB - e.y;
                e.x += std.math.clamp(dx, -160, 160);
                e.y += std.math.clamp(dy, -160, 160);
                if (@abs(dx) < 200 and @abs(dy) < 200) {
                    e.state = D_HOVER;
                    e.t = 0;
                }
            },
            else => e.state = D_HOVER,
        }
    }

    /// ROTO SWARM: a small unit that homes toward the player with a wobble, then
    /// periodically dive-lunges. Fragile (1 HP) — meant to be cleared in bunches
    /// by the ROTO sweep. No wall collision (like the drone); it lives in the
    /// enclosed ROTO chamber. (state 0 = drift, 1 = dive.)
    fn updateSwarm(e: *Enemy, plr_cx: i32, plr_cy: i32) void {
        const tf = @as(f32, @floatFromInt(e.t));
        const sub = @as(f32, @floatFromInt(cfg.SUB));
        const dx = @as(f32, @floatFromInt(plr_cx - e.centerX()));
        const dy = @as(f32, @floatFromInt(plr_cy - e.centerY()));
        const d = @max(@sqrt(dx * dx + dy * dy), 0.001);
        e.dir = if (dx < 0) -1 else 1;
        switch (e.state) {
            0 => { // drift: slow homing + a shimmering wobble
                const spd = 0.45 * sub;
                const wob_x = @sin(tf * 0.10) * 0.5 * sub;
                const wob_y = @cos(tf * 0.13) * 0.5 * sub;
                e.x += @intFromFloat(dx / d * spd + wob_x);
                e.y += @intFromFloat(dy / d * spd + wob_y);
                if (d < 70 and e.t % 150 > 120) { // close + off cooldown → lunge
                    e.vx = @intFromFloat(dx / d * 1.7 * sub);
                    e.vy = @intFromFloat(dy / d * 1.7 * sub);
                    e.state = 1;
                    e.t = 0;
                }
            },
            else => { // dive lunge
                e.x += e.vx;
                e.y += e.vy;
                if (e.t >= 26) {
                    e.state = 0;
                    e.t = 0;
                }
            },
        }
    }

    fn updateTurret(
        e: *Enemy,
        wpn: *weapons.Weapons,
        plr_cx: i32,
        plr_cy: i32,
    ) bool {
        var fired = false;
        e.dir = if (plr_cx < e.centerX()) -1 else 1;
        switch (e.state) {
            T_IDLE => {
                const dx = plr_cx - e.centerX();
                const dy = plr_cy - e.centerY();
                if (@abs(dx) < 74 and @abs(dy) < 26 and e.t % 130 > 95) {
                    e.state = T_CHARGE;
                    e.t = 0;
                }
            },
            T_CHARGE => {
                if (e.t >= 30) {
                    // 3-bolt aimed volley
                    const fdx = @as(f32, @floatFromInt(plr_cx - e.centerX()));
                    const fdy = @as(f32, @floatFromInt(plr_cy - e.centerY()));
                    const d = @max(@sqrt(fdx * fdx + fdy * fdy), 0.001);
                    const base = std.math.atan2(fdy, fdx);
                    var k: i32 = -1;
                    while (k <= 1) : (k += 1) {
                        const a = base + @as(f32, @floatFromInt(k)) * 0.14;
                        const sp: f32 =
                            @floatFromInt(cfg.BOLT_SPEED);
                        wpn.fireBolt(
                            e.centerX() + e.dir * 3,
                            e.centerY(),
                            @intFromFloat(@cos(a) * sp),
                            @intFromFloat(@sin(a) * sp),
                            e.phase,
                            e.bolts_absorbable,
                        );
                    }
                    _ = d;
                    e.state = T_RECOVER;
                    e.t = 0;
                    fired = true;
                }
            },
            T_RECOVER => {
                if (e.t >= 50) {
                    e.state = T_IDLE;
                    e.t = 0;
                }
            },
            else => e.state = T_IDLE,
        }
        return fired;
    }

    /// MIRROR — a phase-locked hostile, damageable ONLY when the player is in
    /// the opposite phase (a ghost when matched). It hovers and fires aimed
    /// phased bolts (same-phase = safe/absorb, opposite = lethal), so flipping
    /// to hurt it is exactly when it can hurt you. Returns true if it fired.
    fn updateMirror(e: *Enemy, wpn: *weapons.Weapons, plr_cx: i32, plr_cy: i32) bool {
        const tf = @as(f32, @floatFromInt(e.t));
        const hx = @as(f32, @floatFromInt(e.anchor_x)) + @sin(tf * 0.030) * 4.0;
        const hy = @as(f32, @floatFromInt(e.anchor_y)) + @sin(tf * 0.050) * 5.0;
        e.x = @as(i32, @intFromFloat(hx)) * cfg.SUB;
        e.y = @as(i32, @intFromFloat(hy)) * cfg.SUB;
        e.dir = if (plr_cx < e.centerX()) -1 else 1;
        if (e.t % 104 == 64) {
            const dx = @as(f32, @floatFromInt(plr_cx - e.centerX()));
            const dy = @as(f32, @floatFromInt(plr_cy - e.centerY()));
            const d = @max(@sqrt(dx * dx + dy * dy), 0.001);
            const sp: f32 = @floatFromInt(cfg.BOLT_SPEED);
            wpn.fireBolt(
                e.centerX(),
                e.centerY(),
                @intFromFloat(dx / d * sp),
                @intFromFloat(dy / d * sp),
                e.phase,
                true,
            );
            return true;
        }
        return false;
    }

    pub fn draw(
        self: *Enemies,
        f: *movy.Frame,
        cam: *const camera.Camera,
        plr_phase: cfg.Phase,
        t: f32,
    ) void {
        for (&self.pool) |*e| {
            if (!e.active) continue;
            const sx = cam.sx(e.pxX());
            const sy = cam.sy(e.pxY());
            const flash: f32 = if (e.hit_flash > 0) 1.0 else 0.0;
            switch (e.kind) {
                .strider => drawStrider(f, e, sx, sy, flash),
                .drone => drawDrone(f, e, sx, sy, flash, t),
                .turret => drawTurret(f, e, sx, sy, flash),
                .mirror => drawMirror(f, e, sx, sy, flash, t, e.phase == plr_phase),
                .wall_crawler => drawCrawler(f, e, sx, sy, flash),
                .walker_heavy => drawWalker(f, e, sx, sy, flash),
                .splitter => drawSplitter(f, e, sx, sy, flash),
                .swarm => drawSwarm(f, e, sx, sy, flash, t),
            }
        }
    }

    /// ROTO SWARM unit: a tiny darting wisp — a hot core in a faint halo, pulsing
    /// (desynced per unit) so a cloud shimmers; brighter mid-dive.
    fn drawSwarm(f: *movy.Frame, e: *Enemy, sx: i32, sy: i32, flash: f32, t: f32) void {
        const diving = e.state != 0;
        const puls = 0.7 + 0.3 * @sin(t * 9.0 + @as(f32, @floatFromInt(e.pxX())));
        var body = pal.ENEMY_BODY.scale(puls).lerp(pal.WHITE, flash);
        if (diving) body = body.lerp(pal.ENEMY_CORE, 0.5);
        f.grect(sx - 1, sy - 1, 6, 6, pal.ENEMY_GLOW.scale(0.8)); // shimmer halo
        f.rect(sx + 1, sy, 2, 4, body); // vertical wisp
        f.rect(sx, sy + 1, 4, 2, body); // + horizontal → diamond
        f.px(sx + 1, sy + 1, pal.ENEMY_CORE.lerp(pal.WHITE, flash)); // hot core
    }

    /// WALL-CRAWLER: an armored bug; grip-legs poke out on the attach side.
    fn drawCrawler(f: *movy.Frame, e: *Enemy, sx: i32, sy: i32, flash: f32) void {
        const body = pal.ENEMY_BODY.lerp(pal.WHITE, flash);
        const dark = pal.ENEMY_DARK.lerp(pal.WHITE, flash);
        f.rect(sx, sy, 5, 5, dark.scale(0.7)); // dark carapace base
        f.rect(sx + 1, sy + 1, 3, 3, body); // shell
        f.px(sx + 1, sy + 1, body.scale(1.1));
        f.px(sx + 3, sy + 1, body.scale(1.1));
        f.px(sx + 2, sy + 2, pal.ENEMY_CORE.lerp(pal.WHITE, flash)); // core
        // grip-legs on the attach side, 2-frame shuffle
        const ph = @mod(e.t / 6, 2);
        const a: i32 = if (ph == 0) 0 else 1;
        const b: i32 = if (ph == 0) 4 else 3;
        if (e.gy > 0) {
            f.px(sx + a, sy + 4, dark);
            f.px(sx + b, sy + 4, dark);
        } else if (e.gy < 0) {
            f.px(sx + a, sy, dark);
            f.px(sx + b, sy, dark);
        } else if (e.gx > 0) {
            f.px(sx + 4, sy + a, dark);
            f.px(sx + 4, sy + b, dark);
        } else {
            f.px(sx, sy + a, dark);
            f.px(sx, sy + b, dark);
        }
        f.grect(sx, sy, 5, 5, pal.ENEMY_GLOW.scale(0.45 + flash));
    }

    /// WALKER-HEAVY: a wide, plated strider — armor seams + an eye on the face.
    fn drawWalker(f: *movy.Frame, e: *Enemy, sx: i32, sy: i32, flash: f32) void {
        const body = pal.ENEMY_BODY.lerp(pal.WHITE, flash);
        const dark = pal.ENEMY_DARK.lerp(pal.WHITE, flash);
        const core = pal.ENEMY_CORE.lerp(pal.WHITE, flash);
        f.rect(sx, sy, 7, 3, dark); // heavy armor base
        f.rect(sx + 1, sy, 5, 2, body); // upper plate
        f.hline(sx, sy, 7, core.scale(0.7)); // top rim
        f.vline(sx + 2, sy, 3, dark.scale(0.6)); // armor seams
        f.vline(sx + 4, sy, 3, dark.scale(0.6));
        f.px(sx + (if (e.dir > 0) @as(i32, 6) else 0), sy + 1, pal.WHITE); // eye
        const ph = @mod(e.t / 8, 2);
        if (ph == 0) {
            f.vline(sx, sy + 3, 2, dark);
            f.vline(sx + 3, sy + 3, 2, dark);
            f.vline(sx + 6, sy + 3, 2, dark);
        } else {
            f.vline(sx + 1, sy + 3, 2, dark);
            f.vline(sx + 5, sy + 3, 2, dark);
        }
        f.grect(sx, sy, 7, 5, pal.ENEMY_GLOW.scale(0.5 + flash));
    }

    /// SPLITTER: a fractured cluster (full) or a tiny blob (mini, state == 1).
    fn drawSplitter(f: *movy.Frame, e: *Enemy, sx: i32, sy: i32, flash: f32) void {
        const body = pal.ENEMY_BODY.lerp(pal.WHITE, flash);
        const core = pal.ENEMY_CORE.lerp(pal.WHITE, flash);
        if (e.state == 1) {
            f.rect(sx, sy, 3, 3, body); // mini blob
            f.px(sx + 1, sy + 1, core);
            f.grect(sx, sy, 3, 3, pal.ENEMY_GLOW.scale(0.4 + flash));
            return;
        }
        // full: four sub-cells split by a bright fracture cross (telegraphs it)
        f.rect(sx, sy, 2, 2, body);
        f.rect(sx + 3, sy, 2, 2, body);
        f.rect(sx, sy + 3, 2, 2, body);
        f.rect(sx + 3, sy + 3, 2, 2, body);
        f.vline(sx + 2, sy, 5, core.scale(0.7));
        f.hline(sx, sy + 2, 5, core.scale(0.7));
        f.px(sx + 2, sy + 2, pal.WHITE.scale(0.85));
        f.grect(sx, sy, 5, 5, pal.ENEMY_GLOW.scale(0.5 + flash));
    }

    fn drawMirror(
        f: *movy.Frame,
        e: *Enemy,
        sx: i32,
        sy: i32,
        flash: f32,
        t: f32,
        ghost: bool,
    ) void {
        _ = e;
        if (ghost) {
            // same phase as you: intangible & invulnerable — faint hollow ring
            const a = 0.22 + 0.06 * @sin(t * 3.0);
            const c = pal.ENEMY_BODY.scale(a);
            f.px(sx + 2, sy, c);
            f.px(sx, sy + 2, c);
            f.px(sx + 4, sy + 2, c);
            f.px(sx + 2, sy + 4, c);
            f.px(sx + 1, sy + 1, c.scale(0.6));
            f.px(sx + 3, sy + 1, c.scale(0.6));
            f.px(sx + 1, sy + 3, c.scale(0.6));
            f.px(sx + 3, sy + 3, c.scale(0.6));
            f.gpx(sx + 2, sy + 2, pal.ENEMY_GLOW.scale(0.18));
        } else {
            // opposite phase: live & vulnerable — bright filled diamond, hot core
            const puls = 0.85 + 0.15 * @sin(t * 8.0);
            const body = pal.ENEMY_BODY.scale(puls).lerp(pal.WHITE, flash);
            f.px(sx + 2, sy, body);
            f.hline(sx + 1, sy + 1, 3, body);
            f.hline(sx, sy + 2, 5, body);
            f.hline(sx + 1, sy + 3, 3, body);
            f.px(sx + 2, sy + 4, body);
            f.px(sx + 2, sy + 2, pal.ENEMY_CORE.lerp(pal.WHITE, flash));
            f.grect(sx, sy, 5, 5, pal.ENEMY_GLOW.scale(0.7 + flash * 0.8));
        }
    }

    fn drawStrider(f: *movy.Frame, e: *Enemy, sx: i32, sy: i32, flash: f32) void {
        const body = pal.ENEMY_BODY.lerp(pal.WHITE, flash);
        const dark = pal.ENEMY_DARK.lerp(pal.WHITE, flash);
        // body block
        f.rect(sx, sy, 5, 3, body);
        f.hline(sx, sy, 5, pal.ENEMY_CORE.lerp(pal.WHITE, flash));
        f.px(
            sx + (if (e.dir > 0) @as(i32, 4) else 0),
            sy + 1,
            pal.WHITE,
        );
        // legs, 2-frame
        const phase = @mod(e.t / 7, 2);
        if (phase == 0) {
            f.vline(sx, sy + 3, 2, dark);
            f.vline(sx + 4, sy + 3, 2, dark);
            f.px(sx + 2, sy + 3, dark);
        } else {
            f.vline(sx + 1, sy + 3, 2, dark);
            f.vline(sx + 3, sy + 3, 2, dark);
        }
        f.grect(sx, sy, 5, 5, pal.ENEMY_GLOW.scale(0.45 + flash));
    }

    fn drawDrone(
        f: *movy.Frame,
        e: *Enemy,
        sx: i32,
        sy: i32,
        flash: f32,
        t: f32,
    ) void {
        var heat: f32 = 0.55;
        if (e.state == D_TELEGRAPH) {
            heat = 0.75 + 0.45 * @sin(t * 22.0); // angry blink
        } else if (e.state == D_DIVE) {
            heat = 1.15;
        }
        const body = pal.ENEMY_BODY.scale(heat).lerp(pal.WHITE, flash);
        // diamond
        f.px(sx + 2, sy, body);
        f.px(sx + 1, sy + 1, body);
        f.px(sx + 3, sy + 1, body);
        f.px(sx, sy + 2, body);
        f.px(sx + 4, sy + 2, body);
        f.px(sx + 1, sy + 3, body);
        f.px(sx + 3, sy + 3, body);
        f.px(sx + 2, sy + 4, body);
        f.px(
            sx + 2,
            sy + 2,
            pal.ENEMY_CORE.scale(0.8 + heat * 0.4),
        );
        const glow_amt: f32 = if (e.state == D_DIVE) 1.1 else 0.5;
        f.grect(
            sx,
            sy,
            5,
            5,
            pal.ENEMY_GLOW.scale(glow_amt + flash * 0.8),
        );
    }

    fn drawTurret(f: *movy.Frame, e: *Enemy, sx: i32, sy: i32, flash: f32) void {
        var charge: f32 = 0;
        if (e.state == T_CHARGE) {
            charge = @as(f32, @floatFromInt(e.t)) / 30.0;
        }
        const body = pal.ENEMY_DARK.lerp(pal.WHITE, flash);
        const dome = pal.ENEMY_BODY.scale(0.8 + charge * 0.7)
            .lerp(pal.WHITE, flash);
        // base
        f.rect(sx, sy + 2, 5, 2, body);
        f.hline(sx, sy + 3, 5, pal.ENEMY_DARK.scale(0.6));
        // dome
        f.rect(sx + 1, sy, 3, 2, dome);
        // barrel toward player
        f.px(
            sx + (if (e.dir > 0) @as(i32, 4) else 0),
            sy + 1,
            pal.ENEMY_CORE.scale(0.7 + charge),
        );
        // charge glow builds up
        f.grect(
            sx,
            sy,
            5,
            4,
            pal.ENEMY_GLOW.scale(0.30 + charge * 1.3 + flash * 0.8),
        );
        if (charge > 0.4) {
            f.gpx(
                sx + (if (e.dir > 0) @as(i32, 5) else -1),
                sy + 1,
                pal.BOLT.scale(charge * 0.8),
            );
        }
    }
};
