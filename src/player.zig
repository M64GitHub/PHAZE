//! Player: subpixel platforming physics tuned for game feel —
//! acceleration/friction running, fixed snappy jump arcs, coyote time,
//! jump buffering, pixel-stepped collision against the tile world.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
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

        // ---- conveyor: a shove while grounded on a belt tile
        if (self.on_ground) {
            const cd = lvl.conveyorDirUnderFeet(self.pxX(), self.pxY());
            if (cd != 0) self.carryBy(cd * cfg.CONV_PUSH, 0, lvl);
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

    /// Move the player by a sub-px delta (a moving platform carrying a rider,
    /// or a conveyor shove), undoing the step if it would embed in geometry.
    pub fn carryBy(self: *Player, dx: i32, dy: i32, lvl: *const level.Level) void {
        if (dx != 0) {
            self.x += dx;
            if (lvl.rectHitsBody(self.pxX(), self.pxY(), cfg.P_W, cfg.P_H))
                self.x -= dx;
        }
        if (dy != 0) {
            self.y += dy;
            if (lvl.rectHitsBody(self.pxX(), self.pxY(), cfg.P_W, cfg.P_H))
                self.y -= dy;
        }
    }

    /// Ride mover `i`, which has just moved. A lift sets its rider exactly on the deck: with
    /// only its own step added, gravity pulls the rider in a little between two steps, and a
    /// fast lift lost everybody who stood still. A shoulder under a ledge is pushed aside.
    pub fn rideOn(self: *Player, i: usize, lvl: *const level.Level) void {
        const m = &lvl.movers[i];
        if (m.dy == 0) return self.carryBy(m.vx, m.vy, lvl);
        const y = m.pxY() - cfg.P_H;
        const x = self.pxX();
        for ([_]i32{ 0, -1, 1, -2, 2, -3, 3 }) |off| {
            if (lvl.rectHitsBodyBut(x + off, y, cfg.P_W, cfg.P_H, i)) continue;
            if (off != 0) self.x = (x + off) * cfg.SUB;
            self.y = y * cfg.SUB;
            break;
        }
        // sideways only now: still inside the deck, every step to the side would be blocked
        self.carryBy(m.vx, 0, lvl);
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
        // riding a moving platform also counts as supported
        if (lvl.moverRiderIndex(self.pxX(), self.pxY()) != null) return true;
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
        f: *movy.Frame,
        cam: *const camera.Camera,
        god: bool,
        t: f32,
    ) void {
        if (cfg.player_classic) {
            self.renderClassic(f, cam, god);
            return;
        }

        const sx = cam.sx(self.pxX());
        const sy = cam.sy(self.pxY());

        // invulnerability blink (still faintly visible)
        const blink = self.invuln > 0 and (self.invuln / 4) % 2 == 1;
        const dim: f32 = if (blink) 0.35 else 1.0;

        const spd = @abs(@as(f32, @floatFromInt(self.vx))) /
            @as(f32, @floatFromInt(cfg.SUB));

        const right = self.facing > 0;
        const bodyc = pal.PLAYER_BODY.scale(dim);
        const dark = pal.PLAYER_DARK.scale(dim);
        const core = pal.PLAYER_CORE.scale(dim);

        // ---- soft glow halo: a blurred bloom hugging the figure. This is the
        // "antialiasing" — the hostiles read as smooth for exactly this reason.
        // It trails a little while moving and settles into a stable aura when
        // still. A dimmer velocity trail rides behind it.
        f.grect(sx - 1, sy - 2, 6, 11, pal.PLAYER_GLOW.scale((0.42 + spd * 0.12) * dim));
        f.grect(sx, sy, cfg.P_W, cfg.P_H, pal.PLAYER_TRAIL.scale((0.28 + spd * 0.45) * dim));
        if (god) f.grect(sx - 1, sy - 2, 6, 11, pal.WHITE.scale(0.05));

        // HUMANOID — head, neck, torso, legs. Head is the SAME width as the
        // body (4px); it reads distinct via a narrow neck pinch and a bright
        // animated VISOR, not by shrinking. No arm — facing is shown by the
        // visor "eye" leaning forward. Detail is carried by the glow + motion.
        const moving = self.on_ground and spd > 0.25;
        const step = @mod(@as(i32, @intFromFloat(@floor(self.run_anim / 4.0))), 2);

        const edge = bodyc.lerp(dark, 0.45); // side columns -> rounded volume

        // ---- HEAD: dim crown, bright VISOR band. Column shading throughout
        // gives left-right volume and fights the horizontal scanline banding.
        f.hline(sx, sy - 1, 4, edge.scale(0.8)); // rounded crown
        const vis = 0.6 + 0.4 * @sin(t * 4.5);
        const visc = bodyc.lerp(core, 0.35);
        f.px(sx, sy, edge);
        f.px(sx + 1, sy, visc);
        f.px(sx + 2, sy, visc);
        f.px(sx + 3, sy, edge);
        // bright "eye" pair on the facing side, with a glow bloom
        const ex = if (right) sx + 2 else sx;
        const eyec = core.scale(0.72 + 0.28 * vis);
        f.px(ex, sy, eyec);
        f.px(ex + 1, sy, eyec);
        f.gpx(ex, sy, pal.PLAYER_CORE.scale(vis * 0.55 * dim));
        f.gpx(ex + 1, sy, pal.PLAYER_CORE.scale(vis * 0.55 * dim));
        // neck (2px, recessed) so the head sits on shoulders
        f.px(sx + 1, sy + 1, dark);
        f.px(sx + 2, sy + 1, dark);

        // ---- TORSO: vertical volume shading (bright core columns, dark sides)
        // + a pulsing chest glint, dark waist.
        f.vline(sx, sy + 2, 3, edge);
        f.vline(sx + 1, sy + 2, 3, bodyc);
        f.vline(sx + 2, sy + 2, 3, bodyc);
        f.vline(sx + 3, sy + 2, 3, edge);
        f.hline(sx, sy + 5, 4, dark); // waist
        const cpulse = 0.5 + 0.5 * @sin(t * 3.0);
        const ccx = sx + (if (right) @as(i32, 2) else 1);
        f.px(ccx, sy + 3, core.scale(0.45 + 0.55 * cpulse));
        f.gpx(ccx, sy + 3, pal.PLAYER_CORE.scale(0.22 * cpulse * dim));

        // ---- LEGS: 2-frame run cycle moving, planted stance idle, tucked airborne.
        if (!self.on_ground) {
            f.px(sx + 1, sy + 6, bodyc);
            f.px(sx + 2, sy + 6, bodyc);
            f.px(sx + 1, sy + 7, dark);
            f.px(sx + 2, sy + 7, dark);
        } else if (moving) {
            if (step == 0) {
                f.px(sx, sy + 6, bodyc); // planted left leg
                f.px(sx, sy + 7, dark);
                f.px(sx + 2, sy + 6, bodyc); // right leg swinging toward center
            } else {
                f.px(sx + 3, sy + 6, bodyc); // planted right leg
                f.px(sx + 3, sy + 7, dark);
                f.px(sx + 1, sy + 6, bodyc); // left leg swinging toward center
            }
        } else {
            f.px(sx, sy + 6, bodyc); // idle: both legs down
            f.px(sx, sy + 7, dark);
            f.px(sx + 3, sy + 6, bodyc);
            f.px(sx + 3, sy + 7, dark);
        }
    }

    /// Original v0.1.0 sprite — a 2px head, torso with a back-edge shadow +
    /// energy core line, tuck/spread jump legs and a 2-frame run cycle.
    /// Selectable with `--classic` / `--player original`.
    fn renderClassic(
        self: *const Player,
        f: *movy.Frame,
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

        const body = pal.PLAYER_BODY.scale(dim);
        const dark = pal.PLAYER_DARK.scale(dim);
        const core = pal.PLAYER_CORE.scale(dim);

        // head
        f.rect(sx + 1, sy, 2, 2, body.scale(1.1));
        f.px(sx + (if (self.facing > 0) @as(i32, 2) else 1), sy + 1, core);

        // torso with energy core line
        f.rect(sx, sy + 2, 4, 4, body);
        f.vline(sx + (if (self.facing > 0) @as(i32, 0) else 3), sy + 2, 4, dark);
        f.vline(
            sx + (if (self.facing > 0) @as(i32, 2) else 1),
            sy + 2,
            3,
            core.scale(0.85),
        );

        // legs
        if (!self.on_ground) {
            if (self.vy < 0) {
                // rising: legs tucked
                f.px(sx + 1, sy + 6, dark);
                f.px(sx + 2, sy + 6, dark);
                f.px(sx + 1, sy + 7, body);
                f.px(sx + 2, sy + 7, body);
            } else {
                // falling: legs spread
                f.px(sx, sy + 6, dark);
                f.px(sx + 3, sy + 6, dark);
                f.px(sx, sy + 7, body);
                f.px(sx + 3, sy + 7, body);
            }
        } else if (spd > 0.15) {
            const phase = @mod(@as(i32, @intFromFloat(self.run_anim)), 2);
            if (phase == 0) {
                f.vline(sx, sy + 6, 2, body);
                f.vline(sx + 3, sy + 6, 2, body);
            } else {
                f.vline(sx + 1, sy + 6, 2, body);
                f.vline(sx + 2, sy + 6, 2, body);
            }
        } else {
            f.vline(sx + 1, sy + 6, 2, body);
            f.vline(sx + 2, sy + 6, 2, body);
        }
    }
};
