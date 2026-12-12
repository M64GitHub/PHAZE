//! Command-line parsing for PHAZE. Turns argv into a `Command` (which mode to
//! run) plus a `GameConfig` (difficulty + flags that apply to every mode), so
//! main() stays a simple parse -> switch.

const std = @import("std");
const cfg = @import("config.zig");

pub const Command = union(enum) {
    run,
    help,
    audio_test,
    shot: Shot,
    title_shot: TitleShot,
    level_shot: LevelShot,
    map: Map,
    gate_shot: GateShot,
    gen_sfx: GenSfx,
    bench: Bench,
    export_levels: ExportLevels,
    export_video: ExportVideo,

    pub const Shot = struct { frames: u32, path: [:0]const u8, spawn_x: ?i32 };
    pub const TitleShot = struct { frames: u32, path: [:0]const u8 };
    pub const LevelShot = struct { idx: usize, frames: u32, path: [:0]const u8 };
    pub const Map = struct { path: [:0]const u8, idx: usize };
    pub const GateShot = struct { path: [:0]const u8 };
    pub const GenSfx = struct { dir: [:0]const u8 };
    pub const Bench = struct { frames: u32 };
    pub const ExportLevels = struct { dir: [:0]const u8 };
    pub const ExportVideo = struct {
        dir: [:0]const u8,
        frames: u32,
        cols: usize, // terminal columns of the recorded screen (rows are fixed)
        title_frames: u32, // title-screen frames before the bot starts the run
        // teaser scenes (tools/teaser.py): where + how the bot plays
        spawn: ?[2]i32 = null, // --at X Y: spawn the player here (world px)
        bot: Bot = .run, // --bot STYLE: the scripted showcase behaviour
        warmup: u32 = 0, // --warmup N: sim N frames before recording starts
        unlock: bool = false, // --unlock: all weapons (seeker + ROTO too)
        no_card: bool = false, // --no-card: skip the sector title card (repeat shots)

        pub const Bot = enum { run, phase, arsenal, roto, boss };
    };
};

pub const Result = struct {
    cmd: Command,
    cfg: cfg.GameConfig,
};

