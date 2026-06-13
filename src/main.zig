//! S.M.B. — SUPER MEGA BLASTER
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
//!
//! Controls:
//!   move   <- -> or A/D        jump  ^ / W / K
//!   fire   SPACE / J           weapon 1/2/3 or TAB
//!   pause  P    restart R      quit  ESC / Q

const std = @import("std");
const movy = @import("movy");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const gfx = @import("gfx.zig");
const input = @import("input.zig");
const title = @import("title.zig");
const game_mod = @import("game.zig");
const termout = @import("termout.zig");
const gate = @import("gate.zig");
const sfxgen = @import("sfxgen.zig");

const AppState = enum { title, playing };

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    // Player sprite style — scanned up front so it applies to every mode
    // (interactive + all headless screenshot modes). `--classic` /
    // `--player original` -> original v0.1.0 sprite; default -> current.
    for (args, 0..) |a, ai| {
        if (std.mem.eql(u8, a, "--classic")) cfg.player_classic = true;
        if (std.mem.eql(u8, a, "--player") and ai + 1 < args.len) {
            const v = args[ai + 1];
            if (std.mem.eql(u8, v, "original") or std.mem.eql(u8, v, "orig") or
                std.mem.eql(u8, v, "classic"))
            {
                cfg.player_classic = true;
            } else if (std.mem.eql(u8, v, "current") or std.mem.eql(u8, v, "new")) {
                cfg.player_classic = false;
            }
        }
    }

    if (args.len >= 2 and std.mem.eql(u8, args[1], "--shot")) {
        if (args.len < 4) {
            std.debug.print("usage: smb --shot <frames> <out.png> [x]\n", .{});
            return;
        }
        const frames = try std.fmt.parseInt(u32, args[2], 10);
        // optional spawn x; tolerate a trailing flag (e.g. --classic) here
        const start_x: ?i32 = if (args.len >= 5)
            (std.fmt.parseInt(i32, args[4], 10) catch null)
        else
            null;
        try runHeadless(allocator, frames, args[3], false, start_x, false, 0);
        return;
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--title-shot")) {
        if (args.len < 4) {
            std.debug.print("usage: smb --title-shot <frames> <out.png>\n", .{});
            return;
        }
        const frames = try std.fmt.parseInt(u32, args[2], 10);
        try runHeadless(allocator, frames, args[3], false, null, true, 0);
        return;
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--gen-sfx")) {
        const dir = if (args.len >= 3) args[2] else "assets/sounds";
        try sfxgen.generateAll(allocator, dir);
        return;
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--audio-test")) {
        const audio = @import("audio.zig");
        var mgr = audio.Manager{};
        mgr.start(MUSIC_PATH);
        std.debug.print("audio live: {}\n", .{mgr.live});
        const seq = [_]audio.Sound{
            .pulse, .disc, .rail,       .explosion, .jump,
            .cube,  .cell, .checkpoint, .portal,    .death,
        };
        for (seq) |s| {
            mgr.playFlat(s);
            std.Thread.sleep(450 * std.time.ns_per_ms);
        }
        mgr.deinit();
        std.debug.print("audio test done\n", .{});
        return;
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--gate-shot")) {
        if (args.len < 3) {
            std.debug.print("usage: smb --gate-shot <out.png>\n", .{});
            return;
        }
        const frame = try gfx.Frame.init(allocator, 100, 66);
        defer frame.deinit();
        var t: f32 = 0;
        var i: u32 = 0;
        while (i < 24) : (i += 1) {
            frame.beginFrame();
            gate.renderScene(frame, 100, 33, t);
            frame.composite();
            t += 0.12;
        }
        try frame.savePng(allocator, args[2].ptr, 6);
        std.debug.print("saved {s}\n", .{args[2]});
        return;
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--map")) {
        if (args.len < 3) {
            std.debug.print("usage: smb --map <out.png> [levelIndex]\n", .{});
            return;
        }
        const lvl_idx: usize = if (args.len >= 4)
            (std.fmt.parseInt(usize, args[3], 10) catch 0)
        else
            0;
        try renderMap(allocator, args[2], lvl_idx);
        return;
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--levelshot")) {
        if (args.len < 5) {
            std.debug.print(
                "usage: smb --levelshot <idx> <frames> <out.png>\n",
                .{},
            );
            return;
        }
        const idx = try std.fmt.parseInt(usize, args[2], 10);
        const frames = try std.fmt.parseInt(u32, args[3], 10);
        try runHeadless(allocator, frames, args[4], false, null, false, idx);
        return;
    }
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--bench")) {
        const frames = if (args.len >= 3)
            try std.fmt.parseInt(u32, args[2], 10)
        else
            600;
        try runHeadless(allocator, frames, null, true, null, false, 0);
        return;
    }

    var kitty_arg: KittyArg = .auto;
    var mute = false;
    var start_level: usize = 0;
    var i: usize = 1;
    while (i < args.len) : (i += 1) {
        const arg = args[i];
        if (std.mem.eql(u8, arg, "--kitty")) kitty_arg = .on;
        if (std.mem.eql(u8, arg, "--no-kitty")) kitty_arg = .off;
        if (std.mem.eql(u8, arg, "--mute")) mute = true;
        if (std.mem.eql(u8, arg, "--start") and i + 1 < args.len) {
            start_level = std.fmt.parseInt(usize, args[i + 1], 10) catch 0;
            i += 1;
        }
    }
    try runTerminal(allocator, kitty_arg, mute, start_level);
}

