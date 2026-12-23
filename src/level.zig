//! Level: tile world + the Living Grid energy field.
//!
//! Tiles render as Tron light-constructs: dark teal bodies, bright edges on
//! exposed faces, white-cyan "ribbons" on walkable tops. Every tile has an
//! energy value; impacts stamp energy locally and big events launch pulse
//! rings that travel through the world geometry. Energy = brightness.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
const camera = @import("camera.zig");

pub const Tile = enum(u8) {
    empty,
    solid,
    platform, // thin, solid only from above
    destruct, // shootable
    hazard, // energy barbs, sits on the tile's floor
    gate_blue, // phased block: solid when player is RED (opposite)
    gate_red, // phased block: solid when player is BLUE (opposite)
    conveyor_l, // solid floor that shoves you left while grounded
    conveyor_r, // solid floor that shoves you right
    crumble, // solid until you stand on it; shakes, drops, respawns
    collapse, // like crumble but NEVER respawns — a one-way "commit" bridge
    laser, // not solid; a telegraphed beam that's lethal during its ON window
    door_violet, // locked: solid until the violet key is held, then opens
    door_amber, // locked: solid until the amber key is held, then opens
    roto_node, // a wall target the ROTO beam charges to open the roto_gates
    roto_gate, // a barrier that opens once a ROTO node has been fully charged

    /// The phase this tile "belongs" to (gates only).
    pub inline fn gateColor(t: Tile) ?cfg.Phase {
        return switch (t) {
            .gate_blue => .blue,
            .gate_red => .red,
            else => null,
        };
    }

    pub inline fn conveyorDir(t: Tile) i32 {
        return switch (t) {
            .conveyor_l => -1,
            .conveyor_r => 1,
            else => 0,
        };
    }

    /// The key colour that unlocks this tile (doors only).
    pub inline fn doorColor(t: Tile) ?KeyColor {
        return switch (t) {
            .door_violet => .violet,
            .door_amber => .amber,
            else => null,
        };
    }

    pub inline fn isCrumbly(t: Tile) bool {
        return t == .crumble or t == .collapse;
    }
};

pub const Theme = enum { transit, firewall, core, undernet };

/// A moving platform / tram / elevator, authored per-level in tile units.
/// It ping-pongs (constant speed) between its start and start+(dx,dy) tiles.
/// `phase` (optional) makes it a PHASE-TRAM: solid only when opposite the
/// active phase, an intangible ghost when matching — like a gate that moves.
pub const MoverSpec = struct {
    tx: i32, // start tile (top-left)
    ty: i32,
    w: i32 = 3, // size in tiles
    h: i32 = 1,
    dx: i32 = 0, // travel vector in tiles (one-way)
    dy: i32 = 0,
    period: u32 = 150, // frames for one one-way trip
    phase: ?cfg.Phase = null,
};

/// Runtime moving block. Position is sub-pixel for smooth slow motion; vx/vy
/// are this frame's delta (sub-px) so a riding player can be carried exactly.
pub const MovingBlock = struct {
    x: i32, // sub-px, top-left
    y: i32,
    w: i32, // px
    h: i32,
    x0: i32, // sub-px start
    y0: i32,
    dx: i32, // sub-px travel vector
    dy: i32,
    period: u32,
    t: u32 = 0,
    vx: i32 = 0, // sub-px delta this frame (carry)
    vy: i32 = 0,
    phase: ?cfg.Phase = null,

    pub inline fn pxX(self: *const MovingBlock) i32 {
        return @divFloor(self.x, cfg.SUB);
    }
    pub inline fn pxY(self: *const MovingBlock) i32 {
        return @divFloor(self.y, cfg.SUB);
    }
    pub inline fn isSolid(self: *const MovingBlock, active: cfg.Phase) bool {
        return if (self.phase) |p| p != active else true;
    }
};

/// A part of a sector with its own tune (tiles). The first zone that holds the
/// player wins; outside every zone the sector's `music` plays.
pub const MusicZone = struct {
    tx: i32,
    ty: i32,
    w: i32,
    h: i32,
    music: [:0]const u8,

    pub fn holds(self: *const MusicZone, tx: i32, ty: i32) bool {
        return tx >= self.tx and tx < self.tx + self.w and ty >= self.ty and ty < self.ty + self.h;
    }
};

/// A part of a CORE sector that lies under the open sky (tiles).
pub const SkyZone = struct {
    tx: i32,
    ty: i32,
    w: i32,
    h: i32,

    pub fn holds(self: *const SkyZone, tx: i32, ty: i32) bool {
        return tx >= self.tx and tx < self.tx + self.w and ty >= self.ty and ty < self.ty + self.h;
    }
};

/// Something that shines in the sky (a moon): centre and radius in tiles.
pub const Glow = struct { tx: i32, ty: i32, r: i32 };

pub const LevelDef = struct {
    name: []const u8,
    data: []const []const u8,
    theme: Theme,
    uses_phase: bool,
    movers: []const MoverSpec = &.{},
    music: [:0]const u8 = "assets/music/music1.mp3", // looping track for this level
    zones: []const MusicZone = &.{}, // districts with a tune of their own

    skies: []const SkyZone = &.{}, // where the core opens into the night
    boots: []const SkyZone = &.{}, // where the world is a C64 that was just switched on
    glows: []const Glow = &.{}, // moons
    arenas: []const SkyZone = &.{}, // where the boss sleeps until you come (at most one)

    /// Is this spot under the open sky?
    pub fn skyAt(self: *const LevelDef, tx: i32, ty: i32) bool {
        for (self.skies) |*z| if (z.holds(tx, ty)) return true;
        return false;
    }

    /// Is this spot on the power-up screen?
    pub fn bootAt(self: *const LevelDef, tx: i32, ty: i32) bool {
        for (self.boots) |*z| if (z.holds(tx, ty)) return true;
        return false;
    }

    /// The tune for a spot in this sector.
    pub fn musicAt(self: *const LevelDef, tx: i32, ty: i32) [:0]const u8 {
        for (self.zones) |*z| if (z.holds(tx, ty)) return z.music;
        return self.music;
    }
};

