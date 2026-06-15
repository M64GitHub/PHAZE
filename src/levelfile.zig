//! PHAZE level file format — a human-readable header + ASCII grid. Shared by
//! the level editor (load/save) and the future `phaze --levels <dir>` runtime
//! loader, so the on-disk format is defined in exactly ONE place.
//!
//! Example (custom-levels/level-1.txt):
//!
//!   name: TRANSIT-01
//!   theme: transit          # transit | firewall | core | undernet
//!   phase: false            # polarity (FLIP) mechanic on/off
//!   music: assets/music/music1.mp3
//!   mover: 30 18 6 1 6 0 120 none   # tx ty w h dx dy period phase(none|blue|red)
//!   ---
//!   ..........#####.....
//!   ...P......#...#....X
//!   ###################
//!
//! Rules: header lines are `key: value`; blank lines and `#` comments are
//! ignored; trailing `# ...` on theme/phase/mover values is tolerated (they are
//! token-parsed); `mover:` may repeat. A line that is exactly `---` ends the
//! header. Every line after `---` is a grid row, taken verbatim and right-padded
//! with '.' to the widest row. Width/height are derived from the rows; trailing
//! blank lines (e.g. a final newline) are dropped.

const std = @import("std");
const level = @import("level.zig");
const cfg = @import("config.zig");

pub const DEFAULT_MUSIC = "assets/music/music1.mp3";
const MAX_MOVERS = 16; // matches level.Level.movers capacity

/// An owned, mutable parsed level. The editor edits `rows` in place. Call
/// `deinit` to free everything.
pub const Parsed = struct {
    allocator: std.mem.Allocator,
    name: []u8,
    theme: level.Theme,
    uses_phase: bool,
    music: [:0]u8, // null-terminated so it can drive miniaudio directly
    rows: [][]u8, // `height` rows, each exactly `width` bytes
    width: usize,
    height: usize,
    movers: [MAX_MOVERS]level.MoverSpec = undefined, // editable in place
    mover_count: usize = 0,

    pub fn deinit(self: *Parsed) void {
        const a = self.allocator;
        a.free(self.name);
        a.free(self.music);
        for (self.rows) |row| a.free(row);
        a.free(self.rows);
    }

    /// The active movers as a slice (for Level.init / serialize).
    pub fn moverSlice(self: *const Parsed) []const level.MoverSpec {
        return self.movers[0..self.mover_count];
    }

    /// Allocate a `[]const []const u8` view of the rows for passing to
    /// `level.Level.init` / `serializeAlloc`. Caller frees the returned slice
    /// (NOT the rows it points at).
    pub fn rowView(self: *const Parsed, allocator: std.mem.Allocator) ![]const []const u8 {
        const v = try allocator.alloc([]const u8, self.rows.len);
        for (self.rows, 0..) |r, i| v[i] = r;
        return v;
    }
};

// ----------------------------------------------------------------- loading

pub fn loadFile(allocator: std.mem.Allocator, path: []const u8) !Parsed {
    const text = try readFileAlloc(allocator, path);
    defer allocator.free(text);
    return parse(allocator, text);
}

fn readFileAlloc(allocator: std.mem.Allocator, path: []const u8) ![]u8 {
    const file = try std.fs.cwd().openFile(path, .{});
    defer file.close();
    const st = try file.stat();
    const buf = try allocator.alloc(u8, @intCast(st.size));
    errdefer allocator.free(buf);
    const n = try file.readAll(buf);
    if (n != buf.len) return try allocator.realloc(buf, n);
    return buf;
}

