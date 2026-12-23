//! Sector title card — a level name (or "SECTOR CLEARED") rendered as a neon
//! pixel banner that assembles from scattered data particles (reverse derez),
//! holds with a travelling energy sweep, then dissolves. Drawn INTO the frame
//! (not via tty), so it is visible in headless PNGs and blooms in the glow
//! buffer like the rest of the world. Borrows title.zig's convergence.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");

const GLYPH_W: i32 = 5;
const GLYPH_H: i32 = 7;
const ADV: i32 = GLYPH_W + 1; // glyph advance incl. a 1-cell gap

// timeline, in frames @60fps
const ASSEMBLE: f32 = 34.0; // per-cell convergence duration
const STAGGER: u32 = 26; // spread of per-cell start delays
const FADE_START: u32 = 116; // begin dissolving
const FADE: f32 = 30.0; // dissolve duration
const LIFE: u32 = FADE_START + @as(u32, @intFromFloat(FADE)); // total active frames

const CARD_Y: i32 = 26; // vertical centre of the banner band (screen px)
const MARGIN: i32 = 16; // keep this many px clear on each side
const MAX_CELL: i32 = 3; // biggest a glyph cell can scale to

// 5x7 block font. Each row is the low 5 bits, bit 4 = leftmost pixel.
const SPACE = [7]u8{ 0, 0, 0, 0, 0, 0, 0 };
const DASH = [7]u8{ 0, 0, 0, 0b11111, 0, 0, 0 };
const PLUS = [7]u8{ 0, 0b00100, 0b00100, 0b11111, 0b00100, 0b00100, 0 };
const BANG = [7]u8{ 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0, 0b00100 };

const LETTERS = [26][7]u8{
    .{ 0b01110, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001 }, // A
    .{ 0b11110, 0b10001, 0b10001, 0b11110, 0b10001, 0b10001, 0b11110 }, // B
    .{ 0b01110, 0b10001, 0b10000, 0b10000, 0b10000, 0b10001, 0b01110 }, // C
    .{ 0b11110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b11110 }, // D
    .{ 0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b11111 }, // E
    .{ 0b11111, 0b10000, 0b10000, 0b11110, 0b10000, 0b10000, 0b10000 }, // F
    .{ 0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01111 }, // G
    .{ 0b10001, 0b10001, 0b10001, 0b11111, 0b10001, 0b10001, 0b10001 }, // H
    .{ 0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b11111 }, // I
    .{ 0b00111, 0b00010, 0b00010, 0b00010, 0b00010, 0b10010, 0b01100 }, // J
    .{ 0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001 }, // K
    .{ 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b10000, 0b11111 }, // L
    .{ 0b10001, 0b11011, 0b10101, 0b10101, 0b10001, 0b10001, 0b10001 }, // M
    .{ 0b10001, 0b11001, 0b10101, 0b10011, 0b10001, 0b10001, 0b10001 }, // N
    .{ 0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110 }, // O
    .{ 0b11110, 0b10001, 0b10001, 0b11110, 0b10000, 0b10000, 0b10000 }, // P
    .{ 0b01110, 0b10001, 0b10001, 0b10001, 0b10101, 0b10010, 0b01101 }, // Q
    .{ 0b11110, 0b10001, 0b10001, 0b11110, 0b10100, 0b10010, 0b10001 }, // R
    .{ 0b01111, 0b10000, 0b10000, 0b01110, 0b00001, 0b00001, 0b11110 }, // S
    .{ 0b11111, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100, 0b00100 }, // T
    .{ 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110 }, // U
    .{ 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01010, 0b00100 }, // V
    .{ 0b10001, 0b10001, 0b10001, 0b10101, 0b10101, 0b11011, 0b10001 }, // W
    .{ 0b10001, 0b10001, 0b01010, 0b00100, 0b01010, 0b10001, 0b10001 }, // X
    .{ 0b10001, 0b10001, 0b01010, 0b00100, 0b00100, 0b00100, 0b00100 }, // Y
    .{ 0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b10000, 0b11111 }, // Z
};

