//! Resize gate: shown when the terminal is smaller than the game needs.
//! Animated, glowing stretch-arrows + live size readout; polls the
//! terminal size and lets the player through the moment it fits.
//! Runs at ~8 fps — it's a doorbell, not a game.

const std = @import("std");
const movy = @import("movy");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const gfx = @import("gfx.zig");

pub const Result = enum { proceed, quit };

const TICK_NS: u64 = 120 * std.time.ns_per_ms;

/// Minimum cells to even draw the gate; below this main prints plain text.
pub const GATE_MIN_COLS: usize = 40;
pub const GATE_MIN_ROWS: usize = 10;

pub fn run(allocator: std.mem.Allocator) !Result {
    var scr: ?movy.Screen = null;
    var frame: ?*gfx.Frame = null;
    var scr_w: usize = 0;
    var scr_h: usize = 0;
    defer {
        if (frame) |f| f.deinit();
        if (scr) |*s| s.deinit(allocator);
    }

    var t: f32 = 0;
    var buf: [64]u8 = undefined;

    while (true) {
        const size = try movy.terminal.getSize();

        if (size.width >= cfg.MIN_TERM_COLS and
            size.height >= cfg.MIN_TERM_ROWS)
        {
            // it fits — flash goodbye if we ever drew anything
            if (frame != null and scr != null) {
                try successFlash(allocator, &scr.?, frame.?);
            }
            return .proceed;
        }

        // quit keys
        while (try movy.input.get()) |ev| {
            switch (ev) {
                .key => |key| switch (key.type) {
                    .Escape, .CtrlC => return .quit,
                    .Char => {
                        if (key.sequence.len > 0 and
                            (key.sequence[0] == 'q' or
                                key.sequence[0] == 'Q') and
                            key.event != .Release)
                        {
                            return .quit;
                        }
                    },
                    else => {},
                },
                .mouse => {},
            }
        }

        // draw (skip while comically small; keep polling)
        if (size.width >= GATE_MIN_COLS and size.height >= GATE_MIN_ROWS) {
            if (size.width != scr_w or size.height != scr_h) {
                if (frame) |f| f.deinit();
                if (scr) |*s| s.deinit(allocator);
                scr = try movy.Screen.init(
                    allocator,
                    size.width,
                    size.height,
                );
                scr.?.setScreenMode(movy.Screen.Mode.bgcolor);
                scr.?.bg_color = .{ .r = 0, .g = 0, .b = 0 };
                frame = try gfx.Frame.init(
                    allocator,
                    @intCast(size.width),
                    @intCast(size.height * 2),
                );
                scr_w = size.width;
                scr_h = size.height;
                _ = std.posix.write(std.posix.STDOUT_FILENO, "\x1b[2J") catch {};
            }

            const f = frame.?;
            f.beginFrame();
            renderScene(f, size.width, size.height, t);
            f.composite();

            const s = &scr.?;
            try s.renderInit();
            try s.addRenderSurface(allocator, f.surface);
            s.render();

            // ---- text block (terminal cells, centered)
            const mid_row = size.height / 2;
            centerText(s, size.width, "R E S I Z E   T H E   G R I D", mid_row - 3, GOLD);
            const cur = std.fmt.bufPrint(
                &buf,
                "current   {d:>3} x {d}",
                .{ size.width, size.height },
            ) catch "";
            centerText(s, size.width, cur, mid_row - 1, BRIGHT);
            const need = std.fmt.bufPrint(
                &buf,
                "needed    {d:>3} x {d}",
                .{ cfg.MIN_TERM_COLS, cfg.MIN_TERM_ROWS },
            ) catch "";
            centerText(s, size.width, need, mid_row, DIM);
            centerText(
                s,
                size.width,
                "zoom out: cmd/ctrl -     q: quit",
                mid_row + 2,
                DIM,
            );

            try s.output();
        }

        t += 0.12;
        std.Thread.sleep(TICK_NS);
    }
}

const BRIGHT = movy.core.types.Rgb{ .r = 0xd9, .g = 0xf7, .b = 0xff };
const DIM = movy.core.types.Rgb{ .r = 0x4a, .g = 0x6e, .b = 0x80 };
const GOLD = movy.core.types.Rgb{ .r = 0xff, .g = 0xc8, .b = 0x66 };
const TXT_BG = movy.core.types.Rgb{ .r = 2, .g = 5, .b = 10 };

fn centerText(
    s: *movy.Screen,
    cols: usize,
    str: []const u8,
    row: usize,
    fg: movy.core.types.Rgb,
) void {
    const col = (cols -| str.len) / 2;
    _ = s.output_surface.putStrXY(str, col, row, fg, TXT_BG);
}

