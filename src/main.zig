//! PHAZE — RUN · GUN · FLIP
//! A neon block run'n'gun for the terminal, built on movy.
//!
//! Usage:
//!   smb [--kitty|--no-kitty]     play (needs a >= 110x38 terminal).
//!                                The kitty keyboard protocol (real key
//!                                press/release events) is AUTODETECTED
//!                                via the CSI ? u / DA handshake;
//!                                --kitty forces it on, --no-kitty off.
//!   smb --classic                use the original v0.1.0 player sprite
//!     (alias: --player original|current)  works with --shot etc. too
//!   smb --shot N out.png [x]     headless: demo-bot plays N frames,
//!                                screenshot (optional spawn x in px)
//!   smb --title-shot N out.png   headless: title screen at frame N
//!   smb --map out.png            headless: whole level in one image
//!   smb --bench N                headless: N frames, print timing
//!   smb -d easy|normal|hard      difficulty (also selectable on title)
//!   smb --help                   list every mode and option
//!
//! Controls:
//!   move   <- -> or A/D        jump  ^ / W / K
//!   fire   SPACE / J           weapon 1/2/3 or TAB
//!   shield v / S               flip  F (polarity)
//!   pause  P    restart R      quit  ESC / Q

const std = @import("std");
const movy = @import("movy");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const input = @import("input.zig");
const title = @import("title.zig");
const card = @import("card.zig");
const game_mod = @import("game.zig");
const gate = @import("gate.zig");
const sfxgen = @import("sfxgen.zig");
const cli = @import("cli.zig");
const leveldata = @import("leveldata.zig");
const levelfile = @import("levelfile.zig");

const AppState = enum { title, playing };

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    // All argv parsing lives in cli.zig: it yields the mode to run plus the
    // run configuration (difficulty + flags). main() just dispatches.
    const parsed = cli.parse(args) catch return; // usage already printed
    cfg.active = parsed.cfg;
    cfg.player_classic = parsed.cfg.classic;

    // `--levels <dir>`: load a custom pack and make it the active level set for
    // every mode below (play, --shot, --start ...). Allocated in an arena kept
    // alive for the whole run — the LevelDefs point into it — and freed at exit.
    var pack_arena = std.heap.ArenaAllocator.init(allocator);
    defer pack_arena.deinit();
    if (parsed.cfg.levels_dir) |dir| {
        leveldata.active = levelfile.loadPack(pack_arena.allocator(), dir) catch |err| {
            std.debug.print("PHAZE: could not load level pack '{s}': {s}\n", .{ dir, @errorName(err) });
            return;
        };
    }

    switch (parsed.cmd) {
        .help => std.debug.print("{s}", .{cli.USAGE}),
        .run => try runTerminal(
            allocator,
            parsed.cfg.kitty,
            parsed.cfg.mute,
            parsed.cfg.start_level,
        ),
        .shot => |s| try runHeadless(allocator, s.frames, s.path, false, s.spawn_x, false, 0),
        .title_shot => |s| try runHeadless(allocator, s.frames, s.path, false, null, true, 0),
        .level_shot => |s| try runHeadless(allocator, s.frames, s.path, false, null, false, s.idx),
        .map => |m| try renderMap(allocator, m.path, m.idx),
        .gate_shot => |g| try runGateShot(allocator, g.path),
        .gen_sfx => |g| try sfxgen.generateAll(allocator, g.dir),
        .audio_test => try runAudioTest(),
        .bench => |b| try runHeadless(allocator, b.frames, null, true, null, false, 0),
        .export_levels => |e| try exportLevels(allocator, e.dir),
        .export_video => |e| try runExport(allocator, e, parsed.cfg.start_level),
    }
}

