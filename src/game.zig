//! Game: owns all systems, routes events between them, drives the juice.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
const bg = @import("bg.zig");
const camera = @import("camera.zig");
const level = @import("level.zig");
const leveldata = @import("leveldata.zig");
const player = @import("player.zig");
const weapons = @import("weapons.zig");
const enemies = @import("enemies.zig");
const boss_mod = @import("boss.zig");
const fx = @import("fx.zig");
const particles = @import("particles.zig");
const input = @import("input.zig");
const audio = @import("audio.zig");
const card_mod = @import("card.zig");

pub const GState = enum { playing, dying, level_done, game_over };

pub const Game = struct {
    allocator: std.mem.Allocator,
    lvl: *level.Level,
    cam: camera.Camera,
    plr: player.Player = .{},
    fxs: fx.Fx = .{},
    parts: particles.Particles,
    wpn: weapons.Weapons = .{},
    foes: enemies.Enemies = .{},
    boss: boss_mod.Boss = .{},
    audio: audio.Manager = .{},
    card: card_mod.Card = .{},
    toast: card_mod.Toast = .{},

    level_index: usize = 0,
    score: u32 = 0,
    next_milestone: u32 = cfg.SCORE_MILESTONE, // next score that fires a pop
    // per-run tally (for the end-of-run debrief; reset in resetRun)
    stat_kills: u32 = 0,
    stat_cubes: u32 = 0,
    stat_shards: u32 = 0,
    stat_deaths: u32 = 0,
    run_frames: u32 = 0,
    // per-sector tally (for the light level wrap-up; reset each beginLevel)
    sector_kills: u32 = 0,
    sector_cubes: u32 = 0,
    sector_start_frame: u32 = 0,
    bonus_nodeath: u32 = 0, // end-of-run bonuses (computed on victory)
    bonus_lives: u32 = 0,
    lives: u8 = cfg.START_LIVES,
    hp: i32 = 3, // current health; set from difficulty in beginLevel/resetRun
    cells: u8 = 1,
    shard_charge: u32 = 0, // collected shards toward the next rail cell
    rail_denied: u8 = 0, // HUD blink when firing rail with no cells
    cur_weapon: weapons.WeaponKind = .pulse,
    unlocked: [weapons.WeaponKind.COUNT]bool =
        .{ true, true, true, false, false },
    roto_angle: f32 = -1.5708, // beam angle (starts straight up)
    roto_meter: i32 = cfg.ROTO_METER_MAX,
    roto_active: bool = false, // planted + beaming this frame
    roto_hit_t: u32 = 0,
    roto_x0: i32 = 0, // beam endpoints (world px) for render
    roto_y0: i32 = 0,
    roto_x1: i32 = 0,
    roto_y1: i32 = 0,
    shields: u8 = 0, // stockpiled whole shields (reserve)
    shield_timer: i32 = 0, // frames left on the current shield (active or banked)
    shield_active: bool = false,
    keys: [level.KEY_COLORS]bool = .{ false, false }, // quest keys held (per level)
    god: bool = false,
    teleport_armed: bool = true, // re-trigger guard for teleport pads

    state: GState = .playing,
    state_t: u32 = 0,
    time_f: u32 = 0,

    phase_warm: f32 = 0, // eased palette warmth (0 blue .. 1 red)
    flip_cd: u32 = 0,

    music: [:0]const u8 = "", // the tune playing now
    boot: f32 = 0, // 1 on the C64's power-up screen
    sky: f32 = 0, // 0 inside the core .. 1 under the open sky
    zone_t: u32 = 0, // frames spent where another tune belongs

    respawn_x: i32 = 0,
    respawn_y: i32 = 0,
    look_down: f32 = 0, // px the camera looks below the player

    pending_flash: f32 = 0,
    pending_flash_col: pal.V3 = pal.WHITE,

    // red screen-edge "you got hit" pulse; dir = side the hit came from (-1 L / +1 R)
    damage_vig: f32 = 0,
    damage_vig_dir: i32 = 0,
    chroma: f32 = 0, // brief R/B channel split on big hits / phase flips

    pub fn init(allocator: std.mem.Allocator) !*Game {
        const self = try allocator.create(Game);
        errdefer allocator.destroy(self);
        const def = leveldata.active[0];
        self.* = .{
            .allocator = allocator,
            .lvl = try level.Level.init(
                allocator,
                def.data,
                def.theme,
                def.uses_phase,
                def.movers,
            ),
            .cam = camera.Camera.init(0x600d5eed),
            .parts = particles.Particles.init(0xbada55),
        };
        self.level_index = 0;
        self.resetRun();
        return self;
    }

    pub fn deinit(self: *Game) void {
        self.audio.deinit();
        self.lvl.deinit();
        self.allocator.destroy(self);
    }

    pub fn levelName(self: *const Game) []const u8 {
        return leveldata.active[self.level_index].name;
    }

    /// 1-based sector number and the total, for the HUD progress readout.
    pub fn levelNumber(self: *const Game) usize {
        return self.level_index + 1;
    }
    pub fn levelCount(self: *const Game) usize {
        _ = self;
        return leveldata.active.len;
    }

    pub fn currentMusic(self: *const Game) [:0]const u8 {
        return leveldata.active[self.level_index].music;
    }

    /// The tune that belongs to where the player is.
    fn musicHere(self: *const Game) [:0]const u8 {
        return leveldata.active[self.level_index].musicAt(
            @divFloor(self.plr.centerX(), cfg.TILE),
            @divFloor(self.plr.centerY(), cfg.TILE),
        );
    }

    fn bootHere(self: *const Game) bool {
        return leveldata.active[self.level_index].bootAt(
            @divFloor(self.plr.centerX(), cfg.TILE),
            @divFloor(self.plr.centerY(), cfg.TILE),
        );
    }

    fn skyHere(self: *const Game) bool {
        return leveldata.active[self.level_index].skyAt(
            @divFloor(self.plr.centerX(), cfg.TILE),
            @divFloor(self.plr.centerY(), cfg.TILE),
        );
    }

    /// Start the sector's music from the top (a fresh sector or a new run).
    fn startMusic(self: *Game) void {
        self.music = self.musicHere();
        self.zone_t = 0;
        self.audio.playMusic(self.music);
    }

    /// Music zones: walk into another district and its tune fades in.
    fn updateMusic(self: *Game) void {
        self.sky = std.math.clamp(self.sky + (if (self.skyHere()) @as(f32, 0.007) else -0.012), 0, 1);
        self.boot = std.math.clamp(self.boot + (if (self.bootHere()) @as(f32, 0.02) else -0.02), 0, 1);
        const want = self.musicHere();
        if (std.mem.eql(u8, want, self.music)) {
            self.zone_t = 0;
            return;
        }
        self.zone_t += 1;
        if (self.zone_t < cfg.ZONE_DWELL) return;
        self.zone_t = 0;
        self.music = want;
        self.audio.fadeMusic(want);
    }

    pub fn isLastLevel(self: *const Game) bool {
        return self.level_index + 1 >= leveldata.active.len;
    }

    /// Dev/headless: jump straight to a level (keeps stats).
    pub fn devGoto(self: *Game, idx: usize) !void {
        try self.loadLevel(idx);
        self.startMusic();
    }

    /// Swap in a fresh copy of LEVELS[idx]. Keeps run stats.
    fn loadLevel(self: *Game, idx: usize) !void {
        // a custom --levels pack can have fewer sectors than --start requests
        const safe = if (idx >= leveldata.active.len) leveldata.active.len - 1 else idx;
        const def = leveldata.active[safe];
        const fresh = try level.Level.init(
            self.allocator,
            def.data,
            def.theme,
            def.uses_phase,
            def.movers,
        );
        self.lvl.deinit();
        self.lvl = fresh;
        self.level_index = safe;
        self.fxs = .{};
        self.parts = particles.Particles.init(0xbada55);
        self.wpn = .{};
        self.beginLevel(); // the caller starts the music (startMusic)
    }

    /// Place the player + reset per-level transient state for self.lvl.
    fn beginLevel(self: *Game) void {
        self.foes.loadFrom(self.lvl);
        self.lvl.glows = leveldata.active[self.level_index].glows;
        const arenas = leveldata.active[self.level_index].arenas;
        self.lvl.arena = if (arenas.len > 0) arenas[0] else null;
        if (self.lvl.boss_tx >= 0) {
            const a: level.SkyZone = self.lvl.arena orelse .{ .tx = 0, .ty = 0, .w = self.lvl.w, .h = self.lvl.h };
            // the ground of the arena: the first solid tile below the boss
            var fy = self.lvl.boss_ty;
            while (fy < self.lvl.h - 1 and self.lvl.tileAt(self.lvl.boss_tx, fy) != .solid) fy += 1;
            self.boss.spawn(
                self.lvl.boss_tx * cfg.TILE,
                self.lvl.boss_ty * cfg.TILE,
                a.tx * cfg.TILE,
                (a.tx + a.w) * cfg.TILE,
                fy * cfg.TILE,
                self.lvl.arena != null,
            );
        } else {
            self.boss.active = false;
        }
        self.plr.spawnAt(self.lvl.spawn_x, self.lvl.spawn_y);
        self.plr.phase = .blue;
        self.sky = if (self.skyHere()) 1 else 0;
        self.boot = if (self.bootHere()) 1 else 0;
        self.phase_warm = 0;
        self.flip_cd = 0;
        self.keys = .{ false, false }; // keys are per-level
        self.lvl.keys_held = self.keys;
        self.teleport_armed = true;
        self.respawn_x = self.lvl.spawn_x;
        self.respawn_y = self.lvl.spawn_y;
        self.hp = cfg.active.difficulty.params().hp_max; // arrive at full health
        self.state = .playing;
        self.state_t = 0;
        self.cam.snap(
            @floatFromInt(self.plr.centerX()),
            @floatFromInt(self.plr.centerY()),
            self.lvl.w * cfg.TILE,
            self.lvl.h * cfg.TILE,
        );
        // reveal the sector name as an assembling neon title card
        self.card.show(self.levelName(), self.cardColor());
        // start this sector's wrap-up tally
        self.sector_kills = 0;
        self.sector_cubes = 0;
        self.sector_start_frame = self.run_frames;
    }

    /// Title-card colour for this sector — matches the theme identity (cyan
    /// transit, gold firewall, magenta core).
    fn cardColor(self: *const Game) pal.V3 {
        return switch (self.lvl.theme) {
            .transit => pal.RIBBON,
            .firewall => pal.v3(1.0, 0.80, 0.38),
            .core => pal.CORE_MOTE,
            .undernet => pal.UNDERNET_NODE,
        };
    }

    /// Pop a reward/info line into the toast feed (cancels any in-flight one).
    fn notify(self: *Game, text: []const u8, col: pal.V3) void {
        self.toast.show(text, col);
    }

    /// Award points AND flash a "+N" bonus toast in `col`.
    fn award(self: *Game, pts: u32, col: pal.V3) void {
        self.score += pts;
        var buf: [12]u8 = undefined;
        self.notify(std.fmt.bufPrint(&buf, "+{d}", .{pts}) catch "+", col);
    }

    /// A satisfying "pickup pop" at (px,py): the flare/shard/sweep vocabulary
    /// the player already loves — a coloured flare ring + a hot white inner
    /// pop, a spark burst, a few derez shards that HOME to the player (the
    /// vacuum), and a soft Living-Grid pulse — all scaled by `weight`
    /// (~0.5 for a little cube, ~1.0 for a big pickup).
    fn pickupPop(self: *Game, px: i32, py: i32, col: pal.V3, weight: f32) void {
        const wx: f32 = @floatFromInt(px);
        const wy: f32 = @floatFromInt(py);
        self.fxs.addRing(wx, wy, col, 0.9 + 0.7 * weight, 12.0 + 8.0 * weight);
        self.fxs.addRing(wx, wy, pal.WHITE, 0.6 + 0.5 * weight, 7.0 + 5.0 * weight);
        self.parts.burst(wx, wy, @intFromFloat(3.0 + 6.0 * weight), col, 0.8 + 0.5 * weight, .spark);
        self.parts.burst(wx, wy, @intFromFloat(2.0 + 4.0 * weight), col, 0.9 + 0.6 * weight, .shard);
        // rotating flare ring — the spin climaxes on collect
        self.parts.ringBurst(wx, wy, @intFromFloat(8.0 + 6.0 * weight), col, 3.0 + 3.0 * weight, 1.4 + 0.6 * weight);
        self.lvl.pulse(px, py, 0.2 + 0.4 * weight);
        self.lvl.stampEnergy(px, py, 0.3 + 0.4 * weight, 1 + @as(i32, @intFromFloat(weight)));
        self.addFlash(0.04 + 0.10 * weight, col);
        // a lingering aura — colour motes ring the player + fade. NOT on cubes:
        // they're too frequent (confetti soup), so only the meaningful pickups
        // (cell / shield / keys, weight >= 0.8) earn the orbit.
        if (weight >= 0.8)
            self.parts.orbitBurst(@intFromFloat(3.0 + 3.0 * weight), col, weight);
    }

    /// Full new run from level 0.
    fn resetRun(self: *Game) void {
        const dp = cfg.active.difficulty.params();
        self.score = 0;
        self.next_milestone = cfg.SCORE_MILESTONE;
        self.stat_kills = 0;
        self.stat_cubes = 0;
        self.stat_shards = 0;
        self.stat_deaths = 0;
        self.run_frames = 0;
        self.bonus_nodeath = 0;
        self.bonus_lives = 0;
        self.lives = dp.start_lives;
        self.hp = dp.hp_max;
        self.cells = 1;
        self.shard_charge = 0;
        self.rail_denied = 0;
        self.cur_weapon = .pulse;
        self.unlocked = .{ true, true, true, false, false };
        self.roto_meter = dp.roto_meter_max;
        self.shields = 0;
        self.shield_timer = 0;
        self.shield_active = false;
        self.beginLevel();
    }

    /// R key / return-to-title: reload from level 0, fresh stats.
    pub fn restartLevel(self: *Game) !void {
        if (self.level_index != 0) {
            try self.loadLevel(0); // also resets transient state
        } else {
            const def = leveldata.active[0];
            const fresh = try level.Level.init(
                self.allocator,
                def.data,
                def.theme,
                def.uses_phase,
                def.movers,
            );
            self.lvl.deinit();
            self.lvl = fresh;
            self.fxs = .{};
            self.parts = particles.Particles.init(0xbada55);
            self.wpn = .{};
        }
        self.resetRun();
        self.startMusic();
    }

    fn deps(self: *Game) weapons.Deps {
        return .{ .lvl = self.lvl, .fxs = &self.fxs, .parts = &self.parts };
    }

    fn enemyAt(self: *Game, px: i32, py: i32) ?*enemies.Enemy {
        for (&self.foes.pool) |*e| {
            if (!e.active) continue;
            if (px >= e.pxX() and px < e.pxX() + e.w and
                py >= e.pxY() and py < e.pxY() + e.h) return e;
        }
        return null;
    }

    /// ROTO beam: hitscan ray from (ox,oy) at roto_angle. PIERCES enemies
    /// and the boss (continues through them), stops at the first solid
    /// tile. On tick frames it damages every target it crosses.
    fn rotoBeam(self: *Game, ox: i32, oy: i32) void {
        const dx = @cos(self.roto_angle);
        const dy = @sin(self.roto_angle);
        const tick = (self.roto_hit_t +% 1) % cfg.ROTO_HIT_EVERY == 0;
        self.roto_hit_t +%= 1;
        if (self.roto_hit_t % 8 == 0) self.audio.play(.roto);

        var endx = ox;
        var endy = oy;
        var boss_hx: i32 = 0;
        var boss_hy: i32 = 0;
        var hit_boss = false;
        var len: f32 = 3;
        const maxlen: f32 = @floatFromInt(cfg.ROTO_LEN);
        while (len < maxlen) : (len += 2) {
            const px = ox + @as(i32, @intFromFloat(dx * len));
            const py = oy + @as(i32, @intFromFloat(dy * len));
            endx = px;
            endy = py;
            if (self.lvl.pointBlocksShot(px, py)) {
                const was_open = self.lvl.roto_open;
                if (self.lvl.chargeRotoAtPx(px, py)) {
                    self.parts.burst(@floatFromInt(px), @floatFromInt(py), 2, pal.ROTO_BEAM, 0.9, .spark);
                    if (!was_open and self.lvl.roto_open) self.onRotoOpened(px, py);
                }
                break; // beam stops at walls
            }
            if (tick) {
                if (self.enemyAt(px, py)) |e| {
                    if (e.hit_flash == 0) self.damageEnemy(e, cfg.ROTO_DMG);
                }
                if (self.boss.active and !hit_boss and
                    self.boss.containsPoint(px, py))
                {
                    hit_boss = true;
                    boss_hx = px;
                    boss_hy = py;
                }
            }
        }
        self.roto_x0 = ox;
        self.roto_y0 = oy;
        self.roto_x1 = endx;
        self.roto_y1 = endy;
        self.lvl.stampEnergy(endx, endy, 0.16, 1);

        if (tick) {
            self.parts.burst(
                @floatFromInt(endx),
                @floatFromInt(endy),
                3,
                pal.ROTO_BEAM,
                1.2,
                .spark,
            );
            if (hit_boss) {
                const res = self.boss.hitAt(boss_hx, boss_hy, self.plr.phase, cfg.ROTO_DMG);
                if (res == .hit or res == .killed) {
                    self.onBossHit(boss_hx, boss_hy);
                    if (res == .killed) self.onBossNodeKilled();
                }
                self.checkBossSplit();
            }
        }
    }

    /// A ROTO node finished charging — the gates just opened. Big payoff beat.
    fn onRotoOpened(self: *Game, x: i32, y: i32) void {
        self.fxs.addRing(@floatFromInt(x), @floatFromInt(y), pal.ROTO_BEAM, 2.4, 30);
        self.fxs.addRing(@floatFromInt(x), @floatFromInt(y), pal.WHITE, 1.6, 22);
        self.lvl.pulse(x, y, 1.4);
        self.lvl.stampEnergy(x, y, 1.2, 3);
        self.addFlash(0.5, pal.ROTO_BEAM);
        self.cam.addTrauma(0.5);
        self.fxs.stop(cfg.HITSTOP_RAIL);
        self.notify("ROTO LOCK RELEASED", pal.ROTO_BEAM);
        self.audio.play(.roto_open);
    }

    fn checkBossSplit(self: *Game) void {
        if (self.boss.maybeSplit()) {
            self.fxs.addRing(
                self.boss.nodes[0].cx,
                self.boss.nodes[0].cy,
                pal.WHITE,
                2.4,
                30,
            );
            self.addFlash(0.6, pal.WHITE);
            self.cam.addTrauma(0.6);
            self.fxs.stop(cfg.HITSTOP_RAIL);
            self.audio.play(.explosion_big);
        }
    }

    /// Steer active homing darts toward the nearest target each frame.
    fn steerSeekers(self: *Game) void {
        for (&self.wpn.projs) |*p| {
            if (!p.active or p.kind != .seeker) continue;
            const sx = p.pxX();
            const sy = p.pxY();
            var best_dx: f32 = 0;
            var best_dy: f32 = 0;
            var best_d2: f32 = 1e18;
            var found = false;
            for (&self.foes.pool) |*e| {
                if (!e.active) continue;
                const ddx: f32 = @floatFromInt(e.centerX() - sx);
                const ddy: f32 = @floatFromInt(e.centerY() - sy);
                const d2 = ddx * ddx + ddy * ddy;
                if (d2 < best_d2) {
                    best_d2 = d2;
                    best_dx = ddx;
                    best_dy = ddy;
                    found = true;
                }
            }
            if (self.boss.active and !self.boss.asleep) {
                for (&self.boss.nodes) |*nd| {
                    if (!nd.alive) continue;
                    const ddx: f32 = nd.cx - @as(f32, @floatFromInt(sx));
                    const ddy: f32 = nd.cy - @as(f32, @floatFromInt(sy));
                    const d2 = ddx * ddx + ddy * ddy;
                    if (d2 < best_d2) {
                        best_d2 = d2;
                        best_dx = ddx;
                        best_dy = ddy;
                        found = true;
                    }
                }
            }
            if (!found) continue;
            const d = @max(@sqrt(best_d2), 0.001);
            const tvx = best_dx / d * @as(f32, @floatFromInt(cfg.SEEKER_SPEED));
            const tvy = best_dy / d * @as(f32, @floatFromInt(cfg.SEEKER_SPEED));
            const cur_vx: f32 = @floatFromInt(p.vx);
            const cur_vy: f32 = @floatFromInt(p.vy);
            p.vx = @intFromFloat(cur_vx + (tvx - cur_vx) * cfg.SEEKER_TURN);
            p.vy = @intFromFloat(cur_vy + (tvy - cur_vy) * cfg.SEEKER_TURN);
        }
    }

    fn addFlash(self: *Game, amt: f32, col: pal.V3) void {
        if (amt > self.pending_flash) {
            self.pending_flash = amt;
            self.pending_flash_col = col;
        }
    }

    // -------------------------------------------------------------- update

    pub fn update(self: *Game, in: *input.Input) !void {
        self.time_f += 1;
        self.card.update();
        self.toast.update();
        if (in.god) self.god = !self.god;
        if (in.restart) try self.restartLevel();

        switch (self.state) {
            .playing => self.updatePlaying(in),
            .dying => self.updateDying(),
            .level_done => self.updateDone(),
            .game_over => self.updateIdle(),
        }
    }

    fn updatePlaying(self: *Game, in: *input.Input) void {
        self.run_frames += 1; // active-play time, for the debrief
        self.updateMusic();
        const pcx = self.plr.centerX();
        const pcy = self.plr.centerY();

        // hitstop: freeze the world, keep camera + rings alive
        if (self.fxs.hitstop > 0) {
            self.fxs.hitstop -= 1;
            self.fxs.update();
            self.camUpdate();
            return;
        }

        // weapon selection (only unlocked weapons)
        if (in.weapon) |w| {
            if (w < weapons.WeaponKind.COUNT and self.unlocked[w]) {
                self.cur_weapon = @enumFromInt(w);
            }
        }
        if (in.cycle) {
            var i: usize = @intFromEnum(self.cur_weapon);
            var n: usize = 0;
            while (n < weapons.WeaponKind.COUNT) : (n += 1) {
                i = (i + 1) % weapons.WeaponKind.COUNT;
                if (self.unlocked[i]) break;
            }
            self.cur_weapon = @enumFromInt(i);
        }

        // polarity flip
        self.flip_cd -|= 1;
        if (in.flip and self.lvl.uses_phase and self.flip_cd == 0) {
            self.plr.phase = self.plr.phase.opposite();
            self.lvl.active_phase = self.plr.phase;
            self.unembed(); // don't get trapped in a newly-solid gate
            self.flip_cd = cfg.FLIP_COOLDOWN;
            self.addFlash(0.30, pal.WHITE);
            self.cam.addTrauma(0.10);
            self.lvl.pulse(pcx, pcy, 0.5);
            self.chroma = 0.6; // phase flip: a synthwave channel-split crunch
            self.audio.play(.flip);
        }
        self.lvl.active_phase = self.plr.phase;
        self.lvl.keys_held = self.keys; // doors read this for solidity/render

        // ROTO-BEAM: planted, sweeping; roots the player while held
        self.roto_active = false;
        const rooted = self.cur_weapon == .roto and in.fireHeld() and
            self.plr.on_ground and self.roto_meter > 0;
        if (rooted) {
            self.roto_active = true;
            if (in.leftHeld()) self.roto_angle -= cfg.ROTO_ROT_SPEED;
            if (in.rightHeld()) self.roto_angle += cfg.ROTO_ROT_SPEED;
            // upper hemisphere: -pi (left) .. 0 (right), through -pi/2 (up)
            self.roto_angle = std.math.clamp(self.roto_angle, -std.math.pi, 0);
            self.roto_meter -= 1;
            self.rotoBeam(pcx, pcy - 1);
        } else {
            const dp = cfg.active.difficulty.params();
            if (self.roto_meter < dp.roto_meter_max)
                self.roto_meter += dp.roto_recharge;
            // firing (discrete weapons)
            if (in.fireHeld()) {
                const gy = pcy - 1;
                switch (self.cur_weapon) {
                    .pulse => {
                        if (self.wpn.firePulse(pcx, gy, self.plr.facing)) {
                            self.lvl.stampEnergy(pcx, gy, 0.12, 1);
                            self.audio.play(.pulse);
                        }
                    },
                    .disc => {
                        if (self.wpn.fireDisc(pcx, gy, self.plr.facing)) {
                            self.parts.burst(
                                @floatFromInt(pcx),
                                @floatFromInt(gy),
                                4,
                                pal.DISC,
                                0.8,
                                .spark,
                            );
                            self.audio.play(.disc);
                        }
                    },
                    .rail => self.fireRail(),
                    .seeker => {
                        if (self.wpn.fireSeeker(pcx, pcy, self.plr.facing)) {
                            self.audio.play(.seeker);
                        }
                    },
                    .roto => {}, // not grounded / no meter: nothing
                }
            }
        }

        // SHIELD: DOWN toggles the energy flare. Each shield lasts ~10s and
        // they STACK — when the active one runs out the next stockpiled shield
        // auto-continues. Toggling off banks the current shield's remainder.
        if (in.down_press) {
            if (self.shield_active) {
                self.shield_active = false; // pause; keep the current timer
                self.audio.play(.shield_down);
            } else if (self.shield_timer > 0) {
                self.shield_active = true; // resume a banked partial shield
                self.addFlash(0.10, pal.SHIELD);
                self.audio.play(.shield_up);
            } else if (self.shields > 0) {
                self.shields -= 1; // draw a fresh shield from the stockpile
                self.shield_timer = cfg.SHIELD_DURATION;
                self.shield_active = true;
                self.addFlash(0.10, pal.SHIELD);
                self.audio.play(.shield_up);
            }
        }
        if (self.shield_active) {
            self.shield_timer -= cfg.SHIELD_DRAIN;
            if (self.shield_timer <= 0) {
                if (self.shields > 0) {
                    self.shields -= 1; // chain straight into the next shield
                    self.shield_timer = cfg.SHIELD_DURATION;
                } else {
                    self.shield_timer = 0;
                    self.shield_active = false;
                    self.audio.play(.shield_down); // stockpile exhausted
                }
            }
        }

        // moving platforms: step them, then carry a riding player. The rider
        // is detected against PRE-move positions so the two move together.
        const ride = self.lvl.moverRiderIndex(self.plr.pxX(), self.plr.pxY());
        self.lvl.stepMovers();
        if (self.plr.on_ground) {
            if (ride) |idx| {
                self.plr.rideOn(idx, self.lvl);
            }
        }

        // player physics (rooted while beaming)
        const ev = self.plr.update(in, self.lvl, rooted);

        // crumble tiles begin to shake the moment you stand on one
        if (self.plr.on_ground)
            self.lvl.touchCrumbleUnderFeet(self.plr.pxX(), self.plr.pxY());

        if (ev.jumped) {
            self.lvl.stampEnergy(pcx, self.plr.feetY() + 1, 0.30, 1);
            self.parts.burst(
                @floatFromInt(pcx),
                @floatFromInt(self.plr.feetY()),
                3,
                pal.PLAYER_TRAIL.scale(3.0),
                0.7,
                .spark,
            );
            self.audio.play(.jump);
        }
        if (ev.landed > 0) {
            const impact = std.math.clamp(ev.landed * 0.30, 0.15, 0.95);
            self.lvl.stampEnergy(pcx, self.plr.feetY() + 2, impact, 2);
            if (ev.landed > 0.8) self.audio.play(.land);
            if (ev.landed > 1.7) {
                self.fxs.addRing(
                    @floatFromInt(pcx),
                    @floatFromInt(self.plr.feetY()),
                    pal.RIBBON_GLOW.scale(0.9),
                    1.2,
                    16,
                );
                self.cam.addTrauma(@min(ev.landed * 0.10, 0.30));
                self.lvl.pulse(pcx, self.plr.feetY(), 0.30);
            }
        }

        // projectiles
        self.wpn.update(self.deps(), pcx, pcy);
        self.steerSeekers();

        // enemies think & act
        const volleys = self.foes.update(self.lvl, &self.wpn, &self.cam, pcx, pcy);
        if (volleys > 0) self.audio.play(.bolt);

        // somebody lands in the arena: the boss wakes up
        if (self.boss.asleep and self.boss.active and self.plr.on_ground) {
            const a = self.lvl.arena.?;
            if (a.holds(@divFloor(pcx, cfg.TILE), @divFloor(pcy, cfg.TILE))) {
                self.boss.wake();
                const c = &self.boss.nodes[0];
                self.fxs.addRing(c.cx, c.cy, pal.BOSS_EDGE, 2.4, 40);
                self.cam.addTrauma(0.6);
                self.audio.play(.explosion_big);
                self.card.show(self.levelName(), self.cardColor());
            }
        }

        // boss thinks & acts
        if (self.boss.active) {
            const bev = self.boss.update(&self.wpn, &self.parts, pcx, pcy);
            if (bev.morphed) {
                self.fxs.addRing(
                    self.boss.nodes[0].cx,
                    self.boss.nodes[0].cy,
                    pal.BOSS_EDGE,
                    1.8,
                    24,
                );
                self.audio.play(.flip);
            }
            if (bev.flipped) self.audio.play(.flip);
            if (bev.slammed) {
                const c = &self.boss.nodes[0];
                const ix: i32 = @intFromFloat(c.cx);
                const iy: i32 = @intFromFloat(c.cy + 13);
                self.fxs.addRing(c.cx, c.cy + 13, pal.WHITE, 2.6, 26);
                self.fxs.addRing(c.cx, c.cy + 13, pal.BOSS_EDGE, 1.6, 20);
                self.parts.burst(c.cx, c.cy + 13, 20, pal.BOSS_EDGE, 2.0, .ember);
                self.lvl.pulse(ix, iy, 1.3);
                self.lvl.stampEnergy(ix, iy, 1.2, 3);
                self.addFlash(0.4, pal.WHITE);
                self.cam.addTrauma(0.7);
                self.fxs.stop(cfg.HITSTOP_KILL);
                self.audio.play(.slam);
            }
        }

        // player shots vs enemies
        for (&self.wpn.projs) |*p| {
            if (!p.active or p.kind == .bolt) continue;
            for (&self.foes.pool) |*e| {
                if (!e.active) continue;
                if (!rectsOverlap(
                    p.pxX() - 1,
                    p.pxY() - 1,
                    3,
                    3,
                    e.pxX(),
                    e.pxY(),
                    e.w,
                    e.h,
                )) continue;
                if (self.mirrorGhost(e)) continue; // shots pass through ghosts
                switch (p.kind) {
                    .pulse, .seeker => {
                        p.active = false;
                        self.damageEnemy(e, 1);
                    },
                    .disc => {
                        // disc pierces; hit_flash gates re-hits
                        if (e.hit_flash == 0) self.damageEnemy(e, 2);
                    },
                    .bolt => {},
                }
                if (!p.active) break;
            }
        }

        // player vs enemies: stomp or die
        for (&self.foes.pool) |*e| {
            if (!e.active) continue;
            if (self.mirrorGhost(e)) continue; // a same-phase mirror is intangible
            if (!rectsOverlap(
                self.plr.pxX(),
                self.plr.pxY(),
                cfg.P_W,
                cfg.P_H,
                e.pxX(),
                e.pxY(),
                e.w,
                e.h,
            )) continue;
            const falling = self.plr.vy > 0;
            if (falling and e.stompable() and
                self.plr.feetY() <= e.pxY() + 2)
            {
                self.plr.vy = cfg.STOMP_BOUNCE_V;
                self.parts.burst(
                    @floatFromInt(e.centerX()),
                    @floatFromInt(e.pxY()),
                    8,
                    pal.ENEMY_CORE,
                    1.2,
                    .spark,
                );
                self.cam.addTrauma(0.16);
                self.fxs.stop(cfg.HITSTOP_STOMP);
                self.lvl.stampEnergy(e.centerX(), e.pxY() + 4, 0.45, 1);
                self.audio.play(.stomp);
                self.damageEnemy(e, 2);
            } else if (e.kind == .swarm) {
                self.hurtPlayer(e.centerX()); // swarm touch is survivable: 1 HP + i-frames
            } else if (!self.invulnerable()) {
                self.killPlayer();
                return;
            }
        }

        // enemy bolts vs player
        for (&self.wpn.projs) |*p| {
            if (!p.active or p.kind != .bolt) continue;
            if (!rectsOverlap(
                p.pxX() - 1,
                p.pxY() - 1,
                3,
                3,
                self.plr.pxX(),
                self.plr.pxY(),
                cfg.P_W,
                cfg.P_H,
            )) continue;

            // polarity: a same-phase bolt is absorbed (charges rail), an
            // opposite-phase / neutral bolt damages
            if (p.absorbable and p.phase == self.plr.phase) {
                p.active = false;
                self.shard_charge += 4;
                self.parts.burst(
                    @floatFromInt(p.pxX()),
                    @floatFromInt(p.pxY()),
                    6,
                    pal.PULSE,
                    1.1,
                    .spark,
                );
                self.addFlash(0.06, pal.PULSE);
                self.lvl.stampEnergy(pcx, pcy, 0.12, 1);
            } else {
                p.active = false;
                self.parts.burst(
                    @floatFromInt(p.pxX()),
                    @floatFromInt(p.pxY()),
                    6,
                    pal.BOLT,
                    1.2,
                    .spark,
                );
                self.hurtPlayer(p.pxX());
                if (self.state != .playing) return; // 0 HP -> died from this bolt
            }
        }

        // player shots + contact vs boss
        if (self.boss.active) {
            for (&self.wpn.projs) |*p| {
                if (!p.active or p.kind == .bolt) continue;
                const dmg: i32 = if (p.kind == .disc) 2 else 1;
                const single = p.kind == .pulse or p.kind == .seeker;
                if (p.kind == .disc and self.boss.justHit(p.pxX(), p.pxY())) continue;
                const res = self.boss.hitAt(p.pxX(), p.pxY(), self.plr.phase, dmg);
                if (res == .hit or res == .killed) {
                    if (single) p.active = false;
                    self.onBossHit(p.pxX(), p.pxY());
                    if (res == .killed) self.onBossNodeKilled();
                } else if (res == .fizzle) {
                    if (single) p.active = false;
                    self.parts.burst(
                        @floatFromInt(p.pxX()),
                        @floatFromInt(p.pxY()),
                        2,
                        pal.BOSS_SHIELD,
                        0.6,
                        .spark,
                    );
                }
            }
            self.checkBossSplit();
            if (!self.boss.alive()) {
                self.bossDefeated();
                return;
            }
            if (self.boss.bodyHits(
                self.plr.pxX(),
                self.plr.pxY(),
                cfg.P_W,
                cfg.P_H,
            ) and !self.invulnerable()) {
                self.killPlayer();
                return;
            }
        }

        // pickups
        for (self.lvl.pickups[0..self.lvl.pickup_count]) |*pk| {
            if (!pk.alive) continue;
            if (!rectsOverlap(
                pk.x,
                pk.y,
                3,
                3,
                self.plr.pxX(),
                self.plr.pxY(),
                cfg.P_W,
                cfg.P_H,
            )) continue;
            pk.alive = false;
            const fx_x: f32 = @floatFromInt(pk.x + 1);
            const fx_y: f32 = @floatFromInt(pk.y + 1);
            switch (pk.kind) {
                .cube => {
                    self.stat_cubes += 1;
                    self.sector_cubes += 1;
                    self.award(cfg.SCORE_CUBE, pal.CUBE);
                    self.pickupPop(pk.x + 1, pk.y + 1, pal.CUBE, 0.5);
                    self.audio.play(.cube);
                },
                .cell => {
                    if (self.cells < cfg.RAIL_CELLS_MAX) self.cells += 1;
                    self.notify("RAIL +1", pal.HUD_RAIL);
                    self.pickupPop(pk.x + 1, pk.y + 1, pal.CELL, 0.9);
                    self.audio.playFlat(.cell);
                },
                .seeker => self.collectWeapon(.seeker, fx_x, fx_y, pal.HUD_SEEKER),
                .roto => self.collectWeapon(.roto, fx_x, fx_y, pal.HUD_ROTO),
                .shield => {
                    if (self.shields < cfg.SHIELD_MAX) self.shields += 1;
                    self.notify("SHIELD +1", pal.SHIELD);
                    self.pickupPop(pk.x + 1, pk.y + 1, pal.SHIELD, 0.9);
                    self.audio.playFlat(.cell);
                },
                .key => {
                    const kc = level.keyColorPal(pk.key_color);
                    self.keys[@intFromEnum(pk.key_color)] = true;
                    self.lvl.keys_held = self.keys; // doors unlock immediately
                    self.notify("KEY!", kc);
                    self.pickupPop(pk.x + 1, pk.y + 1, kc, 1.0);
                    self.audio.playFlat(.cell);
                },
            }
        }

        // teleport pads: stepping onto a pad warps to its linked partner. The
        // armed guard disarms on warp and re-arms once you've left every pad,
        // so you don't ping-pong while standing on the destination.
        if (self.lvl.padIndexAt(self.plr.pxX(), self.plr.pxY(), cfg.P_W, cfg.P_H)) |pi| {
            if (self.teleport_armed) {
                if (self.lvl.padPartner(pi)) |dest| self.doTeleport(dest);
                self.teleport_armed = false;
            }
        } else {
            self.teleport_armed = true;
        }

        // checkpoints (multiple; touching a fresh one banks respawn there)
        for (self.lvl.checkpoints[0..self.lvl.checkpoint_count]) |*cp| {
            if (cp.active) continue;
            const cx = cp.tx * cfg.TILE + 2;
            const cy = (cp.ty + 1) * cfg.TILE;
            if (@abs(pcx - cx) < 9 and @abs(self.plr.feetY() - cy) < 14) {
                cp.active = true;
                self.respawn_x = cx - cfg.P_W / 2;
                self.respawn_y = cy - cfg.P_H;
                self.fxs.addRing(
                    @floatFromInt(cx),
                    @floatFromInt(cy - 5),
                    pal.RIBBON_GLOW.scale(1.2),
                    1.5,
                    26,
                );
                self.lvl.pulse(cx, cy, 0.8);
                self.addFlash(0.15, pal.PLAYER_CORE);
                self.lvl.stampEnergy(cx, cy, 1.0, 3);
                self.notify("CHECKPOINT", pal.RIBBON);
                self.audio.playFlat(.checkpoint);
            }
        }

        // portal
        if (self.lvl.portal_tx >= 0) {
            const c = self.lvl.portalCenter();
            if (rectsOverlap(
                c.x - 4,
                c.y - 15,
                9,
                16,
                self.plr.pxX(),
                self.plr.pxY(),
                cfg.P_W,
                cfg.P_H,
            )) {
                self.enterPortal();
                return;
            }
        }

        // deaths
        const in_pit = self.plr.pxY() > self.lvl.h * cfg.TILE + 12;
        if (ev.died) {
            if (self.god) {
                if (in_pit) {
                    // god mode: teleport back instead of dying
                    self.plr.spawnAt(self.respawn_x, self.respawn_y);
                }
            } else if (self.plr.invuln == 0 or in_pit) {
                self.killPlayer();
                return;
            }
        }

        // particles (shards home to player and charge the rail)
        const collected = self.parts.update(
            self.lvl,
            @floatFromInt(pcx),
            @floatFromInt(pcy),
        );
        if (collected > 0) {
            self.score += collected * 5;
            self.shard_charge += collected;
            self.stat_shards += collected;
            self.lvl.stampEnergy(pcx, pcy, 0.10, 1);
        }
        while (self.shard_charge >= cfg.SHARDS_PER_CELL and
            self.cells < cfg.RAIL_CELLS_MAX)
        {
            self.shard_charge -= cfg.SHARDS_PER_CELL;
            self.cells += 1;
            self.notify("RAIL +1", pal.HUD_RAIL);
            self.parts.burst(
                @floatFromInt(pcx),
                @floatFromInt(pcy),
                10,
                pal.CELL,
                1.2,
                .spark,
            );
            self.fxs.addRing(
                @floatFromInt(pcx),
                @floatFromInt(pcy),
                pal.CELL.scale(0.8),
                1.4,
                20,
            );
            self.addFlash(0.08, pal.CELL);
            self.audio.playFlat(.cell);
        }
        if (self.cells >= cfg.RAIL_CELLS_MAX) {
            // bank at most one pending cell while full
            self.shard_charge = @min(self.shard_charge, cfg.SHARDS_PER_CELL);
        }
        self.rail_denied -|= 1;

        // score milestones: a celebratory pop at the player each time the score
        // crosses the next threshold (while-loop in case one event jumps it).
        while (self.score >= self.next_milestone) {
            const m = self.next_milestone;
            self.next_milestone += cfg.SCORE_MILESTONE;
            const gold = pal.v3(1.0, 0.85, 0.40);
            self.pickupPop(pcx, pcy, gold, 1.2);
            self.cam.addTrauma(0.16);
            self.audio.playFlat(.bonus); // the D-minor arp/bass flourish
            var mb: [16]u8 = undefined;
            self.notify(std.fmt.bufPrint(&mb, "{d}!", .{m}) catch "MILESTONE", gold);
        }

        self.lvl.update();
        self.lvl.tickCrumbles(self.plr.pxX(), self.plr.pxY(), cfg.P_W, cfg.P_H);
        self.fxs.update();
        self.camUpdate();
    }

    /// If the player is inside a now-solid gate (just flipped), nudge them
    /// out (up first, then down); if no nearby free spot, revert the flip.
    fn unembed(self: *Game) void {
        if (!self.lvl.rectHitsBody(
            self.plr.pxX(),
            self.plr.pxY(),
            cfg.P_W,
            cfg.P_H,
        )) return;
        var d: i32 = 1;
        while (d <= cfg.TILE + 2) : (d += 1) {
            if (!self.lvl.rectHitsBody(
                self.plr.pxX(),
                self.plr.pxY() - d,
                cfg.P_W,
                cfg.P_H,
            )) {
                self.plr.y -= d * cfg.SUB;
                return;
            }
            if (!self.lvl.rectHitsBody(
                self.plr.pxX(),
                self.plr.pxY() + d,
                cfg.P_W,
                cfg.P_H,
            )) {
                self.plr.y += d * cfg.SUB;
                self.plr.vy = 0;
                return;
            }
        }
        // boxed in: revert
        self.plr.phase = self.plr.phase.opposite();
        self.lvl.active_phase = self.plr.phase;
    }

    fn camUpdate(self: *Game) void {
        // above the sleeping boss the camera sinks a little: there it is
        var down: f32 = 0;
        if (self.boss.active and self.boss.asleep) {
            const c = &self.boss.nodes[0];
            const dx = c.cx - @as(f32, @floatFromInt(self.plr.centerX()));
            const dy = c.cy - @as(f32, @floatFromInt(self.plr.centerY()));
            if (@abs(dx) < 85 and dy > 0 and dy < 65) down = 17;
        }
        self.look_down += (down - self.look_down) * 0.04;
        self.cam.update(
            @floatFromInt(self.plr.centerX()),
            @as(f32, @floatFromInt(self.plr.centerY())) + self.look_down,
            self.plr.facing,
            self.lvl.w * cfg.TILE,
            self.lvl.h * cfg.TILE,
        );
    }

    fn fireRail(self: *Game) void {
        if (self.wpn.rail_cd > 0) return;
        if (self.cells == 0) {
            // out of cells: flash a warning toast (gated so it doesn't spam)
            if (self.rail_denied == 0) {
                self.rail_denied = 20;
                self.notify("RAIL EMPTY!", pal.HAZARD);
                self.audio.play(.hit);
            }
            return;
        }
        self.cells -= 1;
        self.wpn.rail_cd = 36;
        self.audio.play(.rail);

        const dir = self.plr.facing;
        const gy = self.plr.centerY() - 1;
        const start_x = self.plr.centerX() + dir * 3;
        var x = start_x;
        var guard: u32 = 0;
        while (guard < 600) : (guard += 1) {
            const t = self.lvl.tileAtPx(x, gy);
            if (t == .destruct) {
                _ = weapons.Weapons.tryDerez(self.deps(), x, gy);
            } else if (t == .solid) {
                self.parts.burst(
                    @floatFromInt(x),
                    @floatFromInt(gy),
                    10,
                    pal.RAIL_HALO,
                    1.6,
                    .spark,
                );
                break;
            }
            if (x < 0 or x > self.lvl.w * cfg.TILE) break;
            x += dir * 2;
        }
        self.wpn.startBeam(start_x, x, gy);

        // the beam vaporizes every hostile along its path
        const x_lo = @min(start_x, x);
        const x_hi = @max(start_x, x);
        if (self.boss.active and
            self.boss.railHit(x_lo, x_hi, gy, self.plr.phase, 8))
        {
            self.onBossHit(self.plr.centerX() + dir * 20, gy);
            self.checkBossSplit();
        }
        for (&self.foes.pool) |*e| {
            if (!e.active) continue;
            if (self.mirrorGhost(e)) continue; // rail can't touch a ghost mirror
            if (e.centerX() >= x_lo and e.centerX() <= x_hi and
                gy >= e.pxY() - 1 and gy <= e.pxY() + e.h)
            {
                self.killEnemy(e);
            }
        }

        self.addFlash(0.45, pal.WHITE);
        self.cam.addTrauma(0.55);
        self.fxs.stop(cfg.HITSTOP_RAIL);
        self.lvl.pulse(start_x, gy, 1.0);
        self.fxs.addRing(
            @floatFromInt(start_x),
            @floatFromInt(gy),
            pal.RAIL_HALO,
            2.2,
            20,
        );
        self.parts.burst(
            @floatFromInt(start_x),
            @floatFromInt(gy),
            8,
            pal.RAIL_CORE,
            1.4,
            .spark,
        );
    }

    /// A MIRROR is an intangible, invulnerable ghost while you share its phase;
    /// it only becomes solid/hurtable when you're in the OPPOSITE phase.
    fn mirrorGhost(self: *const Game, e: *const enemies.Enemy) bool {
        return e.kind == .mirror and e.phase == self.plr.phase;
    }

    fn damageEnemy(self: *Game, e: *enemies.Enemy, dmg: i8) void {
        if (self.mirrorGhost(e)) return; // can't hurt a same-phase mirror
        e.hp -= dmg;
        e.hit_flash = 8;
        if (e.hp <= 0) {
            self.killEnemy(e);
        } else {
            self.parts.burst(
                @floatFromInt(e.centerX()),
                @floatFromInt(e.centerY()),
                4,
                pal.ENEMY_CORE,
                0.9,
                .spark,
            );
            self.lvl.stampEnergy(e.centerX(), e.centerY(), 0.25, 1);
            self.audio.play(.hit);
            // WALKER-HEAVY sheds collectible shards each time it's chipped.
            if (e.kind == .walker_heavy) self.parts.burst(
                @floatFromInt(e.centerX()),
                @floatFromInt(e.centerY()),
                5,
                pal.ENEMY_DARK,
                1.0,
                .shard,
            );
        }
    }

    fn killEnemy(self: *Game, e: *enemies.Enemy) void {
        const was_turret = e.kind == .turret;
        e.active = false;
        self.stat_kills += 1;
        self.sector_kills += 1;
        self.award(switch (e.kind) {
            .strider => cfg.SCORE_STRIDER,
            .drone => cfg.SCORE_DRONE,
            .turret => cfg.SCORE_TURRET,
            .mirror => cfg.SCORE_DRONE,
            .wall_crawler => cfg.SCORE_CRAWLER,
            .walker_heavy => cfg.SCORE_WALKER,
            .splitter => if (e.state == 1) @as(u32, 40) else cfg.SCORE_SPLITTER,
            .swarm => @as(u32, 60),
        }, pal.ENEMY_CORE);
        self.parts.derezRect(
            e.pxX(),
            e.pxY(),
            e.w,
            e.h,
            pal.ENEMY_BODY,
            pal.ENEMY_CORE,
            0.5,
        );
        self.fxs.addRing(
            @floatFromInt(e.centerX()),
            @floatFromInt(e.centerY()),
            pal.ENEMY_BODY.scale(0.9),
            1.5,
            22,
        );
        self.lvl.pulse(e.centerX(), e.centerY(), 0.7);
        self.lvl.stampEnergy(e.centerX(), e.centerY(), 0.8, 2);
        self.cam.addTrauma(0.18);
        self.fxs.stop(cfg.HITSTOP_KILL);
        // juicy death: a white-hot pop + a second shockwave + spinning shrapnel
        self.addFlash(0.13, pal.WHITE);
        self.fxs.addRing(@floatFromInt(e.centerX()), @floatFromInt(e.centerY()), pal.WHITE, 2.6, 14);
        self.parts.ringBurst(@floatFromInt(e.centerX()), @floatFromInt(e.centerY()), 9, pal.ENEMY_BODY, 2.5, 1.5);
        self.audio.play(if (was_turret) .explosion_big else .explosion);
        // SPLITTER: a full one breaks into two minis on death (minis, state == 1,
        // never re-split). TODO: let fast shard-collection cancel the split.
        if (e.kind == .splitter and e.state == 0) {
            const mx = e.centerX();
            const my = e.pxY() + e.h - 3; // feet on the ground (minis are 3 px high), or they cannot walk
            self.foes.spawnSplitterMini(mx - 4, my, -1);
            self.foes.spawnSplitterMini(mx + 1, my, 1);
        }
    }

    fn collectWeapon(
        self: *Game,
        w: weapons.WeaponKind,
        fx_x: f32,
        fx_y: f32,
        col: pal.V3,
    ) void {
        self.unlocked[@intFromEnum(w)] = true;
        self.cur_weapon = w; // auto-equip the new toy
        self.score += 250;
        var nb: [12]u8 = undefined;
        self.notify(std.fmt.bufPrint(&nb, "{s}!", .{w.name()}) catch w.name(), col);
        self.parts.burst(fx_x, fx_y, 18, col, 1.6, .spark);
        self.parts.burst(fx_x, fx_y, 8, col, 1.3, .shard); // homing vacuum
        self.fxs.addRing(fx_x, fx_y, col, 1.8, 28);
        self.fxs.addRing(fx_x, fx_y, pal.WHITE, 1.2, 18);
        self.addFlash(0.4, col);
        self.cam.addTrauma(0.25);
        self.lvl.pulse(@intFromFloat(fx_x), @intFromFloat(fx_y), 0.9);
        self.audio.play(.powerup);
        self.parts.orbitBurst(7, col, 1.3); // a fuller, longer weapon aura
    }

    fn onBossHit(self: *Game, hx: i32, hy: i32) void {
        self.parts.burst(
            @floatFromInt(hx),
            @floatFromInt(hy),
            4,
            pal.BOSS_CORE,
            1.0,
            .spark,
        );
        self.audio.play(.hit);
        self.cam.addTrauma(0.08);
    }

    fn onBossNodeKilled(self: *Game) void {
        self.award(500, pal.BOSS_CORE);
        self.cam.addTrauma(0.4);
        self.fxs.stop(cfg.HITSTOP_KILL);
        self.addFlash(0.4, pal.WHITE);
        self.audio.play(.explosion_big);
    }

    fn bossDefeated(self: *Game) void {
        self.score += 5000;
        // end-of-run bonuses fold into the final score the debrief tallies up
        self.bonus_nodeath = if (self.stat_deaths == 0) cfg.BONUS_NODEATH else 0;
        self.bonus_lives = @as(u32, self.lives) * cfg.BONUS_PER_LIFE;
        self.score += self.bonus_nodeath + self.bonus_lives;
        const c = &self.boss.nodes[0];
        self.parts.burst(c.cx, c.cy, 28, pal.BOSS_EDGE, 2.2, .ember);
        var k: usize = 0;
        while (k < 3) : (k += 1) {
            self.fxs.addRing(
                c.cx,
                c.cy,
                pal.WHITE,
                2.0 + @as(f32, @floatFromInt(k)) * 0.6,
                36,
            );
        }
        self.lvl.pulse(@intFromFloat(c.cx), @intFromFloat(c.cy), 1.6);
        self.addFlash(0.85, pal.WHITE);
        self.cam.addTrauma(1.0);
        self.fxs.stop(cfg.HITSTOP_DEATH);
        self.audio.play(.portal);
        self.boss.active = false;
        self.state = .level_done;
        self.state_t = 0;
    }

    /// True while the player ignores all damage: god mode, post-respawn
    /// invuln frames, or an active shield flare.
    fn invulnerable(self: *const Game) bool {
        return self.god or self.plr.invuln > 0 or self.shield_active;
    }

    /// Green energy aura hugging the 4x8 hitbox (drawn into the glow buffer).
    fn drawShieldFlare(self: *const Game, f: *movy.Frame, t: f32) void {
        const sx = self.cam.sx(self.plr.pxX());
        const sy = self.cam.sy(self.plr.pxY());
        const puls = 0.55 + 0.45 * @sin(t * 7.0);
        f.grect(sx - 2, sy - 2, cfg.P_W + 4, cfg.P_H + 4, pal.SHIELD_GLOW.scale(0.5 + 0.9 * puls));
        f.grect(sx - 1, sy - 1, cfg.P_W + 2, cfg.P_H + 2, pal.SHIELD.scale(0.18 + 0.18 * puls));
        // four bright corner nodes -> reads as a force field, not a fill
        const c = pal.SHIELD.scale(0.7 + 0.5 * puls);
        f.px(sx - 1, sy, c);
        f.px(sx + cfg.P_W, sy, c);
        f.px(sx - 1, sy + cfg.P_H - 1, c);
        f.px(sx + cfg.P_W, sy + cfg.P_H - 1, c);
    }

    /// A SURVIVABLE hit (an enemy bolt): spend 1 HP. At 0 HP it escalates to a
    /// real death. Otherwise: brief i-frames + the red damage vignette + a
    /// light-but-meaty feedback burst, so a bolt stream can't drain the whole
    /// bar in one frame. Spikes / lasers / pits / body-contact stay instant.
    fn hurtPlayer(self: *Game, src_x: i32) void {
        if (self.invulnerable()) return; // god / i-frames / active shield eat it
        self.hp -= 1;
        if (self.hp <= 0) {
            self.killPlayer();
            return;
        }
        self.plr.invuln = cfg.HURT_INVULN;
        const cx = self.plr.centerX();
        const cy = self.plr.centerY();
        self.damage_vig = 1.0;
        self.damage_vig_dir = if (src_x < cx) @as(i32, -1) else 1;
        self.chroma = 0.7;
        self.addFlash(0.16, pal.v3(1.0, 0.26, 0.22));
        self.cam.addTrauma(0.40);
        self.fxs.stop(cfg.HITSTOP_HURT);
        self.lvl.pulse(cx, cy, 0.6);
        self.parts.burst(@floatFromInt(cx), @floatFromInt(cy), 8, pal.HEALTH, 1.2, .ember);
        self.audio.play(.hurt);
    }

    fn killPlayer(self: *Game) void {
        self.stat_deaths += 1;
        self.shield_active = false; // the active shield ends with the body
        self.shield_timer = 0; // (stockpiled `shields` carry over to respawn)
        self.state = .dying;
        self.state_t = 0;
        self.parts.derezRect(
            self.plr.pxX(),
            self.plr.pxY(),
            cfg.P_W,
            cfg.P_H,
            pal.PLAYER_BODY,
            pal.PLAYER_CORE,
            0,
        );
        self.parts.burst(
            @floatFromInt(self.plr.centerX()),
            @floatFromInt(self.plr.centerY()),
            14,
            pal.PLAYER_BODY,
            1.6,
            .ember,
        );
        self.fxs.addRing(
            @floatFromInt(self.plr.centerX()),
            @floatFromInt(self.plr.centerY()),
            pal.PLAYER_BODY,
            1.8,
            26,
        );
        self.lvl.pulse(self.plr.centerX(), self.plr.centerY(), 1.1);
        self.addFlash(0.5, pal.v3(1.0, 0.5, 0.35));
        self.cam.addTrauma(0.8);
        self.chroma = 0.85;
        self.fxs.stop(cfg.HITSTOP_DEATH);
        self.audio.play(.death);
        // kill any out discs
        for (&self.wpn.projs) |*p| {
            if (p.active and p.kind == .disc) p.active = false;
        }
        self.wpn.disc_out = false;
    }

    fn enterPortal(self: *Game) void {
        self.state = .level_done;
        self.state_t = 0;
        self.parts.derezRect(
            self.plr.pxX(),
            self.plr.pxY(),
            cfg.P_W,
            cfg.P_H,
            pal.PLAYER_CORE,
            pal.PLAYER_BODY,
            0,
        );
        const c = self.lvl.portalCenter();
        self.fxs.addRing(
            @floatFromInt(c.x),
            @floatFromInt(c.y - 8),
            pal.PORTAL,
            2.0,
            30,
        );
        self.lvl.pulse(c.x, c.y - 8, 1.4);
        self.addFlash(0.65, pal.WHITE);
        self.cam.addTrauma(0.35);
        self.score += 1000;
        self.card.show("SECTOR CLEARED", pal.RIBBON);
        self.audio.playFlat(.portal);
    }

    /// Warp the player to a linked teleport pad: depart FX, relocate (preserve
    /// phase/facing, drop momentum), hard camera cut, arrive FX + warp SFX.
    fn doTeleport(self: *Game, dest: level.Pad) void {
        const ox = self.plr.centerX();
        const oy = self.plr.centerY();
        self.fxs.addRing(@floatFromInt(ox), @floatFromInt(oy), pal.PORTAL, 1.5, 20);
        self.parts.burst(@floatFromInt(ox), @floatFromInt(oy), 12, pal.PORTAL, 1.3, .spark);
        self.lvl.pulse(ox, oy, 0.8);

        self.plr.x = (dest.tx * cfg.TILE) * cfg.SUB;
        self.plr.y = ((dest.ty + 1) * cfg.TILE - cfg.P_H) * cfg.SUB;
        self.plr.vx = 0;
        self.plr.vy = 0;
        self.plr.on_ground = false;

        const nx = self.plr.centerX();
        const ny = self.plr.centerY();
        self.cam.snap(
            @floatFromInt(nx),
            @floatFromInt(ny),
            self.lvl.w * cfg.TILE,
            self.lvl.h * cfg.TILE,
        );
        self.fxs.addRing(@floatFromInt(nx), @floatFromInt(ny), pal.PORTAL, 1.8, 26);
        self.parts.burst(@floatFromInt(nx), @floatFromInt(ny), 14, pal.PORTAL, 1.6, .ember);
        self.lvl.pulse(nx, ny, 1.1);
        self.lvl.stampEnergy(nx, ny, 1.0, 2);
        self.addFlash(0.4, pal.PORTAL);
        self.cam.addTrauma(0.22);
        self.audio.play(.teleport);
    }

    fn updateIdle(self: *Game) void {
        self.state_t += 1;
        _ = self.parts.update(
            self.lvl,
            @floatFromInt(self.plr.centerX()),
            @floatFromInt(self.plr.centerY()),
        );
        self.lvl.stepMovers(); // keep trams alive on the title/menu
        self.lvl.update();
        self.fxs.update();
        self.camUpdate();
    }

    fn updateDying(self: *Game) void {
        self.updateIdle();
        if (self.state_t >= 55) {
            if (self.lives > 0) {
                self.lives -= 1;
                self.lvl.rebuildBridges();
                self.plr.spawnAt(self.respawn_x, self.respawn_y);
                self.hp = cfg.active.difficulty.params().hp_max; // refill on respawn
                self.plr.invuln = cfg.active.difficulty.params().invuln_frames;
                self.cam.snap(
                    @floatFromInt(self.plr.centerX()),
                    @floatFromInt(self.plr.centerY()),
                    self.lvl.w * cfg.TILE,
                    self.lvl.h * cfg.TILE,
                );
                self.state = .playing;
            } else {
                self.state = .game_over;
                self.state_t = 0;
            }
        }
    }

    fn updateDone(self: *Game) void {
        self.updateIdle();
        // not the last level? auto-advance to the next sector after a beat
        if (!self.isLastLevel() and self.state_t >= cfg.LEVEL_DONE_DWELL) {
            self.loadLevel(self.level_index + 1) catch return;
            self.startMusic();
            self.addFlash(0.5, pal.WHITE);
            return;
        }
        // portal fireworks while the stats screen shows
        if (self.state_t % 26 == 5 and self.lvl.portal_tx >= 0) {
            const c = self.lvl.portalCenter();
            self.fxs.addRing(
                @floatFromInt(c.x),
                @floatFromInt(c.y - 8 - @as(i32, @intCast(self.state_t % 3)) * 3),
                pal.PORTAL.scale(0.8),
                1.6,
                26,
            );
            self.lvl.pulse(c.x, c.y - 8, 0.5);
        }
    }

    // -------------------------------------------------------------- render

    pub fn render(self: *Game, f: *movy.Frame) void {
        const t = @as(f32, @floatFromInt(self.time_f)) / 60.0;

        if (self.sky < 1) bg.draw(f, self.cam.x, self.cam.y, t, self.lvl.theme);
        if (self.sky > 0) {
            const s = self.sky * self.sky * (3 - 2 * self.sky);
            bg.drawNight(f, self.cam.x, self.cam.y, t, s, 0);
            for (self.lvl.glows) |m| bg.drawMoonlight(f, self.cam.sx(m.tx * cfg.TILE + 2), self.cam.sy(m.ty * cfg.TILE + 2), @floatFromInt(m.r * cfg.TILE * 2), s);
        }
        self.lvl.render(f, &self.cam, t);
        if (self.boot > 0) {
            bg.bootScreen(f, self.boot);
            // READY. and the portal is the cursor
            if (self.lvl.portal_tx >= 0 and @mod(t, 0.9) < 0.5) {
                const c = self.lvl.portalCenter();
                f.rect(self.cam.sx(c.x - 4), self.cam.sy(c.y - 15), 9, 16, pal.C64_BLUE.lerp(pal.C64_LIGHT, self.boot));
            }
        }
        self.foes.draw(f, &self.cam, self.plr.phase, t);
        self.boss.draw(f, &self.cam, self.plr.phase, t);
        self.parts.draw(f, &self.cam);
        if (self.state == .playing) {
            self.plr.render(f, &self.cam, self.god, t);
            if (self.shield_active) self.drawShieldFlare(f, t);
        }
        self.wpn.draw(f, &self.cam, self.plr.phase);
        if (self.roto_active and self.state == .playing) self.drawRotoBeam(f);
        self.fxs.draw(f, &self.cam);

        if (self.boot < 1) bg.drawFg(f, self.cam.x, t, self.lvl.theme);
        if (self.boot > 0) bg.bootBorder(f, cfg.HUD_H, self.boot);
        self.renderHud(f);
        self.card.render(f);
        self.toast.render(f, pal.C64_BLUE.scale(self.boot));
        self.drawDamageVignette(f);

        // grading
        if (self.pending_flash > 0) {
            if (self.pending_flash > f.flash) {
                f.flash = self.pending_flash;
                f.flash_col = self.pending_flash_col;
            }
            self.pending_flash = 0;
        }
        f.flash *= cfg.FLASH_DECAY;

        // ease the phase-flip clock (drives the FIREWALL warmth swap)
        const target: f32 = if (self.plr.phase == .red) 1.0 else 0.0;
        self.phase_warm += (target - self.phase_warm) * cfg.FLIP_EASE;

        // CORE = a static magenta optic. It's a NO-PHASE theme on purpose:
        // magenta is invariant under the R<->B swap, so the phase flip wouldn't
        // read on it — phase levels stay on the cyan/gold FIREWALL theme.
        const base_tint = if (self.lvl.theme == .core)
            pal.CORE_TINT.lerp(pal.NIGHT_TINT, self.sky)
        else if (self.lvl.theme == .undernet)
            pal.UNDERNET_TINT.lerp(pal.WHITE, self.boot)
        else
            pal.WHITE;
        f.tint = switch (self.state) {
            .dying => pal.v3(1.0, 0.62, 0.55),
            .game_over => pal.v3(0.80, 0.52, 0.50),
            else => base_tint,
        };
        // the R<->B warmth swap is the FIREWALL (gold) phase flip
        f.warmth = if (self.lvl.theme == .firewall) self.phase_warm else 0;
        self.applyChroma(f);
    }

    /// Chromatic aberration: shift the solid layer's R channel one way and B the
    /// other (G stays) for a few frames after a big hit / phase flip. Done here
    /// (before composite()) on the public solid buffer; a per-row scratch keeps
    /// it allocation-free and cheap (one pass while the effect decays).
    fn applyChroma(self: *Game, f: *movy.Frame) void {
        if (self.chroma <= 0.06 or f.w > cfg.MAX_VIEW_W) {
            self.chroma = 0; // (wide --map frames never trigger chroma anyway)
            return;
        }
        const off: i32 = 1 + @as(i32, @intFromFloat(self.chroma * 1.5)); // 1..2 px
        const w = f.w;
        var rowr: [cfg.MAX_VIEW_W]f32 = undefined;
        var rowb: [cfg.MAX_VIEW_W]f32 = undefined;
        var y: i32 = 0;
        while (y < f.h) : (y += 1) {
            var x: i32 = 0;
            while (x < w) : (x += 1) {
                const c = f.solid[f.idx(x, y)];
                rowr[@intCast(x)] = c.r;
                rowb[@intCast(x)] = c.b;
            }
            x = 0;
            while (x < w) : (x += 1) {
                const rx: usize = @intCast(std.math.clamp(x + off, 0, w - 1));
                const bx: usize = @intCast(std.math.clamp(x - off, 0, w - 1));
                f.solid[f.idx(x, y)].r = rowr[rx];
                f.solid[f.idx(x, y)].b = rowb[bx];
            }
        }
        self.chroma *= 0.80;
    }

    fn drawRotoBeam(self: *Game, f: *movy.Frame) void {
        // pink beam with a white-hot core + energy wobble crackle
        var x0 = self.cam.sx(self.roto_x0);
        var y0 = self.cam.sy(self.roto_y0);
        const x1 = self.cam.sx(self.roto_x1);
        const y1 = self.cam.sy(self.roto_y1);
        // unit perpendicular for wobble (beam dir from angle)
        const px = -@sin(self.roto_angle);
        const py = @cos(self.roto_angle);
        const t = @as(f32, @floatFromInt(self.time_f));
        const dx: i32 = @intCast(@abs(x1 - x0));
        const dy: i32 = -@as(i32, @intCast(@abs(y1 - y0)));
        const sx: i32 = if (x0 < x1) 1 else -1;
        const sy: i32 = if (y0 < y1) 1 else -1;
        var err = dx + dy;
        var step: u32 = 0;
        while (step < 400) : (step += 1) {
            // glow halo, pink body, white core
            f.gpx(x0, y0, pal.ROTO_BEAM_GLOW.scale(1.4));
            f.px(x0, y0, pal.ROTO_BEAM);
            f.px(x0, y0, pal.WHITE); // hot core overwrites center
            // energy wobble: sparks oscillating off the beam axis
            if (step % 3 == 0) {
                const w = @sin(t * 0.9 + @as(f32, @floatFromInt(step)) * 0.7) * 2.0;
                const wx = x0 + @as(i32, @intFromFloat(px * w));
                const wy = y0 + @as(i32, @intFromFloat(py * w));
                f.px(wx, wy, pal.ROTO_BEAM.scale(0.7));
                f.gpx(wx, wy, pal.ROTO_BEAM_GLOW);
            }
            if (x0 == x1 and y0 == y1) break;
            const e2 = 2 * err;
            if (e2 >= dy) {
                err += dy;
                x0 += sx;
            }
            if (e2 <= dx) {
                err += dx;
                y0 += sy;
            }
        }
        // hot endpoint + muzzle
        f.rect(x1 - 1, y1 - 1, 3, 3, pal.WHITE);
        f.grect(x1 - 2, y1 - 2, 5, 5, pal.ROTO_BEAM_GLOW.scale(1.6));
        const mx = self.cam.sx(self.roto_x0);
        const my = self.cam.sy(self.roto_y0);
        f.rect(mx - 1, my - 1, 3, 3, pal.ROTO_BEAM);
        f.grect(mx - 2, my - 2, 5, 5, pal.ROTO_BEAM_GLOW.scale(1.4));
    }

    /// Red screen-edge pulse on taking (non-fatal) damage — brightest on the
    /// side the hit came from. Drawn into the glow buffer so it blooms inward;
    /// a transient (decays in ~0.4s), so re-sending its rows while active is fine.
    fn drawDamageVignette(self: *Game, f: *movy.Frame) void {
        if (self.damage_vig <= 0.02) {
            self.damage_vig = 0;
            return;
        }
        const dv = self.damage_vig;
        const W = cfg.view_w;
        const H = cfg.VIEW_H;
        const red = pal.v3(1.0, 0.12, 0.08);
        const th: i32 = 3 + @as(i32, @intFromFloat(dv * 4.0));
        const lk: f32 = if (self.damage_vig_dir < 0) 1.0 else 0.5;
        const rk: f32 = if (self.damage_vig_dir > 0) 1.0 else 0.5;
        f.grect(0, 0, W, th, red.scale(dv * 0.50)); // top (weakest; sits over the HUD)
        f.grect(0, H - th, W, th, red.scale(dv * 0.80)); // bottom
        f.grect(0, 0, th, H, red.scale(dv * 0.85 * lk)); // left
        f.grect(W - th, 0, th, H, red.scale(dv * 0.85 * rk)); // right
        self.damage_vig *= 0.88;
    }

    /// The HUD is a two-tier deck inside a 4px (2 terminal-row) strip: the TOP
    /// row is the tty text layer (score / weapon / phase / shield — drawn in
    /// main.zig), the BOTTOM row (px 2-3) is this glowing widget layer. Keeping
    /// every widget on the bottom row means text and pixels never collide.
    fn renderHud(self: *Game, f: *movy.Frame) void {
        const W = cfg.view_w;
        const yw: i32 = cfg.HUD_H - 2; // widget row: pixels 2..3
        const accent = pal.v3(0.10, 0.42, 0.52); // cyan HUD chrome

        // a slow "breathe" clock for the active weapon: solid colour -> white
        // -> back. Stepped so static widgets stay byte-identical between frames.
        const tf = @as(f32, @floatFromInt(self.time_f));
        const pq = @floor(tf / 4.0) * 4.0; // quantise to 4-frame steps
        const pulse = 0.5 + 0.5 * @sin(pq * 0.09); // 0..1, ~1.2s period

        // panel: dark bar, faint top inset highlight, glowing neon baseline
        f.rect(0, 0, W, cfg.HUD_H, pal.v3(0.008, 0.018, 0.038));
        f.hline(0, 0, W, pal.v3(0.020, 0.052, 0.090));
        f.hline(0, cfg.HUD_H - 1, W, accent.scale(0.40)); // baseline (gaps show it)
        f.ghline(0, cfg.HUD_H - 1, W, accent.scale(0.55)); // baseline bloom

        // Distinct, saturated per-weapon hues so the slots read apart at a
        // glance (cyan / yellow / violet / green / magenta). The rail cells
        // reuse the rail hue. Hard-edged blocks, no per-widget bloom.
        const pip_col = [_]pal.V3{
            pal.HUD_PULSE, pal.HUD_DISC, pal.HUD_RAIL, pal.HUD_SEEKER, pal.HUD_ROTO,
        };

        // ---- lives: crisp cyan blocks, left (display capped at 6) ----
        const live_slots: i32 = @min(@as(i32, cfg.active.difficulty.params().start_lives), 6);
        var i: i32 = 0;
        while (i < live_slots) : (i += 1) {
            const x = 3 + i * 5;
            if (i < self.lives) {
                f.rect(x, yw, 3, 2, pal.PLAYER_BODY);
                f.px(x + 1, yw, pal.PLAYER_CORE); // hot core
            } else {
                f.rect(x, yw, 3, 2, pal.PLAYER_BODY.scale(0.12));
            }
        }

        // ---- quest keys held: crisp key blocks, right of the lives ----
        {
            var ki: usize = 0;
            while (ki < level.KEY_COLORS) : (ki += 1) {
                if (!self.keys[ki]) continue;
                const kx = 5 + live_slots * 5 + @as(i32, @intCast(ki)) * 5;
                const kc = level.keyColorPal(@enumFromInt(ki));
                f.rect(kx, yw, 3, 2, kc);
                f.px(kx + 1, yw, pal.WHITE.scale(0.8)); // glint
            }
        }

        // ---- weapon pips: centred row of 5 hard-edged blocks. The active one
        //      pulses its colour toward white; locked slots are near-dark. ----
        const n_w = weapons.WeaponKind.COUNT;
        const pitch: i32 = 5; // 4px block + 1px gap
        const pip_x0 = @divTrunc(W, 2) - (@as(i32, n_w) * pitch - 1) / 2;
        const roto_idx = @intFromEnum(weapons.WeaponKind.roto);
        i = 0;
        while (i < n_w) : (i += 1) {
            const x = pip_x0 + i * pitch;
            const active = @intFromEnum(self.cur_weapon) == i;
            const col = pip_col[@intCast(i)];
            if (!self.unlocked[@intCast(i)]) {
                f.rect(x, yw, 4, 2, col.scale(0.08)); // ghost slot
                continue;
            }
            // active = saturated, breathing toward white; inactive = dimmed AND
            // desaturated, so the current weapon's colour clearly stands apart.
            const lit = if (active) col.lerp(pal.WHITE, 0.8 * pulse) else desat(col, 0.5).scale(0.42);
            // ROTO's block doubles as its charge meter: a left-to-right fill.
            if (i == roto_idx) {
                const maxm = cfg.active.difficulty.params().roto_meter_max;
                const fillw = @divTrunc(self.roto_meter * 4, maxm);
                f.rect(x, yw, 4, 2, col.scale(0.12));
                if (fillw > 0) f.rect(x, yw, fillw, 2, lit);
            } else {
                f.rect(x, yw, 4, 2, lit);
            }
        }

        // (the rail-ammo count lives on the weapon label "RAIL xN"; gains are
        // announced by the toast feed — no persistent cell widget.)

        // ---- shield: green remaining-time bar; left-anchored under its
        //      "SHIELD xN" label (both at W - HUD_SHIELD_RX), drains rightward. ----
        if (self.shield_timer > 0) {
            const sw = @divTrunc(self.shield_timer * 14, cfg.SHIELD_DURATION);
            if (sw > 0) {
                const sx = W - cfg.HUD_SHIELD_RX;
                const scol = if (self.shield_active) pal.SHIELD else pal.SHIELD.scale(0.5);
                f.rect(sx, yw, sw, 2, scol);
            }
        }

        // ---- health: HP pips in the far-right corner, just past the shield
        //      bar. Rose-red; the last pip pulses when you're down to 1. ----
        {
            const hpmax: i32 = cfg.active.difficulty.params().hp_max;
            const hp_pitch: i32 = 4; // 3px pip + 1px gap
            const hx0 = W - 2 - (hpmax * hp_pitch - 1);
            var h: i32 = 0;
            while (h < hpmax) : (h += 1) {
                const x = hx0 + h * hp_pitch;
                if (h < self.hp) {
                    const lp: f32 = if (self.hp <= 1) 0.55 + 0.45 * pulse else 1.0;
                    f.rect(x, yw, 3, 2, pal.HEALTH.scale(lp));
                    f.px(x + 1, yw, pal.WHITE.scale(0.85)); // hot core
                } else {
                    f.rect(x, yw, 3, 2, pal.HEALTH.scale(0.12)); // spent pip
                }
            }
        }
    }
};

/// Pull a colour toward neutral grey by `amt` (0 = unchanged, 1 = grey).
fn desat(c: pal.V3, amt: f32) pal.V3 {
    const g = (c.r + c.g + c.b) / 3.0;
    return c.lerp(pal.v3(g, g, g), amt);
}

pub fn rectsOverlap(
    ax: i32,
    ay: i32,
    aw: i32,
    ah: i32,
    bx: i32,
    by: i32,
    bw: i32,
    bh: i32,
) bool {
    return ax < bx + bw and ax + aw > bx and ay < by + bh and ay + ah > by;
}