const DIGITS = [10][7]u8{
    .{ 0b01110, 0b10001, 0b10011, 0b10101, 0b11001, 0b10001, 0b01110 }, // 0
    .{ 0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110 }, // 1
    .{ 0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111 }, // 2
    .{ 0b11111, 0b00010, 0b00100, 0b00010, 0b00001, 0b10001, 0b01110 }, // 3
    .{ 0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010 }, // 4
    .{ 0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110 }, // 5
    .{ 0b00110, 0b01000, 0b10000, 0b11110, 0b10001, 0b10001, 0b01110 }, // 6
    .{ 0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000 }, // 7
    .{ 0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110 }, // 8
    .{ 0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100 }, // 9
};

fn glyph(ch: u8) [7]u8 {
    return switch (ch) {
        'A'...'Z' => LETTERS[ch - 'A'],
        'a'...'z' => LETTERS[ch - 'a'],
        '0'...'9' => DIGITS[ch - '0'],
        '-' => DASH,
        '+' => PLUS,
        '!' => BANG,
        else => SPACE,
    };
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

/// Width in px of `text` rendered at the given cell size.
pub fn textWidth(len: usize, cell: i32) i32 {
    if (len == 0) return 0;
    return (@as(i32, @intCast(len)) * ADV - 1) * cell;
}

/// Static 5x7 block-font text, top-left at (x0,y0), `cell` px per font-pixel,
/// hard-edged in `col` with an additive `glow`. The reusable headline/label
/// primitive — callers animate by varying col/glow/position each frame.
pub fn drawText(
    f: *movy.Frame,
    text: []const u8,
    x0: i32,
    y0: i32,
    cell: i32,
    col: pal.V3,
    glow: pal.V3,
) void {
    var gi: usize = 0;
    while (gi < text.len) : (gi += 1) {
        const g = glyph(text[gi]);
        var r: i32 = 0;
        while (r < GLYPH_H) : (r += 1) {
            const bits = g[@intCast(r)];
            var c: i32 = 0;
            while (c < GLYPH_W) : (c += 1) {
                const shift: u3 = @intCast(GLYPH_W - 1 - c);
                if (((bits >> shift) & 1) == 0) continue;
                const px = x0 + (@as(i32, @intCast(gi)) * ADV + c) * cell;
                const py = y0 + r * cell;
                f.rect(px, py, cell, cell, col);
                f.grect(px, py, cell, cell, glow);
            }
        }
    }
}

/// Draw `text` centred horizontally at the largest cell size (≤ max_cell) that
/// fits the viewport, top at screen-y `y`. Returns the bottom y (for stacking).
pub fn drawCentered(
    f: *movy.Frame,
    text: []const u8,
    y: i32,
    max_cell: i32,
    col: pal.V3,
    glow: pal.V3,
) i32 {
    var cell: i32 = max_cell;
    while (cell > 1 and textWidth(text.len, cell) > cfg.view_w - 8) : (cell -= 1) {}
    const x0 = @divTrunc(cfg.view_w - textWidth(text.len, cell), 2);
    drawText(f, text, x0, y, cell, col, glow);
    return y + GLYPH_H * cell;
}

/// Largest glyph-cell size whose banner still fits the viewport with margins.
fn pickCell(len: usize) i32 {
    const cols = @as(i32, @intCast(len)) * ADV - 1;
    var cell: i32 = MAX_CELL;
    while (cell > 1 and cols * cell > cfg.view_w - MARGIN) : (cell -= 1) {}
    return cell;
}

pub const Card = struct {
    active: bool = false,
    t: u32 = 0,
    len: usize = 0,
    buf: [16]u8 = undefined,
    col: pal.V3 = pal.WHITE,

    /// Reveal `text` (truncated to 16 chars) in `col`, restarting the anim.
    pub fn show(self: *Card, text: []const u8, col: pal.V3) void {
        const n = @min(text.len, self.buf.len);
        @memcpy(self.buf[0..n], text[0..n]);
        self.len = n;
        self.col = col;
        self.t = 0;
        self.active = self.len > 0;
    }

    pub fn reset(self: *Card) void {
        self.active = false;
        self.t = 0;
    }

    pub fn update(self: *Card) void {
        if (!self.active) return;
        self.t += 1;
        if (self.t >= LIFE) self.active = false;
    }

    pub fn render(self: *const Card, f: *movy.Frame) void {
        if (!self.active) return;
        const cell = pickCell(self.len);
        const banner_w = (@as(i32, @intCast(self.len)) * ADV - 1) * cell;
        const x0 = @divTrunc(cfg.view_w - banner_w, 2);
        const y0 = CARD_Y - @divTrunc(GLYPH_H * cell, 2);
        const tf: f32 = @floatFromInt(self.t);

        // global dissolve alpha
        var alpha: f32 = 1.0;
        if (self.t > FADE_START) {
            alpha = 1.0 - @as(f32, @floatFromInt(self.t - FADE_START)) / FADE;
            if (alpha <= 0.0) return;
        }

        // a hot bar of light travelling along the assembled banner
        const sweep_span: f32 = @floatFromInt(banner_w + 80);
        const sweep_x = @as(f32, @floatFromInt(x0)) - 40.0 +
            @mod(tf * 1.6, sweep_span);
        const glow = self.col.scale(0.5);

        var k: u32 = 0;
        var gi: usize = 0;
        while (gi < self.len) : (gi += 1) {
            const g = glyph(self.buf[gi]);
            var r: i32 = 0;
            while (r < GLYPH_H) : (r += 1) {
                const bits = g[@intCast(r)];
                var c: i32 = 0;
                while (c < GLYPH_W) : (c += 1) {
                    const shift: u3 = @intCast(GLYPH_W - 1 - c);
                    if (((bits >> shift) & 1) == 0) continue;
                    const tx = x0 + (@as(i32, @intCast(gi)) * ADV + c) * cell;
                    const ty = y0 + r * cell;
                    self.drawCell(f, k, tx, ty, cell, tf, alpha, sweep_x, glow);
                    k += 1;
                }
            }
        }

        // a faint baseline rule, drawn only once the word has assembled
        if (self.t > STAGGER + @as(u32, @intFromFloat(ASSEMBLE))) {
            const ry = y0 + GLYPH_H * cell + 1;
            const pulse = 0.18 + 0.10 * @sin(tf * 0.12);
            f.hline(x0 - 2, ry, banner_w + 4, glow.scale(pulse * alpha));
            f.ghline(x0 - 2, ry, banner_w + 4, glow.scale(0.35 * pulse * alpha));
        }
    }

    fn drawCell(
        self: *const Card,
        f: *movy.Frame,
        k: u32,
        tx: i32,
        ty: i32,
        cell: i32,
        tf: f32,
        alpha: f32,
        sweep_x: f32,
        glow: pal.V3,
    ) void {
        const start: f32 = @floatFromInt(hash(k *% 7 +% 3) % STAGGER);
        const p = smooth((tf - start) / ASSEMBLE);
        if (p < 1.0) {
            // flying in from a scattered start position
            const sx: f32 = @floatFromInt(hash(k *% 13 +% 1) %
                @as(u32, @intCast(cfg.view_w)));
            const sy: f32 = @floatFromInt(hash(k *% 29 +% 5) %
                @as(u32, @intCast(cfg.VIEW_H)));
            const cx: i32 = @intFromFloat(sx + (@as(f32, @floatFromInt(tx)) - sx) * p);
            const cy: i32 = @intFromFloat(sy + (@as(f32, @floatFromInt(ty)) - sy) * p);
            f.rect(cx, cy, cell, cell, self.col.scale((0.35 + 0.55 * p) * alpha));
            f.gpx(cx, cy, glow.scale(0.8 * alpha));
        } else {
            // assembled: steady glow with the sweep highlight passing over
            const dxf = @abs(@as(f32, @floatFromInt(tx)) - sweep_x);
            const hot = @max(0.0, 1.0 - dxf / 16.0);
            const base = 0.66 + 0.08 *
                @sin(tf * 0.05 + @as(f32, @floatFromInt(tx)) * 0.07);
            const b = (base + hot * 0.5) * alpha;
            f.rect(tx, ty, cell, cell, self.col.scale(b));
            f.grect(tx, ty, cell, cell, glow.scale((0.14 + hot * 0.55) * alpha));
        }
    }
};

// ---------------------------------------------------------------------------
// Reward / info toast — a short ASCII line ("RAIL +1", "+100", "SHIELD +1")
// that pops up just under the HUD, flashes a few times, shifts to white, then
// fades out. A new one cancels any in-flight one, so it always reads the most
// recent event and never queues up.

const TOAST_Y: i32 = 6; // screen row just below the HUD strip
const TOAST_CELL: i32 = 1; // small: feedback, not a headline
const TOAST_WHITE: f32 = 22.0; // frames to shift fully toward white
const TOAST_FADE: u32 = 30; // begin fading out here
const TOAST_LIFE: u32 = 46; // total active frames

pub const Toast = struct {
    active: bool = false,
    t: u32 = 0,
    len: usize = 0,
    buf: [18]u8 = undefined,
    col: pal.V3 = pal.WHITE,

    /// Show `text` in `col`, replacing whatever was on screen.
    pub fn show(self: *Toast, text: []const u8, col: pal.V3) void {
        const n = @min(text.len, self.buf.len);
        @memcpy(self.buf[0..n], text[0..n]);
        self.len = n;
        self.col = col;
        self.t = 0;
        self.active = n > 0;
    }

    pub fn update(self: *Toast) void {
        if (!self.active) return;
        self.t += 1;
        if (self.t >= TOAST_LIFE) self.active = false;
    }

    /// `under` is what the text pulses against and fades into: black, or the blue of the C64.
    pub fn render(self: *const Toast, f: *movy.Frame, under: pal.V3) void {
        if (!self.active) return;
        const cols = @as(i32, @intCast(self.len)) * ADV - 1;
        const x0 = @divTrunc(cfg.view_w - cols * TOAST_CELL, 2);
        const tf: f32 = @floatFromInt(self.t);

        const blink = 0.55 + 0.45 * @abs(@sin(tf * 0.4)); // a few quick pulses
        const whiteness = std.math.clamp(tf / TOAST_WHITE, 0.0, 1.0);
        var alpha: f32 = 1.0;
        if (self.t > TOAST_FADE) {
            alpha = 1.0 - @as(f32, @floatFromInt(self.t - TOAST_FADE)) /
                @as(f32, @floatFromInt(TOAST_LIFE - TOAST_FADE));
            if (alpha <= 0.0) return;
        }
        const col = self.col.lerp(pal.WHITE, whiteness * 0.85);
        const b = blink * alpha;
        const glow = col.scale(0.5);

        var gi: usize = 0;
        while (gi < self.len) : (gi += 1) {
            const g = glyph(self.buf[gi]);
            var r: i32 = 0;
            while (r < GLYPH_H) : (r += 1) {
                const bits = g[@intCast(r)];
                var c: i32 = 0;
                while (c < GLYPH_W) : (c += 1) {
                    const shift: u3 = @intCast(GLYPH_W - 1 - c);
                    if (((bits >> shift) & 1) == 0) continue;
                    const px = x0 + (@as(i32, @intCast(gi)) * ADV + c) * TOAST_CELL;
                    const py = TOAST_Y + r * TOAST_CELL;
                    f.rect(px, py, TOAST_CELL, TOAST_CELL, under.lerp(col, b));
                    f.gpx(px, py, glow.scale(0.6 * b));
                }
            }
        }
    }
};