pub fn parse(allocator: std.mem.Allocator, text: []const u8) !Parsed {
    // Locate the `---` separator: bytes after its newline are the grid.
    const goff = blk: {
        var off: usize = 0;
        var it = std.mem.splitScalar(u8, text, '\n');
        while (it.next()) |raw| {
            const t = std.mem.trim(u8, stripCr(raw), " \t");
            if (eql(t, "---")) break :blk off + raw.len + 1;
            off += raw.len + 1;
        }
        return error.NoSeparator;
    };

    // ---- header ----
    var name_src: []const u8 = "UNNAMED";
    var theme: level.Theme = .transit;
    var uses_phase: bool = false;
    var music_src: []const u8 = DEFAULT_MUSIC;
    var movers_buf: [MAX_MOVERS]level.MoverSpec = undefined;
    var mover_count: usize = 0;
    {
        var it = std.mem.splitScalar(u8, text[0..goff], '\n');
        while (it.next()) |raw| {
            const line = std.mem.trim(u8, stripCr(raw), " \t");
            if (line.len == 0 or line[0] == '#') continue;
            if (eql(line, "---")) break;
            const colon = std.mem.indexOfScalar(u8, line, ':') orelse continue;
            const key = std.mem.trim(u8, line[0..colon], " \t");
            const val = std.mem.trim(u8, line[colon + 1 ..], " \t");
            if (eql(key, "name")) {
                name_src = val;
            } else if (eql(key, "theme")) {
                theme = parseTheme(val) orelse return error.BadTheme;
            } else if (eql(key, "phase")) {
                uses_phase = parseBool(val) orelse return error.BadPhase;
            } else if (eql(key, "music")) {
                music_src = val;
            } else if (eql(key, "mover")) {
                if (mover_count < MAX_MOVERS) {
                    movers_buf[mover_count] = try parseMover(val);
                    mover_count += 1;
                }
            }
            // unknown keys are ignored (forward-compatible)
        }
    }

    // ---- grid: first pass measures, second pass fills ----
    const grid = text[goff..];
    var height: usize = 0;
    var width: usize = 0;
    {
        var it = std.mem.splitScalar(u8, grid, '\n');
        var pending_blanks: usize = 0;
        while (it.next()) |raw| {
            const line = stripCr(raw);
            if (line.len == 0) {
                pending_blanks += 1;
                continue;
            }
            height += pending_blanks + 1; // interior blanks count as rows
            pending_blanks = 0;
            if (line.len > width) width = line.len;
        }
        // pending_blanks at EOF (trailing newline / blank lines) are dropped
    }
    if (height == 0 or width == 0) return error.EmptyGrid;

    const rows = try allocator.alloc([]u8, height);
    var filled: usize = 0;
    errdefer {
        var i: usize = 0;
        while (i < filled) : (i += 1) allocator.free(rows[i]);
        allocator.free(rows);
    }
    {
        var it = std.mem.splitScalar(u8, grid, '\n');
        var pending_blanks: usize = 0;
        while (it.next()) |raw| {
            const line = stripCr(raw);
            if (line.len == 0) {
                pending_blanks += 1;
                continue;
            }
            while (pending_blanks > 0) : (pending_blanks -= 1) {
                const blank = try allocator.alloc(u8, width);
                @memset(blank, '.');
                rows[filled] = blank;
                filled += 1;
            }
            const row = try allocator.alloc(u8, width);
            @memcpy(row[0..line.len], line);
            if (line.len < width) @memset(row[line.len..], '.');
            rows[filled] = row;
            filled += 1;
        }
    }

    const name = try allocator.dupe(u8, name_src);
    errdefer allocator.free(name);
    const music = try allocator.dupeZ(u8, music_src);
    errdefer allocator.free(music);
    return Parsed{
        .allocator = allocator,
        .name = name,
        .theme = theme,
        .uses_phase = uses_phase,
        .music = music,
        .rows = rows,
        .width = width,
        .height = height,
        .movers = movers_buf,
        .mover_count = mover_count,
    };
}

// ----------------------------------------------------------------- saving

pub const SerInput = struct {
    name: []const u8,
    theme: level.Theme,
    uses_phase: bool,
    music: []const u8,
    rows: []const []const u8,
    movers: []const level.MoverSpec,
};