/// Quest key/door colours. Extensible; indexed into `keys_held` by ordinal.
pub const KeyColor = enum(u8) { violet, amber };
pub const KEY_COLORS = 2;

pub fn keyColorPal(c: KeyColor) pal.V3 {
    return switch (c) {
        .violet => pal.KEY_VIOLET,
        .amber => pal.KEY_AMBER,
    };
}

pub const PickupKind = enum { cube, cell, seeker, roto, shield, key };

pub const Pickup = struct {
    x: i32, // px, top-left of 3x3
    y: i32,
    kind: PickupKind,
    key_color: KeyColor = .violet, // used when kind == .key
    alive: bool = true,
    // shimmer phase derived from position; no per-pickup state needed
};

pub const EnemyKind = enum {
    strider,
    drone,
    turret,
    mirror,
    wall_crawler, // patrols any surface (floor/ceiling/walls), reverses at ends
    walker_heavy, // wide armored strider: 2 stomps or rail, sheds shards
    splitter, // breaks into two minis on death (minis use state == 1)
    swarm, // ROTO-swarm unit: drifts toward you + dive-bombs; 1 HP; ROTO-sweep bait
};

pub const EnemySpawn = struct {
    kind: EnemyKind,
    tx: i32,
    ty: i32,
    phase: cfg.Phase = .blue, // MIRROR identity (damageable only when OPPOSITE)
};

const Pulse = struct {
    cx: f32,
    cy: f32,
    r: f32 = 0,
    amp: f32,
    alive: bool = true,
};

pub const Checkpoint = struct { tx: i32, ty: i32, active: bool = false };

/// A teleport pad. Pads sharing an `id` are linked (two-way): stepping onto one
/// warps you to its partner. Stored as markers (like checkpoints), not tiles —
/// the cell stays empty/walkable; a floor below it is authored separately.
pub const Pad = struct { tx: i32, ty: i32, id: u8 };

// What one sector can hold. Whatever does not fit is counted in `dropped`.
pub const MAX_PICKUPS = 768;
pub const MAX_ENEMIES = 240;
pub const MAX_CHECKPOINTS = 96;
pub const MAX_PADS = 32;
pub const MAX_MOVERS = 64;
pub const MAX_CRUMBLES = 512;

