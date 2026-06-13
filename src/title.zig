//! Title: "S.M.B." in big light-blocks. The letters assemble from
//! scattered data particles (reverse derez), then shimmer with a
//! periodic energy sweep. Drawn over the living game world.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const gfx = @import("gfx.zig");

const ROWS = 7;
const COLS = 5;
const CELL: i32 = 3;

const S = [ROWS][COLS]u1{
    .{ 0, 1, 1, 1, 1 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 0, 0, 0, 0 },
    .{ 0, 1, 1, 1, 0 },
    .{ 0, 0, 0, 0, 1 },
    .{ 0, 0, 0, 0, 1 },
    .{ 1, 1, 1, 1, 0 },
};

const M = [ROWS][COLS]u1{
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 1, 0, 1, 1 },
    .{ 1, 0, 1, 0, 1 },
    .{ 1, 0, 1, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
};

const B = [ROWS][COLS]u1{
    .{ 1, 1, 1, 1, 0 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 1, 1, 1, 0 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 1, 1, 1, 0 },
};

const LETTER_W: i32 = COLS * CELL; // 15
const LETTER_H: i32 = ROWS * CELL; // 21
const DOT: i32 = 3;
const GAP: i32 = 6;
const TOTAL_W: i32 = LETTER_W * 3 + GAP * 4 + DOT * 2; // 69
const ORIGIN_Y: i32 = 13;

const Target = struct { x: i32, y: i32 };

/// All block positions of the logo, in render order.
fn targets(buf: []Target) usize {
    var n: usize = 0;
    var x = @divTrunc(cfg.view_w - TOTAL_W, 2);
    const letters = [_]*const [ROWS][COLS]u1{ &S, &M, &B };
    for (letters, 0..) |lt, li| {
        for (0..ROWS) |r| {
            for (0..COLS) |c| {
                if (lt[r][c] == 1) {
                    buf[n] = .{
                        .x = x + @as(i32, @intCast(c)) * CELL,
                        .y = ORIGIN_Y + @as(i32, @intCast(r)) * CELL,
                    };
                    n += 1;
                }
            }
        }
        x += LETTER_W + GAP;
        if (li < 2) {
            // baseline dot
            buf[n] = .{ .x = x, .y = ORIGIN_Y + LETTER_H - DOT };
            n += 1;
            x += DOT + GAP;
        }
    }
    return n;
}

inline fn hash(n: u32) u32 {
    var v = n;
    v ^= v >> 16;
    v *%= 0x7feb352d;
    v ^= v >> 15;
    v *%= 0x846ca68b;
    v ^= v >> 16;
    return v;
}

inline fn smooth(t: f32) f32 {
    const c = std.math.clamp(t, 0.0, 1.0);
    return c * c * (3.0 - 2.0 * c);
}

pub fn render(f: *gfx.Frame, t_frames: u32) void {
    var buf: [128]Target = undefined;
    const n = targets(&buf);
    const tf = @as(f32, @floatFromInt(t_frames));

    for (buf[0..n], 0..) |tg, i| {
        const iu: u32 = @intCast(i);
        // staggered convergence
        const start = @as(f32, @floatFromInt(hash(iu * 7 + 3) % 40));
        const p = smooth((tf - start) / 75.0);

        if (p < 1.0) {
            // flying in from scattered positions
            const sx = @as(f32, @floatFromInt(hash(iu * 13 + 1) %
                @as(u32, @intCast(cfg.view_w))));
            const sy = @as(f32, @floatFromInt(hash(iu * 29 + 5) %
                @as(u32, @intCast(cfg.VIEW_H))));
            const cx = sx + (@as(f32, @floatFromInt(tg.x)) - sx) * p;
            const cy = sy + (@as(f32, @floatFromInt(tg.y)) - sy) * p;
            const ix: i32 = @intFromFloat(cx);
            const iy: i32 = @intFromFloat(cy);
            f.rect(ix, iy, 2, 2, pal.RIBBON.scale(0.45 + 0.5 * p));
            f.gpx(ix, iy, pal.RIBBON_GLOW.scale(0.8));
        } else {
            // assembled block with energy sweep
            const sweep_x = @mod(tf * 1.1, 260.0) - 60.0;
            const dx = @abs(@as(f32, @floatFromInt(tg.x)) - sweep_x);
            const hot = @max(0.0, 1.0 - dx / 14.0);
            const base = 0.55 + 0.07 *
                @sin(tf * 0.05 + @as(f32, @floatFromInt(tg.x)) * 0.08);
            const b = base + hot * 0.45;
            f.rect(tg.x, tg.y, CELL, CELL, pal.RIBBON.scale(b));
            // subtle depth: darker bottom row of each cell
            f.hline(
                tg.x,
                tg.y + CELL - 1,
                CELL,
                pal.RIBBON.scale(b * 0.72),
            );
            f.grect(
                tg.x,
                tg.y,
                CELL,
                CELL,
                pal.RIBBON_GLOW.scale(0.10 + hot * 0.55),
            );
        }
    }
}

/// True once the logo has fully assembled (for showing the menu text).
pub fn assembled(t_frames: u32) bool {
    return t_frames > 120;
}