pub const USAGE =
    \\PHAZE — RUN · GUN · FLIP
    \\
    \\Usage: phaze [options]               play (needs a >= 110x38 terminal)
    \\
    \\Options (apply to play and headless modes):
    \\  --difficulty <easy|normal|hard>    set difficulty (default: normal)
    \\  -d <e|n|h>                         short form of --difficulty
    \\  --classic                          original v0.1.0 player sprite
    \\  --player <original|current>        choose the player sprite
    \\  --start <level>                    start at level N (1-based: 1=first, 6=boss)
    \\  --levels <dir>                     play a custom level pack (level-N.txt)
    \\  --kitty | --no-kitty               force kitty keyboard on / off
    \\  --mute                             start muted
    \\  -h, --help                         show this help and exit
    \\
    \\Headless / dev modes:
    \\  --shot <frames> <out.png> [x]      demo-bot N frames -> PNG (opt spawn x)
    \\  --title-shot <frames> <out.png>    title screen at frame N -> PNG
    \\  --levelshot <idx> <frames> <out>   demo-bot on a sector -> PNG
    \\  --map <out.png> [levelIndex]       whole level in one wide PNG
    \\  --export-levels <dir>              dump the built-in levels -> editable pack
    \\  --export-video <dir> <frames> [cols]  record title + demo-bot play as
    \\                                     PNG frames + audio.txt (cols 110-160,
    \\                                     default 132; --title-frames N, 220)
    \\  --gate-shot <out.png>              resize-gate animation -> PNG
    \\  --gen-sfx [dir]                    regenerate assets/sounds/*.wav
    \\  --audio-test                       init audio, play SFX, exit
    \\  --bench [frames]                   timing only, no PNG (default 600)
    \\
;

const Error = error{BadUsage};

pub fn parse(args: [][:0]u8) Error!Result {
    var gc = cfg.GameConfig{};

    // Flags are scanned across ALL args so they compose with any mode
    // (e.g. `--shot 300 out.png --classic`, or `--start 2 -d hard`).
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const a = args[i];
        if (eql(a, "--classic")) {
            gc.classic = true;
        } else if (eql(a, "--player") and i + 1 < args.len) {
            const v = args[i + 1];
            if (eql(v, "original") or eql(v, "orig") or eql(v, "classic")) {
                gc.classic = true;
            } else if (eql(v, "current") or eql(v, "new")) {
                gc.classic = false;
            }
            i += 1;
        } else if ((eql(a, "--difficulty") or eql(a, "-d")) and i + 1 < args.len) {
            if (parseDifficulty(args[i + 1])) |d| gc.difficulty = d;
            i += 1;
        } else if (eql(a, "--kitty")) {
            gc.kitty = .on;
        } else if (eql(a, "--no-kitty")) {
            gc.kitty = .off;
        } else if (eql(a, "--mute")) {
            gc.mute = true;
        } else if (eql(a, "--start") and i + 1 < args.len) {
            gc.start_level = parseInt(usize, args[i + 1]) orelse 0;
            i += 1;
        } else if (eql(a, "--levels") and i + 1 < args.len) {
            gc.levels_dir = args[i + 1];
            i += 1;
        }
    }

    return .{ .cmd = try parseCommand(args), .cfg = gc };
}

fn parseCommand(args: [][:0]u8) Error!Command {
    if (args.len < 2) return .run;
    const a = args[1]; // the mode, when present, is always the first argument

    if (eql(a, "-h") or eql(a, "--help")) return .help;

    if (eql(a, "--shot")) {
        if (args.len < 4) return usageErr("phaze --shot <frames> <out.png> [x]");
        const frames = parseInt(u32, args[2]) orelse
            return usageErr("phaze --shot <frames> <out.png> [x]");
        // optional spawn x; tolerate a trailing flag (e.g. --classic) here
        const spawn_x: ?i32 = if (args.len >= 5) parseInt(i32, args[4]) else null;
        return .{ .shot = .{ .frames = frames, .path = args[3], .spawn_x = spawn_x } };
    }
    if (eql(a, "--title-shot")) {
        if (args.len < 4) return usageErr("phaze --title-shot <frames> <out.png>");
        const frames = parseInt(u32, args[2]) orelse
            return usageErr("phaze --title-shot <frames> <out.png>");
        return .{ .title_shot = .{ .frames = frames, .path = args[3] } };
    }
    if (eql(a, "--levelshot")) {
        if (args.len < 5) return usageErr("phaze --levelshot <idx> <frames> <out.png>");
        const idx = parseInt(usize, args[2]) orelse
            return usageErr("phaze --levelshot <idx> <frames> <out.png>");
        const frames = parseInt(u32, args[3]) orelse
            return usageErr("phaze --levelshot <idx> <frames> <out.png>");
        return .{ .level_shot = .{ .idx = idx, .frames = frames, .path = args[4] } };
    }
    if (eql(a, "--map")) {
        if (args.len < 3) return usageErr("phaze --map <out.png> [levelIndex]");
        const idx: usize = if (args.len >= 4) (parseInt(usize, args[3]) orelse 0) else 0;
        return .{ .map = .{ .path = args[2], .idx = idx } };
    }
    if (eql(a, "--gate-shot")) {
        if (args.len < 3) return usageErr("phaze --gate-shot <out.png>");
        return .{ .gate_shot = .{ .path = args[2] } };
    }
    if (eql(a, "--export-levels")) {
        if (args.len < 3) return usageErr("phaze --export-levels <dir>");
        return .{ .export_levels = .{ .dir = args[2] } };
    }
    if (eql(a, "--export-video")) {
        const use = "phaze --export-video <dir> <frames> [cols] [--title-frames N] [--at X Y] [--bot run|phase|arsenal|roto|boss] [--warmup N] [--unlock] [--no-card]";
        if (args.len < 4) return usageErr(use);
        const frames = parseInt(u32, args[3]) orelse return usageErr(use);
        // optional cols; a trailing flag (e.g. --start 2) is not a number
        const cols: usize = if (args.len >= 5) (parseInt(usize, args[4]) orelse 132) else 132;
        if (cols < cfg.MIN_VIEW_W or cols > cfg.MAX_VIEW_W) return usageErr(use);
        var ev: Command.ExportVideo = .{ .dir = args[2], .frames = frames, .cols = cols, .title_frames = 220 };
        var j: usize = 4;
        while (j < args.len) : (j += 1) {
            const f = args[j];
            const has1 = j + 1 < args.len;
            if (eql(f, "--title-frames") and has1) {
                ev.title_frames = parseInt(u32, args[j + 1]) orelse 220;
            } else if (eql(f, "--warmup") and has1) {
                ev.warmup = parseInt(u32, args[j + 1]) orelse 0;
            } else if (eql(f, "--bot") and has1) {
                ev.bot = std.meta.stringToEnum(Command.ExportVideo.Bot, args[j + 1]) orelse return usageErr(use);
            } else if (eql(f, "--at") and j + 2 < args.len) {
                const x = parseInt(i32, args[j + 1]) orelse return usageErr(use);
                const y = parseInt(i32, args[j + 2]) orelse return usageErr(use);
                ev.spawn = .{ x, y };
            } else if (eql(f, "--unlock")) {
                ev.unlock = true;
            } else if (eql(f, "--no-card")) {
                ev.no_card = true;
            }
        }
        return .{ .export_video = ev };
    }
    if (eql(a, "--gen-sfx")) {
        const dir: [:0]const u8 = if (args.len >= 3) args[2] else "assets/sounds";
        return .{ .gen_sfx = .{ .dir = dir } };
    }
    if (eql(a, "--audio-test")) return .audio_test;
    if (eql(a, "--bench")) {
        const frames: u32 = if (args.len >= 3) (parseInt(u32, args[2]) orelse 600) else 600;
        return .{ .bench = .{ .frames = frames } };
    }

    // Not a headless mode: play. (Flags like --start / -d were handled above.)
    return .run;
}

fn parseDifficulty(s: []const u8) ?cfg.Difficulty {
    if (eql(s, "easy") or eql(s, "e") or eql(s, "0")) return .easy;
    if (eql(s, "normal") or eql(s, "n") or eql(s, "1")) return .normal;
    if (eql(s, "hard") or eql(s, "h") or eql(s, "2")) return .hard;
    return null;
}

fn eql(a: []const u8, b: []const u8) bool {
    return std.mem.eql(u8, a, b);
}

fn parseInt(comptime T: type, s: []const u8) ?T {
    return std.fmt.parseInt(T, s, 10) catch null;
}

fn usageErr(msg: []const u8) Error {
    std.debug.print("usage: {s}\n", .{msg});
    return error.BadUsage;
}
