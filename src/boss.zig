//! DUALITY CORE — the polarity boss.
//!
//! A construct of light-blocks that MORPHS between geometric forms
//! (dissolving and reassembling like the title logo). Its core carries a
//! phase and flips it on a timer. The duel:
//!
//!   * It fires bolts of its core's phase. Match that phase to ABSORB them
//!     (charging your rail); mismatch and they hurt.
//!   * You can only DAMAGE the core while you are the OPPOSITE phase to it
//!     — but that's exactly when its bolts are deadly to you.
//!
//! So you flip constantly: same-phase to soak a barrage and charge, then
//! opposite-phase to unload (rail = burst payoff). At 25% HP the
//! unexpected finale: it SPLITS into two locked cores, one blue, one red —
//! you must juggle both, flipping frantically to harm each in turn.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
const camera = @import("camera.zig");
const weapons = @import("weapons.zig");
const particles = @import("particles.zig");

const BS: i32 = 3; // block size (px) for the big construct
const FORMS = [_][9][]const u8{
    .{ // diamond
        "....X....",
        "...XXX...",
        "..XXXXX..",
        ".XXXXXXX.",
        "XXXXXXXXX",
        ".XXXXXXX.",
        "..XXXXX..",
        "...XXX...",
        "....X....",
    },
    .{ // ring
        "XXXXXXXXX",
        "X.......X",
        "X.......X",
        "X.......X",
        "X.......X",
        "X.......X",
        "X.......X",
        "X.......X",
        "XXXXXXXXX",
    },
    .{ // cross
        "...XXX...",
        "...XXX...",
        "...XXX...",
        "XXXXXXXXX",
        "XXXXXXXXX",
        "XXXXXXXXX",
        "...XXX...",
        "...XXX...",
        "...XXX...",
    },
    .{ // saltire (X)
        "XX.....XX",
        "XXX...XXX",
        ".XXX.XXX.",
        "..XXXXX..",
        "...XXX...",
        "..XXXXX..",
        ".XXX.XXX.",
        "XXX...XXX",
        "XX.....XX",
    },
};

const MAIN_HP: i32 = 132; // 1.0: 44
const SPLIT_HP: i32 = 48; // 1.0: 16

pub const HitResult = enum { miss, fizzle, hit, killed };

const Node = struct {
    alive: bool = false,
    big: bool = true, // big = uses morphing forms; small = split core
    cx: f32 = 0,
    cy: f32 = 0,
    phase: cfg.Phase = .blue,
    hp: i32 = 0,
    hit_flash: u8 = 0,

    fn halfW(self: *const Node) i32 {
        return if (self.big) 4 * BS + 1 else 5;
    }
    fn halfH(self: *const Node) i32 {
        return if (self.big) 4 * BS + 1 else 5;
    }
};