pub const Level = struct {
    allocator: std.mem.Allocator,
    w: i32, // tiles
    h: i32,
    tiles: []Tile,
    energy: []f32,

    spawn_x: i32 = 10, // px
    spawn_y: i32 = 10,

    checkpoints: [MAX_CHECKPOINTS]Checkpoint = undefined,
    checkpoint_count: usize = 0,

    pads: [MAX_PADS]Pad = undefined,
    pad_count: usize = 0,

    portal_tx: i32 = -1,
    portal_ty: i32 = -1,

    boss_tx: i32 = -1, // boss spawn (DUALITY-CORE arena)
    boss_ty: i32 = -1,
    arena: ?SkyZone = null, // the boss stays in here and sleeps until the player is in, too

    theme: Theme = .transit,
    uses_phase: bool = false,
    active_phase: cfg.Phase = .blue, // set each frame from player phase
    keys_held: [KEY_COLORS]bool = .{ false, false }, // synced from game each frame

    pickups: [MAX_PICKUPS]Pickup = undefined,
    pickup_count: usize = 0,

    enemy_spawns: [MAX_ENEMIES]EnemySpawn = undefined,
    enemy_spawn_count: usize = 0,

    pulses: [24]Pulse = undefined,
    pulse_count: usize = 0,

    movers: [MAX_MOVERS]MovingBlock = undefined,
    mover_count: usize = 0,

    // crumble state, per tile (only meaningful where tile == .crumble):
    //   >0 shaking (still solid), counting down to the drop
    //    0 intact (solid)
    //   <0 gone (not solid), counting back up to intact
    crumb: []i16,
    crumble_idx: [MAX_CRUMBLES]usize = undefined,
    crumble_count: usize = 0,

    laser_t: u32 = 0, // global laser blink clock (frames)

    roto_charge: i16 = 0, // beam charge on the ROTO node(s)
    roto_open: bool = false, // ROTO gates open once a node is fully charged

    glows: []const Glow = &.{}, // moons: their tiles shine
    dropped: u32 = 0, // things authored beyond the limits above (must be 0)

    pub fn init(
        allocator: std.mem.Allocator,
        data: []const []const u8,
        theme: Theme,
        uses_phase: bool,
        movers: []const MoverSpec,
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
            .crumb = try allocator.alloc(i16, n),
            .theme = theme,
            .uses_phase = uses_phase,
        };
        @memset(self.tiles, .empty);
        @memset(self.energy, 0);
        @memset(self.crumb, 0);
        self.pulse_count = 0;
        self.pickup_count = 0;
        self.enemy_spawn_count = 0;
        self.mover_count = 0;
        self.crumble_count = 0;
        self.checkpoint_count = 0;
        self.pad_count = 0;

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
                        // rest the player on the tile BELOW the marker (same
                        // convention as the checkpoint respawn) so P can sit on
                        // the walk row without spawning embedded in the floor
                        self.spawn_x = tx * cfg.TILE;
                        self.spawn_y = (ty + 1) * cfg.TILE - cfg.P_H;
                    },
                    'C' => {
                        if (self.checkpoint_count < self.checkpoints.len) {
                            self.checkpoints[self.checkpoint_count] = .{ .tx = tx, .ty = ty };
                            self.checkpoint_count += 1;
                        } else self.dropped += 1;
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
                    'h' => self.addPickup(tx, ty, .shield),
                    's' => self.addEnemy(.strider, tx, ty, .blue),
                    'd' => self.addEnemy(.drone, tx, ty, .blue),
                    't' => self.addEnemy(.turret, tx, ty, .blue),
                    'm' => self.addEnemy(.mirror, tx, ty, .blue),
                    'M' => self.addEnemy(.mirror, tx, ty, .red),
                    'w' => self.addEnemy(.wall_crawler, tx, ty, .blue),
                    'W' => self.addEnemy(.walker_heavy, tx, ty, .blue),
                    'z' => self.addEnemy(.splitter, tx, ty, .blue),
                    'Z' => self.addEnemy(.swarm, tx, ty, .blue),
                    'L' => self.tiles[i] = .laser,
                    '<' => self.tiles[i] = .conveyor_l,
                    '>' => self.tiles[i] = .conveyor_r,
                    '~', '_' => {
                        self.tiles[i] = if (ch == '_') .collapse else .crumble;
                        if (self.crumble_count < self.crumble_idx.len) {
                            self.crumble_idx[self.crumble_count] = i;
                            self.crumble_count += 1;
                        } else self.dropped += 1;
                    },
                    'v' => self.addKey(tx, ty, .violet),
                    'a' => self.addKey(tx, ty, .amber),
                    'V' => self.tiles[i] = .door_violet,
                    'A' => self.tiles[i] = .door_amber,
                    'Y' => self.tiles[i] = .roto_node,
                    'G' => self.tiles[i] = .roto_gate,
                    '1'...'9' => self.addPad(tx, ty, ch - '0'), // teleport pad (id = digit)
                    '.', ' ' => {},
                    else => return error.UnknownTileChar,
                }
            }
        }

        // moving platforms (authored in tile units → sub-px runtime blocks)
        for (movers) |m| {
            if (self.mover_count >= self.movers.len) {
                self.dropped += 1;
                continue;
            }
            self.movers[self.mover_count] = .{
                .x = m.tx * cfg.TILE * cfg.SUB,
                .y = m.ty * cfg.TILE * cfg.SUB,
                .w = m.w * cfg.TILE,
                .h = m.h * cfg.TILE,
                .x0 = m.tx * cfg.TILE * cfg.SUB,
                .y0 = m.ty * cfg.TILE * cfg.SUB,
                .dx = m.dx * cfg.TILE * cfg.SUB,
                .dy = m.dy * cfg.TILE * cfg.SUB,
                .period = @max(m.period, 1),
                .phase = m.phase,
            };
            self.mover_count += 1;
        }
        return self;
    }

    pub fn deinit(self: *Level) void {
        self.allocator.free(self.tiles);
        self.allocator.free(self.energy);
        self.allocator.free(self.crumb);
        self.allocator.destroy(self);
    }

    fn addPickup(self: *Level, tx: i32, ty: i32, kind: PickupKind) void {
        if (self.pickup_count >= self.pickups.len) {
            self.dropped += 1;
            return;
        }
        self.pickups[self.pickup_count] = .{
            .x = tx * cfg.TILE + 1,
            .y = ty * cfg.TILE + 1,
            .kind = kind,
        };
        self.pickup_count += 1;
    }

    fn addKey(self: *Level, tx: i32, ty: i32, color: KeyColor) void {
        if (self.pickup_count >= self.pickups.len) {
            self.dropped += 1;
            return;
        }
        self.pickups[self.pickup_count] = .{
            .x = tx * cfg.TILE + 1,
            .y = ty * cfg.TILE + 1,
            .kind = .key,
            .key_color = color,
        };
        self.pickup_count += 1;
    }

    fn addPad(self: *Level, tx: i32, ty: i32, id: u8) void {
        if (self.pad_count >= self.pads.len) {
            self.dropped += 1;
            return;
        }
        self.pads[self.pad_count] = .{ .tx = tx, .ty = ty, .id = id };
        self.pad_count += 1;
    }

    fn addEnemy(self: *Level, kind: EnemyKind, tx: i32, ty: i32, phase: cfg.Phase) void {
        if (self.enemy_spawn_count >= self.enemy_spawns.len) {
            self.dropped += 1;
            return;
        }
        self.enemy_spawns[self.enemy_spawn_count] = .{
            .kind = kind,
            .tx = tx,
            .ty = ty,
            .phase = phase,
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
        return t == .solid or t == .destruct or
            t == .conveyor_l or t == .conveyor_r;
    }

    /// Phase-aware solidity for a full-block tile (walls, destructibles,
    /// conveyors, gates, and the current state of crumble tiles). A gate is
    /// solid only when its color is OPPOSITE the active phase; same-phase
    /// gates are intangible ghosts. A crumble tile is solid until it drops.
    pub inline fn solidTile(self: *const Level, tx: i32, ty: i32) bool {
        const t = self.tileAt(tx, ty);
        if (isBody(t)) return true;
        if (t.gateColor()) |gc| return gc != self.active_phase;
        if (t.doorColor()) |dc| return !self.keys_held[@intFromEnum(dc)];
        if (t == .roto_node) return true; // a solid wall-mounted target
        if (t == .roto_gate) return !self.roto_open;
        if (t.isCrumbly()) return self.crumb[self.tidx(tx, ty)] >= 0;
        return false;
    }

    /// Does a pixel rect overlap any solid tile or solid mover (phase-aware)?
    pub fn rectHitsBody(self: *const Level, x: i32, y: i32, w: i32, h: i32) bool {
        return self.rectHitsBodyBut(x, y, w, h, null);
    }

    /// The same, but mover `skip` does not count (the lift one stands on).
    pub fn rectHitsBodyBut(self: *const Level, x: i32, y: i32, w: i32, h: i32, skip: ?usize) bool {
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
        for (self.movers[0..self.mover_count], 0..) |*m, i| {
            if (!m.isSolid(self.active_phase)) continue;
            if (skip) |k| if (k == i) continue;
            const mx = m.pxX();
            const my = m.pxY();
            if (x < mx + m.w and x + w > mx and y < my + m.h and y + h > my)
                return true;
        }
        return false;
    }

    // ---- moving platforms & texture tiles --------------------------------

    /// Index of a solid mover the player (feet at py+P_H) is resting on, if
    /// any. Used both to carry a rider and to keep them grounded.
    pub fn moverRiderIndex(self: *const Level, px: i32, py: i32) ?usize {
        const feet = py + cfg.P_H; // pixel row just below the feet
        for (self.movers[0..self.mover_count], 0..) |*m, i| {
            if (!m.isSolid(self.active_phase)) continue;
            const mx = m.pxX();
            const my = m.pxY();
            if (px < mx + m.w and px + cfg.P_W > mx and
                feet >= my - 1 and feet <= my + 1) return i;
        }
        return null;
    }

    /// Advance every mover one frame (constant-speed ping-pong); record each
    /// one's sub-px delta this frame so a rider can be carried exactly.
    pub fn stepMovers(self: *Level) void {
        for (self.movers[0..self.mover_count]) |*m| {
            const ox = m.x;
            const oy = m.y;
            m.t = (m.t + 1) % (2 * m.period);
            const span: f32 = @floatFromInt(m.period);
            const tf: f32 = @floatFromInt(m.t);
            const frac = if (m.t < m.period) tf / span else 2.0 - tf / span;
            m.x = m.x0 + @as(i32, @intFromFloat(@as(f32, @floatFromInt(m.dx)) * frac));
            m.y = m.y0 + @as(i32, @intFromFloat(@as(f32, @floatFromInt(m.dy)) * frac));
            m.vx = m.x - ox;
            m.vy = m.y - oy;
        }
    }

    /// Conveyor direction under the player's feet (-1/0/+1), grounded only.
    pub fn conveyorDirUnderFeet(self: *const Level, px: i32, py: i32) i32 {
        const below = py + cfg.P_H;
        if (@mod(below, cfg.TILE) != 0) return 0; // not standing on a tile top
        const ty = @divFloor(below, cfg.TILE);
        var tx = @divFloor(px, cfg.TILE);
        const tx1 = @divFloor(px + cfg.P_W - 1, cfg.TILE);
        while (tx <= tx1) : (tx += 1) {
            const d = self.tileAt(tx, ty).conveyorDir();
            if (d != 0) return d;
        }
        return 0;
    }

    /// Trigger any intact crumble tile directly under the player's feet.
    pub fn touchCrumbleUnderFeet(self: *Level, px: i32, py: i32) void {
        const below = py + cfg.P_H;
        if (@mod(below, cfg.TILE) != 0) return;
        const ty = @divFloor(below, cfg.TILE);
        if (ty < 0 or ty >= self.h) return;
        var tx = @divFloor(px, cfg.TILE);
        const tx1 = @divFloor(px + cfg.P_W - 1, cfg.TILE);
        while (tx <= tx1) : (tx += 1) {
            if (tx < 0 or tx >= self.w) continue;
            const i = self.tidx(tx, ty);
            if (self.tiles[i].isCrumbly() and self.crumb[i] == 0)
                self.crumb[i] = cfg.CRUMBLE_SHAKE;
        }
    }

    /// LASER beam state from the global blink clock.
    pub inline fn laserOn(self: *const Level) bool {
        return (self.laser_t % cfg.LASER_CYCLE) >= cfg.LASER_CYCLE - cfg.LASER_ON;
    }
    pub inline fn laserWarn(self: *const Level) bool {
        const c = self.laser_t % cfg.LASER_CYCLE;
        return c >= cfg.LASER_CYCLE - cfg.LASER_ON - cfg.LASER_WARN and
            c < cfg.LASER_CYCLE - cfg.LASER_ON;
    }

    /// Hazard overlap: barbs occupy the bottom 3px of a hazard tile; a laser
    /// tile is lethal across its whole cell while its beam is ON.
    pub fn rectHitsHazard(
        self: *const Level,
        x: i32,
        y: i32,
        w: i32,
        h: i32,
    ) bool {
        const laser_live = self.laserOn();
        const tx0 = @divFloor(x, cfg.TILE);
        const ty0 = @divFloor(y, cfg.TILE);
        const tx1 = @divFloor(x + w - 1, cfg.TILE);
        const ty1 = @divFloor(y + h - 1, cfg.TILE);
        var ty = ty0;
        while (ty <= ty1) : (ty += 1) {
            var tx = tx0;
            while (tx <= tx1) : (tx += 1) {
                const tile = self.tileAt(tx, ty);
                if (tile == .hazard) {
                    const barb_top = ty * cfg.TILE + 2;
                    if (y + h - 1 >= barb_top) return true;
                } else if (tile == .laser and laser_live) {
                    return true;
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

    /// The planted ROTO beam charges a node it lands on; at full charge the
    /// ROTO gates open (permanently). Returns true while a node is charging,
    /// so the caller can spawn feedback. Nothing else can trigger a node.
    pub fn chargeRotoAtPx(self: *Level, x: i32, y: i32) bool {
        if (self.roto_open) return false;
        const tx = @divFloor(x, cfg.TILE);
        const ty = @divFloor(y, cfg.TILE);
        if (self.tileAt(tx, ty) != .roto_node) return false;
        self.roto_charge += 2;
        if (self.roto_charge >= cfg.ROTO_NODE_CHARGE) {
            self.roto_charge = cfg.ROTO_NODE_CHARGE;
            self.roto_open = true;
        }
        return true;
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
        self.laser_t +%= 1;
        // (crumble tiles tick in tickCrumbles — it needs the player rect so a
        // tile never re-solidifies on top of a player standing in its divot)
    }

    /// Crumble tiles: shake (still solid) -> drop (gone) -> respawn. Respawn is
    /// DEFERRED while the player overlaps the tile, so it can't trap them.
    pub fn tickCrumbles(self: *Level, px: i32, py: i32, w: i32, h: i32) void {
        for (self.crumble_idx[0..self.crumble_count]) |ci| {
            const s = self.crumb[ci];
            if (s > 0) {
                self.crumb[ci] = s - 1;
                // dropped: a crumble schedules a respawn; a collapse stays gone
                if (self.crumb[ci] == 0)
                    self.crumb[ci] = if (self.tiles[ci] == .collapse) -1 else -cfg.CRUMBLE_RESPAWN;
            } else if (s < 0) {
                if (self.tiles[ci] == .collapse) continue; // one-way: never returns
                // about to re-solidify (-1 -> 0)? hold off while the player is
                // standing in the gap, or it would embed and trap them
                if (s == -1 and self.crumbleHitsRect(ci, px, py, w, h)) continue;
                self.crumb[ci] = s + 1;
            }
        }
    }

    /// One-way bridges stand again when the player starts over from a checkpoint:
    /// the way on may lead across them.
    pub fn rebuildBridges(self: *Level) void {
        for (self.crumble_idx[0..self.crumble_count]) |ci| {
            if (self.tiles[ci] == .collapse) self.crumb[ci] = 0;
        }
    }

    fn crumbleHitsRect(self: *const Level, ci: usize, px: i32, py: i32, w: i32, h: i32) bool {
        const wi: usize = @intCast(self.w);
        const tx: i32 = @intCast(ci % wi);
        const ty: i32 = @intCast(ci / wi);
        const bx = tx * cfg.TILE;
        const by = ty * cfg.TILE;
        return px < bx + cfg.TILE and px + w > bx and
            py < by + cfg.TILE and py + h > by;
    }

    /// Total energy affecting a tile right now (field + traveling rings).
    fn energyAtTile(self: *const Level, tx: i32, ty: i32) f32 {
        var e = self.energy[self.tidx(tx, ty)];
        const cx = @as(f32, @floatFromInt(tx * cfg.TILE + cfg.TILE / 2));
        const cy = @as(f32, @floatFromInt(ty * cfg.TILE + cfg.TILE / 2));
        for (self.glows) |m| {
            const dx: f32 = @floatFromInt(tx - m.tx);
            const dy: f32 = @floatFromInt(ty - m.ty);
            const d = @sqrt(dx * dx + dy * dy) / @as(f32, @floatFromInt(m.r));
            if (d < 1) e += 0.55 * (1 - d * d * 0.5);
        }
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
        f: *movy.Frame,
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
        // visible rows derived from the frame (normally == PLAY_H; a tall
        // full-level map frame renders everything)
        const ty1 = @min(
            ty0 + @divFloor(f.h, cfg.TILE) + 3,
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
                    .conveyor_l, .conveyor_r => drawConveyor(f, tile, sx, sy, e, t),
                    .crumble, .collapse => drawCrumble(
                        f,
                        sx,
                        sy,
                        self.crumb[self.tidx(tx, ty)],
                        e,
                        tf,
                        tile == .collapse,
                    ),
                    .laser => self.drawLaser(f, sx, sy),
                    .door_violet, .door_amber => self.drawDoor(f, tile, sx, sy, t),
                    .roto_node => self.drawRotoNode(f, sx, sy),
                    .roto_gate => self.drawRotoGate(f, sx, sy, t),
                    .empty => unreachable,
                }
            }
        }

        self.drawMovers(f, cam, t);
        self.drawCheckpoint(f, cam, tf);
        self.drawPads(f, cam, t);
        self.drawPortal(f, cam, t);
        self.drawPickups(f, cam, tp);
    }

    fn drawMovers(
        self: *const Level,
        f: *movy.Frame,
        cam: *const camera.Camera,
        t: f32,
    ) void {
        const ts = @floor(t * 16.0) / 16.0;
        for (self.movers[0..self.mover_count]) |*m| {
            const sx = cam.sx(m.pxX());
            const sy = cam.sy(m.pxY());
            const solid = m.isSolid(self.active_phase);
            if (m.phase) |pc| {
                // PHASE-TRAM: reuse the gate visual language (filled+hatched
                // when solid now, ghost wireframe when matching your phase)
                drawPhaseTram(f, sx, sy, m.w, m.h, pc, solid, ts);
            } else {
                drawTram(f, sx, sy, m.w, m.h, ts);
            }
        }
    }

    fn drawSolid(
        self: *const Level,
        f: *movy.Frame,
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
        f: *movy.Frame,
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
        f: *movy.Frame,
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

    fn drawDestruct(f: *movy.Frame, sx: i32, sy: i32, e: f32) void {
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

    fn drawHazard(f: *movy.Frame, tx: i32, sx: i32, sy: i32, t: f32) void {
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

    fn drawLaser(self: *const Level, f: *movy.Frame, sx: i32, sy: i32) void {
        const T = cfg.TILE;
        const cx = sx + @divFloor(T, 2);
        if (self.laserOn()) {
            // lethal: a bright orange beam with a hot core + glow
            const c = self.laser_t % cfg.LASER_CYCLE;
            const onf: f32 = @floatFromInt(c - (cfg.LASER_CYCLE - cfg.LASER_ON));
            const fl = 0.85 + 0.15 * @sin(onf * 1.4);
            f.vline(cx - 1, sy, T, pal.HAZARD.scale(0.5 * fl));
            f.vline(cx, sy, T, pal.HAZARD.scale(fl));
            f.vline(cx + 1, sy, T, pal.HAZARD.scale(0.5 * fl));
            f.gvline(cx, sy, T, pal.BOLT_GLOW.scale(0.9 * fl));
            f.px(cx, sy, pal.WHITE.scale(0.8));
        } else if (self.laserWarn()) {
            // telegraph: thin flickering line
            const fl: f32 = if ((self.laser_t / 3) % 2 == 0) 0.5 else 0.2;
            f.vline(cx, sy, T, pal.HAZARD.scale(fl));
            f.gvline(cx, sy, T, pal.BOLT_GLOW.scale(0.25 * fl));
        } else {
            // off: faint emitter studs so the threat line is readable
            f.px(cx, sy, pal.HAZARD.scale(0.18));
            f.px(cx, sy + T - 1, pal.HAZARD.scale(0.18));
        }
    }

    fn drawConveyor(f: *movy.Frame, tile: Tile, sx: i32, sy: i32, e: f32, t: f32) void {
        const T = cfg.TILE;
        const dir = tile.conveyorDir();
        f.rect(sx, sy, T, T, pal.TILE_BODY_DARK.scale(1.0 + e * 1.4));
        f.vline(sx, sy, T, pal.TILE_EDGE.scale(0.5 + e));
        f.vline(sx + T - 1, sy, T, pal.TILE_EDGE.scale(0.5 + e));
        // bright animated belt on top: a stripe scrolling in the travel dir
        const tb = @floor(t * 12.0) / 12.0;
        const scroll: i32 = @intFromFloat(@mod(tb * @as(f32, @floatFromInt(dir)) * 3.0, 3.0));
        var c: i32 = 0;
        while (c < T) : (c += 1) {
            const bright: f32 = if (@mod(c + scroll, 3) == 0) 1.0 else 0.5;
            f.px(sx + c, sy, pal.CONV_ARROW.scale((0.45 + 0.55 * bright) + e));
        }
        f.ghline(sx, sy, T, pal.CONV_ARROW.scale(0.24 + e * 0.5));
        // a small direction chevron on the body
        const ax = sx + @divFloor(T, 2);
        f.px(ax, sy + 2, pal.CONV_ARROW.scale(0.55));
        f.px(ax + dir, sy + 1, pal.CONV_ARROW.scale(0.40));
        f.px(ax + dir, sy + 3, pal.CONV_ARROW.scale(0.40));
    }

    fn drawCrumble(f: *movy.Frame, sx: i32, sy: i32, state: i16, e: f32, t: f32, collapse: bool) void {
        const T = cfg.TILE;
        if (state < 0) {
            // gone: faint corner ghosts (crumble will return; collapse won't)
            const a = if (collapse) 0.05 else 0.09 + 0.05 * @sin(t * 3.0);
            f.px(sx, sy, pal.CRUMBLE_EDGE.scale(a));
            f.px(sx + T - 1, sy, pal.CRUMBLE_EDGE.scale(a));
            f.px(sx, sy + T - 1, pal.CRUMBLE_EDGE.scale(a));
            f.px(sx + T - 1, sy + T - 1, pal.CRUMBLE_EDGE.scale(a));
            return;
        }
        var jx: i32 = 0;
        var warn: f32 = 0;
        if (state > 0) {
            warn = 1.0 - @as(f32, @floatFromInt(state)) /
                @as(f32, @floatFromInt(cfg.CRUMBLE_SHAKE));
            jx = if (@mod(state, 2) == 0) @as(i32, 1) else -1; // shake jitter
        }
        // a collapse (one-way) tile reads hotter even at rest, to warn it's a
        // commit — its edge is tinted toward the warning colour.
        const idle_warn: f32 = if (collapse) 0.35 else 0.0;
        const body = pal.CRUMBLE_BODY.lerp(pal.CRUMBLE_WARN, @max(warn, idle_warn) * 0.45).scale(1.0 + e);
        f.rect(sx + jx, sy, T, T, body);
        const ec = pal.CRUMBLE_EDGE.lerp(pal.CRUMBLE_WARN, @max(warn, idle_warn)).scale(0.55 + e + warn * 0.4);
        f.hline(sx + jx, sy, T, ec);
        f.px(sx + jx + 1, sy + 2, ec); // fissures
        f.px(sx + jx + 2, sy + 3, ec);
        f.px(sx + jx + 3, sy + 1, ec.scale(0.7));
        if (warn > 0) f.grect(sx + jx, sy, T, T, pal.CRUMBLE_WARN.scale(warn * 0.30));
    }

    /// Locked door (key-gated). Reuses the gate visual language: a filled,
    /// hatched, key-coloured construct when locked; a faint frame when open.
    fn drawDoor(self: *const Level, f: *movy.Frame, tile: Tile, sx: i32, sy: i32, t: f32) void {
        const T = cfg.TILE;
        const dc = tile.doorColor().?;
        const col = keyColorPal(dc);
        const locked = !self.keys_held[@intFromEnum(dc)];
        if (locked) {
            f.rect(sx, sy, T, T, pal.DOOR_BODY);
            f.rectOutline(sx, sy, T, T, col.scale(0.85));
            // keyhole: a bright dot + slit in the door's colour
            f.px(sx + 2, sy + 1, col);
            f.px(sx + 2, sy + 2, col.scale(0.8));
            f.grect(sx, sy, T, T, col.scale(0.18));
        } else {
            // open: faint side jambs so you can read where the door was
            const a = 0.16 + 0.05 * @sin(t * 2.5);
            f.vline(sx, sy, T, col.scale(a));
            f.vline(sx + T - 1, sy, T, col.scale(a));
        }
    }

    /// ROTO node: a wall-mounted target. Charge fills it from the bottom; once
    /// open it reads as a hot activated core. Pink = the ROTO weapon's colour.
    fn drawRotoNode(self: *const Level, f: *movy.Frame, sx: i32, sy: i32) void {
        const T = cfg.TILE;
        const c = pal.ROTO_BEAM;
        if (self.roto_open) {
            f.rect(sx, sy, T, T, c.scale(0.45));
            f.rectOutline(sx, sy, T, T, pal.WHITE.scale(0.85));
            f.px(sx + @divFloor(T, 2), sy + @divFloor(T, 2), pal.WHITE);
            f.grect(sx - 1, sy - 1, T + 2, T + 2, pal.ROTO_BEAM_GLOW.scale(0.9));
            return;
        }
        const frac = @as(f32, @floatFromInt(self.roto_charge)) /
            @as(f32, @floatFromInt(cfg.ROTO_NODE_CHARGE));
        f.rect(sx, sy, T, T, pal.DESTRUCT_BODY); // dark socket
        const fillh: i32 = @intFromFloat(frac * @as(f32, @floatFromInt(T)));
        if (fillh > 0) f.rect(sx, sy + (T - fillh), T, fillh, c.scale(0.55));
        f.rectOutline(sx, sy, T, T, c.scale(0.55 + 0.35 * frac));
        f.px(sx + @divFloor(T, 2), sy + @divFloor(T, 2), c.scale(0.6 + 0.4 * frac));
        f.grect(sx, sy, T, T, pal.ROTO_BEAM_GLOW.scale(0.2 + 0.6 * frac));
    }

    /// ROTO gate: a barrier (hatched pink construct) that opens — becomes a
    /// faint passable frame — once a node has been charged.
    fn drawRotoGate(self: *const Level, f: *movy.Frame, sx: i32, sy: i32, t: f32) void {
        const T = cfg.TILE;
        const c = pal.ROTO_BEAM;
        if (!self.roto_open) {
            f.rect(sx, sy, T, T, pal.DESTRUCT_BODY.scale(1.1));
            var i: i32 = 0; // diagonal phase-construct hatch
            while (i < T) : (i += 1) f.px(sx + i, sy + i, c.scale(0.7));
            f.rectOutline(sx, sy, T, T, c.scale(0.7));
            f.grect(sx, sy, T, T, pal.ROTO_BEAM_GLOW.scale(0.30));
        } else {
            const a = 0.16 + 0.06 * @sin(t * 2.5);
            f.vline(sx, sy, T, c.scale(a));
            f.vline(sx + T - 1, sy, T, c.scale(a));
        }
    }

    fn drawTram(f: *movy.Frame, sx: i32, sy: i32, w: i32, h: i32, t: f32) void {
        f.rect(sx, sy, w, h, pal.TRAM_BODY);
        f.rectOutline(sx, sy, w, h, pal.TRAM_EDGE.scale(0.7));
        f.hline(sx, sy, w, pal.TRAM_RAIL); // walkable ribbon top
        f.ghline(sx, sy, w, pal.TRAM_EDGE.scale(0.4));
        f.vline(sx, sy, h, pal.TRAM_RAIL.scale(0.7)); // end clamps
        f.vline(sx + w - 1, sy, h, pal.TRAM_RAIL.scale(0.7));
        // motion dashes scrolling along the underside
        const off: i32 = @intFromFloat(@mod(t * 8.0, 4.0));
        var c: i32 = 1;
        while (c < w - 1) : (c += 1) {
            if (@mod(c + off, 4) == 0) f.px(sx + c, sy + h - 1, pal.TRAM_EDGE.scale(0.8));
        }
        f.grect(sx, sy, w, h, pal.TRAM_EDGE.scale(0.10));
    }

    fn drawPhaseTram(
        f: *movy.Frame,
        sx: i32,
        sy: i32,
        w: i32,
        h: i32,
        pc: cfg.Phase,
        solid: bool,
        t: f32,
    ) void {
        _ = pc;
        if (solid) {
            f.rect(sx, sy, w, h, pal.GATE_FILL);
            var yy: i32 = 0; // diagonal phase-construct hatch
            while (yy < h) : (yy += 1) {
                var xx: i32 = 0;
                while (xx < w) : (xx += 1) {
                    if (@mod(xx + yy, 3) == 0)
                        f.px(sx + xx, sy + yy, pal.GATE_HATCH.scale(0.85));
                }
            }
            f.rectOutline(sx, sy, w, h, pal.GATE_EDGE.scale(0.85));
            f.hline(sx, sy, w, pal.GATE_EDGE); // walkable ribbon top
            f.grect(sx, sy, w, h, pal.GATE_GLOW.scale(0.30));
        } else {
            // ghost: passable now — show faint so the player can plan
            const a = 0.20 + 0.07 * @sin(t * 3.0);
            f.rectOutline(sx, sy, w, h, pal.GATE_EDGE.scale(a));
            f.px(sx, sy, pal.GATE_EDGE.scale(a * 2.2));
            f.px(sx + w - 1, sy, pal.GATE_EDGE.scale(a * 2.2));
            f.px(sx, sy + h - 1, pal.GATE_EDGE.scale(a * 2.2));
            f.px(sx + w - 1, sy + h - 1, pal.GATE_EDGE.scale(a * 2.2));
        }
    }

    fn drawCheckpoint(
        self: *const Level,
        f: *movy.Frame,
        cam: *const camera.Camera,
        t: f32,
    ) void {
        const hgt: i32 = 11;
        for (self.checkpoints[0..self.checkpoint_count]) |cp| {
            const sx = cam.sx(cp.tx * cfg.TILE + 2);
            const sy = cam.sy((cp.ty + 1) * cfg.TILE);
            if (cp.active) {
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
    }

    /// Pad hue by id, so a linked pair reads as the same colour at a glance.
    fn padColor(id: u8) pal.V3 {
        return switch (id % 6) {
            1 => pal.v3(0.40, 0.95, 1.00), // cyan
            2 => pal.v3(1.00, 0.80, 0.30), // gold
            3 => pal.v3(0.45, 1.00, 0.60), // green
            4 => pal.v3(0.80, 0.50, 1.00), // violet
            5 => pal.v3(1.00, 0.50, 0.80), // pink
            else => pal.v3(0.60, 0.85, 1.00), // pale blue
        };
    }

    /// Teleport pads: a glowing pad on the floor with a rising shimmer column.
    fn drawPads(
        self: *const Level,
        f: *movy.Frame,
        cam: *const camera.Camera,
        t: f32,
    ) void {
        const ts = @floor(t * 12.0) / 12.0;
        const T = cfg.TILE;
        for (self.pads[0..self.pad_count]) |pad| {
            const col = padColor(pad.id);
            const bx = cam.sx(pad.tx * T);
            const fy = cam.sy((pad.ty + 1) * T - 1); // pad sits on the floor line
            const cxp = bx + @divFloor(T, 2);
            const puls = 0.6 + 0.4 * @sin(ts * 3.0 + @as(f32, @floatFromInt(pad.tx)));
            // glowing pad surface + halo
            f.grect(bx - 1, fy - 2, T + 2, 4, col.scale(0.22 * puls));
            f.hline(bx, fy, T, col.scale(0.65 + 0.35 * puls));
            f.ghline(bx, fy, T, col.scale(0.45 + 0.45 * puls));
            f.px(cxp, fy, pal.WHITE.scale(0.7 + 0.3 * puls));
            // rising shimmer column (a faint portal beam over the pad)
            var yy: i32 = 1;
            while (yy <= T) : (yy += 1) {
                const fade = 1.0 - @as(f32, @floatFromInt(yy)) /
                    @as(f32, @floatFromInt(T + 1));
                const a = (0.14 + 0.10 * @sin(ts * 4.0 +
                    @as(f32, @floatFromInt(yy)) * 0.7)) * fade;
                f.px(cxp, fy - yy, col.scale(a * 1.6));
            }
        }
    }

    fn drawPortal(
        self: *const Level,
        f: *movy.Frame,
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

    /// Index of the first teleport pad whose cell the given pixel rect overlaps.
    pub fn padIndexAt(self: *const Level, px: i32, py: i32, w: i32, h: i32) ?usize {
        for (self.pads[0..self.pad_count], 0..) |pad, i| {
            const bx = pad.tx * cfg.TILE;
            const by = pad.ty * cfg.TILE;
            if (px < bx + cfg.TILE and px + w > bx and
                py < by + cfg.TILE and py + h > by) return i;
        }
        return null;
    }

    /// The first OTHER pad sharing this pad's id — its teleport partner.
    pub fn padPartner(self: *const Level, idx: usize) ?Pad {
        const id = self.pads[idx].id;
        for (self.pads[0..self.pad_count], 0..) |pad, i| {
            if (i != idx and pad.id == id) return pad;
        }
        return null;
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
        f: *movy.Frame,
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
                .seeker => {
                    drawWeaponPickup(f, sx + 1, sy + 1, t, pal.SEEKER, pal.SEEKER_GLOW, .seeker);
                    drawOrbit(f, sx + 1, sy + 1, t, pal.SEEKER, 3, 3.5, 5.0, 1, false);
                },
                .roto => {
                    drawWeaponPickup(f, sx + 1, sy + 1, t, pal.ROTO_BEAM, pal.ROTO_BEAM_GLOW, .roto);
                    // amped: two COUNTER-rotating rings + comet trails
                    drawOrbit(f, sx + 1, sy + 1, t, pal.ROTO_BEAM, 4, 4.0, 5.5, 1, true);
                    drawOrbit(f, sx + 1, sy + 1, t, pal.ROTO_BEAM, 3, 2.5, 7.0, -1, true);
                },
                .shield => {
                    // shield charge: bright pulsating 2x2 green block
                    // (R~=B green reads green in both polarity phases)
                    const puls = 0.6 + 0.4 * @sin(phase * 2.4);
                    f.grect(sx - 1, sy - 1, 5, 5, pal.SHIELD_GLOW.scale(0.45 + 0.7 * puls));
                    f.rect(sx, sy, 2, 2, pal.SHIELD.scale(0.8 + 0.4 * puls));
                    f.gpx(sx, sy, pal.SHIELD.scale(0.35));
                    drawOrbit(f, sx, sy, t, pal.SHIELD, 3, 3.5, 5.0, 1, false);
                },
                .key => {
                    // a small key glyph: a bow (ring) + shaft + tooth, in colour
                    const c = keyColorPal(p.key_color);
                    const puls = 0.7 + 0.3 * @sin(phase * 2.2);
                    const cc = c.scale(0.7 + 0.4 * puls);
                    f.px(sx, sy, cc); // bow
                    f.px(sx + 1, sy, cc);
                    f.px(sx, sy + 1, cc);
                    f.px(sx + 1, sy + 1, c.scale(puls)); // shaft
                    f.px(sx + 2, sy + 1, c.scale(puls));
                    f.px(sx + 2, sy + 2, cc); // tooth
                    f.px(sx + 1, sy, pal.WHITE.scale(0.5 * puls)); // glint
                    f.grect(sx - 1, sy - 1, 5, 5, c.scale(0.22 * puls));
                    drawOrbit(f, sx + 1, sy + 1, t, c, 3, 3.5, 5.5, 1, false);
                },
            }
        }
    }

    /// A small, very bright pulsating square weapon pickup at (cx,cy).
    fn drawWeaponPickup(
        f: *movy.Frame,
        cx: i32,
        cy: i32,
        t: f32,
        col: pal.V3,
        glow: pal.V3,
        kind: PickupKind,
    ) void {
        _ = kind;
        const puls = 0.7 + 0.3 * @sin(t * 6.0 + @as(f32, @floatFromInt(cx)));
        // tight glow + bright 3x3 square + white core
        f.grect(cx - 2, cy - 2, 5, 5, glow.scale(0.6 + 0.6 * puls));
        f.rect(cx - 1, cy - 1, 3, 3, col.scale(0.9 + 0.4 * puls));
        f.px(cx, cy, pal.WHITE);
    }

    /// Orbiting energy points around a pickup — the "rotating" flourish. `n` points
    /// circle the centre (gently breathing radius); `dir` ±1 is the spin direction;
    /// `trail` adds a dim comet tail behind each (used to amp the ROTO pickup with
    /// two counter-rotating rings). Stepped angle clock so it's a tidy 18 fps spin.
    fn drawOrbit(f: *movy.Frame, cx: i32, cy: i32, t: f32, col: pal.V3, n: i32, radius: f32, speed: f32, dir: f32, trail: bool) void {
        const ta = @floor(t * 18.0) / 18.0;
        const r = radius + 0.5 * @sin(ta * 2.2);
        var i: i32 = 0;
        while (i < n) : (i += 1) {
            const a = dir * ta * speed +
                @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, @floatFromInt(n)));
            const ox = cx + @as(i32, @intFromFloat(@cos(a) * r));
            const oy = cy + @as(i32, @intFromFloat(@sin(a) * r));
            if (trail) {
                const ax = cx + @as(i32, @intFromFloat(@cos(a - dir * 0.5) * r));
                const ay = cy + @as(i32, @intFromFloat(@sin(a - dir * 0.5) * r));
                f.gpx(ax, ay, col.scale(0.3));
            }
            f.gpx(ox, oy, col.scale(0.55));
            f.px(ox, oy, pal.WHITE.lerp(col, 0.4));
        }
    }
};
