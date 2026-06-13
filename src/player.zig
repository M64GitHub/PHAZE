//! Player: subpixel platforming physics tuned for game feel —
//! acceleration/friction running, fixed snappy jump arcs, coyote time,
//! jump buffering, pixel-stepped collision against the tile world.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const gfx = @import("gfx.zig");
const camera = @import("camera.zig");
const level = @import("level.zig");
const input = @import("input.zig");

pub const Events = struct {
    landed: f32 = 0, // impact speed px/frame; 0 = no landing this frame
    jumped: bool = false,
    died: bool = false,
};

pub const Player = struct {
    x: i32 = 0, // sub-px, hitbox top-left
    y: i32 = 0,
    vx: i32 = 0,
    vy: i32 = 0,
    on_ground: bool = false,
    coyote: u8 = 0,
    facing: i32 = 1,
    run_anim: f32 = 0,
    invuln: u32 = 0,
    phase: cfg.Phase = .blue,

    pub fn spawnAt(self: *Player, px_x: i32, px_y: i32) void {
        self.* = .{
            .x = px_x * cfg.SUB,
            .y = px_y * cfg.SUB,
        };
    }

    pub inline fn pxX(self: *const Player) i32 {
        return @divFloor(self.x, cfg.SUB);
    }
    pub inline fn pxY(self: *const Player) i32 {
        return @divFloor(self.y, cfg.SUB);
    }
    pub inline fn centerX(self: *const Player) i32 {
        return self.pxX() + cfg.P_W / 2;
    }
    pub inline fn centerY(self: *const Player) i32 {
        return self.pxY() + cfg.P_H / 2;
    }
    pub inline fn feetY(self: *const Player) i32 {
        return self.pxY() + cfg.P_H - 1;
    }

    pub fn update(
        self: *Player,
        in: *input.Input,
        lvl: *const level.Level,
        rooted: bool,
    ) Events {
        var ev = Events{};

        // ---- horizontal control (rooted = planted ROTO beam: no L/R move,
        // no jump; L/R are repurposed to aim the beam by the caller)
        const accel: i32 = if (self.on_ground) cfg.P_ACCEL else cfg.P_AIR_ACCEL;
        const l = in.leftHeld() and !rooted;
        const r = in.rightHeld() and !rooted;
        if (l and !r) {
            self.vx -= accel;
            self.facing = -1;
        } else if (r and !l) {
            self.vx += accel;
            self.facing = 1;
        } else if (self.on_ground) {
            self.vx = @divTrunc(self.vx * cfg.P_FRICTION_NUM, 256);
            if (@abs(self.vx) < 10) self.vx = 0;
        } else {
            self.vx = @divTrunc(self.vx * cfg.P_AIR_DRAG_NUM, 256);
        }
        self.vx = std.math.clamp(self.vx, -cfg.P_MAX_RUN, cfg.P_MAX_RUN);

        // ---- gravity
        self.vy += if (self.vy < 0) cfg.P_GRAV_UP else cfg.P_GRAV_DOWN;
        self.vy = @min(self.vy, cfg.P_MAX_FALL);

        // ---- coyote + jump
        if (self.on_ground) {
            self.coyote = cfg.COYOTE_FRAMES;
        } else {
            self.coyote -|= 1;
        }
        if (!rooted and in.jump_buf > 0 and (self.on_ground or self.coyote > 0)) {
            self.vy = cfg.P_JUMP_V;
            self.on_ground = false;
            self.coyote = 0;
            in.jump_buf = 0;
            ev.jumped = true;
        }

        // ---- move X, pixel-stepped
        {
            const old_px = self.pxX();
            self.x += self.vx;
            const new_px = self.pxX();
            if (new_px != old_px) {
                const dir: i32 = if (new_px > old_px) 1 else -1;
                var cur = old_px;
                var blocked = false;
                while (cur != new_px) {
                    const nxt = cur + dir;
                    if (lvl.rectHitsBody(nxt, self.pxY(), cfg.P_W, cfg.P_H)) {
                        blocked = true;
                        break;
                    }
                    cur = nxt;
                }
                if (blocked) {
                    self.x = if (dir > 0)
                        cur * cfg.SUB + (cfg.SUB - 1)
                    else
                        cur * cfg.SUB;
                    self.vx = 0;
                }
            }
        }

        // ---- move Y, pixel-stepped (platforms land from above only)
        {
            const old_py = self.pxY();
            self.y += self.vy;
            const new_py = self.pxY();
            if (new_py != old_py) {
                const dir: i32 = if (new_py > old_py) 1 else -1;
                var cur = old_py;
                var blocked = false;
                while (cur != new_py) {
                    const nxt = cur + dir;
                    if (lvl.rectHitsBody(self.pxX(), nxt, cfg.P_W, cfg.P_H)) {
                        blocked = true;
                        break;
                    }
                    if (dir > 0) {
                        const feet = nxt + cfg.P_H - 1;
                        if (@mod(feet, cfg.TILE) == 0 and
                            self.platformUnderFeet(lvl, feet))
                        {
                            blocked = true;
                            break;
                        }
                    }
                    cur = nxt;
                }
                if (blocked) {
                    if (dir > 0) {
                        if (!self.on_ground) {
                            ev.landed = @as(f32, @floatFromInt(self.vy)) /
                                @as(f32, @floatFromInt(cfg.SUB));
                        }
                        self.on_ground = true;
                    }
                    self.vy = 0;
                    self.y = cur * cfg.SUB;
                }
            }
        }

        // ---- still supported?
        if (self.on_ground and !self.supported(lvl)) {
            self.on_ground = false;
        }

        // ---- hazards & pit
        if (lvl.rectHitsHazard(self.pxX(), self.pxY(), cfg.P_W, cfg.P_H)) {
            ev.died = true;
        }
        if (self.pxY() > lvl.h * cfg.TILE + 12) {
            ev.died = true;
        }

        // ---- anim bookkeeping
        if (self.on_ground) {
            self.run_anim += @abs(@as(f32, @floatFromInt(self.vx))) /
                @as(f32, @floatFromInt(cfg.SUB)) * 0.55;
        }
        self.invuln -|= 1;

        return ev;
    }

    fn platformUnderFeet(
        self: *const Player,
        lvl: *const level.Level,
        feet_row: i32,
    ) bool {
        const ty = @divFloor(feet_row, cfg.TILE);
        var tx = @divFloor(self.pxX(), cfg.TILE);
        const tx1 = @divFloor(self.pxX() + cfg.P_W - 1, cfg.TILE);
        while (tx <= tx1) : (tx += 1) {
            if (lvl.tileAt(tx, ty) == .platform) return true;
        }
        return false;
    }

    fn supported(self: *const Player, lvl: *const level.Level) bool {
        const below = self.pxY() + cfg.P_H; // pixel row below feet
        const ty = @divFloor(below, cfg.TILE);
        const top_aligned = @mod(below, cfg.TILE) == 0;
        var tx = @divFloor(self.pxX(), cfg.TILE);
        const tx1 = @divFloor(self.pxX() + cfg.P_W - 1, cfg.TILE);
        while (tx <= tx1) : (tx += 1) {
            if (lvl.solidTile(tx, ty)) return true;
            if (lvl.tileAt(tx, ty) == .platform and top_aligned) return true;
        }
        return false;
    }

    pub fn render(
        self: *const Player,
        f: *gfx.Frame,
        cam: *const camera.Camera,
        god: bool,
    ) void {
        const sx = cam.sx(self.pxX());
        const sy = cam.sy(self.pxY());

        // invulnerability blink (still faintly visible)
        const blink = self.invuln > 0 and (self.invuln / 4) % 2 == 1;
        const dim: f32 = if (blink) 0.35 else 1.0;

        const spd = @abs(@as(f32, @floatFromInt(self.vx))) /
            @as(f32, @floatFromInt(cfg.SUB));

        // light trail into the persistent glow buffer
        f.grect(
            sx,
            sy,
            cfg.P_W,
            cfg.P_H,
            pal.PLAYER_TRAIL.scale((0.40 + spd * 0.45) * dim),
        );
        if (god) f.grect(sx - 1, sy - 1, 6, 10, pal.WHITE.scale(0.05));

        // SENTRY MECH — a blocky robot in a 4px-wide body (sx..sx+3) with
        // 1px shoulder/limb overhang. Hitbox stays 4x8; overhang is cosmetic.
        const body = pal.PLAYER_BODY.scale(dim);
        const dark = pal.PLAYER_DARK.scale(dim);
        const core = pal.PLAYER_CORE.scale(dim);
        const right = self.facing > 0;

        // antenna / sensor light (blinks), leaning the way we face
        const ant_x = sx + (if (right) @as(i32, 2) else 1);
        const sensor = (self.run_anim / 1.0);
        const blinkon = @mod(@as(i32, @intFromFloat(sensor)), 6) < 3;
        f.px(ant_x, sy - 1, if (blinkon) core else dark);

        // head: a 2px helmet, dark "jaw" pixel on the back side
        f.px(sx + 1, sy, body.scale(1.15));
        f.px(sx + 2, sy, body.scale(1.15));
        // visor band: bright eye on the facing side, dim on the other
        f.px(sx + 1, sy + 1, if (right) dark else core);
        f.px(sx + 2, sy + 1, if (right) core else dark);

        // shoulders: pads overhang the body for a mech silhouette
        f.px(sx - 1, sy + 2, dark);
        f.px(sx + 4, sy + 2, dark);
        f.rect(sx, sy + 2, 4, 1, body.scale(1.05));

        // torso with a glowing reactor core down the middle
        f.rect(sx, sy + 3, 4, 3, body);
        f.vline(sx, sy + 3, 3, dark); // left plating shade
        f.px(sx + 1, sy + 3, core);
        f.px(sx + 2, sy + 3, core);
        f.px(sx + 1, sy + 4, core.scale(0.8));
        f.px(sx + 2, sy + 4, core.scale(0.8));
        f.grect(sx + 1, sy + 3, 2, 2, pal.PLAYER_BODY.scale(0.5 * dim));

        // legs: mechanical pistons, animated
        if (!self.on_ground) {
            if (self.vy < 0) {
                // thrusting up: legs tucked, jets below
                f.px(sx + 1, sy + 6, dark);
                f.px(sx + 2, sy + 6, dark);
                f.px(sx + 1, sy + 7, body);
                f.px(sx + 2, sy + 7, body);
                f.gpx(sx + 1, sy + 8, core.scale(0.5));
                f.gpx(sx + 2, sy + 8, core.scale(0.5));
            } else {
                // falling: legs braced wide
                f.px(sx, sy + 6, body);
                f.px(sx + 3, sy + 6, body);
                f.px(sx - 1, sy + 7, dark);
                f.px(sx + 4, sy + 7, dark);
                f.px(sx, sy + 7, body);
                f.px(sx + 3, sy + 7, body);
            }
        } else if (spd > 0.15) {
            // striding: 2-frame piston gait with planted feet
            const phase = @mod(@as(i32, @intFromFloat(self.run_anim)), 2);
            if (phase == 0) {
                f.vline(sx, sy + 6, 2, body);
                f.vline(sx + 3, sy + 6, 2, dark);
                f.px(sx - 1, sy + 7, body); // front foot
            } else {
                f.vline(sx, sy + 6, 2, dark);
                f.vline(sx + 3, sy + 6, 2, body);
                f.px(sx + 4, sy + 7, body); // front foot
            }
        } else {
            // idle stance: two planted legs + small feet
            f.vline(sx, sy + 6, 2, body);
            f.vline(sx + 3, sy + 6, 2, body);
            f.px(sx, sy + 6, dark);
            f.px(sx + 3, sy + 6, dark);
        }
    }
};
