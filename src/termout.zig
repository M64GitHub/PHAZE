//! Terminal output path built for sustained 60 fps:
//!
//!   TermOut — encodes a RenderSurface to ANSI, but only rows that changed
//!             since the last frame (absolute cursor addressing per row),
//!             and never re-emits a color that is already active.
//!             A calm frame costs a few KB instead of ~200KB.
//!
//!   Writer  — a thread that owns the blocking write(). The game thread
//!             hands it the newest encoded frame and moves on; if the
//!             terminal emulator stalls (e.g. while it processes
//!             keystrokes), we drop terminal frames instead of freezing
//!             the simulation.

const std = @import("std");
const movy = @import("movy");

const Rgb = movy.core.types.Rgb;

inline fn rgbEq(a: Rgb, b: Rgb) bool {
    return a.r == b.r and a.g == b.g and a.b == b.b;
}

fn rgbRowEq(a: []const Rgb, b: []const Rgb) bool {
    for (a, b) |x, y| {
        if (!rgbEq(x, y)) return false;
    }
    return true;
}

/// Append a decimal (0..999) to buf at i.
inline fn putNum(buf: []u8, i: *usize, n: u32) void {
    if (n >= 100) {
        buf[i.*] = '0' + @as(u8, @intCast(n / 100));
        i.* += 1;
        buf[i.*] = '0' + @as(u8, @intCast((n / 10) % 10));
        i.* += 1;
        buf[i.*] = '0' + @as(u8, @intCast(n % 10));
        i.* += 1;
    } else if (n >= 10) {
        buf[i.*] = '0' + @as(u8, @intCast(n / 10));
        i.* += 1;
        buf[i.*] = '0' + @as(u8, @intCast(n % 10));
        i.* += 1;
    } else {
        buf[i.*] = '0' + @as(u8, @intCast(n));
        i.* += 1;
    }
}

inline fn putStr(buf: []u8, i: *usize, s: []const u8) void {
    @memcpy(buf[i.*..][0..s.len], s);
    i.* += s.len;
}

inline fn putBg(buf: []u8, i: *usize, c: Rgb) void {
    putStr(buf, i, "\x1b[48;2;");
    putNum(buf, i, c.r);
    buf[i.*] = ';';
    i.* += 1;
    putNum(buf, i, c.g);
    buf[i.*] = ';';
    i.* += 1;
    putNum(buf, i, c.b);
    buf[i.*] = 'm';
    i.* += 1;
}

inline fn putFg(buf: []u8, i: *usize, c: Rgb) void {
    putStr(buf, i, "\x1b[38;2;");
    putNum(buf, i, c.r);
    buf[i.*] = ';';
    i.* += 1;
    putNum(buf, i, c.g);
    buf[i.*] = ';';
    i.* += 1;
    putNum(buf, i, c.b);
    buf[i.*] = 'm';
    i.* += 1;
}

