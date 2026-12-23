//! PHAZE level editor — entry point.
//!
//!   phaze-edit [dir]                  open a level PACK (default: custom-levels)
//!   phaze-edit <file>                 open a single level file directly
//!   phaze-edit --shot <file> <out> [frames] [tx ty] [pal] [scroll] [preview]
//!   phaze-edit --browseshot <dir> <out> [sel]   headless: render the browser
//!   phaze-edit --export <idx> <file>  dump a built-in level to the text format
//!   phaze-edit --new <WxH> <file>     create a blank starter level
//!   phaze-edit --check <file>         load + print a level file's metadata

const std = @import("std");
const leveldata = @import("leveldata.zig");
const levelfile = @import("levelfile.zig");
const editor = @import("editor.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    if (args.len >= 2 and eql(args[1], "--export")) {
        if (args.len < 4) return usage();
        const idx = std.fmt.parseInt(usize, args[2], 10) catch return usage();
        if (idx >= leveldata.LEVELS.len) {
            std.debug.print("level index out of range (0..{d})\n", .{leveldata.LEVELS.len - 1});
            return;
        }
        const def = leveldata.LEVELS[idx];
        try levelfile.saveFile(allocator, args[3], .{
            .name = def.name,
            .theme = def.theme,
            .uses_phase = def.uses_phase,
            .music = def.music,
            .rows = def.data,
            .movers = def.movers,
            .zones = def.zones,
            .skies = def.skies,
            .boots = def.boots,
            .arenas = def.arenas,
            .glows = def.glows,
        });
        std.debug.print("exported LEVELS[{d}] \"{s}\" -> {s}\n", .{ idx, def.name, args[3] });
        return;
    }

    if (args.len >= 2 and eql(args[1], "--new")) {
        if (args.len < 4) return usage();
        const dims = editor.parseDims(args[2]) orelse return usage();
        try editor.createBlank(allocator, args[3], dims.w, dims.h, "NEW");
        std.debug.print("created {d}x{d} blank level -> {s}\n", .{ dims.w, dims.h, args[3] });
        return;
    }

    if (args.len >= 2 and eql(args[1], "--check")) {
        if (args.len < 3) return usage();
        var p = try levelfile.loadFile(allocator, args[2]);
        defer p.deinit();
        std.debug.print(
            "OK  name=\"{s}\" theme={s} phase={} dims={d}x{d} movers={d}\n",
            .{ p.name, @tagName(p.theme), p.uses_phase, p.width, p.height, p.mover_count },
        );
        return;
    }

    if (args.len >= 2 and eql(args[1], "--selftest")) {
        if (args.len < 3) return usage();
        try editor.selfTest(allocator, args[2]);
        return;
    }

    if (args.len >= 2 and eql(args[1], "--shot")) {
        if (args.len < 4) return usage();
        var opts = editor.ShotOpts{};
        if (args.len >= 5) opts.frames = std.fmt.parseInt(u32, args[4], 10) catch 30;
        if (args.len >= 7) {
            opts.cur_tx = std.fmt.parseInt(i32, args[5], 10) catch null;
            opts.cur_ty = std.fmt.parseInt(i32, args[6], 10) catch null;
        }
        for (args) |a| {
            if (eql(a, "pal")) opts.focus_pal = true;
            if (eql(a, "scroll")) opts.move_dx = 1;
            if (eql(a, "preview")) opts.preview = true;
            if (eql(a, "mover")) opts.mover = true;
            if (eql(a, "help")) opts.help = true;
            if (eql(a, "note")) opts.note = true;
            if (eql(a, "resize")) opts.resize = true;
            if (eql(a, "meta")) opts.meta = true;
        }
        try editor.shot(allocator, args[2], args[3], opts);
        return;
    }

    if (args.len >= 2 and eql(args[1], "--browseshot")) {
        if (args.len < 4) return usage();
        const sel: usize = if (args.len >= 5) (std.fmt.parseInt(usize, args[4], 10) catch 0) else 0;
        const prompt: u8 = if (args.len >= 6) (std.fmt.parseInt(u8, args[5], 10) catch 0) else 0;
        try editor.browserShot(allocator, args[2], args[3], sel, prompt);
        return;
    }

    // Interactive. An explicit non-flag arg picks the target; otherwise the
    // default pack dir. A directory opens the browser; a file opens directly;
    // anything else is an error (the dir must exist).
    const target = if (args.len >= 2 and args[1].len > 0 and args[1][0] != '-')
        args[1]
    else
        "custom-levels";

    if (std.fs.cwd().openDir(target, .{})) |dir0| {
        var dir = dir0;
        dir.close();
        try editor.runPack(allocator, target);
        return;
    } else |_| {}

    if (std.fs.cwd().openFile(target, .{})) |fh| {
        fh.close();
        try editor.run(allocator, target);
        return;
    } else |_| {}

    std.debug.print("error: '{s}' is not an existing directory or level file.\n", .{target});
    if (eql(target, "custom-levels"))
        std.debug.print("hint: create one with `phaze-edit --export 0 custom-levels/level-1.txt`\n", .{});
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn usage() void {
    std.debug.print(
        \\PHAZE level editor
        \\  phaze-edit [dir]                  open a level pack (default: custom-levels)
        \\  phaze-edit <file>                 open a single level file
        \\  phaze-edit --export <idx> <file>  dump a built-in level to text
        \\  phaze-edit --new <WxH> <file>     create a blank starter level
        \\  phaze-edit --check <file>         validate + print a level file
        \\
    , .{});
}
