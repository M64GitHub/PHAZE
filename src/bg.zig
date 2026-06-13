//! Parallax background: gradient sky, drifting data motes,
//! silhouette towers, wire-grid horizon floor.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const gfx = @import("gfx.zig");

const HORIZON_Y: i32 = 46; // screen px

inline fn hash(n: u32) u32 {
    var x = n;
    x ^= x >> 16;
    x *%= 0x7feb352d;
    x ^= x >> 15;
    x *%= 0x846ca68b;
    x ^= x >> 16;
    return x;
}

inline fn hashf(n: u32) f32 {
    return @as(f32, @floatFromInt(hash(n) & 0xffff)) / 65535.0;
}

pub fn draw(f: *gfx.Frame, cam_x: f32, t: f32, firewall: bool) void {
    // ---- sky gradient (covers whole frame; everything draws over it)
    // breathing is time-stepped so unchanged frames stay byte-identical
    // for the dirty-row output path
    const tq = @floor(t * 2.0) / 2.0;
    const breath = 0.85 + 0.15 * @sin(tq * 0.23);
    var y: i32 = 0;
    while (y < f.h) : (y += 1) {
        const ty = @as(f32, @floatFromInt(y)) /
            @as(f32, @floatFromInt(f.h - 1));
        f.hline(0, y, f.w, pal.BG_TOP.lerp(pal.BG_BOT, ty * ty).scale(breath));
    }

    // ---- FIREWALL: slow vertical scan bars sweeping across (data wall)
    if (firewall) {
        const tb = @floor(t * 6.0) / 6.0;
        var b: u32 = 0;
        while (b < 5) : (b += 1) {
            const fb = @as(f32, @floatFromInt(b));
            const span = @as(f32, @floatFromInt(cfg.view_w + 40));
            var bx = @mod(fb * 47.0 + tb * 7.0, span) - 20.0;
            _ = &bx;
            const ix: i32 = @intFromFloat(bx);
            f.gvline(ix, 0, f.h, pal.GATE_GLOW.scale(0.10));
            f.vline(ix, 0, f.h, pal.GATE_GLOW.scale(0.18));
        }
    }

    // ---- drifting data motes (parallax 0.25)
    var i: u32 = 0;
    while (i < 42) : (i += 1) {
        const fi = @as(f32, @floatFromInt(i));
        const speed = 0.15 + hashf(i * 7 + 1) * 0.35;
        const span = @as(f32, @floatFromInt(cfg.view_w + 20));
        var mx = hashf(i * 3) * span + t * speed * 8.0 - cam_x * 0.25;
        mx = @mod(mx, span) - 10.0;
        const my = 5.0 + hashf(i * 5 + 2) * 38.0 + @sin(t * 0.4 + fi) * 1.5;
        const b = 0.25 + 0.6 * hashf(i * 11 + 3);
        f.gpx(
            @intFromFloat(mx),
            @intFromFloat(my),
            pal.MOTE.scale(b * 0.16),
        );
    }

    // ---- silhouette towers (parallax 0.5)
    var k: u32 = 0;
    while (k < 24) : (k += 1) {
        const wx = @as(f32, @floatFromInt(k)) * 64.0 +
            hashf(k * 13 + 5) * 40.0;
        const sx = @as(i32, @intFromFloat(wx - cam_x * 0.5));
        const tw = 8 + @as(i32, @intCast(hash(k * 17 + 7) % 12));
        if (sx + tw < 0 or sx > f.w) continue;
        const th = 10 + @as(i32, @intCast(hash(k * 23 + 11) % 28));
        const top = HORIZON_Y - th;
        f.rect(sx, top, tw, th, pal.TOWER);
        f.hline(sx, top, tw, pal.TOWER_EDGE);
        f.vline(sx, top, th, pal.TOWER_EDGE.scale(0.6));
        f.vline(sx + tw - 1, top, th, pal.TOWER_EDGE.scale(0.6));
        // sparse lit windows
        var wy: i32 = top + 2;
        while (wy < HORIZON_Y - 2) : (wy += 3) {
            var wx2: i32 = sx + 2;
            while (wx2 < sx + tw - 2) : (wx2 += 3) {
                const hsh = hash(@as(u32, @intCast(wx2 + wy * 977)) +
                    k * 131);
                if (hsh % 13 == 0) {
                    const tb = @floor(t * 4.0) / 4.0; // stepped blink
                    const blink = 0.5 + 0.5 *
                        @sin(tb * 0.8 + @as(f32, @floatFromInt(hsh % 7)));
                    f.px(wx2, wy, pal.MOTE.scale(0.5 + 0.5 * blink));
                }
            }
        }
    }

    // ---- wire-grid floor below horizon (parallax 0.7 on verticals)
    f.hline(0, HORIZON_Y, f.w, pal.GRID_LINE);
    f.ghline(0, HORIZON_Y, f.w, pal.GRID_LINE.scale(0.25));

    // horizontal perspective lines, spacing grows
    const rows = [_]i32{ 2, 5, 9, 14, 20, 27 };
    for (rows, 0..) |dy, ri| {
        const fade = 1.0 - @as(f32, @floatFromInt(ri)) * 0.13;
        f.hline(0, HORIZON_Y + dy, f.w, pal.GRID_LINE_FAR.scale(fade));
    }

    // vertical lines marching with parallax
    const spacing: f32 = 14.0;
    const off = @mod(-cam_x * 0.7, spacing);
    var vx: f32 = off - spacing;
    while (vx < @as(f32, @floatFromInt(f.w)) + spacing) : (vx += spacing) {
        const ix: i32 = @intFromFloat(vx);
        f.vline(ix, HORIZON_Y + 1, f.h - HORIZON_Y - 1, pal.GRID_LINE_FAR);
    }
}