inline fn hash(n: u32) u32 {
    var x = n;
    x ^= x >> 16;
    x *%= 0x7feb352d;
    x ^= x >> 15;
    x *%= 0x846ca68b;
    x ^= x >> 16;
    return x;
}
inline fn hf(n: u32) f32 {
    return @as(f32, @floatFromInt(hash(n) & 0xffff)) / 65535.0;
}
inline fn smooth(t: f32) f32 {
    const c = std.math.clamp(t, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

pub const Events = struct {
    flipped: bool = false,
    morphed: bool = false,
    split: bool = false,
    died: bool = false,
    slammed: bool = false, // impacted the ground this frame
};

pub const Boss = struct {
    active: bool = false,
    nodes: [2]Node = .{ .{}, .{} },
    home_y: f32 = 0,
    x0: f32 = 0, // it stays between these two
    x1: f32 = 0,
    asleep: bool = false, // a cloud of blocks, until somebody comes in

    form_idx: usize = 0,
    form_t: u32 = 0,
    morphing: bool = false,
    morph_t: u32 = 0,
    next_form: usize = 0,

    attack_t: u32 = 0,
    spin: f32 = 0,
    phase_t: u32 = 0,
    intro_t: u32 = 0,

    aggr: f32 = 1.0,
    did_split: bool = false,
    total_max: i32 = 1,

    // slam state (big node)
    mode: Mode = .hover,
    mode_t: u32 = 0,
    slam_t: u32 = 0,
    exposed: bool = false, // grounded = damageable in ANY phase
    floor_y: f32 = 0,

    prng: std.Random.DefaultPrng = std.Random.DefaultPrng.init(0xB055),

    const Mode = enum { hover, telegraph, dive, grounded, rise };

    /// `x0`..`x1` is the arena, `floor` the top of its ground (px).
    pub fn spawn(self: *Boss, cx: i32, cy: i32, x0: i32, x1: i32, floor: i32, asleep: bool) void {
        self.* = .{};
        self.active = true;
        self.asleep = asleep;
        self.x0 = @floatFromInt(x0);
        self.x1 = @floatFromInt(x1);
        self.home_y = @floatFromInt(cy);
        const dp = cfg.active.difficulty.params();
        // a recurring chapter-end boss — tuned a bit softer than the original
        // 60 so players get to enjoy the morph/split fight more often. Since 1.1 it
        // stands at the end of a long way: three times the health of 1.0, so that
        // the fight lasts about as long as its tune.
        const main_hp = cfg.scaleHp(MAIN_HP, dp.boss_hp_mul);
        self.nodes[0] = .{
            .alive = true,
            .big = true,
            .cx = @floatFromInt(cx),
            .cy = @floatFromInt(cy),
            .phase = .blue,
            .hp = main_hp,
        };
        self.total_max = main_hp;
        self.intro_t = 60;
        self.floor_y = @as(f32, @floatFromInt(floor)) - 2;
    }

    /// Somebody is here: pull the cloud together and begin.
    pub fn wake(self: *Boss) void {
        self.asleep = false;
        self.intro_t = 45;
        self.morphing = true;
        self.morph_t = 0;
        self.next_form = 0;
    }

    pub fn alive(self: *const Boss) bool {
        if (!self.active) return false;
        for (self.nodes) |n| if (n.alive) return true;
        return false;
    }

    fn aggression(self: *Boss) void {
        // total remaining HP fraction drives aggression + split
        var hp: i32 = 0;
        for (self.nodes) |n| {
            if (n.alive) hp += n.hp;
        }
        const frac = @as(f32, @floatFromInt(hp)) /
            @as(f32, @floatFromInt(self.total_max));
        const dp = cfg.active.difficulty.params();
        self.aggr = dp.boss_aggro_base + (1.0 - frac) * dp.boss_aggro_gain;
    }

    pub fn update(
        self: *Boss,
        wpn: *weapons.Weapons,
        parts: *particles.Particles,
        plr_cx: i32,
        plr_cy: i32,
    ) Events {
        var ev = Events{};
        if (!self.active) return ev;
        const rnd = self.prng.random();

        if (self.asleep) return ev;
        if (self.intro_t > 0) {
            self.intro_t -= 1;
            return ev;
        }

        self.aggression();
        self.spin += 0.04 + self.aggr * 0.02;
        self.phase_t += 1;
        for (&self.nodes) |*n| n.hit_flash -|= 1;

        const big_active = self.nodes[0].big and self.nodes[0].alive;

        // flip + morph only while hovering (not mid-slam)
        if (big_active and self.mode == .hover) {
            if (self.phase_t >= 200) {
                self.phase_t = 0;
                self.nodes[0].phase = self.nodes[0].phase.opposite();
                ev.flipped = true;
            }
            if (self.morphing) {
                self.morph_t += 1;
                if (self.morph_t >= 50) {
                    self.morphing = false;
                    self.form_idx = self.next_form;
                    ev.morphed = true;
                }
            } else {
                self.form_t += 1;
                const dur: u32 = @intFromFloat(360.0 / self.aggr);
                if (self.form_t >= dur) self.startMorph(parts);
            }
        }

        // ---- slam state machine (big node): hover -> telegraph -> dive ->
        // grounded (EXPOSED, any-phase vulnerable) -> rise
        self.exposed = big_active and self.mode == .grounded;
        if (big_active) {
            switch (self.mode) {
                .hover => {
                    self.slam_t += 1;
                    const every: u32 =
                        @intFromFloat(@as(f32, cfg.BOSS_SLAM_EVERY) / self.aggr);
                    if (!self.morphing and self.slam_t >= every) {
                        self.mode = .telegraph;
                        self.mode_t = 0;
                    }
                },
                .telegraph => {
                    self.mode_t += 1;
                    if (self.mode_t >= cfg.BOSS_TELEGRAPH) {
                        self.mode = .dive;
                        self.mode_t = 0;
                    }
                },
                .dive => {},
                .grounded => {
                    self.mode_t += 1;
                    if (self.mode_t >= cfg.BOSS_GROUNDED) {
                        self.mode = .rise;
                        self.mode_t = 0;
                    }
                },
                .rise => {},
            }
        }

        // ---- movement
        for (&self.nodes, 0..) |*n, i| {
            if (!n.alive) continue;
            const phase_off = @as(f32, @floatFromInt(i)) * 3.14159;
            const bob = @sin(self.spin * 1.3 + phase_off) * 5.0;
            const pcxf = @as(f32, @floatFromInt(plr_cx));

            if (n.big) {
                // vertical depends on slam mode
                switch (self.mode) {
                    .hover => n.cy += (self.home_y + bob - n.cy) * 0.08,
                    .telegraph => n.cy += (self.home_y - 7 - n.cy) * 0.2,
                    .dive => {
                        n.cy += 4.2;
                        if (n.cy >= self.floor_y) {
                            n.cy = self.floor_y;
                            self.mode = .grounded;
                            self.mode_t = 0;
                            ev.slammed = true;
                        }
                    },
                    .grounded => n.cy = self.floor_y,
                    .rise => {
                        n.cy -= 2.5;
                        if (n.cy <= self.home_y) {
                            n.cy = self.home_y;
                            self.mode = .hover;
                            self.slam_t = 0;
                        }
                    },
                }
                // horizontal: track player while hovering/telegraphing,
                // lock once committed to the dive
                if (self.mode == .hover or self.mode == .telegraph) {
                    const tx = std.math.clamp(pcxf, self.x0 + 30, self.x1 - 30);
                    n.cx += std.math.clamp(tx - n.cx, -0.7, 0.7);
                }
            } else {
                // split cores: bob + flank the player
                n.cy += (self.home_y + 10 + bob - n.cy) * 0.08;
                const want_dx: f32 = if (i == 0) -26 else 26;
                const tx = std.math.clamp(pcxf + want_dx, self.x0 + 30, self.x1 - 30);
                n.cx += std.math.clamp(tx - n.cx, -0.95, 0.95);
            }
        }

        // ---- attacks (big node only while hovering; split cores always)
        if (!self.morphing) {
            self.attack_t += 1;
            const interval: u32 = @intFromFloat(64.0 / self.aggr);
            if (self.attack_t >= interval) {
                self.attack_t = 0;
                for (&self.nodes) |*n| {
                    if (!n.alive) continue;
                    if (n.big and self.mode != .hover) continue;
                    self.fire(n, wpn, plr_cx, plr_cy, rnd);
                }
            }
        }

        return ev;
    }

    fn startMorph(self: *Boss, parts: *particles.Particles) void {
        // dissolve the current form into shards
        self.dissolve(parts);
        self.morphing = true;
        self.morph_t = 0;
        self.next_form = (self.form_idx + 1) % FORMS.len;
        self.form_t = 0;
    }

    fn dissolve(self: *Boss, parts: *particles.Particles) void {
        const n = &self.nodes[0];
        const form = FORMS[self.form_idx];
        for (form, 0..) |row, my| {
            for (row, 0..) |ch, mx| {
                if (ch != 'X') continue;
                const bx = n.cx + @as(f32, @floatFromInt(@as(i32, @intCast(mx)) - 4)) *
                    @as(f32, @floatFromInt(BS));
                const by = n.cy + @as(f32, @floatFromInt(@as(i32, @intCast(my)) - 4)) *
                    @as(f32, @floatFromInt(BS));
                parts.burst(bx, by, 1, pal.BOSS_EDGE, 1.4, .ember);
            }
        }
    }

    fn fire(
        self: *Boss,
        n: *Node,
        wpn: *weapons.Weapons,
        plr_cx: i32,
        plr_cy: i32,
        rnd: std.Random,
    ) void {
        const x: i32 = @intFromFloat(n.cx);
        const y: i32 = @intFromFloat(n.cy);
        const sp: f32 = @floatFromInt(cfg.BOLT_SPEED);
        if (!n.big) {
            // split cores: quick aimed double
            self.aimed(wpn, x, y, plr_cx, plr_cy, n.phase, 2, 0.12);
            return;
        }
        switch (self.form_idx) {
            0 => { // diamond: radial burst
                const count: i32 = 10;
                var k: i32 = 0;
                while (k < count) : (k += 1) {
                    const a = self.spin + @as(f32, @floatFromInt(k)) *
                        (std.math.tau / @as(f32, @floatFromInt(count)));
                    wpn.fireBolt(
                        x,
                        y,
                        @intFromFloat(@cos(a) * sp),
                        @intFromFloat(@sin(a) * sp),
                        n.phase,
                        true,
                    );
                }
            },
            1 => { // ring: spinning arms (2 opposed)
                var k: i32 = 0;
                while (k < 2) : (k += 1) {
                    const a = self.spin * 2.0 + @as(f32, @floatFromInt(k)) * std.math.pi;
                    wpn.fireBolt(
                        x,
                        y,
                        @intFromFloat(@cos(a) * sp),
                        @intFromFloat(@sin(a) * sp),
                        n.phase,
                        true,
                    );
                }
            },
            2 => { // cross: 4 cardinal streams
                const dirs = [_][2]f32{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 } };
                for (dirs) |d| {
                    wpn.fireBolt(
                        x,
                        y,
                        @intFromFloat(d[0] * sp),
                        @intFromFloat(d[1] * sp),
                        n.phase,
                        true,
                    );
                }
            },
            else => { // saltire: aimed spread at player
                self.aimed(wpn, x, y, plr_cx, plr_cy, n.phase, 3, 0.16);
            },
        }
        _ = rnd;
    }

    fn aimed(
        self: *Boss,
        wpn: *weapons.Weapons,
        x: i32,
        y: i32,
        plr_cx: i32,
        plr_cy: i32,
        phase: cfg.Phase,
        n: i32,
        spread: f32,
    ) void {
        _ = self;
        const dx: f32 = @floatFromInt(plr_cx - x);
        const dy: f32 = @floatFromInt(plr_cy - y);
        const base = std.math.atan2(dy, dx);
        const sp: f32 = @floatFromInt(cfg.BOLT_SPEED);
        var k: i32 = 0;
        while (k < n) : (k += 1) {
            const off = (@as(f32, @floatFromInt(k)) -
                @as(f32, @floatFromInt(n - 1)) / 2.0) * spread;
            const a = base + off;
            wpn.fireBolt(
                x,
                y,
                @intFromFloat(@cos(a) * sp),
                @intFromFloat(@sin(a) * sp),
                phase,
                true,
            );
        }
    }

    /// Is this node currently damageable by a player of the given phase?
    /// During a grounded slam the core is EXPOSED — any phase damages it.
    fn vulnerable(self: *const Boss, n: *const Node, player_phase: cfg.Phase) bool {
        return n.alive and (self.exposed or player_phase != n.phase);
    }

    /// Did the node at (px,py) just take a hit? A piercing DISC waits for that,
    /// as it does with enemies; otherwise it hits again on every frame inside.
    pub fn justHit(self: *const Boss, px: i32, py: i32) bool {
        for (&self.nodes) |*n| {
            if (!n.alive or n.hit_flash == 0) continue;
            const nx: i32 = @intFromFloat(n.cx);
            const ny: i32 = @intFromFloat(n.cy);
            if (px >= nx - n.halfW() and px <= nx + n.halfW() and
                py >= ny - n.halfH() and py <= ny + n.halfH()) return true;
        }
        return false;
    }

    /// A shot/beam at (px,py). Applies damage if it lands on a vulnerable
    /// node. Returns what happened (for fx/sound).
    pub fn hitAt(
        self: *Boss,
        px: i32,
        py: i32,
        player_phase: cfg.Phase,
        dmg: i32,
    ) HitResult {
        if (!self.active or self.intro_t > 0 or self.morphing) return .miss;
        for (&self.nodes) |*n| {
            if (!n.alive) continue;
            const nx: i32 = @intFromFloat(n.cx);
            const ny: i32 = @intFromFloat(n.cy);
            if (px < nx - n.halfW() or px > nx + n.halfW() or
                py < ny - n.halfH() or py > ny + n.halfH()) continue;
            if (!self.vulnerable(n, player_phase)) return .fizzle;
            n.hp -= dmg;
            n.hit_flash = 8;
            if (n.hp <= 0) {
                n.alive = false;
                self.afterKill();
                return .killed;
            }
            return .hit;
        }
        return .miss;
    }

    /// Rail beam sweep: damage every vulnerable node whose body the
    /// horizontal beam at y crosses within [x0,x1]. Returns true if any hit.
    pub fn railHit(
        self: *Boss,
        x0: i32,
        x1: i32,
        y: i32,
        player_phase: cfg.Phase,
        dmg: i32,
    ) bool {
        if (!self.active or self.intro_t > 0 or self.morphing) return false;
        const lo = @min(x0, x1);
        const hi = @max(x0, x1);
        var any = false;
        for (&self.nodes) |*n| {
            if (!n.alive) continue;
            const nx: i32 = @intFromFloat(n.cx);
            const ny: i32 = @intFromFloat(n.cy);
            if (y < ny - n.halfH() or y > ny + n.halfH()) continue;
            if (nx + n.halfW() < lo or nx - n.halfW() > hi) continue;
            if (!self.vulnerable(n, player_phase)) continue;
            n.hp -= dmg;
            n.hit_flash = 8;
            if (n.hp <= 0) n.alive = false;
            any = true;
        }
        return any;
    }

    fn afterKill(self: *Boss) void {
        // big node at <=25% would have split before dying; this path is a
        // split core dying, or the big node dying outright.
        _ = self;
    }

    /// Call after damage to check the split threshold. Returns true the
    /// frame the split happens.
    pub fn maybeSplit(self: *Boss) bool {
        if (self.did_split or !self.nodes[0].big or !self.nodes[0].alive)
            return false;
        const frac = @as(f32, @floatFromInt(self.nodes[0].hp)) /
            @as(f32, @floatFromInt(self.total_max));
        if (frac > 0.25) return false;
        self.did_split = true;
        const dp = cfg.active.difficulty.params();
        const cx = self.nodes[0].cx;
        const cy = self.nodes[0].cy;
        self.nodes[0] = .{
            .alive = true,
            .big = false,
            .cx = cx - 18,
            .cy = cy,
            .phase = .blue,
            .hp = cfg.scaleHp(SPLIT_HP, dp.boss_hp_mul),
        };
        self.nodes[1] = .{
            .alive = true,
            .big = false,
            .cx = cx + 18,
            .cy = cy,
            .phase = .red,
            .hp = cfg.scaleHp(SPLIT_HP, dp.boss_hp_mul),
        };
        self.morphing = false;
        return true;
    }

    /// Is (px,py) inside any live node's body? (beam stop test, no damage)
    pub fn containsPoint(self: *Boss, px: i32, py: i32) bool {
        if (!self.active or self.intro_t > 0) return false;
        for (&self.nodes) |*n| {
            if (!n.alive) continue;
            const nx: i32 = @intFromFloat(n.cx);
            const ny: i32 = @intFromFloat(n.cy);
            if (px >= nx - n.halfW() and px <= nx + n.halfW() and
                py >= ny - n.halfH() and py <= ny + n.halfH()) return true;
        }
        return false;
    }

    /// Does the boss body overlap the player rect (contact damage)?
    pub fn bodyHits(self: *Boss, px: i32, py: i32, w: i32, h: i32) bool {
        if (!self.active or self.intro_t > 0) return false;
        for (&self.nodes) |*n| {
            if (!n.alive) continue;
            const nx: i32 = @intFromFloat(n.cx);
            const ny: i32 = @intFromFloat(n.cy);
            if (px < nx + n.halfW() and px + w > nx - n.halfW() and
                py < ny + n.halfH() and py + h > ny - n.halfH())
                return true;
        }
        return false;
    }

    // ----------------------------------------------------------- render

    pub fn draw(
        self: *Boss,
        f: *movy.Frame,
        cam: *const camera.Camera,
        player_phase: cfg.Phase,
        t: f32,
    ) void {
        if (!self.active) return;
        for (&self.nodes, 0..) |*n, i| {
            if (!n.alive) continue;
            if (n.big) {
                self.drawBig(f, cam, n, player_phase, t);
            } else {
                drawSmall(f, cam, n, player_phase, t, @intCast(i));
            }
        }
    }

    fn drawBig(
        self: *Boss,
        f: *movy.Frame,
        cam: *const camera.Camera,
        n: *const Node,
        player_phase: cfg.Phase,
        t: f32,
    ) void {
        const form = if (self.morphing) FORMS[self.next_form] else FORMS[self.form_idx];
        const p: f32 = if (self.asleep or (self.morphing and self.intro_t > 0))
            0.12 + 0.06 * @sin(t * 1.6) // breathing
        else if (self.morphing)
            smooth(@as(f32, @floatFromInt(self.morph_t)) / 50.0)
        else
            1.0;
        const vuln = self.exposed or player_phase != n.phase;
        const flash: f32 = if (n.hit_flash > 0) 1.0 else 0.0;
        const cxs = cam.sx(@intFromFloat(n.cx));
        const cys = cam.sy(@intFromFloat(n.cy));

        // asleep: a heart beats in the cloud, twice and a pause
        const beat = @mod(t, 1.0);
        const thump = if (self.asleep) @exp(-7 * beat) + 0.7 * @exp(-9 * @mod(beat + 0.72, 1.0)) else 0;

        var idx: u32 = 0;
        for (form, 0..) |row, my| {
            for (row, 0..) |ch, mx| {
                if (ch != 'X') {
                    idx += 1;
                    continue;
                }
                const is_core = mx == 4 and my == 4;
                const txp = cxs + (@as(i32, @intCast(mx)) - 4) * BS;
                const typ = cys + (@as(i32, @intCast(my)) - 4) * BS;
                var dx = txp;
                var dy = typ;
                if (p < 1.0) {
                    // converge from a scattered start (reassembly)
                    const ang = hf(idx * 7 + 1) * std.math.tau;
                    const dist = 22.0 * (1.0 - p);
                    dx = txp + @as(i32, @intFromFloat(@cos(ang) * dist));
                    dy = typ + @as(i32, @intFromFloat(@sin(ang) * dist));
                }
                const bright = if (self.asleep) 0.60 + 0.75 * thump else 0.5 + 0.5 * p;
                if (is_core) {
                    const core_col = if (vuln)
                        pal.BOSS_CORE.scale((0.7 + 0.3 * @sin(t * 9.0)) * bright)
                    else
                        pal.BOSS_SHIELD.scale(bright);
                    f.rect(dx, dy, BS, BS, core_col);
                    f.grect(
                        dx - 2,
                        dy - 2,
                        BS + 4,
                        BS + 4,
                        (if (vuln) pal.BOSS_CORE else pal.BOSS_GLOW)
                            .scale(if (vuln) 0.5 else 0.2),
                    );
                } else {
                    const body = pal.BOSS_BODY.scale(bright)
                        .lerp(pal.WHITE, flash * 0.8);
                    f.rect(dx, dy, BS, BS, body);
                    f.px(dx, dy, pal.BOSS_EDGE.scale(bright));
                }
                idx += 1;
            }
        }
        f.grect(
            cxs - 14,
            cys - 14,
            29,
            29,
            pal.BOSS_GLOW.scale(0.25 + flash * 0.5 + thump * 0.9),
        );
    }

    fn drawSmall(
        f: *movy.Frame,
        cam: *const camera.Camera,
        n: *const Node,
        player_phase: cfg.Phase,
        t: f32,
        idx: i32,
    ) void {
        _ = idx;
        const sx = cam.sx(@intFromFloat(n.cx));
        const sy = cam.sy(@intFromFloat(n.cy));
        const vuln = player_phase != n.phase;
        const flash: f32 = if (n.hit_flash > 0) 1.0 else 0.0;
        // a mini phase-construct: bright 5x5 hollow square frame + hot core,
        // reads as one half of the boss (not a stray bubble)
        const edge = pal.BOSS_EDGE.scale(0.9 + 0.3 * @sin(t * 5.0)).lerp(pal.WHITE, flash);
        f.rectOutline(sx - 2, sy - 2, 5, 5, edge);
        // corner accents pulse
        const acc = pal.BOSS_EDGE.lerp(pal.WHITE, flash);
        f.px(sx - 2, sy - 2, acc);
        f.px(sx + 2, sy - 2, acc);
        f.px(sx - 2, sy + 2, acc);
        f.px(sx + 2, sy + 2, acc);
        const core = if (vuln)
            pal.BOSS_CORE.scale(0.7 + 0.3 * @sin(t * 9.0))
        else
            pal.BOSS_SHIELD;
        f.rect(sx - 1, sy - 1, 3, 3, core.scale(0.5));
        f.px(sx, sy, core);
        f.grect(
            sx - 3,
            sy - 3,
            7,
            7,
            pal.BOSS_GLOW.scale(if (vuln) 1.1 else 0.4),
        );
    }
};