const KittyArg = enum { auto, on, off };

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

fn runHeadless(
    allocator: std.mem.Allocator,
    frames: u32,
    shot_path: ?[:0]const u8,
    bench: bool,
    start_x: ?i32,
    title_mode: bool,
    level_index: usize,
) !void {
    const frame = try gfx.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    const game = try game_mod.Game.init(allocator);
    defer game.deinit();

    if (level_index != 0) try game.devGoto(level_index);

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

    cfg.view_w = game.lvl.w * cfg.TILE; // see everything
    const frame = try gfx.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();

    var in = input.Input{};
    var i: u32 = 0;
    while (i < 90) : (i += 1) {
        in.newFrame();
        try game.update(&in);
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
};

const MUSIC_PATH = "assets/music/music.mp3";

fn runTerminal(
    allocator: std.mem.Allocator,
    kitty_arg: KittyArg,
    mute: bool,
    start_level: usize,
) !void {
    var terminal_size = try movy.terminal.getSize();
    if (terminal_size.width < gate.GATE_MIN_COLS or
        terminal_size.height < gate.GATE_MIN_ROWS)
    {
        // too small even for the animated resize gate
        std.debug.print(
            "S.M.B. needs a terminal of at least {d}x{d} cells " ++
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

    const frame = try gfx.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    const game = try game_mod.Game.init(allocator);
    defer game.deinit();

    // audio: opens the device + starts looping music (no-op if built with
    // -Daudio=false). --mute starts silent; M toggles at runtime.
    game.audio.start(MUSIC_PATH);
    if (mute) game.audio.toggleMute();

    // dirty-row encoder + non-blocking writer thread
    const term_out = try termout.TermOut.init(
        allocator,
        @intCast(cfg.view_w),
        @intCast(cfg.VIEW_H),
        @intCast(screen.x + 1),
        @intCast(@divTrunc(screen.y, 2) + 1),
    );
    defer term_out.deinit();
    const writer = try termout.Writer.init(allocator, term_out.out.len);
    defer writer.deinit();

    var tty = Tty{
        .screen = &screen,
        .col0 = 0,
        .row0 = 0,
    };

    var in = input.Input{ .kitty = kitty };
    var app: AppState = .title;
    var title_t: u32 = 0;
    var paused = false;
    var hud_buf: [96]u8 = undefined;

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
        const t_frame0 = std.time.nanoTimestamp();

        in.newFrame();
        while (try movy.input.get()) |ev| {
            in.feed(ev);
        }
        if (in.quit) break;
        if (in.perf) perf_on = !perf_on;
        if (in.mute) game.audio.toggleMute();

        // ---------------- update
        switch (app) {
            .title => {
                title_t +%= 1;
                try game.update(&in); // empty-ish input: world lives, player idles
                if (in.confirm) {
                    if (title.assembled(title_t)) {
                        try game.restartLevel();
                        if (start_level != 0) try game.devGoto(start_level);
                        app = .playing;
                        paused = false;
                    } else {
                        title_t = 130; // skip the assembly animation
                    }
                }
            },
            .playing => {
                if (in.pause) paused = !paused;
                if (in.next and !game.isLastLevel()) {
                    try game.devGoto(game.level_index + 1);
                }
                if (!paused) try game.update(&in);

                const finished = (game.state == .game_over and
                    game.state_t > 40) or
                    (game.state == .level_done and game.state_t > 90);
                if (finished and in.confirm) {
                    try game.restartLevel();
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
        if (paused) frame.tint = pal.v3(0.45, 0.55, 0.75);
        frame.composite();

        try screen.renderInit();
        try screen.addRenderSurface(allocator, frame.surface);
        screen.render();

        const t_gfx_done = std.time.nanoTimestamp();

        // ---------------- render text overlays
        switch (app) {
            .title => {
                if (title.assembled(title_t)) {
                    tty.center("S U P E R   M E G A   B L A S T E R", 19, TXT_BRIGHT);
                    if ((title_t / 26) % 2 == 0) {
                        tty.center(">>  PRESS SPACE TO RUN  <<", 23, TXT_GOLD);
                    }
                    tty.center("move A/D or arrows   jump W/K/up   fire SPACE/J   weapon 1/2/3", 27, TXT_DIM);
                    tty.center("F: flip polarity (FIREWALL)   stomp orange - derez violet", 29, TXT_DIM);
                    if (kitty) {
                        tty.center("[ kitty keyboard: exact key events ]", 32, TXT_DIM);
                    }
                    tty.center("a movy engine game", 34, TXT_DIM);
                }
            },
            .playing => {
                var wbuf: [12]u8 = undefined;
                const wlabel: []const u8 = if (game.cur_weapon == .rail)
                    std.fmt.bufPrint(
                        &wbuf,
                        "RAIL x{d}",
                        .{game.cells},
                    ) catch "RAIL"
                else
                    game.cur_weapon.name();
                const hud = try std.fmt.bufPrint(
                    &hud_buf,
                    " SCORE {d:0>6}   {s}{s}",
                    .{
                        game.score,
                        wlabel,
                        if (game.god) "   [GOD]" else "",
                    },
                );
                _ = screen.output_surface.putStrXYTransparent(
                    hud,
                    tty.col0 + 18,
                    tty.row0,
                    TXT_BRIGHT,
                    TXT_BG,
                );

                // phase indicator (FIREWALL): stable colored label
                if (game.lvl.uses_phase) {
                    const red = game.plr.phase == .red;
                    const lbl = if (red) " PHASE:RED " else " PHASE:BLUE";
                    const col = if (red)
                        movy.core.types.Rgb{ .r = 0xff, .g = 0x9a, .b = 0x3a }
                    else
                        movy.core.types.Rgb{ .r = 0x5a, .g = 0xd8, .b = 0xff };
                    const w: usize = @intCast(cfg.view_w);
                    _ = screen.output_surface.putStrXYTransparent(
                        lbl,
                        w / 2 - 6,
                        tty.row0,
                        col,
                        TXT_BG,
                    );
                }

                if (paused) {
                    tty.center("  P A U S E D  ", 17, TXT_BRIGHT);
                }

                // brief sector-transition banner between levels
                if (game.state == .level_done and !game.isLastLevel() and
                    game.state_t < 80)
                {
                    tty.center("  S E C T O R   C L E A R  ", 15, TXT_GOLD);
                }
                if (game.state == .game_over and game.state_t > 40) {
                    tty.center("  G A M E   O V E R  ", 15, TXT_BRIGHT);
                    const s = try std.fmt.bufPrint(
                        &hud_buf,
                        "  FINAL SCORE {d}  ",
                        .{game.score},
                    );
                    tty.center(s, 18, TXT_BRIGHT);
                    if ((game.state_t / 26) % 2 == 0) {
                        tty.center("  SPACE: BACK TO TITLE  ", 21, TXT_GOLD);
                    }
                }
                if (game.state == .level_done and game.isLastLevel() and
                    game.state_t > 90)
                {
                    tty.center("  S Y S T E M   C L E A R  ", 14, TXT_BRIGHT);
                    const s = try std.fmt.bufPrint(
                        &hud_buf,
                        "  SCORE {d}   LIVES {d}  ",
                        .{ game.score, game.lives },
                    );
                    tty.center(s, 17, TXT_BRIGHT);
                    if ((game.state_t / 26) % 2 == 0) {
                        tty.center("  SPACE: BACK TO TITLE  ", 20, TXT_GOLD);
                    }
                }
            },
        }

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
                    writer.last_write_ms,
                    writer.drops,
                    term_out.rows_emitted,
                },
            ) catch "";
            const w: usize = @intCast(cfg.view_w);
            tty.put(perf, w -| (perf.len + 1), 1, TXT_DIM);
        }

        // encode dirty rows; hand off to the writer thread (never blocks)
        const ansi = term_out.build(screen.output_surface);
        writer.send(ansi);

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
