//! Title: "PHAZE" in big light-blocks. The letters assemble from
//! scattered data particles (reverse derez), then shimmer with a
//! periodic energy sweep. Drawn over the living game world.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");

const ROWS = 7;
const COLS = 5;
const CELL: i32 = 3;

const P = [ROWS][COLS]u1{
    .{ 1, 1, 1, 1, 0 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 1, 1, 1, 0 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 0, 0, 0, 0 },
};

const H = [ROWS][COLS]u1{
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 1, 1, 1, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
};

const A = [ROWS][COLS]u1{
    .{ 0, 1, 1, 1, 0 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 1, 1, 1, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
    .{ 1, 0, 0, 0, 1 },
};

const Z = [ROWS][COLS]u1{
    .{ 1, 1, 1, 1, 1 },
    .{ 0, 0, 0, 0, 1 },
    .{ 0, 0, 0, 1, 0 },
    .{ 0, 0, 1, 0, 0 },
    .{ 0, 1, 0, 0, 0 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 1, 1, 1, 1 },
};

const E = [ROWS][COLS]u1{
    .{ 1, 1, 1, 1, 1 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 1, 1, 1, 0 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 0, 0, 0, 0 },
    .{ 1, 1, 1, 1, 1 },
};

const LETTER_W: i32 = COLS * CELL; // 15
const LETTER_H: i32 = ROWS * CELL; // 21
const GAP: i32 = 6;
const TOTAL_W: i32 = LETTER_W * 5 + GAP * 4; // 99
const ORIGIN_Y: i32 = 13;

const Target = struct { x: i32, y: i32 };

/// All block positions of the logo, in render order.
fn targets(buf: []Target) usize {
    var n: usize = 0;
    var x = @divTrunc(cfg.view_w - TOTAL_W, 2);
    const letters = [_]*const [ROWS][COLS]u1{ &P, &H, &A, &Z, &E };
    for (letters) |lt| {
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

// the polarity-flip tint the scanline flushes each letter toward (PHAZE!)
const PHASE_TINT = pal.v3(1.00, 0.78, 0.35);
const BOOT: f32 = 118.0; // frame the logo "powers on" (assembly complete)

pub fn render(f: *movy.Frame, t_frames: u32) void {
    var buf: [128]Target = undefined;
    const n = targets(&buf);
    const tf = @as(f32, @floatFromInt(t_frames));
    const cx: i32 = @divTrunc(cfg.view_w, 2);
    const cyl: i32 = ORIGIN_Y + @divTrunc(LETTER_H, 2);

    // ---- power-on: a screen flash + expanding shockwave rings at boot ----
    if (tf >= BOOT and tf < BOOT + 50.0) {
        const bt = tf - BOOT;
        const fl = @max(0.0, 0.65 * (1.0 - bt / 14.0));
        if (fl > f.flash) {
            f.flash = fl;
            f.flash_col = pal.RIBBON;
        }
        const ra = @max(0.0, 1.0 - bt / 50.0);
        f.gring(@floatFromInt(cx), @floatFromInt(cyl), bt * 2.8, pal.RIBBON_GLOW.scale(1.3 * ra));
        f.gring(@floatFromInt(cx), @floatFromInt(cyl), bt * 1.7, pal.RIBBON_GLOW.scale(0.8 * ra));
    }

    // a bold scanline racing left -> right across the assembled glyphs
    const sweep_x = @mod(tf * 1.7, 230.0) - 45.0;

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
            const cxp = sx + (@as(f32, @floatFromInt(tg.x)) - sx) * p;
            const cyp = sy + (@as(f32, @floatFromInt(tg.y)) - sy) * p;
            f.rect(@intFromFloat(cxp), @intFromFloat(cyp), 2, 2, pal.RIBBON.scale(0.45 + 0.5 * p));
            f.gpx(@intFromFloat(cxp), @intFromFloat(cyp), pal.RIBBON_GLOW.scale(0.8));
        } else {
            // assembled: a white-hot scanline races across, trailing a gold
            // "phase flush" that fades back to cyan behind it (PHAZE = flip)
            const d = @as(f32, @floatFromInt(tg.x)) - sweep_x; // + ahead, - behind
            const hot = @max(0.0, 1.0 - @abs(d) / 12.0);
            const trail = if (d < 0.0) @max(0.0, 1.0 - (-d) / 42.0) else 0.0;
            const base = 0.80 + 0.08 *
                @sin(tf * 0.05 + @as(f32, @floatFromInt(tg.x)) * 0.08);
            const col = pal.RIBBON.lerp(PHASE_TINT, trail * 0.85);
            f.rect(tg.x, tg.y, CELL, CELL, col.scale(base + hot * 0.55));
            if (hot > 0.80) f.rect(tg.x, tg.y, CELL, CELL, pal.WHITE.scale(0.90));
            f.grect(tg.x, tg.y, CELL, CELL, pal.RIBBON_GLOW.scale(0.16 + hot * 0.55 + trail * 0.25));
        }
    }

    // a glowing rule that draws outward under the logo once it powers on
    if (tf > BOOT) {
        const grow = smooth((tf - BOOT) / 26.0);
        const half: i32 = @intFromFloat(@as(f32, @floatFromInt(@divTrunc(TOTAL_W, 2) + 6)) * grow);
        if (half > 0) {
            const uy = ORIGIN_Y + LETTER_H + 2;
            const puls = 0.45 + 0.12 * @sin(tf * 0.10);
            f.hline(cx - half, uy, half * 2, pal.RIBBON.scale(puls));
            f.ghline(cx - half, uy, half * 2, pal.RIBBON_GLOW.scale(0.6 * puls));
        }
    }
}

/// True once the logo has fully assembled (for showing the menu text).
pub fn assembled(t_frames: u32) bool {
    return t_frames > 120;
}
