//! Level: tile world + the Living Grid energy field.
//!
//! Tiles render as Tron light-constructs: dark teal bodies, bright edges on
//! exposed faces, white-cyan "ribbons" on walkable tops. Every tile has an
//! energy value; impacts stamp energy locally and big events launch pulse
//! rings that travel through the world geometry. Energy = brightness.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const gfx = @import("gfx.zig");
const camera = @import("camera.zig");

pub const Tile = enum(u8) {
    empty,
    solid,
    platform, // thin, solid only from above
    destruct, // shootable
    hazard, // energy barbs, sits on the tile's floor
    gate_blue, // phased block: solid when player is RED (opposite)
    gate_red, // phased block: solid when player is BLUE (opposite)

    /// The phase this tile "belongs" to (gates only).
    pub inline fn gateColor(t: Tile) ?cfg.Phase {
        return switch (t) {
            .gate_blue => .blue,
            .gate_red => .red,
            else => null,
        };
    }
};

pub const Theme = enum { transit, firewall };

pub const LevelDef = struct {
    name: []const u8,
    data: []const []const u8,
    theme: Theme,
    uses_phase: bool,
};

pub const PickupKind = enum { cube, cell, seeker, roto };

pub const Pickup = struct {
    x: i32, // px, top-left of 3x3
    y: i32,
    kind: PickupKind,
    alive: bool = true,
    // shimmer phase derived from position; no per-pickup state needed
};

pub const EnemyKind = enum { strider, drone, turret };

pub const EnemySpawn = struct {
    kind: EnemyKind,
    tx: i32,
    ty: i32,
};

const Pulse = struct {
    cx: f32,
    cy: f32,
    r: f32 = 0,
    amp: f32,
    alive: bool = true,
};