/// Pixel part of the gate (pure, also used by --gate-shot).
pub fn renderScene(f: *gfx.Frame, cols: usize, rows: usize, t: f32) void {
    // background gradient + faint grid floor
    var y: i32 = 0;
    while (y < f.h) : (y += 1) {
        const ty = @as(f32, @floatFromInt(y)) /
            @as(f32, @floatFromInt(f.h - 1));
        f.hline(0, y, f.w, pal.BG_TOP.lerp(pal.BG_BOT, ty * ty));
    }
    const horizon = f.h - @divTrunc(f.h, 5);
    f.hline(0, horizon, f.w, pal.GRID_LINE);
    var gx: i32 = 0;
    while (gx < f.w) : (gx += 14) {
        f.vline(gx, horizon + 1, f.h - horizon, pal.GRID_LINE_FAR);
    }

    const need_w = cols < cfg.MIN_TERM_COLS;
    const need_h = rows < cfg.MIN_TERM_ROWS;
    const cx = @divTrunc(f.w, 2);

    // breathing pulse + stretch animation
    const pulse = 0.62 + 0.38 * @sin(t * 2.8);
    const stretch = 0.5 + 0.5 * @sin(t * 1.7);

    // ---- horizontal stretch-arrow, lower third
    {
        const ay = f.h - @divTrunc(f.h, 4);
        const base = @divTrunc(f.w * 28, 100);
        const extra = @divTrunc(f.w * 9, 100);
        const half = base + @as(i32, @intFromFloat(
            @as(f32, @floatFromInt(extra)) * stretch,
        ));
        const b: f32 = if (need_w) pulse else 0.18;
        const col = pal.PLAYER_BODY.scale(b);
        f.hline(cx - half, ay, half * 2, col);
        arrowHead(f, cx - half, ay, -1, b);
        arrowHead(f, cx + half, ay, 1, b);
        if (need_w) {
            f.ghline(cx - half, ay, half * 2, pal.PULSE_GLOW.scale(pulse * 0.5));
        }
    }

    // ---- vertical stretch-arrow, right side
    {
        const ax = f.w - 8;
        const mid_y = @divTrunc(f.h, 2);
        const vbase = @divTrunc(f.h * 30, 100);
        const vextra = @divTrunc(f.h * 9, 100);
        const vhalf = vbase + @as(i32, @intFromFloat(
            @as(f32, @floatFromInt(vextra)) * (1.0 - stretch),
        ));
        const b: f32 = if (need_h) pulse else 0.18;
        const col = pal.PLAYER_BODY.scale(b);
        f.vline(ax, mid_y - vhalf, vhalf * 2, col);
        arrowHeadV(f, ax, mid_y - vhalf, -1, b);
        arrowHeadV(f, ax, mid_y + vhalf, 1, b);
        if (need_h) {
            f.gvline(ax, mid_y - vhalf, vhalf * 2, pal.PULSE_GLOW.scale(pulse * 0.5));
        }
    }
}

/// '<' / '>' chevron; dir -1 = pointing left, 1 = pointing right.
fn arrowHead(f: *gfx.Frame, x: i32, y: i32, dir: i32, b: f32) void {
    const col = pal.PLAYER_BODY.scale(b);
    const tip = pal.PLAYER_CORE.scale(@min(b * 1.3, 1.0));
    var d: i32 = 1;
    while (d <= 3) : (d += 1) {
        f.px(x - dir * d, y - d, col);
        f.px(x - dir * d, y + d, col);
    }
    f.px(x, y, tip);
    f.gpx(x, y, pal.PULSE_GLOW.scale(b));
}

/// '^' / 'v' chevron; dir -1 = pointing up, 1 = pointing down.
fn arrowHeadV(f: *gfx.Frame, x: i32, y: i32, dir: i32, b: f32) void {
    const col = pal.PLAYER_BODY.scale(b);
    const tip = pal.PLAYER_CORE.scale(@min(b * 1.3, 1.0));
    var d: i32 = 1;
    while (d <= 3) : (d += 1) {
        f.px(x - d, y - dir * d, col);
        f.px(x + d, y - dir * d, col);
    }
    f.px(x, y, tip);
    f.gpx(x, y, pal.PULSE_GLOW.scale(b));
}

fn successFlash(
    allocator: std.mem.Allocator,
    s: *movy.Screen,
    f: *gfx.Frame,
) !void {
    var i: u32 = 0;
    while (i < 5) : (i += 1) {
        f.beginFrame();
        // keep the last scene as background; ring + flash over it
        const cx = @as(f32, @floatFromInt(@divTrunc(f.w, 2)));
        const cy = @as(f32, @floatFromInt(@divTrunc(f.h, 2)));
        f.gring(cx, cy, @as(f32, @floatFromInt(i)) * 9.0 + 4.0, pal.RAIL_HALO.scale(0.9 - @as(f32, @floatFromInt(i)) * 0.16));
        f.flash = 0.45 - @as(f32, @floatFromInt(i)) * 0.09;
        f.composite();
        try s.renderInit();
        try s.addRenderSurface(allocator, f.surface);
        s.render();
        try s.output();
        std.Thread.sleep(55 * std.time.ns_per_ms);
    }
}
