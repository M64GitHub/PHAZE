//! Fx: visual ripple rings + hitstop counter + grading triggers.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const gfx = @import("gfx.zig");
const camera = @import("camera.zig");

const Ring = struct {
    x: f32, // world px
    y: f32,
    r: f32 = 0,
    speed: f32,
    life: f32,
    max: f32,
    col: pal.V3,
};

pub const Fx = struct {
    rings: [32]Ring = undefined,
    ring_count: usize = 0,
    hitstop: u32 = 0,

    pub fn init() Fx {
        return .{};
    }

    pub fn addRing(
        self: *Fx,
        x: f32,
        y: f32,
        col: pal.V3,
        speed: f32,
        life: f32,
    ) void {
        if (self.ring_count >= self.rings.len) return;
        self.rings[self.ring_count] = .{
            .x = x,
            .y = y,
            .speed = speed,
            .life = life,
            .max = life,
            .col = col,
        };
        self.ring_count += 1;
    }

    pub fn stop(self: *Fx, frames: u32) void {
        self.hitstop = @max(self.hitstop, frames);
    }

    pub fn update(self: *Fx) void {
        var i: usize = 0;
        while (i < self.ring_count) {
            var rg = &self.rings[i];
            rg.r += rg.speed;
            rg.life -= 1;
            if (rg.life <= 0) {
                self.ring_count -= 1;
                self.rings[i] = self.rings[self.ring_count];
            } else {
                i += 1;
            }
        }
    }

    pub fn draw(self: *Fx, f: *gfx.Frame, cam: *const camera.Camera) void {
        for (self.rings[0..self.ring_count]) |rg| {
            const a = rg.life / rg.max;
            const sx = rg.x - cam.x + @as(f32, @floatFromInt(cam.shake_x));
            const sy = rg.y - cam.y +
                @as(f32, @floatFromInt(cam.shake_y + cfg.HUD_H));
            f.gring(sx, sy, rg.r, rg.col.scale(a * a));
        }
    }
};