/// `--export-levels <dir>`: dump the built-in LEVELS to the editor's pack
/// format (level-1.txt ...). Edit them in phaze-edit, then play with
/// `phaze --levels <dir>` — or hand a level back for re-integration.
fn exportLevels(allocator: std.mem.Allocator, dir: []const u8) !void {
    for (leveldata.LEVELS, 0..) |def, i| {
        const path = try std.fmt.allocPrint(allocator, "{s}/level-{d}.txt", .{ dir, i + 1 });
        defer allocator.free(path);
        try levelfile.saveFile(allocator, path, .{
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
        std.debug.print("  exported {s}  ->  {s}\n", .{ def.name, path });
    }
    std.debug.print("done: {d} levels -> {s}/  (edit, then `phaze --levels {s}`)\n", .{ leveldata.LEVELS.len, dir, dir });
}

fn runGateShot(allocator: std.mem.Allocator, path: [:0]const u8) !void {
    const frame = try movy.Frame.init(allocator, 100, 66);
    defer frame.deinit();
    var t: f32 = 0;
    var i: u32 = 0;
    while (i < 24) : (i += 1) {
        frame.beginFrame();
        gate.renderScene(frame, 100, 33, t);
        frame.composite();
        t += 0.12;
    }
    try frame.savePng(allocator, path.ptr, 6);
    std.debug.print("saved {s}\n", .{path});
}

fn runAudioTest() !void {
    const audio = @import("audio.zig");
    var mgr = audio.Manager{};
    mgr.start(MUSIC_PATH);
    std.debug.print("audio live: {}\n", .{mgr.live});
    audio.report(MUSIC_PATH);
    const seq = [_]audio.Sound{
        .pulse,     .bolt,          .disc,  .rail,    .stomp,
        .explosion, .explosion_big, .slam,  .jump,    .land,
        .cube,      .cell,          .checkpoint, .powerup, .portal,
        .flip,      .seeker,        .roto,  .hit,    .hurt,
        .teleport,  .roto_open,     .shield_up,      .shield_down,   .death,
    };
    for (seq) |s| {
        mgr.playFlat(s);
        std.Thread.sleep(450 * std.time.ns_per_ms);
    }
    mgr.deinit();
    std.debug.print("audio test done\n", .{});
}

// ---------------------------------------------------------------- headless

/// Scripted demo bot: runs right, hops, shoots — exercises the systems so
/// screenshots show real gameplay.
fn botInput(in: *input.Input, i: u32) void {
    if (i == 0) in.god = true; // toggle god on, bot is fearless not skilled
    in.right = 2;
    if (i % 42 == 0) in.jump_buf = 5;
    if (i % 80 < 22) in.fire = 2;
    if (i % 55 == 0) in.flip = true; // exercise polarity on phase levels
    if (i == 300) in.weapon = 1;
    if (i == 460) in.weapon = 0;
    if (i == 700) in.weapon = 2;
    if (i == 706) in.fire = 2;
}

/// movy.Screen.init paints a clear-screen block to stdout (it expects a live
/// terminal); the export has none, so that output goes to /dev/null.
fn initScreenQuiet(allocator: std.mem.Allocator, cols: usize, rows: usize) !movy.Screen {
    const saved = try std.posix.dup(std.posix.STDOUT_FILENO);
    defer std.posix.close(saved);
    const devnull = try std.posix.openZ("/dev/null", .{ .ACCMODE = .WRONLY }, 0);
    try std.posix.dup2(devnull, std.posix.STDOUT_FILENO);
    std.posix.close(devnull);
    defer std.posix.dup2(saved, std.posix.STDOUT_FILENO) catch {};
    return movy.Screen.init(allocator, cols, rows);
}

/// The export's bot: the demo bot's shooting, plus a lookahead mover (`smartMove`)
/// that only jumps where it lands, so a recording travels the sector instead of
/// falling into pits (god mode would teleport it back to the spawn each time).
fn exportBotInput(in: *input.Input, i: u32, game: *game_mod.Game) void {
    botInput(in, i);
    smartMove(in, game);
}

/// A scripted move for the lookahead: hold `dir` (+1 right, 0 none, -1 left)
/// for `hold` frames, pressing jump at frame `jump_at` (null = never). With a
/// jump, the direction is held until the landing instead. Afterwards the plan
/// lets go: it judges only the next move, not every pit beyond it.
const MovePlan = struct { dir: i32, jump_at: ?u32 = null, hold: u32 = 18 };

/// Run a copy of the player through `plan` for `horizon` frames on the live
/// level (Player.update only reads it). Returns the px gained to the right, or
/// null if the plan hits a hazard / pit or isn't standing on something at the
/// end (`need_ground`).
fn simPlan(game: *game_mod.Game, plan: MovePlan, horizon: u32, need_ground: bool) ?i32 {
    var p = game.plr;
    const x0 = p.pxX();
    const pit_y = game.lvl.h * cfg.TILE;
    var jumped = false;
    var holding = true;
    var t: u32 = 0;
    while (t < horizon) : (t += 1) {
        if (plan.jump_at != null) {
            if (jumped and p.on_ground) holding = false; // landed: let go
        } else if (t >= plan.hold) holding = false;
        var tin = input.Input{};
        if (holding) {
            if (plan.dir > 0) tin.right = 2 else if (plan.dir < 0) tin.left = 2;
        }
        if (plan.jump_at) |j| if (t == j) {
            tin.jump_buf = 5;
        };
        const ev = p.update(&tin, game.lvl, false);
        if (ev.jumped) jumped = true;
        if (ev.died or p.pxY() > pit_y) return null;
    }
    if (need_ground and !p.on_ground) return null;
    if (plan.jump_at != null and !jumped) return null; // the jump never fired
    return p.pxX() - x0;
}

/// Teaser/export movement: head right, but look ~1.2 s ahead. On the ground,
/// compare "keep running" with "jump now / in k frames" and take the safe plan
/// that gets furthest (a jump only wins if it clearly beats running); in the
/// air, steer right / coast / back off to land on the platform, not past it.
/// No safe plan: try again allowing a long drop (vertical sectors), else stop
/// at the edge rather than walk into the pit.
fn smartMove(in: *input.Input, game: *game_mod.Game) void {
    in.left = 0;
    in.right = 0;
    in.jump_buf = 0;
    const p = &game.plr;
    if (p.on_ground) {
        var best: ?i32 = null;
        var best_jump: ?u32 = null;
        var pass: u32 = 0;
        while (pass < 2 and best == null) : (pass += 1) {
            const horizon: u32 = if (pass == 0) 75 else 150;
            const ground = pass == 0;
            // run on if any run-then-brake is safe (shorter holds = creep
            // up to an edge, where only a jump stays safe)
            for ([_]u32{ 18, 10, 5, 2 }) |hold| {
                if (simPlan(game, .{ .dir = 1, .hold = hold }, horizon, ground)) |g| {
                    best = g;
                    best_jump = null;
                    break;
                }
            }
            var k: u32 = 0;
            while (k <= 24) : (k += 2) {
                const g = simPlan(game, .{ .dir = 1, .jump_at = k }, horizon, ground) orelse continue;
                // a jump has to clearly beat running (walls, gaps, steps)
                if (best == null or g > best.? + 3) {
                    best = g;
                    best_jump = k;
                }
            }
        }
        if (best) |g| {
            if (g > 0 or best_jump != null) in.right = 2;
            if (best_jump) |k| if (k == 0) {
                in.jump_buf = 5;
            };
        }
        return;
    }
    // just walked off an edge: coyote frames still allow the planned jump
    if (p.coyote > 0 and p.vy >= 0) {
        if (simPlan(game, .{ .dir = 1, .jump_at = 0 }, 90, true) != null) {
            in.right = 2;
            in.jump_buf = 5;
            return;
        }
    }
    // airborne: pick the steer that lands safely furthest right
    var best: ?i32 = null;
    var dir: i32 = 1;
    for ([_]i32{ 1, 0, -1 }) |d| {
        const g = simPlan(game, .{ .dir = d, .hold = 90 }, 90, true) orelse continue;
        if (best == null or g > best.?) {
            best = g;
            dir = d;
        }
    }
    if (dir > 0) in.right = 2 else if (dir < 0) in.left = 2;
}

/// Teaser scenes (`--export-video ... --bot STYLE`, driven by tools/teaser.py):
/// scripted showcase behaviours. All play in god mode (the HUD tag is hidden).
fn sceneBotInput(in: *input.Input, i: u32, game: *game_mod.Game, style: cli.Command.ExportVideo.Bot) void {
    if (i == 0) in.god = true;
    switch (style) {
        // the export bot: run right, hop ledges/walls, shoot, flip now and then
        .run => exportBotInput(in, i, game),
        // run + flip polarity on a fast beat (FIREWALL palette swap + chroma)
        .phase => {
            exportBotInput(in, i, game);
            in.flip = (i % 40 == 20);
            in.fire = 2;
        },
        // run + cycle pulse -> disc -> rail -> seeker, firing in bursts
        .arsenal => {
            exportBotInput(in, i, game);
            in.flip = false;
            const order = [_]u8{ 0, 1, 2, 3 };
            if (i % 70 == 0) in.weapon = order[(i / 70) % order.len];
            in.fire = if (i % 70 < 50) 2 else 0;
            game.cells = cfg.RAIL_CELLS_MAX;
        },
        // plant and sweep the ROTO beam left/right over the upper hemisphere
        .roto => {
            if (i == 0) in.weapon = 4;
            in.fire = 2;
            // ~2 s per sweep, starting toward the right
            if ((i / 110) % 2 == 0) in.right = 2 else in.left = 2;
            game.roto_meter = cfg.active.difficulty.params().roto_meter_max; // a video, not a fight
        },
        // boss arena: shield up, plant the ROTO and track the boss (or a split
        // core) with the beam, flipping whenever the target is immune; every
        // couple of seconds unplant, reposition under it and pepper it with seekers.
        .boss => {
            const b = &game.boss;
            const p = &game.plr;
            if (i == 0) {
                game.shields = 2;
                // the ROTO shreds it: extra HP so the fight lasts ~9 s
                b.nodes[0].hp = @divTrunc(b.total_max * 16, 10);
            }
            // keep the energy flare up the whole fight
            if (!game.shield_active) in.down_press = true;
            game.shield_timer = cfg.SHIELD_DURATION;
            game.roto_meter = cfg.active.difficulty.params().roto_meter_max;
            game.cells = cfg.RAIL_CELLS_MAX;

            // target: the first live node (the big core, then the split cores)
            var ti: ?usize = null;
            for (b.nodes, 0..) |n, k| if (n.alive) {
                ti = k;
                break;
            };
            const t = b.nodes[ti orelse return];
            if (!b.exposed and t.phase == p.phase) in.flip = true;

            const ox: f32 = @floatFromInt(p.centerX());
            const oy: f32 = @floatFromInt(p.centerY() - 1);
            if (i % 180 < 110) {
                // planted ROTO, beam steered toward the target
                in.weapon = 4;
                in.fire = 2;
                const want = std.math.clamp(std.math.atan2(t.cy - oy, t.cx - ox), -std.math.pi, 0);
                if (want < game.roto_angle - 0.04) in.left = 2 else if (want > game.roto_angle + 0.04) in.right = 2;
            } else {
                // reposition under the target, seekers out
                in.weapon = 3;
                in.fire = 2;
                if (t.cx > ox + 6) in.right = 2 else if (t.cx < ox - 6) in.left = 2;
            }
        },
    }
}

fn runHeadless(
    allocator: std.mem.Allocator,
    frames: u32,
    shot_path: ?[:0]const u8,
    bench: bool,
    start_x: ?i32,
    title_mode: bool,
    level_index: usize,
) !void {
    const frame = try movy.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    const game = try game_mod.Game.init(allocator);
    defer game.deinit();

    if (level_index != 0) try game.devGoto(level_index);
    if (title_mode) game.card.reset(); // title-shot: no card behind the logo

    if (start_x) |sx| {
        game.plr.spawnAt(sx, 20);
        game.respawn_x = sx;
        game.respawn_y = 20;
    }

    var in = input.Input{};

    var timer = try std.time.Timer.start();
    var i: u32 = 0;
    while (i < frames) : (i += 1) {
        in.newFrame();
        if (!title_mode) botInput(&in, i);
        try game.update(&in);
        frame.beginFrame();
        game.render(frame);
        if (title_mode) title.render(frame, i);
        frame.composite();
    }
    const total_ns = timer.read();

    if (bench) {
        const ms_per_frame = @as(f64, @floatFromInt(total_ns)) /
            @as(f64, @floatFromInt(frames)) / 1_000_000.0;
        std.debug.print(
            "bench: {d} frames, {d:.3} ms/frame ({d:.0} fps headroom)\n",
            .{ frames, ms_per_frame, 1000.0 / ms_per_frame },
        );
    }

    if (shot_path) |path| {
        try frame.savePng(allocator, path.ptr, 6);
        std.debug.print("saved {s} (player at x={d})\n", .{
            path,
            game.plr.pxX(),
        });
    }
}

/// `--export-video DIR FRAMES [cols]`: record the game as a video, frame by
/// frame (movy.VideoExport -> DIR/frame_NNNNNN.png). It runs the same screen,
/// overlays and text as the live game on the fixed 60 fps clock (one game step
/// per frame, never the wall clock): the title screen for `title_frames`, then
/// START into the run, which the demo bot plays. There is no audio device, so
/// the music switches and SFX go to a cue sheet, DIR/audio.txt.
fn runExport(allocator: std.mem.Allocator, opt: cli.Command.ExportVideo, start_level: usize) !void {
    cfg.view_w = @intCast(opt.cols);
    const view_rows: usize = @intCast(@divTrunc(cfg.VIEW_H, 2));

    var screen = try initScreenQuiet(allocator, opt.cols, view_rows);
    defer screen.deinit(allocator);
    screen.setScreenMode(movy.Screen.Mode.bgcolor);
    screen.bg_color = .{ .r = 0, .g = 0, .b = 0 };

    const frame = try movy.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    const game = try game_mod.Game.init(allocator);
    defer game.deinit();
    game.card.reset(); // no sector card behind the title logo

    const ve = try movy.VideoExport.init(allocator, opt.cols, view_rows, .{ .out_dir = opt.dir });
    defer ve.deinit();

    var rec = @import("audio.zig").Recorder{ .allocator = allocator };
    defer rec.deinit();
    game.audio.rec = &rec;
    if (opt.title_frames > 0) game.audio.playMusic(TITLE_MUSIC);

    var tty = Tty{ .screen = &screen, .col0 = 0, .row0 = 0 };
    var in = input.Input{};
    var app: AppState = .title;
    var title_t: u32 = 0;
    var ui_t: u32 = 0;
    var bot_i: u32 = 0;

    std.debug.print("exporting {d} frames ({d}x{d} cells -> {d}x{d} px) to {s}/\n", .{
        opt.frames, opt.cols, view_rows, ve.img_w, ve.img_h, opt.dir,
    });
    while (ve.frame_n < opt.frames) {
        rec.frame = ve.frame_n;
        ui_t +%= 1;
        in.newFrame();
        if (app == .title and ve.frame_n >= opt.title_frames) {
            // START, as the title's confirm does (difficulty from -d)
            try game.restartLevel();
            if (start_level > 1) try game.devGoto(start_level - 1);
            app = .playing;
            if (opt.unlock) game.unlocked = @splat(true);
            if (opt.no_card) game.card.reset();
            if (opt.spawn) |sp| {
                game.plr.spawnAt(sp[0], sp[1]);
                game.respawn_x = sp[0];
                game.respawn_y = sp[1];
                game.cam.snap( // no pan from the level start
                    @floatFromInt(game.plr.centerX()),
                    @floatFromInt(game.plr.centerY()),
                    game.lvl.w * cfg.TILE,
                    game.lvl.h * cfg.TILE,
                );
            }
            // teaser scene: settle the sim off-camera, with the cue sheet off
            if (opt.warmup > 0) {
                game.audio.rec = null;
                var w: u32 = 0;
                while (w < opt.warmup) : (w += 1) {
                    in.newFrame();
                    sceneBotInput(&in, bot_i, game, opt.bot);
                    bot_i += 1;
                    try game.update(&in);
                    frame.beginFrame(); // keep the persistent glow buffer warm
                    game.render(frame);
                    frame.composite();
                }
                game.audio.rec = &rec;
                in.newFrame();
            }
        }
        switch (app) {
            .title => {
                title_t +%= 1;
                try game.update(&in);
            },
            .playing => {
                sceneBotInput(&in, bot_i, game, opt.bot);
                bot_i += 1;
                try game.update(&in);
            },
        }

        const ov = Overlay{
            .app = app,
            .sel_diff = cfg.active.difficulty,
            .title_t = title_t,
            .paused = false,
            .ui_t = ui_t,
            .kitty = false,
            .show_god = false,
        };
        frame.beginFrame();
        game.render(frame);
        if (app == .title) title.render(frame, title_t);
        drawFrameOverlays(frame, game, ov);
        frame.composite();

        try screen.renderInit();
        try screen.addRenderSurface(allocator, frame.surface);
        screen.render();
        drawOverlays(&tty, game, ov);

        try ve.writeFrame(screen.output_surface);
        if (ve.frame_n % 300 == 0) std.debug.print("  {d}/{d}  sector {d} x={d}\n", .{
            ve.frame_n, opt.frames, game.levelNumber(), game.plr.pxX(),
        });
    }

    const cue_path = try std.fmt.allocPrint(allocator, "{s}/audio.txt", .{opt.dir});
    defer allocator.free(cue_path);
    try rec.save(cue_path, ve.frame_n);
    std.debug.print("done: {d} frames + {s} (bot ended in sector {d}, x={d})\n", .{
        ve.frame_n, cue_path, game.levelNumber(), game.plr.pxX(),
    });
}

/// Dev tool: render the whole level into one wide PNG (every junction
/// visible at once).
fn renderMap(
    allocator: std.mem.Allocator,
    path: [:0]const u8,
    level_index: usize,
) !void {
    const game = try game_mod.Game.init(allocator);
    defer game.deinit();
    if (level_index != 0) try game.devGoto(level_index);
    game.card.reset(); // the wide map shot shouldn't show a title card

    cfg.view_w = game.lvl.w * cfg.TILE; // see everything (full width)
    const fh = @max(cfg.VIEW_H, game.lvl.h * cfg.TILE + cfg.HUD_H); // full height too
    const frame = try movy.Frame.init(allocator, cfg.view_w, fh);
    defer frame.deinit();

    var in = input.Input{};
    var i: u32 = 0;
    while (i < 90) : (i += 1) {
        in.newFrame();
        try game.update(&in);
        game.cam.x = 0; // pin to top-left so the whole level is in frame
        game.cam.y = 0;
        game.cam.shake_x = 0;
        game.cam.shake_y = 0;
        frame.beginFrame();
        game.render(frame);
        frame.composite();
    }
    try frame.savePng(allocator, path.ptr, 3);
    std.debug.print("saved {s}\n", .{path});
}

// ---------------------------------------------------------------- terminal

const TXT_BRIGHT = movy.core.types.Rgb{ .r = 0xd9, .g = 0xf7, .b = 0xff };
const TXT_DIM = movy.core.types.Rgb{ .r = 0x4a, .g = 0x6e, .b = 0x80 };
const TXT_BG = movy.core.types.Rgb{ .r = 2, .g = 5, .b = 10 };
const TXT_GOLD = movy.core.types.Rgb{ .r = 0xff, .g = 0xc8, .b = 0x66 };
const TXT_GREEN = movy.core.types.Rgb{ .r = 0x5a, .g = 0xff, .b = 0x6a };
const TXT_GREEN_DIM = movy.core.types.Rgb{ .r = 0x2a, .g = 0x6e, .b = 0x34 };

const Tty = struct {
    screen: *movy.Screen,
    col0: usize,
    row0: usize,

    fn put(self: *Tty, str: []const u8, col: usize, row: usize, fg: movy.core.types.Rgb) void {
        _ = self.screen.output_surface.putStrXY(
            str,
            self.col0 + col,
            self.row0 + row,
            fg,
            TXT_BG,
        );
    }

    fn center(self: *Tty, str: []const u8, row: usize, fg: movy.core.types.Rgb) void {
        const w: usize = @intCast(cfg.view_w);
        const col = (w -| str.len) / 2;
        self.put(str, col, row, fg);
    }

    /// A centred line that types itself, t frames in, at the cursor of a C64: a
    /// space in reverse, solid while it types and blinking when it waits.
    fn typeIn(self: *Tty, str: []const u8, t: u32, row: usize, fg: movy.core.types.Rgb) void {
        const w: usize = @intCast(cfg.view_w);
        const col = (w -| (str.len + 1)) / 2;
        const n = @min(t / 3, str.len);
        self.put(str[0..n], col, row, fg);
        if (n < str.len or (t / 20) % 2 == 0)
            _ = self.screen.output_surface.putStrXY(" ", self.col0 + col + n, self.row0 + row, fg, fg);
    }
};

const MUSIC_PATH = "assets/music/music1.mp3"; // --audio-test bed track
// Title/intro screen track. Hands off to the level's own track on START, and
// is restored when a run ends and we return to the title.
const TITLE_MUSIC = "assets/music/musicI.mp3";

const MOTTO = "10 PRINT \"AND WHAT ELSE COULD IT DO?\"";
const CREDIT_TURN: u32 = 300; // frames each last line of the title screen stays
const HEADLINE_Y: i32 = 12; // screen-y of a modal headline's top row
const SCORE_ROLL_START: u32 = 95; // victory state_t when the FINAL SCORE starts rolling
const SCORE_ROLL_LEN: f32 = 55.0; // frames the roll takes

/// A modal screen overlay drawn into the frame: dim the world to `scrim`, then
/// a glowing pixel headline that breathes, eased in by `b` (0..1). The stats
/// and prompt below it are layered on afterwards as tty text.
fn drawScreen(f: *movy.Frame, headline: []const u8, col: pal.V3, scrim: f32, ui_t: u32, b: f32) void {
    const m = 1.0 - (1.0 - scrim) * b; // ease the dim in alongside the fade
    f.shadeRect(0, 0, cfg.view_w, cfg.VIEW_H, m);
    const t = @as(f32, @floatFromInt(ui_t));
    const puls = 0.85 + 0.15 * @sin(t * 0.11);
    const bright = b * puls;
    _ = card.drawCentered(f, headline, HEADLINE_Y, 3, col.scale(bright), col.scale(0.55 * bright));
}

/// One-line run debrief for the end screens: enemies, cubes, shards, time.
fn runStats(buf: []u8, game: *game_mod.Game) []const u8 {
    const secs = game.run_frames / 60;
    return std.fmt.bufPrint(buf, "ENEMIES {d}   CUBES {d}   SHARDS {d}   TIME {d}:{d:0>2}", .{
        game.stat_kills, game.stat_cubes, game.stat_shards, secs / 60, secs % 60,
    }) catch "";
}

/// One-line per-sector wrap-up (light debrief) shown under the SECTOR CLEARED
/// card: what you did in the sector you just finished.
fn sectorStats(buf: []u8, game: *game_mod.Game) []const u8 {
    const secs = (game.run_frames -| game.sector_start_frame) / 60;
    return std.fmt.bufPrint(buf, "ENEMIES {d}   CUBES {d}   TIME {d}:{d:0>2}", .{
        game.sector_kills, game.sector_cubes, secs / 60, secs % 60,
    }) catch "";
}

/// The UI state the overlays read, shared by the live game and --export-video.
const Overlay = struct {
    app: AppState,
    sel_diff: cfg.Difficulty,
    title_t: u32,
    paused: bool,
    ui_t: u32,
    kitty: bool,
    show_god: bool = true, // the export hides the bot's " [GOD]" HUD tag
};

/// Pixel overlays drawn into the frame before composite (so they bloom).
fn drawFrameOverlays(frame: *movy.Frame, game: *game_mod.Game, ov: Overlay) void {
    // modal screen overlays — a dimming scrim + a glowing pixel headline,
    // drawn into the frame (so they bloom + screenshot-verify); stats and
    // prompts are layered on as tty text after compositing.
    if (ov.app == .playing) {
        if (ov.paused) {
            drawScreen(frame, "PAUSED", pal.v3(0.55, 0.78, 1.00), 0.42, ov.ui_t, 1.0);
        } else if (game.state == .game_over and game.state_t > 22) {
            const b = std.math.clamp(@as(f32, @floatFromInt(game.state_t - 22)) / 16.0, 0.0, 1.0);
            drawScreen(frame, "GAME OVER", pal.v3(1.00, 0.42, 0.36), 0.34, ov.ui_t, b);
        } else if (game.state == .level_done and game.isLastLevel() and game.state_t > 60) {
            const gold = pal.v3(1.00, 0.86, 0.40);
            const b = std.math.clamp(@as(f32, @floatFromInt(game.state_t - 60)) / 22.0, 0.0, 1.0);
            drawScreen(frame, "SYSTEM CLEAR", gold, 0.30, ov.ui_t, b);
            // the centrepiece: a big FINAL SCORE that rolls up, scored by a
            // rising tally tick and capped with the arp when it lands.
            if (game.state_t >= SCORE_ROLL_START) {
                const roll = std.math.clamp(@as(f32, @floatFromInt(game.state_t - SCORE_ROLL_START)) / SCORE_ROLL_LEN, 0.0, 1.0);
                const shown: u32 = @intFromFloat(@as(f32, @floatFromInt(game.score)) * roll);
                var scb: [10]u8 = undefined;
                const ss = std.fmt.bufPrint(&scb, "{d:0>6}", .{shown}) catch "000000";
                const puls = 0.85 + 0.15 * @sin(@as(f32, @floatFromInt(ov.ui_t)) * 0.18);
                _ = card.drawCentered(frame, ss, 30, 2, gold.scale(puls), gold.scale(0.16 * puls));
                if (!ov.paused) {
                    if (roll < 1.0 and game.state_t % 3 == 0)
                        game.audio.playPitched(.tally, 0.90 + 1.05 * roll);
                    if (game.state_t == SCORE_ROLL_START + @as(u32, @intFromFloat(SCORE_ROLL_LEN)))
                        game.audio.playFlat(.bonus);
                }
            }
        }
    }
}

/// Terminal-text overlays (HUD labels, title menu, screen stats/prompts),
/// written into the Screen's output surface after screen.render().
fn drawOverlays(tty: *Tty, game: *game_mod.Game, ov: Overlay) void {
    var hud_buf: [96]u8 = undefined;
    switch (ov.app) {
        .title => {
            if (title.assembled(ov.title_t)) {
                tty.center("R U N      G U N      F L I P", 19, TXT_GOLD);

                // difficulty selector — up/down to choose, space to run
                tty.center("-  D I F F I C U L T Y  -", 22, TXT_DIM);
                for ([_]cfg.Difficulty{ .easy, .normal, .hard }, 0..) |d, di| {
                    const row: usize = 24 + di;
                    if (d == ov.sel_diff) {
                        var lb: [24]u8 = undefined;
                        const s = std.fmt.bufPrint(&lb, "[ {s} ]", .{d.label()}) catch d.label();
                        tty.center(s, row, TXT_GOLD);
                    } else {
                        tty.center(d.label(), row, TXT_DIM);
                    }
                }
                // live flavour line for the highlighted difficulty
                var dd: [40]u8 = undefined;
                const flav: []const u8 = switch (ov.sel_diff) {
                    .easy => "a gentle warm-up",
                    .normal => "the intended run",
                    .hard => "no mercy",
                };
                const desc = std.fmt.bufPrint(&dd, "{d} LIVES  -  {s}", .{
                    ov.sel_diff.params().start_lives, flav,
                }) catch flav;
                tty.center(desc, 27, TXT_DIM);

                if ((ov.title_t / 26) % 2 == 0) {
                    tty.center(">>  PRESS SPACE TO RUN  <<", 29, TXT_GOLD);
                }
                tty.center("up/down: difficulty    move A/D - arrows    jump W/K/up", 31, TXT_DIM);
                tty.center("fire SPACE/J    flip F    down: shield    weapon 1-5", 33, TXT_DIM);
                // last line, taking turns: the engine, the makers, the motto, the keyboard
                const turn = (ov.title_t / CREDIT_TURN) % @as(u32, if (ov.kitty) 4 else 3);
                switch (turn) {
                    0 => tty.center("built on movy, the terminal graphics engine    -    github.com/M64GitHub/movy", 35, TXT_DIM),
                    1 => tty.center("a game by m64    -    code: Claude    -    music: m64 x Suno", 35, TXT_DIM),
                    2 => tty.typeIn(MOTTO, ov.title_t % CREDIT_TURN, 35, TXT_DIM),
                    else => tty.center("[ kitty keyboard: exact key events ]", 35, TXT_DIM),
                }
            }
        },
        .playing => {
            // HUD text lane (top terminal row); the glowing widget lane
            // below it is drawn into the frame by game.renderHud. Columns
            // are laid out so the labels never overlap down to a 110-wide
            // terminal: SCORE left, PHASE left-centre, WEAPON centred over
            // its pips, SHIELD + difficulty anchored to the right.
            const w_u: usize = @intCast(cfg.view_w);

            // SCORE — left
            const score_s = std.fmt.bufPrint(
                &hud_buf,
                "SCORE {d:0>6}",
                .{game.score},
            ) catch "SCORE";
            _ = tty.screen.output_surface.putStrXYTransparent(
                score_s,
                tty.col0 + 1,
                tty.row0,
                TXT_BRIGHT,
                TXT_BG,
            );

            // WEAPON name — centred over the pip row
            var wbuf: [12]u8 = undefined;
            const wlabel: []const u8 = if (game.cur_weapon == .rail)
                std.fmt.bufPrint(&wbuf, "RAIL x{d}", .{game.cells}) catch "RAIL"
            else
                game.cur_weapon.name();
            _ = tty.screen.output_surface.putStrXYTransparent(
                wlabel,
                tty.col0 + (w_u -| wlabel.len) / 2,
                tty.row0,
                TXT_BRIGHT,
                TXT_BG,
            );

            // DIFFICULTY (+ GOD) — far-right corner, dim
            var dbuf: [20]u8 = undefined;
            const dlabel = std.fmt.bufPrint(&dbuf, "{s}{s}", .{
                cfg.active.difficulty.label(),
                if (game.god and ov.show_god) " [GOD]" else "",
            }) catch cfg.active.difficulty.label();
            const dx: usize = w_u -| (dlabel.len + 1);
            _ = tty.screen.output_surface.putStrXYTransparent(
                dlabel,
                tty.col0 + dx,
                tty.row0,
                TXT_DIM,
                TXT_BG,
            );

            // SECTOR n/N — persistent sector progress, gold, just left of
            // the difficulty tag (anchored to dx so god-mode can't collide)
            var lbuf: [16]u8 = undefined;
            const lstr = std.fmt.bufPrint(&lbuf, "SECTOR {d}/{d}", .{
                game.levelNumber(), game.levelCount(),
            }) catch "SECTOR";
            _ = tty.screen.output_surface.putStrXYTransparent(
                lstr,
                tty.col0 + (dx -| (lstr.len + 2)),
                tty.row0,
                TXT_GOLD,
                TXT_BG,
            );

            // SHIELD count — green "SHIELD xN", sitting directly over its
            // bar (both anchored at W - HUD_SHIELD_RX; see game.renderHud)
            const sh_total: u8 = game.shields +
                @as(u8, if (game.shield_timer > 0) 1 else 0);
            if (sh_total > 0) {
                var sbuf: [16]u8 = undefined;
                const sstr = std.fmt.bufPrint(&sbuf, "SHIELD x{d}", .{sh_total}) catch "SHIELD";
                const sx: usize = @intCast(cfg.view_w - cfg.HUD_SHIELD_RX);
                _ = tty.screen.output_surface.putStrXYTransparent(
                    sstr,
                    tty.col0 + sx,
                    tty.row0,
                    if (game.shield_active) TXT_GREEN else TXT_GREEN_DIM,
                    TXT_BG,
                );
            }

            // PHASE — left-centre, colour-coded (FIREWALL sectors only)
            if (game.lvl.uses_phase) {
                const red = game.plr.phase == .red;
                const lbl = if (red) "PHASE:RED" else "PHASE:BLUE";
                const col = if (red)
                    movy.core.types.Rgb{ .r = 0xff, .g = 0x9a, .b = 0x3a }
                else
                    movy.core.types.Rgb{ .r = 0x5a, .g = 0xd8, .b = 0xff };
                _ = tty.screen.output_surface.putStrXYTransparent(
                    lbl,
                    tty.col0 + 15,
                    tty.row0,
                    col,
                    TXT_BG,
                );
            }

            // The PAUSED / GAME OVER / SYSTEM CLEAR headlines are now glowing
            // pixel text (drawScreen, pre-composite); here we lay the stats
            // and prompts beneath them. Blinks run off the free clock ov.ui_t.
            const blink = (ov.ui_t / 26) % 2 == 0;
            var sbuf2: [48]u8 = undefined;
            var stbuf: [64]u8 = undefined;
            if (ov.paused) {
                if (blink) tty.center("PRESS P  -  RESUME", 20, TXT_GOLD);
                tty.center("ESC quit    R restart    M music    X fx", 22, TXT_DIM);
            }
            // light level wrap-up: the SECTOR CLEARED card (pixel) gets a
            // one-line per-sector recap under it before the next sector loads
            if (game.state == .level_done and !game.isLastLevel() and game.state_t > 30) {
                tty.center(sectorStats(&stbuf, game), 17, TXT_DIM);
            }
            if (game.state == .game_over and game.state_t > 40) {
                const s = std.fmt.bufPrint(&hud_buf, "FINAL SCORE {d}", .{game.score}) catch "FINAL SCORE";
                tty.center(s, 19, TXT_BRIGHT);
                const s2 = std.fmt.bufPrint(&sbuf2, "SECTOR REACHED {d} / {d}", .{
                    game.levelNumber(), game.levelCount(),
                }) catch "";
                tty.center(s2, 20, TXT_DIM);
                tty.center(runStats(&stbuf, game), 21, TXT_DIM);
                if (blink) tty.center("PRESS SPACE  -  RETURN TO TITLE", 22, TXT_GOLD);
            }
            if (game.state == .level_done and game.isLastLevel() and
                game.state_t > 90)
            {
                // headline + the rolling FINAL SCORE are pixel text (pre-
                // composite); the run stats + bonuses reveal in sequence here.
                if (game.state_t > 110) tty.center(runStats(&stbuf, game), 23, TXT_DIM);
                if (game.state_t > 130 and (game.bonus_nodeath > 0 or game.bonus_lives > 0)) {
                    const bs = std.fmt.bufPrint(&sbuf2, "NO-DEATH +{d}    LIVES +{d}", .{
                        game.bonus_nodeath, game.bonus_lives,
                    }) catch "";
                    tty.center(bs, 24, TXT_GOLD);
                }
                if (blink and game.state_t > 155)
                    tty.center("PRESS SPACE  -  RETURN TO TITLE", 26, TXT_GOLD);
            }
        },
    }
}

fn runTerminal(
    allocator: std.mem.Allocator,
    kitty_arg: cfg.KittyArg,
    mute: bool,
    start_level: usize,
) !void {
    var terminal_size = try movy.terminal.getSize();
    if (terminal_size.width < gate.GATE_MIN_COLS or
        terminal_size.height < gate.GATE_MIN_ROWS)
    {
        // too small even for the animated resize gate
        std.debug.print(
            "PHAZE needs a terminal of at least {d}x{d} cells " ++
                "(yours is {d}x{d}).\n" ++
                "Zoom out (cmd/ctrl + minus) or enlarge the window.\n",
            .{
                cfg.MIN_TERM_COLS,
                cfg.MIN_TERM_ROWS,
                terminal_size.width,
                terminal_size.height,
            },
        );
        return;
    }

    try movy.terminal.beginRawMode();
    defer movy.terminal.endRawMode();
    try movy.terminal.beginAlternateScreen();
    defer movy.terminal.endAlternateScreen();

    // movy enables all-motion mouse reporting; we don't use the mouse,
    // and motion floods stdin — switch it off.
    _ = try std.posix.write(
        std.posix.STDOUT_FILENO,
        "\x1b[?1003l\x1b[?1006l\x1b[?1000l",
    );

    // kitty keyboard protocol: real press/release events on supporting
    // terminals (must be pushed inside the alternate screen)
    const kitty = switch (kitty_arg) {
        .on => true,
        .off => false,
        .auto => movy.input.detectKittyKeyboard(300),
    };
    if (kitty) movy.input.enableKittyKeyboard();
    defer if (kitty) movy.input.disableKittyKeyboard();

    // animated resize gate: waits (with style) until the terminal fits
    if (try gate.run(allocator) == .quit) return;
    _ = try std.posix.write(std.posix.STDOUT_FILENO, "\x1b[2J");
    terminal_size = try movy.terminal.getSize();

    // adapt viewport width to the terminal (uses full width up to the cap)
    cfg.view_w = std.math.clamp(
        @as(i32, @intCast(terminal_size.width)),
        cfg.MIN_VIEW_W,
        cfg.MAX_VIEW_W,
    );

    // The Screen covers ONLY the game area, not the whole terminal:
    // every byte written per frame costs terminal-emulator time, so we
    // don't repaint border rows that never change.
    const view_rows: usize = @intCast(@divTrunc(cfg.VIEW_H, 2));
    var screen = try movy.Screen.init(
        allocator,
        @intCast(cfg.view_w),
        view_rows,
    );
    defer screen.deinit(allocator);
    screen.setScreenMode(movy.Screen.Mode.bgcolor);
    screen.bg_color = .{ .r = 0, .g = 0, .b = 0 };

    // center the game area in the terminal
    const off_cols = (@as(i32, @intCast(terminal_size.width)) - cfg.view_w);
    const off_rows = (@as(i32, @intCast(terminal_size.height)) -
        @as(i32, @intCast(view_rows)));
    screen.setXY(@divTrunc(off_cols, 2), @divTrunc(off_rows, 2) * 2);

    // movy's Screen.init runs colorClear with its DEFAULT bg (0x20 dark gray)
    // BEFORE we override bg_color to black — and at the terminal's top-left, not
    // our centered offset — leaving a gray viewport-sized block up there. Wipe
    // the whole terminal to true-black so the margins match (SGR bg=black, then
    // erase-display uses it).
    _ = try std.posix.write(std.posix.STDOUT_FILENO, "\x1b[48;2;0;0;0m\x1b[2J\x1b[H");

    const frame = try movy.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    const game = try game_mod.Game.init(allocator);
    defer game.deinit();
    game.card.reset(); // no sector card behind the title logo

    // audio: opens the device + starts looping music (no-op if built with
    // -Daudio=false). --mute starts silent; M toggles at runtime. The title
    // screen gets its own intro track; START swaps in the level's track.
    game.audio.start(TITLE_MUSIC);
    if (mute) game.audio.toggleMute();

    // dirty-row encoder + non-blocking writer thread (movy engine)
    const dout = try movy.DiffOutput.init(allocator, &screen, .threaded);
    defer dout.deinit();

    var tty = Tty{
        .screen = &screen,
        .col0 = 0,
        .row0 = 0,
    };

    var in = input.Input{ .kitty = kitty };
    var app: AppState = .title;
    var sel_diff: cfg.Difficulty = cfg.active.difficulty; // seeded by --difficulty
    var title_t: u32 = 0;
    var paused = false;
    var freeze = false; // undocumented backtick key: halt the sim w/o the PAUSED overlay (screenshots)
    var ui_t: u32 = 0; // free-running clock for screen anims (ticks while paused)

    // perf overlay state (F1)
    var perf_on = false;
    var pf_upd: f64 = 0;
    var pf_gfx: f64 = 0;
    var pf_out: f64 = 0;
    var pf_n: f64 = 0;
    var pf_peak: f64 = 0;
    var pf_show_upd: f64 = 0;
    var pf_show_gfx: f64 = 0;
    var pf_show_out: f64 = 0;
    var pf_show_peak: f64 = 0;
    var perf_buf: [96]u8 = undefined;

    var next_deadline: i128 = std.time.nanoTimestamp();

    while (true) {
        next_deadline += cfg.FRAME_NS;
        ui_t +%= 1;
        const t_frame0 = std.time.nanoTimestamp();

        in.newFrame();
        while (try movy.input.get()) |ev| {
            in.feed(ev);
        }
        if (in.quit) break;
        if (in.perf) perf_on = !perf_on;
        if (in.music) game.audio.toggleMusic();
        if (in.sfx) game.audio.toggleSfx();

        // ---------------- update
        switch (app) {
            .title => {
                title_t +%= 1;
                try game.update(&in); // empty-ish input: world lives, player idles
                if (title.assembled(title_t)) {
                    if (in.up_press) sel_diff = sel_diff.prev();
                    if (in.down_press) sel_diff = sel_diff.next();
                }
                if (in.confirm) {
                    if (title.assembled(title_t)) {
                        cfg.active.difficulty = sel_diff;
                        try game.restartLevel();
                        // --start is 1-based: 1 = level 1 (normal start); >1 jumps
                        if (start_level > 1) try game.devGoto(start_level - 1);
                        app = .playing;
                        paused = false;
                    } else {
                        title_t = 130; // skip the assembly animation
                    }
                }
            },
            .playing => {
                if (in.pause) paused = !paused;
                if (in.freeze) freeze = !freeze; // undocumented: stealth-pause for clean shots
                if (in.next and !game.isLastLevel()) {
                    try game.devGoto(game.level_index + 1);
                }
                if (!paused and !freeze) try game.update(&in);

                const finished = (game.state == .game_over and
                    game.state_t > 40) or
                    (game.state == .level_done and game.isLastLevel() and
                        game.state_t > 90);
                if (finished and in.confirm) {
                    try game.restartLevel();
                    game.audio.playMusic(TITLE_MUSIC); // back to the intro track
                    game.card.reset(); // keep the title clean
                    app = .title;
                    title_t = 0;
                }
            },
        }

        const t_upd_done = std.time.nanoTimestamp();

        // ---------------- render pixels
        frame.beginFrame();
        game.render(frame);
        if (app == .title) title.render(frame, title_t);
        const ov = Overlay{
            .app = app,
            .sel_diff = sel_diff,
            .title_t = title_t,
            .paused = paused,
            .ui_t = ui_t,
            .kitty = kitty,
        };
        drawFrameOverlays(frame, game, ov);
        frame.composite();

        try screen.renderInit();
        try screen.addRenderSurface(allocator, frame.surface);
        screen.render();

        const t_gfx_done = std.time.nanoTimestamp();

        // ---------------- render text overlays
        drawOverlays(&tty, game, ov);

        // perf overlay (averaged over the previous window)
        if (perf_on) {
            const perf = std.fmt.bufPrint(
                &perf_buf,
                "upd {d:.2} gfx {d:.2} enc {d:.2} pk {d:.1} | w {d:.1}ms dr {d} rows {d} ",
                .{
                    pf_show_upd,
                    pf_show_gfx,
                    pf_show_out,
                    pf_show_peak,
                    dout.lastWriteMs(),
                    dout.droppedFrames(),
                    dout.rows_emitted,
                },
            ) catch "";
            const w: usize = @intCast(cfg.view_w);
            tty.put(perf, w -| (perf.len + 1), 1, TXT_DIM);
        }

        // encode dirty rows; hand off to the writer thread (never blocks)
        try dout.output(&screen);

        const t_out_done = std.time.nanoTimestamp();

        // ---------------- perf accounting
        const ms = 1.0 / 1_000_000.0;
        const d_upd = @as(f64, @floatFromInt(t_upd_done - t_frame0)) * ms;
        const d_gfx = @as(f64, @floatFromInt(t_gfx_done - t_upd_done)) * ms;
        const d_out = @as(f64, @floatFromInt(t_out_done - t_gfx_done)) * ms;
        pf_upd += d_upd;
        pf_gfx += d_gfx;
        pf_out += d_out;
        pf_peak = @max(pf_peak, d_upd + d_gfx + d_out);
        pf_n += 1;
        if (pf_n >= 30) {
            pf_show_upd = pf_upd / pf_n;
            pf_show_gfx = pf_gfx / pf_n;
            pf_show_out = pf_out / pf_n;
            pf_show_peak = pf_peak;
            pf_upd = 0;
            pf_gfx = 0;
            pf_out = 0;
            pf_peak = 0;
            pf_n = 0;
        }

        // ---------------- drift-compensating frame pacing
        const now = std.time.nanoTimestamp();
        if (now < next_deadline) {
            std.Thread.sleep(@intCast(next_deadline - now));
        } else if (now - next_deadline >
            @as(i128, @intCast(cfg.FRAME_NS * 3)))
        {
            // terminal stalled hard: resync instead of fast-forwarding
            next_deadline = now;
        }
    }
}