pub const Level = struct {
    allocator: std.mem.Allocator,
    w: i32, // tiles
    h: i32,
    tiles: []Tile,
    energy: []f32,

    spawn_x: i32 = 10, // px
    spawn_y: i32 = 10,

    checkpoint_tx: i32 = -1,
    checkpoint_ty: i32 = -1,
    checkpoint_active: bool = false,

    portal_tx: i32 = -1,
    portal_ty: i32 = -1,

    boss_tx: i32 = -1, // boss spawn (DUALITY-CORE arena)
    boss_ty: i32 = -1,

    theme: Theme = .transit,
    uses_phase: bool = false,
    active_phase: cfg.Phase = .blue, // set each frame from player phase

    pickups: [96]Pickup = undefined,
    pickup_count: usize = 0,

    enemy_spawns: [32]EnemySpawn = undefined,
    enemy_spawn_count: usize = 0,

    pulses: [24]Pulse = undefined,
    pulse_count: usize = 0,

    pub fn init(
        allocator: std.mem.Allocator,
        data: []const []const u8,
        theme: Theme,
        uses_phase: bool,
    ) !*Level {
        const h: i32 = @intCast(data.len);
        if (h == 0) return error.EmptyLevel;
        const w: i32 = @intCast(data[0].len);
        for (data) |row| {
            if (row.len != @as(usize, @intCast(w))) return error.RaggedLevel;
        }

        const self = try allocator.create(Level);
        errdefer allocator.destroy(self);

        const n: usize = @intCast(w * h);
        self.* = .{
            .allocator = allocator,
            .w = w,
            .h = h,
            .tiles = try allocator.alloc(Tile, n),
            .energy = try allocator.alloc(f32, n),
            .theme = theme,
            .uses_phase = uses_phase,
        };
        @memset(self.tiles, .empty);
        @memset(self.energy, 0);
        self.pulse_count = 0;
        self.pickup_count = 0;
        self.enemy_spawn_count = 0;

        var ty: i32 = 0;
        while (ty < h) : (ty += 1) {
            var tx: i32 = 0;
            while (tx < w) : (tx += 1) {
                const ch = data[@intCast(ty)][@intCast(tx)];
                const i = self.tidx(tx, ty);
                switch (ch) {
                    '#' => self.tiles[i] = .solid,
                    '=' => self.tiles[i] = .platform,
                    'D' => self.tiles[i] = .destruct,
                    '^' => self.tiles[i] = .hazard,
                    'P' => {
                        self.spawn_x = tx * cfg.TILE;
                        self.spawn_y = ty * cfg.TILE;
                    },
                    'C' => {
                        self.checkpoint_tx = tx;
                        self.checkpoint_ty = ty;
                    },
                    'X' => {
                        self.portal_tx = tx;
                        self.portal_ty = ty;
                    },
                    'b' => self.tiles[i] = .gate_blue,
                    'r' => self.tiles[i] = .gate_red,
                    'B' => {
                        self.boss_tx = tx;
                        self.boss_ty = ty;
                    },
                    'o' => self.addPickup(tx, ty, .cube),
                    'e' => self.addPickup(tx, ty, .cell),
                    'k' => self.addPickup(tx, ty, .seeker),
                    'y' => self.addPickup(tx, ty, .roto),
                    's' => self.addEnemy(.strider, tx, ty),
                    'd' => self.addEnemy(.drone, tx, ty),
                    't' => self.addEnemy(.turret, tx, ty),
                    '.', ' ' => {},
                    else => return error.UnknownTileChar,
                }
            }
        }
        return self;
    }

    pub fn deinit(self: *Level) void {
        self.allocator.free(self.tiles);
        self.allocator.free(self.energy);
        self.allocator.destroy(self);
    }

    fn addPickup(self: *Level, tx: i32, ty: i32, kind: PickupKind) void {
        if (self.pickup_count >= self.pickups.len) return;
        self.pickups[self.pickup_count] = .{
            .x = tx * cfg.TILE + 1,
            .y = ty * cfg.TILE + 1,
            .kind = kind,
        };
        self.pickup_count += 1;
    }

    fn addEnemy(self: *Level, kind: EnemyKind, tx: i32, ty: i32) void {
        if (self.enemy_spawn_count >= self.enemy_spawns.len) return;
        self.enemy_spawns[self.enemy_spawn_count] = .{
            .kind = kind,
            .tx = tx,
            .ty = ty,
        };
        self.enemy_spawn_count += 1;
    }

    // ------------------------------------------------------------ queries

    pub inline fn tidx(self: *const Level, tx: i32, ty: i32) usize {
        return @as(usize, @intCast(ty)) * @as(usize, @intCast(self.w)) +
            @as(usize, @intCast(tx));
    }

    pub fn tileAt(self: *const Level, tx: i32, ty: i32) Tile {
        if (tx < 0 or tx >= self.w) return .solid; // side walls
        if (ty < 0 or ty >= self.h) return .empty; // open sky / pit
        return self.tiles[self.tidx(tx, ty)];
    }

    pub inline fn tileAtPx(self: *const Level, x: i32, y: i32) Tile {
        return self.tileAt(@divFloor(x, cfg.TILE), @divFloor(y, cfg.TILE));
    }

    pub inline fn isBody(t: Tile) bool {
        return t == .solid or t == .destruct;
    }

    /// Phase-aware solidity for a full-block tile (walls, destructibles,
    /// and gates). A gate is solid only when its color is OPPOSITE the
    /// active phase; same-phase gates are intangible ghosts.
    pub inline fn solidTile(self: *const Level, tx: i32, ty: i32) bool {
        const t = self.tileAt(tx, ty);
        if (isBody(t)) return true;
        if (t.gateColor()) |gc| return gc != self.active_phase;
        return false;
    }

    /// Does a pixel rect overlap any solid tile (phase-aware)?
    pub fn rectHitsBody(self: *const Level, x: i32, y: i32, w: i32, h: i32) bool {
        const tx0 = @divFloor(x, cfg.TILE);
        const ty0 = @divFloor(y, cfg.TILE);
        const tx1 = @divFloor(x + w - 1, cfg.TILE);
        const ty1 = @divFloor(y + h - 1, cfg.TILE);
        var ty = ty0;
        while (ty <= ty1) : (ty += 1) {
            var tx = tx0;
            while (tx <= tx1) : (tx += 1) {
                if (self.solidTile(tx, ty)) return true;
            }
        }
        return false;
    }

    /// Hazard overlap: barbs occupy the bottom 3px of a hazard tile.
    pub fn rectHitsHazard(
        self: *const Level,
        x: i32,
        y: i32,
        w: i32,
        h: i32,
    ) bool {
        const tx0 = @divFloor(x, cfg.TILE);
        const ty0 = @divFloor(y, cfg.TILE);
        const tx1 = @divFloor(x + w - 1, cfg.TILE);
        const ty1 = @divFloor(y + h - 1, cfg.TILE);
        var ty = ty0;
        while (ty <= ty1) : (ty += 1) {
            var tx = tx0;
            while (tx <= tx1) : (tx += 1) {
                if (self.tileAt(tx, ty) == .hazard) {
                    const barb_top = ty * cfg.TILE + 2;
                    if (y + h - 1 >= barb_top) return true;
                }
            }
        }
        return false;
    }

    /// Solid for projectiles (platforms don't block shots; gates block
    /// only in their solid phase).
    pub inline fn pointBlocksShot(self: *const Level, x: i32, y: i32) bool {
        return self.solidTile(
            @divFloor(x, cfg.TILE),
            @divFloor(y, cfg.TILE),
        );
    }

    /// Destroy a destructible tile at pixel pos. Returns tile coords if
    /// something was derezzed (caller spawns particles/pulse).
    pub fn derezAtPx(self: *Level, x: i32, y: i32) ?struct { tx: i32, ty: i32 } {
        const tx = @divFloor(x, cfg.TILE);
        const ty = @divFloor(y, cfg.TILE);
        if (tx < 0 or tx >= self.w or ty < 0 or ty >= self.h) return null;
        const i = self.tidx(tx, ty);
        if (self.tiles[i] != .destruct) return null;
        self.tiles[i] = .empty;
        return .{ .tx = tx, .ty = ty };
    }

    // ------------------------------------------------------- Living Grid

    /// Stamp energy directly into tiles around a point (pixel coords).
    pub fn stampEnergy(self: *Level, x: i32, y: i32, amt: f32, rad: i32) void {
        const ctx = @divFloor(x, cfg.TILE);
        const cty = @divFloor(y, cfg.TILE);
        var dy = -rad;
        while (dy <= rad) : (dy += 1) {
            var dx = -rad;
            while (dx <= rad) : (dx += 1) {
                const tx = ctx + dx;
                const ty = cty + dy;
                if (tx < 0 or tx >= self.w or ty < 0 or ty >= self.h)
                    continue;
                const d: f32 = @floatFromInt(dx * dx + dy * dy);
                const fall = 1.0 / (1.0 + d * 0.9);
                const i = self.tidx(tx, ty);
                self.energy[i] = @min(self.energy[i] + amt * fall, 1.6);
            }
        }
    }

    /// Launch a traveling energy ring through the grid (pixel coords).
    pub fn pulse(self: *Level, x: i32, y: i32, amp: f32) void {
        if (self.pulse_count >= self.pulses.len) return;
        self.pulses[self.pulse_count] = .{
            .cx = @floatFromInt(x),
            .cy = @floatFromInt(y),
            .amp = amp,
        };
        self.pulse_count += 1;
    }

    pub fn update(self: *Level) void {
        // decay tile energy
        for (self.energy) |*e| {
            e.* *= 0.90;
            if (e.* < 0.004) e.* = 0;
        }
        // advance pulses, compact dead ones
        var i: usize = 0;
        while (i < self.pulse_count) {
            var p = &self.pulses[i];
            p.r += 1.6;
            p.amp *= 0.982;
            if (p.r > 130 or p.amp < 0.03) {
                self.pulse_count -= 1;
                self.pulses[i] = self.pulses[self.pulse_count];
            } else {
                i += 1;
            }
        }
    }

    /// Total energy affecting a tile right now (field + traveling rings).
    fn energyAtTile(self: *const Level, tx: i32, ty: i32) f32 {
        var e = self.energy[self.tidx(tx, ty)];
        const cx = @as(f32, @floatFromInt(tx * cfg.TILE + cfg.TILE / 2));
        const cy = @as(f32, @floatFromInt(ty * cfg.TILE + cfg.TILE / 2));
        for (self.pulses[0..self.pulse_count]) |p| {
            const dx = cx - p.cx;
            const dy = cy - p.cy;
            const d = @sqrt(dx * dx + dy * dy);
            const band = 1.0 - @abs(d - p.r) / 7.0;
            if (band > 0) e += p.amp * band;
        }
        return @min(e, 1.6);
    }

    // ------------------------------------------------------------ render

    pub fn render(
        self: *const Level,
        f: *gfx.Frame,
        cam: *const camera.Camera,
        t: f32,
    ) void {
        const tx0 = @max(
            @divFloor(@as(i32, @intFromFloat(cam.x)), cfg.TILE) - 1,
            0,
        );
        const tx1 = @min(
            tx0 + @divFloor(cfg.view_w, cfg.TILE) + 3,
            self.w,
        );
        const ty0 = @max(
            @divFloor(@as(i32, @intFromFloat(cam.y)), cfg.TILE) - 1,
            0,
        );
        const ty1 = @min(
            ty0 + @divFloor(cfg.PLAY_H, cfg.TILE) + 3,
            self.h,
        );

        // animation clocks are time-stepped so that rows which look static
        // really are byte-identical between frames (dirty-row output)
        const ts = @floor(t * 20.0) / 20.0; // ribbon shimmer
        const tf = @floor(t * 10.0) / 10.0; // hazard flicker / checkpoint
        const tp = @floor(t * 12.0) / 12.0; // pickup sparkle

        var ty = ty0;
        while (ty < ty1) : (ty += 1) {
            var tx = tx0;
            while (tx < tx1) : (tx += 1) {
                const tile = self.tiles[self.tidx(tx, ty)];
                if (tile == .empty) continue;
                const sx = cam.sx(tx * cfg.TILE);
                const sy = cam.sy(ty * cfg.TILE);
                const e = self.energyAtTile(tx, ty);
                switch (tile) {
                    .solid => self.drawSolid(f, tx, ty, sx, sy, e, ts),
                    .platform => drawPlatform(f, tx, sx, sy, e, ts),
                    .destruct => drawDestruct(f, sx, sy, e),
                    .hazard => drawHazard(f, tx, sx, sy, tf),
                    .gate_blue, .gate_red => self.drawGate(
                        f,
                        tile,
                        sx,
                        sy,
                        e,
                        ts,
                    ),
                    .empty => unreachable,
                }
            }
        }

        self.drawCheckpoint(f, cam, tf);
        self.drawPortal(f, cam, t);
        self.drawPickups(f, cam, tp);
    }

    fn drawSolid(
        self: *const Level,
        f: *gfx.Frame,
        tx: i32,
        ty: i32,
        sx: i32,
        sy: i32,
        e: f32,
        t: f32,
    ) void {
        const checker = @mod(tx + ty, 2) == 0;
        const base = if (checker) pal.TILE_BODY else pal.TILE_BODY_DARK;
        const boost = 1.0 + e * 1.9;
        f.rect(sx, sy, cfg.TILE, cfg.TILE, base.scale(boost));

        const open_up = !Level.isBody(self.tileAt(tx, ty - 1));
        const open_dn = !Level.isBody(self.tileAt(tx, ty + 1));
        const open_l = !Level.isBody(self.tileAt(tx - 1, ty));
        const open_r = !Level.isBody(self.tileAt(tx + 1, ty));

        const edge = pal.TILE_EDGE.scale(1.0 + e * 1.4);
        if (open_dn) f.hline(sx, sy + cfg.TILE - 1, cfg.TILE, edge);
        if (open_l) f.vline(sx, sy, cfg.TILE, edge);
        if (open_r) f.vline(sx + cfg.TILE - 1, sy, cfg.TILE, edge);

        // underside inside-corners: a neighbour's exposed underside edge
        // runs into this wall column — set our bottom corner pixel so the
        // edge line connects to the face vline starting one row below
        if (Level.isBody(self.tileAt(tx, ty + 1))) {
            const left_under = Level.isBody(self.tileAt(tx - 1, ty)) and
                !Level.isBody(self.tileAt(tx - 1, ty + 1));
            const right_under = Level.isBody(self.tileAt(tx + 1, ty)) and
                !Level.isBody(self.tileAt(tx + 1, ty + 1));
            if (left_under) f.px(sx, sy + cfg.TILE - 1, edge);
            if (right_under) f.px(sx + cfg.TILE - 1, sy + cfg.TILE - 1, edge);
        }

        if (open_up) {
            // walkable ribbon: shimmering bright top line
            const shim = 0.78 + 0.10 *
                @sin(t * 2.2 + @as(f32, @floatFromInt(tx)) * 0.45);
            f.hline(sx, sy, cfg.TILE, pal.RIBBON.scale(shim + e * 0.5));
            f.ghline(
                sx,
                sy,
                cfg.TILE,
                pal.RIBBON_GLOW.scale(0.30 + e * 0.9),
            );
        } else {
            // inside corners: where a neighbouring walk-ribbon runs into
            // this wall base, set the corner pixel so the light lines
            // connect instead of leaving a notch
            const shim = 0.78 + 0.10 *
                @sin(t * 2.2 + @as(f32, @floatFromInt(tx)) * 0.45);
            const rc = pal.RIBBON.scale(shim + e * 0.5);
            const left_walk = Level.isBody(self.tileAt(tx - 1, ty)) and
                !Level.isBody(self.tileAt(tx - 1, ty - 1));
            const right_walk = Level.isBody(self.tileAt(tx + 1, ty)) and
                !Level.isBody(self.tileAt(tx + 1, ty - 1));
            if (left_walk) f.px(sx, sy, rc);
            if (right_walk) f.px(sx + cfg.TILE - 1, sy, rc);
        }

        if (e > 0.07) {
            f.grect(
                sx,
                sy,
                cfg.TILE,
                cfg.TILE,
                pal.RIBBON_GLOW.scale(e * 0.40),
            );
        }
    }

    fn drawPlatform(
        f: *gfx.Frame,
        tx: i32,
        sx: i32,
        sy: i32,
        e: f32,
        t: f32,
    ) void {
        const shim = 0.72 + 0.12 *
            @sin(t * 2.6 + @as(f32, @floatFromInt(tx)) * 0.7);
        f.hline(sx, sy, cfg.TILE, pal.RIBBON.scale(shim + e * 0.5));
        f.hline(sx, sy + 1, cfg.TILE, pal.TILE_EDGE.scale(0.8 + e));
        f.ghline(sx, sy, cfg.TILE, pal.RIBBON_GLOW.scale(0.35 + e * 0.9));
    }

    fn drawGate(
        self: *const Level,
        f: *gfx.Frame,
        tile: Tile,
        sx: i32,
        sy: i32,
        e: f32,
        t: f32,
    ) void {
        const T = cfg.TILE;
        const gc = tile.gateColor().?;
        const solid = gc != self.active_phase;
        if (solid) {
            // filled phase construct: bright, hatched, distinct from world
            const boost = 1.0 + e * 1.6;
            f.rect(sx, sy, T, T, pal.GATE_FILL.scale(boost));
            // diagonal hatch marks it as a phase construct
            var i: i32 = 0;
            while (i < T) : (i += 1) {
                f.px(sx + i, sy + i, pal.GATE_HATCH.scale(0.9 + e));
            }
            f.rectOutline(sx, sy, T, T, pal.GATE_EDGE.scale(0.85 + e));
            f.grect(sx, sy, T, T, pal.GATE_GLOW.scale(0.30 + e * 0.6));
        } else {
            // ghost: passable now, shown faint (corners brighter) so the
            // player can plan the next flip
            const a = 0.20 + 0.07 * @sin(t * 3.0);
            f.rectOutline(sx, sy, T, T, pal.GATE_EDGE.scale(a));
            f.px(sx, sy, pal.GATE_EDGE.scale(a * 2.2));
            f.px(sx + T - 1, sy, pal.GATE_EDGE.scale(a * 2.2));
            f.px(sx, sy + T - 1, pal.GATE_EDGE.scale(a * 2.2));
            f.px(sx + T - 1, sy + T - 1, pal.GATE_EDGE.scale(a * 2.2));
        }
    }

    fn drawDestruct(f: *gfx.Frame, sx: i32, sy: i32, e: f32) void {
        const boost = 1.0 + e * 1.9;
        f.rect(sx, sy, cfg.TILE, cfg.TILE, pal.DESTRUCT_BODY.scale(boost));
        f.rectOutline(
            sx,
            sy,
            cfg.TILE,
            cfg.TILE,
            pal.DESTRUCT_EDGE.scale(0.55 + e),
        );
        // inner mark
        f.px(sx + 2, sy + 2, pal.DESTRUCT_EDGE.scale(0.9 + e));
        if (e > 0.07) {
            f.grect(sx, sy, cfg.TILE, cfg.TILE, pal.DESTRUCT_EDGE.scale(e * 0.3));
        }
    }

    fn drawHazard(f: *gfx.Frame, tx: i32, sx: i32, sy: i32, t: f32) void {
        const flick = 0.75 + 0.25 * @sin(t * 9.0 +
            @as(f32, @floatFromInt(tx)) * 1.3);
        var c: i32 = 0;
        while (c < cfg.TILE) : (c += 1) {
            const phase: i32 =
                @intFromFloat(@mod(t * 6.0 + @as(f32, @floatFromInt(tx * 5 + c)), 2.0));
            const hgt: i32 = 2 + phase;
            f.vline(
                sx + c,
                sy + cfg.TILE - hgt,
                hgt,
                pal.HAZARD.scale(flick * (0.7 + 0.3 *
                    @as(f32, @floatFromInt(@mod(c, 2))))),
            );
        }
        f.ghline(
            sx,
            sy + cfg.TILE - 2,
            cfg.TILE,
            pal.BOLT_GLOW.scale(0.35 * flick),
        );
    }

    fn drawCheckpoint(
        self: *const Level,
        f: *gfx.Frame,
        cam: *const camera.Camera,
        t: f32,
    ) void {
        if (self.checkpoint_tx < 0) return;
        const bx = self.checkpoint_tx * cfg.TILE + 2;
        const base_y = (self.checkpoint_ty + 1) * cfg.TILE;
        const sx = cam.sx(bx);
        const sy = cam.sy(base_y);
        const hgt: i32 = 11;
        if (self.checkpoint_active) {
            const puls = 0.7 + 0.3 * @sin(t * 4.0);
            f.vline(sx, sy - hgt, hgt, pal.RIBBON.scale(puls));
            f.gvline(sx, sy - hgt, hgt, pal.RIBBON_GLOW.scale(0.6 * puls));
            f.px(sx, sy - hgt - 1, pal.WHITE.scale(puls));
        } else {
            const puls = 0.45 + 0.18 * @sin(t * 2.0);
            f.vline(sx, sy - hgt, hgt, pal.TILE_EDGE.scale(puls));
            f.gvline(sx, sy - hgt, hgt, pal.RIBBON_GLOW.scale(0.18));
        }
    }

    fn drawPortal(
        self: *const Level,
        f: *gfx.Frame,
        cam: *const camera.Camera,
        t: f32,
    ) void {
        if (self.portal_tx < 0) return;
        const c = self.portalCenter();
        const gx = cam.sx(c.x - 4); // gate rect 9 wide, 16 tall
        const gy = cam.sy(c.y - 15);
        const gw: i32 = 9;
        const gh: i32 = 16;

        // frame
        const breath = 0.55 + 0.20 * @sin(t * 1.7);
        f.rectOutline(gx, gy, gw, gh, pal.PORTAL.scale(breath));
        f.grect(gx, gy, gw, gh, pal.RIBBON_GLOW.scale(0.22));

        // inner shimmer film
        var ix: i32 = 1;
        while (ix < gw - 1) : (ix += 1) {
            const a = 0.10 + 0.10 *
                @sin(@as(f32, @floatFromInt(ix)) * 1.4 + t * 3.1);
            f.vline(gx + ix, gy + 1, gh - 2, pal.PORTAL.scale(a));
        }

        // orbiting energy points around the perimeter
        const per: f32 = @floatFromInt(2 * (gw + gh - 2));
        var k: i32 = 0;
        while (k < 6) : (k += 1) {
            const p = @mod(
                t * 26.0 + @as(f32, @floatFromInt(k)) * per / 6.0,
                per,
            );
            const pos = perimeterPoint(gx, gy, gw, gh, p);
            f.gpx(pos.x, pos.y, pal.PORTAL.scale(0.9));
            f.px(pos.x, pos.y, pal.WHITE);
        }
    }

    pub fn portalCenter(self: *const Level) struct { x: i32, y: i32 } {
        // X marker tile: gate stands on the marker tile's bottom edge
        return .{
            .x = self.portal_tx * cfg.TILE + 2,
            .y = (self.portal_ty + 1) * cfg.TILE - 1,
        };
    }

    fn perimeterPoint(
        gx: i32,
        gy: i32,
        gw: i32,
        gh: i32,
        p: f32,
    ) struct { x: i32, y: i32 } {
        var d: i32 = @intFromFloat(p);
        if (d < gw) return .{ .x = gx + d, .y = gy };
        d -= gw;
        if (d < gh - 1) return .{ .x = gx + gw - 1, .y = gy + 1 + d };
        d -= gh - 1;
        if (d < gw - 1) return .{ .x = gx + gw - 2 - d, .y = gy + gh - 1 };
        d -= gw - 1;
        return .{ .x = gx, .y = gy + gh - 2 - d };
    }

    fn drawPickups(
        self: *const Level,
        f: *gfx.Frame,
        cam: *const camera.Camera,
        t: f32,
    ) void {
        for (self.pickups[0..self.pickup_count]) |p| {
            if (!p.alive) continue;
            const phase = t * 2.0 + @as(f32, @floatFromInt(p.x)) * 0.21;
            const bob: i32 = @intFromFloat(@sin(phase) * 1.4);
            const sx = cam.sx(p.x);
            const sy = cam.sy(p.y) + bob;
            switch (p.kind) {
                .cube => {
                    // data gem: glowing diamond with a hot core
                    const c = pal.CUBE;
                    const puls = 0.55 + 0.25 * @sin(phase * 2.3);
                    f.px(sx + 1, sy, c.scale(puls));
                    f.px(sx, sy + 1, c.scale(puls * 0.8));
                    f.px(sx + 2, sy + 1, c.scale(puls * 0.8));
                    f.px(sx + 1, sy + 2, c.scale(puls * 0.7));
                    f.px(sx + 1, sy + 1, pal.WHITE.scale(0.95));
                    f.gpx(sx + 1, sy + 1, c.scale(0.30));
                },
                .cell => {
                    // rail cell: violet diamond, strong pulse
                    const puls = 0.7 + 0.3 * @sin(phase * 2.0);
                    const c = pal.CELL.scale(puls);
                    f.px(sx + 1, sy, c);
                    f.px(sx, sy + 1, c);
                    f.px(sx + 2, sy + 1, c);
                    f.px(sx + 1, sy + 2, c);
                    f.px(sx + 1, sy + 1, pal.WHITE.scale(puls));
                    f.grect(sx, sy, 3, 3, pal.CELL.scale(0.20 * puls));
                },
                .seeker => drawWeaponPickup(
                    f,
                    sx + 1,
                    sy + 1,
                    t,
                    pal.SEEKER,
                    pal.SEEKER_GLOW,
                    .seeker,
                ),
                .roto => drawWeaponPickup(
                    f,
                    sx + 1,
                    sy + 1,
                    t,
                    pal.ROTO,
                    pal.ROTO_GLOW,
                    .roto,
                ),
            }
        }
    }

    /// A big animated, glowing weapon pickup emblem centered at (cx,cy).
    fn drawWeaponPickup(
        f: *gfx.Frame,
        cx: i32,
        cy: i32,
        t: f32,
        col: pal.V3,
        glow: pal.V3,
        kind: PickupKind,
    ) void {
        const puls = 0.6 + 0.4 * @sin(t * 3.0 + @as(f32, @floatFromInt(cx)));
        // breathing halo
        f.grect(cx - 4, cy - 4, 9, 9, glow.scale(0.5 + 0.5 * puls));
        f.grect(cx - 2, cy - 2, 5, 5, glow.scale(0.8 + 0.4 * puls));
        // diamond frame
        f.px(cx, cy - 3, col.scale(puls));
        f.px(cx, cy + 3, col.scale(puls));
        f.px(cx - 3, cy, col.scale(puls));
        f.px(cx + 3, cy, col.scale(puls));
        f.px(cx, cy, pal.WHITE);

        if (kind == .seeker) {
            // three orbiting "homing" sparks
            var k: i32 = 0;
            while (k < 3) : (k += 1) {
                const a = t * 3.0 + @as(f32, @floatFromInt(k)) * 2.094;
                const ox: i32 = @intFromFloat(@cos(a) * 2.6);
                const oy: i32 = @intFromFloat(@sin(a) * 2.6);
                f.px(cx + ox, cy + oy, col);
                f.gpx(cx + ox, cy + oy, col.scale(0.6));
            }
        } else {
            // a rotating beam spoke
            const a = t * 2.4;
            var r: i32 = 1;
            while (r <= 3) : (r += 1) {
                const fx_ = @as(f32, @floatFromInt(r));
                const ox: i32 = @intFromFloat(@cos(a) * fx_);
                const oy: i32 = @intFromFloat(@sin(a) * fx_);
                f.px(cx + ox, cy + oy, col.scale(puls));
                f.px(cx - ox, cy - oy, col.scale(puls * 0.6));
            }
        }
    }
};