/// Serialize to a freshly-allocated byte buffer (caller frees).
pub fn serializeAlloc(allocator: std.mem.Allocator, in: SerInput) ![]u8 {
    var cap: usize = 1024 + in.name.len + in.music.len + in.movers.len * 80;
    for (in.rows) |r| cap += r.len + 1;
    const buf = try allocator.alloc(u8, cap);
    errdefer allocator.free(buf);

    var n: usize = 0;
    n += (try std.fmt.bufPrint(buf[n..], "name: {s}\n", .{in.name})).len;
    n += (try std.fmt.bufPrint(buf[n..], "theme: {s}\n", .{@tagName(in.theme)})).len;
    n += (try std.fmt.bufPrint(buf[n..], "phase: {s}\n", .{if (in.uses_phase) "true" else "false"})).len;
    n += (try std.fmt.bufPrint(buf[n..], "music: {s}\n", .{in.music})).len;
    for (in.movers) |m| {
        n += (try std.fmt.bufPrint(buf[n..], "mover: {d} {d} {d} {d} {d} {d} {d} {s}\n", .{
            m.tx, m.ty, m.w, m.h, m.dx, m.dy, m.period, phaseName(m.phase),
        })).len;
    }
    n += (try std.fmt.bufPrint(buf[n..], "---\n", .{})).len;
    for (in.rows) |r| {
        @memcpy(buf[n .. n + r.len], r);
        n += r.len;
        buf[n] = '\n';
        n += 1;
    }
    // shrink to the exact length so the returned slice is freeable as-is
    return try allocator.realloc(buf, n);
}

pub fn saveFile(allocator: std.mem.Allocator, path: []const u8, in: SerInput) !void {
    const bytes = try serializeAlloc(allocator, in);
    defer allocator.free(bytes);
    if (std.fs.path.dirname(path)) |dir| std.fs.cwd().makePath(dir) catch {};
    const file = try std.fs.cwd().createFile(path, .{});
    defer file.close();
    try file.writeAll(bytes);
}

// ----------------------------------------------------------------- helpers

fn stripCr(line: []const u8) []const u8 {
    if (line.len > 0 and line[line.len - 1] == '\r') return line[0 .. line.len - 1];
    return line;
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn firstToken(s: []const u8) []const u8 {
    var it = std.mem.tokenizeAny(u8, s, " \t");
    return it.next() orelse "";
}

fn parseTheme(s: []const u8) ?level.Theme {
    const tok = firstToken(s);
    if (eql(tok, "transit")) return .transit;
    if (eql(tok, "firewall")) return .firewall;
    if (eql(tok, "core")) return .core;
    if (eql(tok, "undernet")) return .undernet;
    return null;
}

fn parseBool(s: []const u8) ?bool {
    const tok = firstToken(s);
    if (eql(tok, "true") or eql(tok, "1") or eql(tok, "yes") or eql(tok, "on")) return true;
    if (eql(tok, "false") or eql(tok, "0") or eql(tok, "no") or eql(tok, "off")) return false;
    return null;
}

fn phaseName(p: ?cfg.Phase) []const u8 {
    if (p) |ph| return switch (ph) {
        .blue => "blue",
        .red => "red",
    };
    return "none";
}

fn parseMover(s: []const u8) !level.MoverSpec {
    var it = std.mem.tokenizeAny(u8, s, " \t");
    const tx = try nextI32(&it);
    const ty = try nextI32(&it);
    const w = try nextI32(&it);
    const h = try nextI32(&it);
    const dx = try nextI32(&it);
    const dy = try nextI32(&it);
    const period = try nextU32(&it);
    const ph_tok = it.next() orelse "none";
    const phase: ?cfg.Phase =
        if (eql(ph_tok, "none")) null else if (eql(ph_tok, "blue")) .blue else if (eql(ph_tok, "red")) .red else return error.BadMover;
    return .{ .tx = tx, .ty = ty, .w = w, .h = h, .dx = dx, .dy = dy, .period = period, .phase = phase };
}

fn nextI32(it: anytype) !i32 {
    const tok = it.next() orelse return error.BadMover;
    return std.fmt.parseInt(i32, tok, 10) catch return error.BadMover;
}

fn nextU32(it: anytype) !u32 {
    const tok = it.next() orelse return error.BadMover;
    return std.fmt.parseInt(u32, tok, 10) catch return error.BadMover;
}