pub const TermOut = struct {
    allocator: std.mem.Allocator,
    w: usize, // pixels (== terminal columns)
    h: usize, // pixel rows (2 per terminal row)
    origin_col: u32, // 1-based terminal coords of the game area
    origin_row: u32,
    prev_colors: []Rgb,
    prev_chars: []u21,
    out: []u8,
    force_full: bool = true,
    /// stats: rows emitted last frame / total rows
    rows_emitted: usize = 0,

    pub fn init(
        allocator: std.mem.Allocator,
        w: usize,
        h: usize,
        origin_col: u32,
        origin_row: u32,
    ) !*TermOut {
        const self = try allocator.create(TermOut);
        errdefer allocator.destroy(self);
        const n = w * h;
        self.* = .{
            .allocator = allocator,
            .w = w,
            .h = h,
            .origin_col = origin_col,
            .origin_row = origin_row,
            .prev_colors = try allocator.alloc(Rgb, n),
            .prev_chars = try allocator.alloc(u21, n),
            // worst case: every cell emits bg+fg+glyph (~45B) + row headers
            .out = try allocator.alloc(u8, w * (h / 2) * 56 + h * 24 + 64),
        };
        @memset(self.prev_chars, 0);
        return self;
    }

    pub fn deinit(self: *TermOut) void {
        self.allocator.free(self.prev_colors);
        self.allocator.free(self.prev_chars);
        self.allocator.free(self.out);
        self.allocator.destroy(self);
    }

    /// Encode the dirty rows of `surf` into the internal buffer.
    /// Assumes the surface is fully opaque (the game frame always is).
    pub fn build(self: *TermOut, surf: *movy.RenderSurface) []u8 {
        const w = self.w;
        var idx: usize = 0;
        self.rows_emitted = 0;

        var row: usize = 0;
        const text_rows = self.h / 2;
        while (row < text_rows) : (row += 1) {
            const up_off = (row * 2) * w;
            const lo_off = up_off + w;

            if (!self.force_full) {
                const colors_same =
                    rgbRowEq(surf.color_map[up_off..][0..w], self.prev_colors[up_off..][0..w]) and
                    rgbRowEq(surf.color_map[lo_off..][0..w], self.prev_colors[lo_off..][0..w]);
                const chars_same =
                    std.mem.eql(u21, surf.char_map[up_off..][0..w], self.prev_chars[up_off..][0..w]);
                if (colors_same and chars_same) continue;
            }
            self.rows_emitted += 1;

            // absolute cursor position: ESC[row;colH
            putStr(self.out, &idx, "\x1b[");
            putNum(self.out, &idx, self.origin_row + @as(u32, @intCast(row)));
            self.out[idx] = ';';
            idx += 1;
            putNum(self.out, &idx, self.origin_col);
            self.out[idx] = 'H';
            idx += 1;

            // emit the row; track active colors to skip redundant codes
            var cur_bg: ?Rgb = null;
            var cur_fg: ?Rgb = null;
            var x: usize = 0;
            while (x < w) : (x += 1) {
                const upper = surf.color_map[up_off + x];
                const lower = surf.color_map[lo_off + x];
                const ch = surf.char_map[up_off + x];

                if (ch != 0) {
                    // text cell: fg = upper, bg = lower
                    if (cur_fg == null or !rgbEq(cur_fg.?, upper)) {
                        putFg(self.out, &idx, upper);
                        cur_fg = upper;
                    }
                    if (cur_bg == null or !rgbEq(cur_bg.?, lower)) {
                        putBg(self.out, &idx, lower);
                        cur_bg = lower;
                    }
                    const n = std.unicode.utf8Encode(
                        @intCast(ch),
                        self.out[idx..][0..4],
                    ) catch blk: {
                        self.out[idx] = '?';
                        break :blk 1;
                    };
                    idx += n;
                } else if (rgbEq(upper, lower)) {
                    // uniform cell: background + space (fg untouched)
                    if (cur_bg == null or !rgbEq(cur_bg.?, upper)) {
                        putBg(self.out, &idx, upper);
                        cur_bg = upper;
                    }
                    self.out[idx] = ' ';
                    idx += 1;
                } else {
                    // half-block: bg = upper, fg = lower, glyph lower-half
                    if (cur_bg == null or !rgbEq(cur_bg.?, upper)) {
                        putBg(self.out, &idx, upper);
                        cur_bg = upper;
                    }
                    if (cur_fg == null or !rgbEq(cur_fg.?, lower)) {
                        putFg(self.out, &idx, lower);
                        cur_fg = lower;
                    }
                    putStr(self.out, &idx, "\xE2\x96\x84"); // ▄
                }
            }
            putStr(self.out, &idx, "\x1b[0m");

            // remember this row
            @memcpy(self.prev_colors[up_off..][0..w], surf.color_map[up_off..][0..w]);
            @memcpy(self.prev_colors[lo_off..][0..w], surf.color_map[lo_off..][0..w]);
            @memcpy(self.prev_chars[up_off..][0..w], surf.char_map[up_off..][0..w]);
        }

        self.force_full = false;
        return self.out[0..idx];
    }
};

// ---------------------------------------------------------------- Writer

pub const Writer = struct {
    allocator: std.mem.Allocator,
    mutex: std.Thread.Mutex = .{},
    cond: std.Thread.Condition = .{},
    mailbox: []u8,
    standby: []u8,
    mail_len: usize = 0,
    pending: bool = false,
    stop: bool = false,
    thread: ?std.Thread = null,

    // stats (written by writer thread, read for the F1 overlay; u32
    // loads/stores are fine for a debug display)
    drops: u32 = 0,
    last_write_ms: f64 = 0,

    pub fn init(allocator: std.mem.Allocator, cap: usize) !*Writer {
        const self = try allocator.create(Writer);
        errdefer allocator.destroy(self);
        self.* = .{
            .allocator = allocator,
            .mailbox = try allocator.alloc(u8, cap),
            .standby = try allocator.alloc(u8, cap),
        };
        self.thread = try std.Thread.spawn(.{}, run, .{self});
        return self;
    }

    pub fn deinit(self: *Writer) void {
        self.mutex.lock();
        self.stop = true;
        self.cond.signal();
        self.mutex.unlock();
        if (self.thread) |t| t.join();
        self.allocator.free(self.mailbox);
        self.allocator.free(self.standby);
        self.allocator.destroy(self);
    }

    /// Hand the newest frame to the writer. Never blocks on the terminal.
    /// If the previous frame is still unsent it is replaced (dropped).
    pub fn send(self: *Writer, bytes: []const u8) void {
        if (bytes.len == 0) return;
        self.mutex.lock();
        if (self.pending) self.drops +%= 1;
        const n = @min(bytes.len, self.mailbox.len);
        @memcpy(self.mailbox[0..n], bytes[0..n]);
        self.mail_len = n;
        self.pending = true;
        self.cond.signal();
        self.mutex.unlock();
    }

    fn run(self: *Writer) void {
        while (true) {
            self.mutex.lock();
            while (!self.pending and !self.stop) {
                self.cond.wait(&self.mutex);
            }
            if (self.stop) {
                self.mutex.unlock();
                return;
            }
            // swap mailbox/standby so send() can refill while we write
            const buf = self.mailbox;
            const len = self.mail_len;
            self.mailbox = self.standby;
            self.standby = buf;
            self.pending = false;
            self.mutex.unlock();

            var timer = std.time.Timer.start() catch null;
            var off: usize = 0;
            while (off < len) {
                const n = std.posix.write(
                    std.posix.STDOUT_FILENO,
                    buf[off..len],
                ) catch break;
                if (n == 0) break;
                off += n;
            }
            if (timer) |*t| {
                self.last_write_ms =
                    @as(f64, @floatFromInt(t.read())) / 1_000_000.0;
            }
        }
    }
};
