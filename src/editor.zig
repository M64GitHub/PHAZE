//! PHAZE level editor — the WYSIWYG app: model + input + render. The map is the
//! REAL game renderer (`level.Level.render` into a `movy.Frame`), so what you
//! place is exactly what you'll play.
//!
//! Flow (pack mode): BROWSER (pick/create a level in a dir) -> EDITOR. ESC steps
//! up the hierarchy: preview -> edit -> browser -> quit.
//!
//! Editor modes:
//!   EDIT    — static world, cursor + palette, place/erase, mover envelopes.
//!   PREVIEW — the world animates (movers/lasers/conveyors); no player. `V`.
//!
//! Chrome is hybrid: big in-frame pixel font for status/title; crisp tty text
//! for the dense palette names + hints. movy does NOT clear the solid buffer, so
//! render() fills the whole frame; the glow buffer is wiped on movement.

const std = @import("std");
const movy = @import("movy");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const card = @import("card.zig");
const camera = @import("camera.zig");
const level = @import("level.zig");
const levelfile = @import("levelfile.zig");

const PANEL_W: i32 = 32; // right palette strip (px == tty columns)
const STATUS_H: i32 = 8; // top status bar (px)
const LIST_TOP: i32 = 18; // first palette row (px)
const ITEM_H: i32 = 4; // palette row pitch (px)
const GLOW_BLOOM: f32 = 0.72; // settled-view glow persistence (movy default)
const BG = pal.V3{ .r = 0.008, .g = 0.020, .b = 0.038 };

fn mapW() i32 {
    return cfg.view_w - PANEL_W;
}

// ----------------------------------------------------------------- palette

const Brush = struct { ch: u8, name: []const u8 };

const PALETTE = [_]Brush{
    .{ .ch = '.', .name = "ERASE" },
    .{ .ch = '#', .name = "SOLID" },
    .{ .ch = '=', .name = "PLATFORM" },
    .{ .ch = 'D', .name = "DESTRUCT" },
    .{ .ch = '~', .name = "CRUMBLE" },
    .{ .ch = '_', .name = "COLLAPSE" },
    .{ .ch = '<', .name = "CONVEY L" },
    .{ .ch = '>', .name = "CONVEY R" },
    .{ .ch = '^', .name = "HAZARD" },
    .{ .ch = 'L', .name = "LASER" },
    .{ .ch = 'b', .name = "GATE BLU" },
    .{ .ch = 'r', .name = "GATE RED" },
    .{ .ch = 'V', .name = "DOOR VIO" },
    .{ .ch = 'A', .name = "DOOR AMB" },
    .{ .ch = 'v', .name = "KEY VIO" },
    .{ .ch = 'a', .name = "KEY AMB" },
    .{ .ch = 'o', .name = "CUBE" },
    .{ .ch = 'e', .name = "CELL" },
    .{ .ch = 'h', .name = "SHIELD" },
    .{ .ch = 'k', .name = "SEEKER" },
    .{ .ch = 'y', .name = "ROTO" },
    .{ .ch = 'Y', .name = "ROTO NODE" },
    .{ .ch = 'G', .name = "ROTO GATE" },
    .{ .ch = 's', .name = "STRIDER" },
    .{ .ch = 'd', .name = "DRONE" },
    .{ .ch = 't', .name = "TURRET" },
    .{ .ch = 'm', .name = "MIRROR B" },
    .{ .ch = 'M', .name = "MIRROR R" },
    .{ .ch = 'w', .name = "CRAWLER" },
    .{ .ch = 'W', .name = "HEAVY" },
    .{ .ch = 'z', .name = "SPLITTER" },
    .{ .ch = 'Z', .name = "SWARM" },
    .{ .ch = 'C', .name = "CHECKPT" },
    .{ .ch = 'P', .name = "PLAYER" },
    .{ .ch = 'X', .name = "EXIT" },
    .{ .ch = 'B', .name = "BOSS" },
    .{ .ch = 0, .name = "MOVER" },
    .{ .ch = '1', .name = "PAD 1" },
    .{ .ch = '2', .name = "PAD 2" },
    .{ .ch = '3', .name = "PAD 3" },
    .{ .ch = '4', .name = "PAD 4" },
    .{ .ch = '5', .name = "PAD 5" },
    .{ .ch = '6', .name = "PAD 6" },
    .{ .ch = '7', .name = "PAD 7" },
    .{ .ch = '8', .name = "PAD 8" },
    .{ .ch = '9', .name = "PAD 9" },
};

/// Sentinel palette `ch`: the MOVER brush opens the mover dialog (not a tile).
const MOVER_CH: u8 = 0;

/// The standard sector tracks the MUSIC metadata field cycles through.
const MUSIC_TRACKS = [_][]const u8{
    "assets/music/music1.mp3",
    "assets/music/music2.mp3",
    "assets/music/music3.mp3",
    "assets/music/music4.mp3",
    "assets/music/music5.mp3",
    "assets/music/musicB.mp3",
};

fn isSingleton(ch: u8) bool {
    return ch == 'P' or ch == 'X' or ch == 'B';
}

fn padColor(id: u8) pal.V3 {
    return switch (id % 6) {
        1 => pal.v3(0.40, 0.95, 1.00),
        2 => pal.v3(1.00, 0.80, 0.30),
        3 => pal.v3(0.45, 1.00, 0.60),
        4 => pal.v3(0.80, 0.50, 1.00),
        5 => pal.v3(1.00, 0.50, 0.80),
        else => pal.v3(0.60, 0.85, 1.00),
    };
}

fn brushColor(ch: u8) pal.V3 {
    return switch (ch) {
        '.' => pal.v3(0.16, 0.19, 0.24),
        '#' => pal.TILE_EDGE,
        '=' => pal.RIBBON,
        'D' => pal.DESTRUCT_EDGE,
        '~' => pal.CRUMBLE_EDGE,
        '_' => pal.CRUMBLE_WARN,
        '<', '>' => pal.CONV_ARROW,
        '^', 'L' => pal.HAZARD,
        'b' => pal.GATE_EDGE,
        'r' => pal.v3(1.00, 0.52, 0.32),
        'V', 'v' => pal.KEY_VIOLET,
        'A', 'a' => pal.KEY_AMBER,
        'o' => pal.CUBE,
        'e' => pal.CELL,
        'h' => pal.SHIELD,
        'k' => pal.SEEKER,
        'y' => pal.ROTO,
        'Y' => pal.ROTO_BEAM,
        'G' => pal.ROTO_BEAM.scale(0.6),
        's', 'd', 't' => pal.ENEMY_BODY,
        'w' => pal.v3(1.00, 0.68, 0.16),
        'W' => pal.v3(0.78, 0.26, 0.04),
        'z' => pal.v3(1.00, 0.42, 0.22),
        'Z' => pal.v3(1.00, 0.55, 0.40),
        'm' => pal.v3(0.40, 0.85, 1.00),
        'M' => pal.v3(1.00, 0.50, 0.35),
        'C' => pal.RIBBON,
        'P' => pal.PLAYER_BODY,
        'X' => pal.PORTAL,
        'B' => pal.BOSS_EDGE,
        '1'...'9' => padColor(ch - '0'),
        MOVER_CH => pal.TRAM_RAIL,
        else => pal.WHITE,
    };
}

fn enemyColor(kind: level.EnemyKind, phase: cfg.Phase) pal.V3 {
    return switch (kind) {
        .strider, .drone, .turret => pal.ENEMY_BODY,
        .wall_crawler => pal.v3(1.00, 0.68, 0.16),
        .walker_heavy => pal.v3(0.78, 0.26, 0.04),
        .splitter => pal.v3(1.00, 0.42, 0.22),
        .swarm => pal.v3(1.00, 0.55, 0.40),
        .mirror => if (phase == .blue) pal.v3(0.40, 0.85, 1.00) else pal.v3(1.00, 0.50, 0.35),
    };
}

fn phaseAbbr(p: ?cfg.Phase) []const u8 {
    if (p) |ph| return switch (ph) {
        .blue => "B",
        .red => "R",
    };
    return "-";
}

/// Cycle none → blue → red (and back) by `d` (±1).
fn cyclePhase(p: ?cfg.Phase, d: i32) ?cfg.Phase {
    const idx: i32 = if (p) |ph| (if (ph == .blue) @as(i32, 1) else 2) else 0;
    return switch (@mod(idx + d, 3)) {
        1 => .blue,
        2 => .red,
        else => null,
    };
}

/// The `?` help overlay frame (a dimmed scrim + neon box + title). The key list
/// itself is drawn as crisp tty text over this (see Editor.drawTtyOverlay).
fn drawHelp(f: *movy.Frame) void {
    @memset(f.solid, pal.BLACK); // erase the screen (movy exposes both buffers)
    @memset(f.glow, pal.BLACK); // the glow was bleeding through the overlay
    const bx: i32 = 2; // near-full-screen so the centered title/footer fit inside
    const by: i32 = 2;
    const bw = cfg.view_w - 4;
    const bh = cfg.VIEW_H - 4;
    f.rect(bx, by, bw, bh, pal.v3(0.02, 0.05, 0.10));
    f.rectOutline(bx, by, bw, bh, pal.v3(0.40, 0.85, 1.0));
    _ = card.drawCentered(f, "PHAZE EDITOR KEYS", by + 2, 1, pal.v3(0.6, 0.95, 1.0), pal.v3(0.1, 0.3, 0.4));
    _ = card.drawCentered(f, "PRESS ANY KEY", cfg.VIEW_H - 11, 1, pal.v3(0.5, 0.66, 0.76), pal.v3(0.1, 0.2, 0.25));
}

// ----------------------------------------------------------------- editor

const Focus = enum { map, palette };
const Mode = enum { edit, preview };

pub const Editor = struct {
    allocator: std.mem.Allocator,
    path: []const u8,
    lvl: levelfile.Parsed,
    rebuilt: ?*level.Level = null,
    dirty_render: bool = true,
    unsaved: bool = false,

    mode: Mode = .edit,
    preview_frames: u32 = 0,
    glow_wipe: bool = true,

    cam: camera.Camera,
    prev_cam_x: i32 = std.math.minInt(i32),
    prev_cam_y: i32 = std.math.minInt(i32),
    cam_moved: bool = true,
    prev_cur_tx: i32 = std.math.minInt(i32),
    prev_cur_ty: i32 = std.math.minInt(i32),
    content_changed: bool = true,
    pv_x: f32 = 0, // preview camera pan (px, top-left)
    pv_y: f32 = 0,

    cur_tx: i32 = 1,
    cur_ty: i32 = 1,
    focus: Focus = .map,
    sel: usize = 1, // default brush: SOLID
    tick: u32 = 0,
    want_quit: bool = false, // hard quit (Q)
    want_back: bool = false, // ESC from edit: return to the browser
    pending_back: bool = false, // armed unsaved-discard guard
    want_playtest: bool = false, // T: save + spawn the game on this level

    notice_buf: [48]u8 = undefined,
    notice_len: usize = 0,
    notice_t: u32 = 0,

    // mover form dialog
    md_open: bool = false,
    md: level.MoverSpec = undefined,
    md_field: usize = 0,
    md_edit_idx: ?usize = null,
    help_open: bool = false,
    // resize dialog
    rz_open: bool = false,
    rz_w: i32 = 0,
    rz_h: i32 = 0,
    rz_field: usize = 0,
    // metadata dialog (NAME text · THEME/PHASE/MUSIC cycle)
    meta_open: bool = false,
    m_name: [32]u8 = undefined,
    m_name_len: usize = 0,
    m_theme: level.Theme = .transit,
    m_phase: bool = false,
    m_music: [64]u8 = undefined,
    m_music_len: usize = 0,
    m_field: usize = 0,

    pub fn init(allocator: std.mem.Allocator, path: []const u8) !Editor {
        var ed = Editor{
            .allocator = allocator,
            .path = path,
            .lvl = try levelfile.loadFile(allocator, path),
            .cam = camera.Camera.init(1),
        };
        outer: for (ed.lvl.rows, 0..) |row, y| {
            for (row, 0..) |c, x| {
                if (c == 'P') {
                    ed.cur_tx = @intCast(x);
                    ed.cur_ty = @intCast(y);
                    break :outer;
                }
            }
        }
        return ed;
    }

    pub fn deinit(self: *Editor) void {
        if (self.rebuilt) |l| l.deinit();
        self.lvl.deinit();
    }

    fn iW(self: *const Editor) i32 {
        return @intCast(self.lvl.width);
    }
    fn iH(self: *const Editor) i32 {
        return @intCast(self.lvl.height);
    }
    fn curMapW(self: *const Editor) i32 {
        return if (self.mode == .edit) mapW() else cfg.view_w;
    }

    fn notify(self: *Editor, text: []const u8) void {
        const n = @min(text.len, self.notice_buf.len);
        @memcpy(self.notice_buf[0..n], text[0..n]);
        self.notice_len = n;
        self.notice_t = 120;
    }

    // -------------------------------------------------------------- editing

    fn moveCursor(self: *Editor, dx: i32, dy: i32) void {
        self.cur_tx = std.math.clamp(self.cur_tx + dx, 0, self.iW() - 1);
        self.cur_ty = std.math.clamp(self.cur_ty + dy, 0, self.iH() - 1);
    }

    fn clearChar(self: *Editor, ch: u8) void {
        for (self.lvl.rows) |row| {
            for (row) |*c| {
                if (c.* == ch) c.* = '.';
            }
        }
    }

    fn placeChar(self: *Editor, ch: u8) void {
        if (self.cur_tx < 0 or self.cur_tx >= self.iW() or
            self.cur_ty < 0 or self.cur_ty >= self.iH()) return;
        if (isSingleton(ch)) self.clearChar(ch);
        self.lvl.rows[@intCast(self.cur_ty)][@intCast(self.cur_tx)] = ch;
        self.dirty_render = true;
        self.unsaved = true;
        self.pending_back = false; // a new edit re-arms the discard guard
    }

    fn save(self: *Editor) void {
        const view = self.lvl.rowView(self.allocator) catch {
            self.notify("OUT OF MEM");
            return;
        };
        defer self.allocator.free(view);
        levelfile.saveFile(self.allocator, self.path, .{
            .name = self.lvl.name,
            .theme = self.lvl.theme,
            .uses_phase = self.lvl.uses_phase,
            .music = self.lvl.music,
            .rows = view,
            .movers = self.lvl.moverSlice(),
            .zones = self.lvl.zoneSlice(),
            .skies = self.lvl.skies[0..self.lvl.sky_count],
            .boots = self.lvl.boots[0..self.lvl.boot_count],
            .arenas = self.lvl.arenas[0..self.lvl.arena_count],
            .glows = self.lvl.glows[0..self.lvl.glow_count],
        }) catch {
            self.notify("SAVE FAILED");
            return;
        };
        self.unsaved = false;
        self.notify("SAVED");
    }

    fn toggleMode(self: *Editor) void {
        if (self.mode == .edit) {
            self.pv_x = self.cam.x; // preview pan continues from the edit view
            self.pv_y = self.cam.y;
            self.mode = .preview;
        } else {
            self.mode = .edit;
        }
        self.preview_frames = 0;
        self.dirty_render = true; // rebuild → movers reset to their start
    }

    // -------------------------------------------------------------- input

    pub fn handleEvent(self: *Editor, ev: movy.input.InputEvent) void {
        switch (ev) {
            .key => |key| {
                if (self.help_open) {
                    self.help_open = false; // any key closes the help overlay
                    return;
                }
                if (self.rz_open) {
                    self.rzKey(key);
                    return;
                }
                if (self.meta_open) {
                    self.metaKey(key);
                    return;
                }
                if (self.md_open) {
                    self.mdKey(key);
                    return;
                }
                switch (key.type) {
                    .Escape, .CtrlC => self.onEscape(),
                    .Backspace => if (self.mode == .edit) self.placeChar('.'),
                    .Left => self.onDir(-1, 0),
                    .Right => self.onDir(1, 0),
                    .Up => self.onDir(0, -1),
                    .Down => self.onDir(0, 1),
                    .Tab => if (self.mode == .edit) {
                        self.focus = if (self.focus == .map) .palette else .map;
                    },
                    .Enter => if (self.mode == .edit) self.onConfirm(),
                    .Char => {
                        if (key.sequence.len == 0) return;
                        const c = key.sequence[0];
                        switch (c) {
                            'v', 'V' => self.toggleMode(),
                            'q', 'Q' => self.want_quit = true,
                            '?' => self.help_open = true,
                            else => if (self.mode == .edit) switch (c) {
                                ' ' => self.onConfirm(),
                                'p', 'P' => self.placeChar('P'),
                                'e', 'E' => self.placeChar('X'),
                                's', 'S' => self.save(),
                                't', 'T' => self.want_playtest = true,
                                'r', 'R' => self.openResize(),
                                'm', 'M' => self.openMeta(),
                                'g', 'G' => self.pickBrush(),
                                'x', 'X', '.', 0x7f, 0x08 => self.placeChar('.'),
                                else => {},
                            },
                        }
                    },
                    else => {},
                }
            },
            .mouse => {},
        }
    }

    fn onEscape(self: *Editor) void {
        if (self.mode == .preview) {
            self.mode = .edit;
            self.dirty_render = true; // reset movers to start
            return;
        }
        if (self.unsaved and !self.pending_back) {
            self.pending_back = true;
            self.notify("UNSAVED  S SAVE  ESC DROP");
            return;
        }
        self.want_back = true;
    }

    fn onDir(self: *Editor, dx: i32, dy: i32) void {
        if (self.mode == .preview) {
            const step: f32 = @floatFromInt(cfg.TILE * 2); // arrows pan directly
            self.pv_x += @as(f32, @floatFromInt(dx)) * step;
            self.pv_y += @as(f32, @floatFromInt(dy)) * step;
            return;
        }
        if (self.focus == .map) {
            self.moveCursor(dx, dy);
        } else {
            if (dy < 0 and self.sel > 0) self.sel -= 1;
            if (dy > 0 and self.sel + 1 < PALETTE.len) self.sel += 1;
            if (dx < 0) self.focus = .map;
        }
    }

    fn onConfirm(self: *Editor) void {
        if (self.focus != .map) {
            self.focus = .map;
            return;
        }
        // Editing a mover takes priority wherever the cursor hovers one — no
        // need to have the MOVER brush selected. (Delete it to free the cell.)
        if (self.moverAtCursor() != null) {
            self.openMover();
            return;
        }
        const ch = PALETTE[self.sel].ch;
        if (ch == MOVER_CH) self.openMover() else self.placeChar(ch);
    }

    /// Eyedropper: the grid char under the cursor becomes the selected brush.
    fn pickBrush(self: *Editor) void {
        if (self.cur_tx < 0 or self.cur_tx >= self.iW() or
            self.cur_ty < 0 or self.cur_ty >= self.iH()) return;
        // hovering a mover → pick the MOVER brush (not the empty tile beneath)
        if (self.moverAtCursor() != null) {
            for (PALETTE, 0..) |b, i| {
                if (b.ch == MOVER_CH) {
                    self.sel = i;
                    self.notify("MOVER");
                    return;
                }
            }
        }
        const ch = self.lvl.rows[@intCast(self.cur_ty)][@intCast(self.cur_tx)];
        for (PALETTE, 0..) |b, i| {
            if (b.ch == ch) {
                self.sel = i;
                self.notify(b.name);
                return;
            }
        }
        self.sel = 0; // unknown / blank → ERASE
        self.notify("ERASE");
    }

    // ---- resize ---------------------------------------------------------

    fn openResize(self: *Editor) void {
        self.rz_w = self.iW();
        self.rz_h = self.iH();
        self.rz_field = 0;
        self.rz_open = true;
    }

    fn rzKey(self: *Editor, key: anytype) void {
        switch (key.type) {
            .Escape, .CtrlC => self.rz_open = false,
            .Enter => {
                self.applyResize();
                self.rz_open = false;
            },
            .Left => self.rz_field = 0,
            .Right => self.rz_field = 1,
            .Up => self.rzAdjust(1),
            .Down => self.rzAdjust(-1),
            else => {},
        }
    }

    fn rzAdjust(self: *Editor, d: i32) void {
        if (self.rz_field == 0) {
            self.rz_w = std.math.clamp(self.rz_w + d, 4, 2000);
        } else {
            self.rz_h = std.math.clamp(self.rz_h + d, 4, 400);
        }
    }

    /// Resize the grid, top-left anchored: width grows/shrinks on the RIGHT,
    /// height on the BOTTOM, so every existing cell keeps its (tx,ty).
    fn applyResize(self: *Editor) void {
        const a = self.allocator;
        const new_w: usize = @intCast(self.rz_w);
        const new_h: usize = @intCast(self.rz_h);
        const old_h = self.lvl.rows.len;
        if (new_w == self.lvl.width and new_h == old_h) return;

        // 1) height shrink: free the rows we're dropping off the bottom
        if (new_h < old_h) {
            for (self.lvl.rows[new_h..old_h]) |r| a.free(r);
        }
        // 2) resize the row-pointer array
        self.lvl.rows = a.realloc(self.lvl.rows, new_h) catch {
            self.notify("RESIZE FAILED");
            return;
        };
        // 3) initialise any new bottom rows immediately so every slot is valid
        var y = old_h;
        while (y < new_h) : (y += 1) {
            const r = a.alloc(u8, new_w) catch {
                self.lvl.rows = a.realloc(self.lvl.rows, y) catch self.lvl.rows[0..y];
                self.lvl.height = y;
                self.notify("RESIZE FAILED");
                return;
            };
            @memset(r, '.');
            self.lvl.rows[y] = r;
        }
        self.lvl.height = new_h; // rows.len == new_h, all slots valid
        // 4) width: realloc each row, padding new cells on the right with '.'
        y = 0;
        while (y < new_h) : (y += 1) {
            const row = self.lvl.rows[y];
            if (row.len == new_w) continue;
            const ow = row.len;
            const nr = a.realloc(row, new_w) catch {
                self.notify("RESIZE FAILED");
                return;
            };
            if (new_w > ow) @memset(nr[ow..], '.');
            self.lvl.rows[y] = nr;
        }
        self.lvl.width = new_w;

        // keep the cursor inside the new bounds
        self.cur_tx = std.math.clamp(self.cur_tx, 0, self.iW() - 1);
        self.cur_ty = std.math.clamp(self.cur_ty, 0, self.iH() - 1);
        self.dirty_render = true;
        self.unsaved = true;
        self.notify("RESIZED");
    }

    // ---- metadata -------------------------------------------------------

    fn openMeta(self: *Editor) void {
        const nn = @min(self.lvl.name.len, self.m_name.len);
        @memcpy(self.m_name[0..nn], self.lvl.name[0..nn]);
        self.m_name_len = nn;
        const mm = @min(self.lvl.music.len, self.m_music.len);
        @memcpy(self.m_music[0..mm], self.lvl.music[0..mm]);
        self.m_music_len = mm;
        self.m_theme = self.lvl.theme;
        self.m_phase = self.lvl.uses_phase;
        self.m_field = 0;
        self.meta_open = true;
    }

    fn metaKey(self: *Editor, key: anytype) void {
        switch (key.type) {
            .Escape, .CtrlC => self.meta_open = false,
            .Enter => {
                self.applyMeta();
                self.meta_open = false;
            },
            .Up => self.m_field = (self.m_field + 3) % 4,
            .Down => self.m_field = (self.m_field + 1) % 4,
            .Left => self.metaAdjust(-1),
            .Right => self.metaAdjust(1),
            .Backspace => if (self.m_field == 0 and self.m_name_len > 0) {
                self.m_name_len -= 1;
            },
            .Char => {
                if (key.sequence.len == 0) return;
                const c = key.sequence[0];
                if (c == 0x7f or c == 0x08) {
                    if (self.m_field == 0 and self.m_name_len > 0) self.m_name_len -= 1;
                } else if (self.m_field == 0 and c >= 0x20 and c < 0x7f) {
                    if (self.m_name_len < self.m_name.len) {
                        self.m_name[self.m_name_len] = c;
                        self.m_name_len += 1;
                    }
                }
            },
            else => {},
        }
    }

    fn metaAdjust(self: *Editor, d: i32) void {
        switch (self.m_field) {
            1 => {
                const order = [_]level.Theme{ .transit, .firewall, .core, .undernet };
                const i: i32 = switch (self.m_theme) {
                    .transit => 0,
                    .firewall => 1,
                    .core => 2,
                    .undernet => 3,
                };
                self.m_theme = order[@intCast(@mod(i + d, 4))];
            },
            2 => self.m_phase = !self.m_phase,
            3 => {
                var idx: i32 = -1;
                for (MUSIC_TRACKS, 0..) |t, i| {
                    if (std.mem.eql(u8, self.m_music[0..self.m_music_len], t)) {
                        idx = @intCast(i);
                        break;
                    }
                }
                idx = @mod(idx + d, @as(i32, @intCast(MUSIC_TRACKS.len)));
                const t = MUSIC_TRACKS[@intCast(idx)];
                const n = @min(t.len, self.m_music.len);
                @memcpy(self.m_music[0..n], t);
                self.m_music_len = n;
            },
            else => {},
        }
    }

    fn applyMeta(self: *Editor) void {
        const a = self.allocator;
        const nn = a.dupe(u8, self.m_name[0..self.m_name_len]) catch {
            self.notify("OUT OF MEM");
            return;
        };
        const mm = a.dupeZ(u8, self.m_music[0..self.m_music_len]) catch {
            a.free(nn);
            self.notify("OUT OF MEM");
            return;
        };
        a.free(self.lvl.name);
        self.lvl.name = nn;
        a.free(self.lvl.music);
        self.lvl.music = mm;
        self.lvl.theme = self.m_theme;
        self.lvl.uses_phase = self.m_phase;
        self.dirty_render = true;
        self.unsaved = true;
        self.notify("METADATA SET");
    }

    // -------------------------------------------------------------- update

    pub fn update(self: *Editor) void {
        const edited = self.dirty_render;
        self.tick +%= 1;
        if (self.notice_t > 0) self.notice_t -= 1;
        if (self.dirty_render) self.rebuild();

        if (self.mode == .preview) {
            self.preview_frames +%= 1;
            if (self.rebuilt) |l| {
                l.update();
                l.stepMovers();
            }
        }

        self.updateCamera();

        const cursor_moved = self.cur_tx != self.prev_cur_tx or
            self.cur_ty != self.prev_cur_ty;
        self.prev_cur_tx = self.cur_tx;
        self.prev_cur_ty = self.cur_ty;
        self.content_changed = cursor_moved or self.cam_moved or edited;
        self.glow_wipe = if (self.mode == .preview) self.cam_moved else self.content_changed;
    }

    fn rebuild(self: *Editor) void {
        if (self.rebuilt) |l| {
            l.deinit();
            self.rebuilt = null;
        }
        const view = self.lvl.rowView(self.allocator) catch {
            self.notify("OUT OF MEM");
            return;
        };
        defer self.allocator.free(view);
        self.rebuilt = level.Level.init(
            self.allocator,
            view,
            self.lvl.theme,
            self.lvl.uses_phase,
            self.lvl.moverSlice(),
        ) catch {
            self.notify("BAD GRID");
            return;
        };
        self.rebuilt.?.active_phase = .blue;
        self.dirty_render = false;
    }

    fn updateCamera(self: *Editor) void {
        const T = cfg.TILE;
        const lw = self.iW() * T;
        const lh = self.iH() * T;
        const mw = self.curMapW();
        const maxx: f32 = @floatFromInt(@max(lw - mw, 0));
        const maxy: f32 = @floatFromInt(@max(lh - cfg.PLAY_H, 0));

        if (self.mode == .preview) {
            // arrows pan the camera directly (no cursor to chase)
            self.pv_x = std.math.clamp(self.pv_x, 0, maxx);
            self.pv_y = std.math.clamp(self.pv_y, 0, maxy);
            self.cam.x = self.pv_x;
            self.cam.y = self.pv_y;
        } else {
            const cx = self.cur_tx * T + @divFloor(T, 2);
            const cy = self.cur_ty * T + @divFloor(T, 2);
            self.cam.x = std.math.clamp(@as(f32, @floatFromInt(cx - @divFloor(mw, 2))), 0, maxx);
            self.cam.y = std.math.clamp(@as(f32, @floatFromInt(cy - @divFloor(cfg.PLAY_H, 2))), 0, maxy);
        }
        self.cam.shake_x = 0;
        self.cam.shake_y = 0;

        const rx: i32 = @intFromFloat(@round(self.cam.x));
        const ry: i32 = @intFromFloat(@round(self.cam.y));
        self.cam_moved = rx != self.prev_cam_x or ry != self.prev_cam_y;
        self.prev_cam_x = rx;
        self.prev_cam_y = ry;
    }

    // -------------------------------------------------------------- render

    fn palVisible() i32 {
        return @max(@as(i32, 1), @divFloor(cfg.VIEW_H - 2 - LIST_TOP, ITEM_H));
    }

    fn palScroll(self: *const Editor) i32 {
        const vis = palVisible();
        const s = @as(i32, @intCast(self.sel)) - @divFloor(vis, 2);
        return std.math.clamp(s, 0, @max(0, @as(i32, @intCast(PALETTE.len)) - vis));
    }

    pub fn render(self: *Editor, f: *movy.Frame) void {
        f.warmth = 0;
        // match the game's per-theme grade: CORE = magenta, UNDERNET = green
        f.tint = if (self.lvl.theme == .core)
            pal.CORE_TINT
        else if (self.lvl.theme == .undernet)
            pal.UNDERNET_TINT
        else
            pal.WHITE;
        f.rect(0, 0, cfg.view_w, cfg.VIEW_H, BG);

        const t: f32 = if (self.mode == .edit)
            1.5
        else
            @as(f32, @floatFromInt(self.preview_frames)) / 60.0;

        const saved_vw = cfg.view_w;
        cfg.view_w = self.curMapW();
        if (self.rebuilt) |l| l.render(f, &self.cam, t);
        cfg.view_w = saved_vw;

        if (self.mode == .edit) {
            if (self.rebuilt) |l| self.drawOverlays(f, l);
            self.drawMoverEnvelopes(f);
            if (self.md_open) self.drawEnvelope(f, self.md, 1.7); // live working mover
            if (!self.meta_open) self.drawCursor(f);
            self.drawPanel(f);
        }
        self.drawStatus(f);
        self.drawNotice(f);
        if (self.md_open) self.drawMoverDialog(f);
        if (self.rz_open) self.drawResizeDialog(f);
        if (self.meta_open) self.drawMetaDialog(f);
        if (self.help_open) drawHelp(f);
    }

    fn drawOverlays(self: *Editor, f: *movy.Frame, l: *const level.Level) void {
        const T = cfg.TILE;
        const mw = mapW();

        for (l.enemy_spawns[0..l.enemy_spawn_count]) |sp| {
            const sx = self.cam.sx(sp.tx * T);
            const sy = self.cam.sy(sp.ty * T);
            if (sx < 0 or sx >= mw) continue;
            const col = enemyColor(sp.kind, sp.phase);
            f.rect(sx, sy + 1, T - 1, T - 1, col.scale(0.85));
            f.px(sx + 1, sy + 2, pal.WHITE.scale(0.7));
            f.grect(sx, sy, T, T, col.scale(0.18));
        }

        const psx = self.cam.sx(l.spawn_x);
        const psy = self.cam.sy(l.spawn_y);
        if (psx >= 0 and psx < mw) {
            f.grect(psx - 1, psy - 1, cfg.P_W + 2, cfg.P_H + 2, pal.PLAYER_GLOW.scale(0.7));
            f.rect(psx, psy, cfg.P_W, cfg.P_H, pal.PLAYER_BODY);
            f.vline(psx + @divFloor(cfg.P_W, 2), psy, cfg.P_H, pal.PLAYER_CORE.scale(0.9));
        }

        if (l.boss_tx >= 0) {
            const bx = self.cam.sx(l.boss_tx * T - 5);
            const by = self.cam.sy(l.boss_ty * T - 4);
            if (bx < mw) {
                f.grect(bx - 1, by - 1, 18, 14, pal.BOSS_GLOW.scale(0.8));
                f.rect(bx, by, 16, 12, pal.BOSS_BODY);
                f.rectOutline(bx, by, 16, 12, pal.BOSS_EDGE);
                f.rect(bx + 6, by + 4, 4, 4, pal.BOSS_CORE);
            }
        }
    }

    fn drawMoverEnvelopes(self: *Editor, f: *movy.Frame) void {
        for (self.lvl.moverSlice()) |m| self.drawEnvelope(f, m, 1.0);
    }

    /// One mover's travel path: faint swept-area envelope + a brighter ghost at
    /// the END + a centre track line. `k` scales intensity (the working mover in
    /// the dialog is drawn brighter).
    fn drawEnvelope(self: *Editor, f: *movy.Frame, m: level.MoverSpec, k: f32) void {
        const T = cfg.TILE;
        const mw = self.curMapW();
        const w = m.w * T;
        const h = m.h * T;
        const sx0 = m.tx * T;
        const sy0 = m.ty * T;
        const ex0 = (m.tx + m.dx) * T;
        const ey0 = (m.ty + m.dy) * T;
        const col = if (m.phase != null) pal.GATE_EDGE else pal.TRAM_EDGE;

        const env_x = @min(sx0, ex0);
        const env_y = @min(sy0, ey0);
        const env_w = (@max(sx0, ex0) + w) - env_x;
        const env_h = (@max(sy0, ey0) + h) - env_y;
        const px = self.cam.sx(env_x);
        const py = self.cam.sy(env_y);
        if (px >= mw or px + env_w < 0) return;

        if (k > 1.2) f.grect(px, py, env_w, env_h, col.scale(0.12));
        f.rectOutline(px, py, env_w, env_h, col.scale(0.20 * k));
        f.rectOutline(self.cam.sx(ex0), self.cam.sy(ey0), w, h, col.scale(0.42 * k));

        const sc_x = self.cam.sx(sx0 + @divFloor(w, 2));
        const sc_y = self.cam.sy(sy0 + @divFloor(h, 2));
        const ec_x = self.cam.sx(ex0 + @divFloor(w, 2));
        const ec_y = self.cam.sy(ey0 + @divFloor(h, 2));
        if (m.dx != 0 and m.dy == 0) {
            const lx = @min(sc_x, ec_x);
            f.hline(lx, sc_y, @max(sc_x, ec_x) - lx + 1, col.scale(0.30 * k));
        } else if (m.dy != 0 and m.dx == 0) {
            const ly = @min(sc_y, ec_y);
            f.vline(sc_x, ly, @max(sc_y, ec_y) - ly + 1, col.scale(0.30 * k));
        }
    }

    // ---- mover authoring ------------------------------------------------

    fn moverAtCursor(self: *const Editor) ?usize {
        for (self.lvl.movers[0..self.lvl.mover_count], 0..) |m, i| {
            if (self.cur_tx >= m.tx and self.cur_tx < m.tx + m.w and
                self.cur_ty >= m.ty and self.cur_ty < m.ty + m.h) return i;
        }
        return null;
    }

    /// Open the mover dialog — editing the one under the cursor, or a new one
    /// seeded at the cursor (a sensible rightward tram).
    fn openMover(self: *Editor) void {
        if (self.moverAtCursor()) |i| {
            self.md = self.lvl.movers[i];
            self.md_edit_idx = i;
        } else {
            self.md = .{ .tx = self.cur_tx, .ty = self.cur_ty, .w = 3, .h = 1, .dx = 4, .dy = 0, .period = 120, .phase = null };
            self.md_edit_idx = null;
        }
        self.md_field = 0;
        self.md_open = true;
    }

    fn commitMover(self: *Editor) void {
        if (self.md_edit_idx) |i| {
            self.lvl.movers[i] = self.md;
        } else if (self.lvl.mover_count < self.lvl.movers.len) {
            self.lvl.movers[self.lvl.mover_count] = self.md;
            self.lvl.mover_count += 1;
        } else {
            self.notify("MOVER LIMIT (16)");
            self.md_open = false;
            return;
        }
        self.md_open = false;
        self.dirty_render = true;
        self.unsaved = true;
        self.pending_back = false;
    }

    fn deleteMover(self: *Editor, i: usize) void {
        var j = i;
        while (j + 1 < self.lvl.mover_count) : (j += 1) self.lvl.movers[j] = self.lvl.movers[j + 1];
        self.lvl.mover_count -= 1;
        self.md_open = false;
        self.dirty_render = true;
        self.unsaved = true;
    }

    fn mdKey(self: *Editor, key: anytype) void {
        switch (key.type) {
            .Escape, .CtrlC => self.md_open = false,
            .Enter => self.commitMover(),
            .Left => self.md_field = (self.md_field + 7) % 8,
            .Right => self.md_field = (self.md_field + 1) % 8,
            .Up => self.mdAdjust(1),
            .Down => self.mdAdjust(-1),
            .Char => {
                if (key.sequence.len == 0) return;
                switch (key.sequence[0]) {
                    'x', 'X', 0x7f, 0x08 => if (self.md_edit_idx) |i| self.deleteMover(i),
                    else => {},
                }
            },
            else => {},
        }
    }

    fn mdAdjust(self: *Editor, d: i32) void {
        switch (self.md_field) {
            0 => self.md.tx = std.math.clamp(self.md.tx + d, 0, self.iW() - 1),
            1 => self.md.ty = std.math.clamp(self.md.ty + d, 0, self.iH() - 1),
            2 => self.md.w = std.math.clamp(self.md.w + d, 1, 24),
            3 => self.md.h = std.math.clamp(self.md.h + d, 1, 24),
            4 => self.md.dx = std.math.clamp(self.md.dx + d, -60, 60),
            5 => self.md.dy = std.math.clamp(self.md.dy + d, -60, 60),
            6 => self.md.phase = cyclePhase(self.md.phase, d),
            7 => {
                const p: i32 = @intCast(self.md.period);
                self.md.period = @intCast(std.math.clamp(p + d * 10, 10, 990));
            },
            else => {},
        }
    }

    fn fieldStr(self: *const Editor, fi: usize, buf: []u8) []const u8 {
        const m = self.md;
        return (switch (fi) {
            0 => std.fmt.bufPrint(buf, "TX {d}", .{m.tx}),
            1 => std.fmt.bufPrint(buf, "TY {d}", .{m.ty}),
            2 => std.fmt.bufPrint(buf, "W {d}", .{m.w}),
            3 => std.fmt.bufPrint(buf, "H {d}", .{m.h}),
            4 => std.fmt.bufPrint(buf, "DX {d}", .{m.dx}),
            5 => std.fmt.bufPrint(buf, "DY {d}", .{m.dy}),
            6 => std.fmt.bufPrint(buf, "PH {s}", .{phaseAbbr(m.phase)}),
            else => std.fmt.bufPrint(buf, "P {d}", .{m.period}),
        }) catch "?";
    }

    /// A bottom strip with the 8 mover fields in a 4×2 grid (the live envelope
    /// shows on the map above).
    fn drawMoverDialog(self: *Editor, f: *movy.Frame) void {
        const sh: i32 = 26;
        const sy = cfg.VIEW_H - sh;
        f.rect(0, sy, cfg.view_w, sh, pal.v3(0.02, 0.05, 0.09));
        f.hline(0, sy, cfg.view_w, pal.v3(0.40, 0.85, 1.0));
        const title = if (self.md_edit_idx != null) "EDIT MOVER  X DEL" else "NEW MOVER";
        card.drawText(f, title, 4, sy + 1, 1, pal.v3(0.6, 0.95, 1.0), pal.v3(0.1, 0.3, 0.4));

        var fi: usize = 0;
        while (fi < 8) : (fi += 1) {
            const col_i: i32 = @intCast(fi % 4);
            const row_i: i32 = @intCast(fi / 4);
            const fx = 6 + col_i * 36;
            const fy = sy + 9 + row_i * 8;
            const selected = fi == self.md_field;
            if (selected) f.rect(fx - 2, fy - 1, 35, 8, pal.v3(0.10, 0.30, 0.42));
            var b: [16]u8 = undefined;
            const s = self.fieldStr(fi, &b);
            const c = if (selected) pal.WHITE else pal.v3(0.55, 0.72, 0.82);
            card.drawText(f, s, fx, fy, 1, c, c.scale(0.25));
        }
    }

    fn drawResizeDialog(self: *Editor, f: *movy.Frame) void {
        const sh: i32 = 22;
        const sy = cfg.VIEW_H - sh;
        f.rect(0, sy, cfg.view_w, sh, pal.v3(0.02, 0.05, 0.09));
        f.hline(0, sy, cfg.view_w, pal.v3(0.40, 0.85, 1.0));
        var tb: [40]u8 = undefined;
        const t = std.fmt.bufPrint(&tb, "RESIZE  (FROM {d}x{d})", .{ self.lvl.width, self.lvl.height }) catch "RESIZE";
        card.drawText(f, t, 4, sy + 1, 1, pal.v3(0.6, 0.95, 1.0), pal.v3(0.1, 0.3, 0.4));

        const wsel = self.rz_field == 0;
        if (wsel) f.rect(4, sy + 9, 52, 9, pal.v3(0.10, 0.30, 0.42));
        var wb: [16]u8 = undefined;
        const ws = std.fmt.bufPrint(&wb, "W {d}", .{self.rz_w}) catch "W";
        card.drawText(f, ws, 8, sy + 10, 1, if (wsel) pal.WHITE else pal.v3(0.55, 0.72, 0.82), pal.v3(0.1, 0.25, 0.3));

        const hsel = self.rz_field == 1;
        if (hsel) f.rect(64, sy + 9, 52, 9, pal.v3(0.10, 0.30, 0.42));
        var hb: [16]u8 = undefined;
        const hs = std.fmt.bufPrint(&hb, "H {d}", .{self.rz_h}) catch "H";
        card.drawText(f, hs, 68, sy + 10, 1, if (hsel) pal.WHITE else pal.v3(0.55, 0.72, 0.82), pal.v3(0.1, 0.25, 0.3));
    }

    fn metaLine(f: *movy.Frame, x: i32, y: i32, s: []const u8, active: bool) void {
        if (active) f.rect(x - 4, y - 1, cfg.view_w - 24, 8, pal.v3(0.10, 0.30, 0.42));
        const c = if (active) pal.WHITE else pal.v3(0.55, 0.72, 0.82);
        card.drawText(f, s, x, y, 1, c, c.scale(0.25));
    }

    fn drawMetaDialog(self: *Editor, f: *movy.Frame) void {
        f.shadeRect(0, 0, cfg.view_w, cfg.VIEW_H, 0.30);
        const bw = cfg.view_w - 16;
        const bh: i32 = 48;
        const bx: i32 = 8;
        const by = @divTrunc(cfg.VIEW_H - bh, 2);
        f.rect(bx, by, bw, bh, pal.v3(0.02, 0.06, 0.10));
        f.rectOutline(bx, by, bw, bh, pal.v3(0.4, 0.85, 1.0));
        _ = card.drawCentered(f, "LEVEL METADATA", by + 3, 1, pal.v3(0.6, 0.95, 1.0), pal.v3(0.1, 0.3, 0.4));

        const blink = (self.tick / 16) % 2 == 0;
        const fx = bx + 8;
        var b: [80]u8 = undefined;

        const cur_n = if (self.m_field == 0 and blink) "_" else "";
        metaLine(f, fx, by + 13, std.fmt.bufPrint(&b, "NAME   {s}{s}", .{ self.m_name[0..self.m_name_len], cur_n }) catch "NAME", self.m_field == 0);
        metaLine(f, fx, by + 21, std.fmt.bufPrint(&b, "THEME  {s}", .{@tagName(self.m_theme)}) catch "THEME", self.m_field == 1);
        metaLine(f, fx, by + 29, std.fmt.bufPrint(&b, "PHASE  {s}", .{if (self.m_phase) "ON (FLIP)" else "OFF"}) catch "PHASE", self.m_field == 2);
        const mbase = std.fs.path.basename(self.m_music[0..self.m_music_len]);
        metaLine(f, fx, by + 37, std.fmt.bufPrint(&b, "MUSIC  {s}", .{mbase}) catch "MUSIC", self.m_field == 3);
    }

    fn drawCursor(self: *Editor, f: *movy.Frame) void {
        const T = cfg.TILE;
        const sx = self.cam.sx(self.cur_tx * T);
        const sy = self.cam.sy(self.cur_ty * T);
        const active = self.focus == .map;
        const blink = (self.tick / 16) % 2 == 0;
        const base: f32 = if (active) (if (blink) 1.0 else 0.6) else 0.28;
        // over a mover the cursor turns tram-cyan to signal "ENTER edits it"
        const over_mover = self.moverAtCursor() != null;
        const col = if (over_mover) pal.TRAM_RAIL.scale(base) else pal.WHITE.scale(base);
        const bc = brushColor(PALETTE[self.sel].ch);
        f.rect(sx + 1, sy + 1, T - 2, T - 2, bc.scale(0.30 * base + 0.05));
        f.rectOutline(sx, sy, T, T, col);
        f.grect(sx, sy, T, T, col.scale(if (over_mover) 0.6 else 0.30));
    }

    fn drawPanel(self: *Editor, f: *movy.Frame) void {
        const x0 = mapW();
        f.rect(x0, STATUS_H, PANEL_W, cfg.VIEW_H - STATUS_H, pal.v3(0.015, 0.045, 0.075));
        const pal_focus = self.focus == .palette;
        const border = if (pal_focus) pal.v3(0.55, 0.95, 1.0) else pal.v3(0.10, 0.40, 0.50);
        f.vline(x0, STATUS_H, cfg.VIEW_H - STATUS_H, border);
        card.drawText(f, "TILES", x0 + 3, STATUS_H + 2, 1, border, border.scale(0.4));

        const vis = palVisible();
        const scroll = self.palScroll();
        const len: i32 = @intCast(PALETTE.len);
        var k: i32 = 0;
        while (k < vis and scroll + k < len) : (k += 1) {
            const idx: usize = @intCast(scroll + k);
            const e = PALETTE[idx];
            const y = LIST_TOP + k * ITEM_H;
            const selected = idx == self.sel;
            if (selected) f.rect(x0 + 1, y, PANEL_W - 2, ITEM_H, pal.v3(0.06, 0.18, 0.26));
            f.rect(x0 + 3, y + 1, 6, 2, brushColor(e.ch).scale(if (selected) 1.0 else 0.8));
        }
    }

    fn drawStatus(self: *Editor, f: *movy.Frame) void {
        f.rect(0, 0, cfg.view_w, STATUS_H, pal.v3(0.015, 0.04, 0.065));
        f.hline(0, STATUS_H - 1, cfg.view_w, pal.v3(0.08, 0.30, 0.40));

        var buf: [80]u8 = undefined;
        if (self.mode == .preview) {
            const s = std.fmt.bufPrint(&buf, "PREVIEW  {d}x{d}", .{ self.lvl.width, self.lvl.height }) catch "PREVIEW";
            card.drawText(f, s, 2, 1, 1, pal.v3(1.0, 0.82, 0.34), pal.v3(0.4, 0.30, 0.08));
            return;
        }

        const star = if (self.unsaved) "*" else " ";
        // when hovering a mover, SPACE edits it — surface that as the action
        const action = if (self.moverAtCursor() != null) "EDIT MOVER" else PALETTE[self.sel].name;
        const s = std.fmt.bufPrint(&buf, "{s}{s} {d},{d} {d}x{d}", .{
            star,        action,         self.cur_tx,
            self.cur_ty, self.lvl.width, self.lvl.height,
        }) catch "PHAZE EDIT";
        card.drawText(f, s, 2, 1, 1, pal.v3(0.75, 0.92, 1.0), pal.v3(0.1, 0.3, 0.4));
    }

    /// Transient toasts (SAVED, the unsaved-ESC warning, picked brush, errors)
    /// render as a centred banner below the status bar with a dark backing — the
    /// old right-aligned status slot collided with the status text.
    fn drawNotice(self: *Editor, f: *movy.Frame) void {
        if (self.notice_t == 0) return;
        const n = self.notice_buf[0..self.notice_len];
        const w = card.textWidth(n.len, 1);
        const x = @divTrunc(cfg.view_w - w, 2);
        const y: i32 = STATUS_H + 4;
        f.rect(x - 4, y - 2, w + 8, 11, pal.v3(0.05, 0.035, 0.02));
        f.rectOutline(x - 4, y - 2, w + 8, 11, pal.v3(0.6, 0.45, 0.2));
        card.drawText(f, n, x, y, 1, pal.v3(1.0, 0.86, 0.45), pal.v3(0.35, 0.25, 0.08));
    }

    pub fn drawTtyOverlay(self: *Editor, screen: *movy.Screen) void {
        const rows: usize = @intCast(@divTrunc(cfg.VIEW_H, 2));

        if (self.help_open) {
            const help_lines = [_][]const u8{
                "ARROWS     move cursor",
                "SPACE      place  /  edit mover under cursor",
                "G          pick brush under cursor (eyedropper)",
                "X / BKSP   erase tile",
                "P  /  E    place player  /  exit",
                "TAB        focus palette   (UP/DOWN select)",
                "V          preview <-> edit",
                "T          playtest (spawn the game on this level)",
                "S          save        R   resize the level",
                "M          edit metadata (name/theme/phase/music)",
                "?          toggle this help",
                "ESC        back to browser      Q   quit",
            };
            var r: usize = 6;
            for (help_lines) |ln| {
                _ = screen.output_surface.putStrXY(ln, 16, r, TXT_BRIGHT, TXT_BG);
                r += 2;
            }
            return;
        }

        if (self.md_open) {
            _ = screen.output_surface.putStrXY(
                "MOVER:  <- -> field   up/down value   ENTER ok   X delete   ESC cancel",
                1,
                rows - 1,
                TXT_DIM,
                TXT_BG,
            );
            return;
        }

        if (self.rz_open) {
            _ = screen.output_surface.putStrXY(
                "RESIZE:  <- -> W/H   up/down value   ENTER apply   ESC cancel",
                1,
                rows - 1,
                TXT_DIM,
                TXT_BG,
            );
            return;
        }

        if (self.meta_open) {
            _ = screen.output_surface.putStrXY(
                "META:  up/down field   <- -> / type value   ENTER apply   ESC cancel",
                1,
                rows - 1,
                TXT_DIM,
                TXT_BG,
            );
            return;
        }

        if (self.mode == .edit) {
            const name_col: usize = @intCast(mapW() + 11);
            const vis = palVisible();
            const scroll = self.palScroll();
            const len: i32 = @intCast(PALETTE.len);
            const pal_focus = self.focus == .palette;
            var k: i32 = 0;
            while (k < vis and scroll + k < len) : (k += 1) {
                const idx: usize = @intCast(scroll + k);
                const e = PALETTE[idx];
                const row: usize = @intCast(@divTrunc(LIST_TOP + k * ITEM_H, 2));
                const selected = idx == self.sel;
                var nb: [20]u8 = undefined;
                const s = std.fmt.bufPrint(&nb, "{s}{s}", .{
                    if (selected) ">" else " ", e.name,
                }) catch e.name;
                const fg = if (selected) (if (pal_focus) TXT_GOLD else TXT_BRIGHT) else TXT_DIM;
                const bg = if (selected) TXT_HL_BG else TXT_BG;
                _ = screen.output_surface.putStrXY(s, name_col, row, fg, bg);
            }
        }

        const hint = if (self.mode == .edit)
            "ARROWS move  SPACE place/edit  G pick  X erase  V preview  T play  S save  ? help  ESC back"
        else
            "PREVIEW - ARROWS scroll   V edit   ESC edit   Q quit";
        _ = screen.output_surface.putStrXY(hint, 1, rows - 1, TXT_DIM, TXT_BG);
    }
};

// ----------------------------------------------------------------- browser

const MAX_ENTRIES = 64;

const Entry = struct {
    fname: [64]u8 = undefined,
    fname_len: usize = 0,
    lname: [24]u8 = undefined,
    lname_len: usize = 0,
    theme: level.Theme = .transit,
    uses_phase: bool = false,
    w: usize = 0,
    h: usize = 0,

    fn fnameSlice(self: *const Entry) []const u8 {
        return self.fname[0..self.fname_len];
    }
    fn stem(self: *const Entry) []const u8 {
        const s = self.fnameSlice();
        return if (std.mem.endsWith(u8, s, ".txt")) s[0 .. s.len - 4] else s;
    }
};

/// `level-<N>.txt` → N (for natural numeric ordering); null otherwise.
fn levelNum(fname: []const u8) ?usize {
    const pre = "level-";
    if (!std.mem.startsWith(u8, fname, pre)) return null;
    var i: usize = pre.len;
    var n: usize = 0;
    var any = false;
    while (i < fname.len and fname[i] >= '0' and fname[i] <= '9') : (i += 1) {
        n = n * 10 + (fname[i] - '0');
        any = true;
    }
    return if (any) n else null;
}

fn entryLess(_: void, a: Entry, b: Entry) bool {
    const an = levelNum(a.fname[0..a.fname_len]);
    const bn = levelNum(b.fname[0..b.fname_len]);
    if (an != null and bn != null) return an.? < bn.?;
    return std.mem.lessThan(u8, a.fname[0..a.fname_len], b.fname[0..b.fname_len]);
}

/// The pack file-picker: scans a directory for `*.txt` levels, lists their
/// metadata, opens one or creates a new one (W×H prompt → `level-<n>.txt`).
const Browser = struct {
    allocator: std.mem.Allocator,
    dir: []const u8,
    entries: [MAX_ENTRIES]Entry = undefined,
    count: usize = 0,
    sel: usize = 0,
    tick: u32 = 0,
    want_quit: bool = false,
    chosen: ?[]const u8 = null,
    pathbuf: [512]u8 = undefined,

    prompting: bool = false,
    prompt_stage: enum { size, name } = .size,
    inbuf: [16]u8 = undefined,
    inlen: usize = 0,
    name_buf: [24]u8 = undefined,
    name_len: usize = 0,
    confirm_del: bool = false,

    notice_buf: [40]u8 = undefined,
    notice_len: usize = 0,
    notice_t: u32 = 0,

    fn init(allocator: std.mem.Allocator, dir: []const u8) Browser {
        var br = Browser{ .allocator = allocator, .dir = dir };
        br.rescan();
        return br;
    }

    fn notify(self: *Browser, text: []const u8) void {
        const n = @min(text.len, self.notice_buf.len);
        @memcpy(self.notice_buf[0..n], text[0..n]);
        self.notice_len = n;
        self.notice_t = 150;
    }

    fn rescan(self: *Browser) void {
        self.count = 0;
        var d = std.fs.cwd().openDir(self.dir, .{ .iterate = true }) catch return;
        defer d.close();
        var it = d.iterate();
        while (it.next() catch null) |ent| {
            if (self.count >= MAX_ENTRIES) break;
            if (ent.kind != .file) continue;
            if (!std.mem.endsWith(u8, ent.name, ".txt")) continue;
            var pb: [512]u8 = undefined;
            const full = std.fmt.bufPrint(&pb, "{s}/{s}", .{ self.dir, ent.name }) catch continue;
            var p = levelfile.loadFile(self.allocator, full) catch continue;
            defer p.deinit();
            var e = Entry{};
            const fl = @min(ent.name.len, e.fname.len);
            @memcpy(e.fname[0..fl], ent.name[0..fl]);
            e.fname_len = fl;
            const nl = @min(p.name.len, e.lname.len);
            @memcpy(e.lname[0..nl], p.name[0..nl]);
            e.lname_len = nl;
            e.theme = p.theme;
            e.uses_phase = p.uses_phase;
            e.w = p.width;
            e.h = p.height;
            self.entries[self.count] = e;
            self.count += 1;
        }
        std.mem.sort(Entry, self.entries[0..self.count], {}, entryLess);
        if (self.sel > self.count) self.sel = self.count;
    }

    fn handleEvent(self: *Browser, ev: movy.input.InputEvent) void {
        switch (ev) {
            .key => |key| {
                if (self.prompting) {
                    self.promptKey(key);
                    return;
                }
                if (self.confirm_del) {
                    switch (key.type) {
                        .Escape => self.confirm_del = false,
                        .Char => {
                            if (key.sequence.len == 0) return;
                            switch (key.sequence[0]) {
                                'y', 'Y' => self.doDelete(),
                                else => self.confirm_del = false, // default: cancel
                            }
                        },
                        else => {},
                    }
                    return;
                }
                switch (key.type) {
                    .Escape, .CtrlC => self.want_quit = true,
                    .Up => if (self.sel > 0) {
                        self.sel -= 1;
                    },
                    .Down => if (self.sel < self.count) {
                        self.sel += 1;
                    },
                    .Enter => self.onEnter(),
                    .Char => {
                        if (key.sequence.len == 0) return;
                        switch (key.sequence[0]) {
                            'q', 'Q' => self.want_quit = true,
                            'n', 'N' => self.startPrompt(),
                            'd', 'D', 'x', 'X' => if (self.sel < self.count) {
                                self.confirm_del = true;
                            },
                            ' ' => self.onEnter(),
                            else => {},
                        }
                    },
                    else => {},
                }
            },
            .mouse => {},
        }
    }

    fn onEnter(self: *Browser) void {
        if (self.sel >= self.count) {
            self.startPrompt();
            return;
        }
        const e = &self.entries[self.sel];
        self.chosen = std.fmt.bufPrint(&self.pathbuf, "{s}/{s}", .{ self.dir, e.fnameSlice() }) catch null;
    }

    fn doDelete(self: *Browser) void {
        self.confirm_del = false;
        if (self.sel >= self.count) return;
        var pb: [512]u8 = undefined;
        const full = std.fmt.bufPrint(&pb, "{s}/{s}", .{ self.dir, self.entries[self.sel].fnameSlice() }) catch return;
        std.fs.cwd().deleteFile(full) catch {
            self.notify("DELETE FAILED");
            return;
        };
        self.rescan(); // clamps sel
        self.notify("DELETED");
    }

    fn startPrompt(self: *Browser) void {
        self.prompting = true;
        self.prompt_stage = .size;
        self.name_len = 0;
        const def = "80x20";
        @memcpy(self.inbuf[0..def.len], def);
        self.inlen = def.len;
    }

    fn promptKey(self: *Browser, key: anytype) void {
        switch (self.prompt_stage) {
            .size => switch (key.type) {
                .Escape => self.prompting = false,
                .Backspace => {
                    if (self.inlen > 0) self.inlen -= 1;
                },
                .Enter => {
                    if (parseDims(self.inbuf[0..self.inlen]) == null) {
                        self.notify("BAD SIZE (e.g. 80x20)");
                        return;
                    }
                    self.prompt_stage = .name; // size ok → name it
                },
                .Char => {
                    if (key.sequence.len == 0) return;
                    const c = key.sequence[0];
                    if (c == 0x7f or c == 0x08) {
                        if (self.inlen > 0) self.inlen -= 1;
                    } else if ((c >= '0' and c <= '9') or c == 'x' or c == 'X') {
                        if (self.inlen < self.inbuf.len) {
                            self.inbuf[self.inlen] = if (c == 'X') 'x' else c;
                            self.inlen += 1;
                        }
                    }
                },
                else => {},
            },
            .name => switch (key.type) {
                .Escape => self.prompt_stage = .size, // back to the size field
                .Backspace => {
                    if (self.name_len > 0) self.name_len -= 1;
                },
                .Enter => self.commitNew(),
                .Char => {
                    if (key.sequence.len == 0) return;
                    const c = key.sequence[0];
                    if (c == 0x7f or c == 0x08) {
                        if (self.name_len > 0) self.name_len -= 1;
                    } else if (c >= 0x20 and c < 0x7f) {
                        if (self.name_len < self.name_buf.len) {
                            self.name_buf[self.name_len] = c;
                            self.name_len += 1;
                        }
                    }
                },
                else => {},
            },
        }
    }

    fn commitNew(self: *Browser) void {
        const dims = parseDims(self.inbuf[0..self.inlen]) orelse {
            self.notify("BAD SIZE (e.g. 80x20)");
            self.prompt_stage = .size;
            return;
        };
        var namebuf: [32]u8 = undefined;
        const fname = self.nextLevelName(&namebuf);
        var full2: [512]u8 = undefined;
        const full = std.fmt.bufPrint(&full2, "{s}/{s}", .{ self.dir, fname }) catch {
            self.notify("PATH TOO LONG");
            return;
        };
        const lname = if (self.name_len > 0) self.name_buf[0..self.name_len] else "NEW";
        createBlank(self.allocator, full, dims.w, dims.h, lname) catch {
            self.notify("CREATE FAILED");
            return;
        };
        self.prompting = false;
        self.chosen = std.fmt.bufPrint(&self.pathbuf, "{s}/{s}", .{ self.dir, fname }) catch null;
    }

    fn nextLevelName(self: *Browser, buf: []u8) []const u8 {
        var n: usize = 1;
        while (n < 1000) : (n += 1) {
            var tmp: [32]u8 = undefined;
            const cand = std.fmt.bufPrint(&tmp, "level-{d}.txt", .{n}) catch continue;
            var taken = false;
            for (self.entries[0..self.count]) |*e| {
                if (std.mem.eql(u8, e.fnameSlice(), cand)) {
                    taken = true;
                    break;
                }
            }
            if (!taken) return std.fmt.bufPrint(buf, "level-{d}.txt", .{n}) catch "level-new.txt";
        }
        return "level-new.txt";
    }

    fn render(self: *Browser, f: *movy.Frame) void {
        f.rect(0, 0, cfg.view_w, cfg.VIEW_H, BG);
        const by = card.drawCentered(f, "PHAZE LEVEL EDITOR", 4, 2, pal.v3(0.55, 0.92, 1.0), pal.v3(0.10, 0.35, 0.45));

        if (self.prompting) {
            self.drawPrompt(f);
            return;
        }
        if (self.confirm_del) {
            self.drawConfirmDel(f);
            return;
        }

        var pbuf: [72]u8 = undefined;
        const base = std.fs.path.basename(self.dir);
        const noun = if (self.count == 1) "LEVEL" else "LEVELS";
        const pl = std.fmt.bufPrint(&pbuf, "{s}   {d} {s}", .{ base, self.count, noun }) catch base;
        _ = card.drawCentered(f, pl, by + 3, 1, pal.v3(0.45, 0.62, 0.72), pal.v3(0.08, 0.20, 0.26));

        const list_x: i32 = @divTrunc(cfg.view_w, 2) - 40;
        const top: i32 = 24;
        const pitch: i32 = 8;
        const total: i32 = @intCast(self.count + 1);
        const visible = @max(@as(i32, 1), @divFloor(cfg.VIEW_H - top - 12, pitch));
        var scroll = @as(i32, @intCast(self.sel)) - @divFloor(visible, 2);
        scroll = std.math.clamp(scroll, 0, @max(0, total - visible));

        var k: i32 = 0;
        while (k < visible and scroll + k < total) : (k += 1) {
            const idx: usize = @intCast(scroll + k);
            const selected = idx == self.sel;
            const ry = top + k * pitch;
            if (selected) f.rect(list_x - 4, ry - 1, 90, pitch, pal.v3(0.06, 0.18, 0.26));
            const col = if (selected) pal.WHITE else pal.v3(0.5, 0.66, 0.76);
            const glow = col.scale(0.22);
            var rb: [48]u8 = undefined;
            if (idx < self.count) {
                const e = &self.entries[idx];
                const s = std.fmt.bufPrint(&rb, "{s}{s}  {d}x{d}", .{
                    if (selected) ">" else " ", e.stem(), e.w, e.h,
                }) catch "?";
                card.drawText(f, s, list_x, ry, 1, col, glow);
            } else {
                card.drawText(f, if (selected) "> + NEW LEVEL" else "  + NEW LEVEL", list_x, ry, 1, col, glow);
            }
        }

        // bottom info line: a transient notice, else the selected level's detail
        const info_y = cfg.VIEW_H - 9;
        if (self.notice_t > 0) {
            _ = card.drawCentered(f, self.notice_buf[0..self.notice_len], info_y, 1, pal.v3(1.0, 0.6, 0.4), pal.v3(0.3, 0.15, 0.1));
        } else if (self.sel < self.count) {
            const e = &self.entries[self.sel];
            var db: [72]u8 = undefined;
            const tag = if (e.uses_phase) "FLIP" else @tagName(e.theme);
            const d = std.fmt.bufPrint(&db, "{s}   {s}", .{ e.lname[0..e.lname_len], tag }) catch "";
            _ = card.drawCentered(f, d, info_y, 1, pal.v3(0.70, 0.85, 0.50), pal.v3(0.15, 0.25, 0.10));
        }

    }

    fn drawPrompt(self: *Browser, f: *movy.Frame) void {
        const bw = cfg.view_w - 16;
        const bh: i32 = 38;
        const bx: i32 = 8;
        const by = @divTrunc(cfg.VIEW_H - bh, 2);
        f.rect(bx, by, bw, bh, pal.v3(0.02, 0.06, 0.10));
        f.rectOutline(bx, by, bw, bh, pal.v3(0.4, 0.85, 1.0));
        _ = card.drawCentered(f, "NEW LEVEL", by + 3, 1, pal.v3(0.6, 0.95, 1.0), pal.v3(0.1, 0.3, 0.4));

        const blink = (self.tick / 16) % 2 == 0;
        const sz_active = self.prompt_stage == .size;
        const cur_sz = if (sz_active and blink) "_" else "";
        const cur_nm = if (!sz_active and blink) "_" else "";

        var sb: [40]u8 = undefined;
        const ssz = std.fmt.bufPrint(&sb, "SIZE  {s}{s}", .{ self.inbuf[0..self.inlen], cur_sz }) catch "SIZE";
        const szc = if (sz_active) pal.WHITE else pal.v3(0.5, 0.66, 0.76);
        _ = card.drawCentered(f, ssz, by + 13, 1, szc, szc.scale(0.25));

        var nb: [40]u8 = undefined;
        const snm = std.fmt.bufPrint(&nb, "NAME  {s}{s}", .{ self.name_buf[0..self.name_len], cur_nm }) catch "NAME";
        const nmc = if (!sz_active) pal.WHITE else pal.v3(0.5, 0.66, 0.76);
        _ = card.drawCentered(f, snm, by + 23, 1, nmc, nmc.scale(0.25));
    }

    fn drawConfirmDel(self: *Browser, f: *movy.Frame) void {
        const bw = cfg.view_w - 16;
        const bh: i32 = 36;
        const bx: i32 = 8;
        const by = @divTrunc(cfg.VIEW_H - bh, 2);
        f.rect(bx, by, bw, bh, pal.v3(0.10, 0.02, 0.02));
        f.rectOutline(bx, by, bw, bh, pal.v3(1.0, 0.45, 0.35));
        _ = card.drawCentered(f, "DELETE LEVEL", by + 3, 1, pal.v3(1.0, 0.55, 0.40), pal.v3(0.35, 0.10, 0.06));
        if (self.sel < self.count) {
            const e = &self.entries[self.sel];
            var b: [40]u8 = undefined;
            const s = std.fmt.bufPrint(&b, "{s}  {d}x{d}", .{ e.stem(), e.w, e.h }) catch e.stem();
            _ = card.drawCentered(f, s, by + 14, 1, pal.WHITE, pal.v3(0.3, 0.2, 0.2));
        }
        _ = card.drawCentered(f, "Y DELETE     N CANCEL", by + 24, 1, pal.v3(0.95, 0.75, 0.55), pal.v3(0.25, 0.15, 0.10));
    }

    fn drawTty(self: *Browser, screen: *movy.Screen) void {
        const rows: usize = @intCast(@divTrunc(cfg.VIEW_H, 2));
        const hint = if (self.confirm_del)
            "Y  delete this level       N / ESC  cancel"
        else if (self.prompting)
            (if (self.prompt_stage == .size)
                "type  W x H    BKSP edit    ENTER -> name    ESC cancel"
            else
                "type a NAME    BKSP edit    ENTER create    ESC back")
        else
            "UP/DOWN select   ENTER open   N new   D delete   ESC quit";
        _ = screen.output_surface.putStrXY(hint, 1, rows - 1, TXT_DIM, TXT_BG);
    }
};

// ----------------------------------------------------------------- helpers

const Dims = struct { w: usize, h: usize };

pub fn parseDims(s: []const u8) ?Dims {
    const x = std.mem.indexOfScalar(u8, s, 'x') orelse
        std.mem.indexOfScalar(u8, s, 'X') orelse return null;
    const w = std.fmt.parseInt(usize, s[0..x], 10) catch return null;
    const h = std.fmt.parseInt(usize, s[x + 1 ..], 10) catch return null;
    if (w < 4 or h < 4 or w > 2000 or h > 400) return null;
    return .{ .w = w, .h = h };
}

/// A blank canvas with a solid floor + a player and exit on it.
pub fn createBlank(allocator: std.mem.Allocator, path: []const u8, w: usize, h: usize, name: []const u8) !void {
    const rows = try allocator.alloc([]u8, h);
    defer {
        for (rows) |r| allocator.free(r);
        allocator.free(rows);
    }
    for (rows) |*r| {
        r.* = try allocator.alloc(u8, w);
        @memset(r.*, '.');
    }
    @memset(rows[h - 1], '#');
    if (h >= 2 and w >= 5) {
        rows[h - 2][2] = 'P';
        rows[h - 2][w - 3] = 'X';
    }
    const view = try allocator.alloc([]const u8, h);
    defer allocator.free(view);
    for (rows, 0..) |r, i| view[i] = r;
    try levelfile.saveFile(allocator, path, .{
        .name = name,
        .theme = .transit,
        .uses_phase = false,
        .music = levelfile.DEFAULT_MUSIC,
        .rows = view,
        .movers = &.{},
    });
}

// ----------------------------------------------------------------- drivers

const TXT_BG = movy.core.types.Rgb{ .r = 2, .g = 6, .b = 11 };
const TXT_DIM = movy.core.types.Rgb{ .r = 0x52, .g = 0x74, .b = 0x86 };
const TXT_BRIGHT = movy.core.types.Rgb{ .r = 0xe2, .g = 0xf7, .b = 0xff };
const TXT_HL_BG = movy.core.types.Rgb{ .r = 0x10, .g = 0x33, .b = 0x46 };
const TXT_GOLD = movy.core.types.Rgb{ .r = 0xff, .g = 0xc8, .b = 0x66 };

fn glowFor(wipe: bool) f32 {
    return if (wipe) 0.0 else GLOW_BLOOM;
}

fn pace(next_deadline: *i128) void {
    const now = std.time.nanoTimestamp();
    if (now < next_deadline.*) {
        std.Thread.sleep(@intCast(next_deadline.* - now));
    } else if (now - next_deadline.* > @as(i128, @intCast(cfg.FRAME_NS * 3))) {
        next_deadline.* = now;
    }
}

pub const ShotOpts = struct {
    frames: u32 = 30,
    cur_tx: ?i32 = null,
    cur_ty: ?i32 = null,
    focus_pal: bool = false,
    sel: ?usize = null,
    move_dx: i32 = 0,
    preview: bool = false,
    mover: bool = false,
    help: bool = false,
    note: bool = false, // trigger the unsaved-ESC notice (verify the banner)
    resize: bool = false,
    meta: bool = false,
};

/// Headless: load a file, render the editor for N frames, write a 6x PNG.
pub fn shot(allocator: std.mem.Allocator, path: []const u8, out: [:0]const u8, opts: ShotOpts) !void {
    cfg.view_w = 150;
    const frame = try movy.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    var ed = try Editor.init(allocator, path);
    defer ed.deinit();
    if (opts.cur_tx) |x| ed.cur_tx = x;
    if (opts.cur_ty) |y| ed.cur_ty = y;
    if (opts.focus_pal) ed.focus = .palette;
    if (opts.sel) |s| ed.sel = @min(s, PALETTE.len - 1);
    if (opts.preview) {
        ed.mode = .preview;
        ed.pv_x = @floatFromInt(ed.cur_tx * cfg.TILE);
        ed.pv_y = @floatFromInt(ed.cur_ty * cfg.TILE);
    }
    if (opts.mover) ed.openMover();
    if (opts.help) ed.help_open = true;
    if (opts.note) {
        ed.unsaved = true;
        ed.onEscape(); // raises the "UNSAVED  S SAVE  ESC DROP" notice
    }
    if (opts.resize) ed.openResize();
    if (opts.meta) ed.openMeta();

    var i: u32 = 0;
    while (i < opts.frames) : (i += 1) {
        if (opts.move_dx != 0) ed.moveCursor(opts.move_dx, 0);
        ed.update();
        frame.glow_decay = glowFor(ed.glow_wipe);
        frame.beginFrame();
        ed.render(frame);
        frame.composite();
    }
    try frame.savePng(allocator, out.ptr, 6);
    std.debug.print("saved {s}\n", .{out});
}

/// Headless: render the pack browser to a PNG (sel selects a row).
pub fn browserShot(allocator: std.mem.Allocator, dir: []const u8, out: [:0]const u8, sel: usize, prompt: u8) !void {
    cfg.view_w = 150;
    const frame = try movy.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    var br = Browser.init(allocator, dir);
    br.sel = @min(sel, br.count);
    if (prompt == 3) {
        br.confirm_del = true;
    } else if (prompt >= 1) {
        br.startPrompt();
        if (prompt >= 2) {
            br.prompt_stage = .name;
            const nm = "MY LEVEL";
            @memcpy(br.name_buf[0..nm.len], nm);
            br.name_len = nm.len;
        }
    }
    var i: u32 = 0;
    while (i < 8) : (i += 1) {
        br.tick +%= 1;
        frame.glow_decay = 0;
        frame.beginFrame();
        br.render(frame);
        frame.composite();
    }
    try frame.savePng(allocator, out.ptr, 6);
    std.debug.print("saved {s}\n", .{out});
}

/// Headless logic check for the edit/save path (no terminal needed).
pub fn selfTest(allocator: std.mem.Allocator, src_path: []const u8) !void {
    const tmp = "/tmp/phaze-edit-selftest.txt";
    {
        var p = try levelfile.loadFile(allocator, src_path);
        defer p.deinit();
        const view = try p.rowView(allocator);
        defer allocator.free(view);
        try levelfile.saveFile(allocator, tmp, .{
            .name = p.name,
            .theme = p.theme,
            .uses_phase = p.uses_phase,
            .music = p.music,
            .rows = view,
            .movers = p.moverSlice(),
            .zones = p.zoneSlice(),
            .skies = p.skies[0..p.sky_count],
            .boots = p.boots[0..p.boot_count],
            .arenas = p.arenas[0..p.arena_count],
            .glows = p.glows[0..p.glow_count],
        });
    }

    var ed = try Editor.init(allocator, tmp);
    defer ed.deinit();

    ed.cur_tx = 40;
    ed.cur_ty = 2;
    ed.placeChar('#');
    const ok_place = ed.lvl.rows[2][40] == '#';

    ed.cur_tx = 50;
    ed.cur_ty = 2;
    ed.placeChar('P');
    const ok_singleton = countChar(&ed, 'P') == 1 and ed.lvl.rows[2][50] == 'P';

    ed.save();
    var p2 = try levelfile.loadFile(allocator, tmp);
    defer p2.deinit();
    const ok_persist = p2.rows[2][40] == '#' and p2.rows[2][50] == 'P';

    // mover authoring: add one, save, reload, confirm it persisted
    ed.cur_tx = 20;
    ed.cur_ty = 10;
    ed.openMover();
    ed.md.w = 2;
    ed.md.dx = 6;
    ed.commitMover();
    const added = ed.lvl.mover_count;
    ed.save();
    var p3 = try levelfile.loadFile(allocator, tmp);
    defer p3.deinit();
    var ok_mover = added > 0 and p3.mover_count == added;
    if (ok_mover) {
        var found = false;
        for (p3.moverSlice()) |m| {
            if (m.tx == 20 and m.ty == 10 and m.dx == 6 and m.w == 2) found = true;
        }
        ok_mover = found;
    }

    // mover-edit priority: SPACE over a mover edits it regardless of brush
    ed.cur_tx = 20;
    ed.cur_ty = 10;
    ed.focus = .map;
    ed.sel = 1; // SOLID brush — must NOT place; should edit the mover instead
    ed.onConfirm();
    const ok_priority = ed.md_open and ed.md_edit_idx != null;
    ed.md_open = false;

    // pick (eyedropper): the char under the cursor becomes the brush
    ed.sel = 0; // ERASE, so a successful pick has to change it
    ed.cur_tx = 40;
    ed.cur_ty = 2; // a '#' was placed here earlier
    ed.pickBrush();
    const ok_pick = PALETTE[ed.sel].ch == '#';

    // resize: grow then shrink, top-left anchored (a marker cell stays put)
    ed.lvl.rows[3][3] = '#';
    const ow = ed.lvl.width;
    const oh = ed.lvl.height;
    ed.rz_w = @intCast(ow + 10);
    ed.rz_h = @intCast(oh + 5);
    ed.applyResize();
    const grew = ed.lvl.width == ow + 10 and ed.lvl.height == oh + 5 and
        ed.lvl.rows.len == oh + 5 and ed.lvl.rows[oh].len == ow + 10 and ed.lvl.rows[3][3] == '#';
    ed.rz_w = 20;
    ed.rz_h = 12;
    ed.applyResize();
    const shrank = ed.lvl.width == 20 and ed.lvl.height == 12 and
        ed.lvl.rows.len == 12 and ed.lvl.rows[0].len == 20 and ed.lvl.rows[3][3] == '#';
    const ok_resize = grew and shrank;

    // metadata: set name / theme / phase, apply, confirm it stuck
    ed.openMeta();
    const newname = "MY EDIT";
    @memcpy(ed.m_name[0..newname.len], newname);
    ed.m_name_len = newname.len;
    ed.m_theme = .firewall;
    ed.m_phase = true;
    ed.applyMeta();
    const ok_meta = std.mem.eql(u8, ed.lvl.name, "MY EDIT") and
        ed.lvl.theme == .firewall and ed.lvl.uses_phase;

    std.debug.print(
        "selftest: place={s} singleton={s} persist={s} mover={s} priority={s} pick={s} resize={s} meta={s} unsaved={}\n",
        .{ passStr(ok_place), passStr(ok_singleton), passStr(ok_persist), passStr(ok_mover), passStr(ok_priority), passStr(ok_pick), passStr(ok_resize), passStr(ok_meta), ed.unsaved },
    );
}

fn countChar(ed: *const Editor, ch: u8) usize {
    var n: usize = 0;
    for (ed.lvl.rows) |row| {
        for (row) |c| {
            if (c == ch) n += 1;
        }
    }
    return n;
}

fn passStr(ok: bool) []const u8 {
    return if (ok) "PASS" else "FAIL";
}

// --- terminal setup shared by run() and runPack() -------------------------

const Term = struct {
    screen: movy.Screen,
    frame: *movy.Frame,
    dout: *movy.DiffOutput,
};

/// In-editor playtest: save the level, hand the terminal to a freshly spawned
/// game (`phaze --levels <dir> --start <thisLevel>`), and reclaim it on exit.
/// Only valid for `level-N.txt` files — that's what the `--levels` loader reads.
fn runPlaytest(allocator: std.mem.Allocator, ed: *Editor) void {
    const base = std.fs.path.basename(ed.path);
    if (levelfile.levelIndexOf(base) == null) {
        ed.notify("PLAY NEEDS level-N.txt");
        return;
    }
    ed.save();
    const dir = std.fs.path.dirname(ed.path) orelse ".";
    const idx = levelfile.packIndexOf(dir, base) orelse 0;
    var idxbuf: [12]u8 = undefined;
    const idxs = std.fmt.bufPrint(&idxbuf, "{d}", .{idx + 1}) catch "1"; // --start is 1-based

    // the game binary sits next to phaze-edit (zig-out/bin/phaze)
    const exedir = std.fs.selfExeDirPathAlloc(allocator) catch {
        ed.notify("PLAY: NO BIN");
        return;
    };
    defer allocator.free(exedir);
    const game = std.fs.path.join(allocator, &.{ exedir, "phaze" }) catch {
        ed.notify("PLAY: NO BIN");
        return;
    };
    defer allocator.free(game);

    // hand the terminal over: leave raw mode + the alternate screen so the
    // child game owns the tty (it sets up / tears down its own modes)
    movy.terminal.endAlternateScreen();
    movy.terminal.endRawMode();

    var child = std.process.Child.init(
        &.{ game, "--levels", dir, "--start", idxs },
        allocator,
    );
    child.stdin_behavior = .Inherit;
    child.stdout_behavior = .Inherit;
    child.stderr_behavior = .Inherit;
    const result = child.spawnAndWait();

    // take the terminal back: raw + alt screen, mouse-reporting off, clear
    movy.terminal.beginRawMode() catch {};
    movy.terminal.beginAlternateScreen() catch {};
    _ = std.posix.write(std.posix.STDOUT_FILENO, "\x1b[?1003l\x1b[?1006l\x1b[?1000l\x1b[48;2;0;0;0m\x1b[2J\x1b[H") catch {};
    // drop any input the child left buffered so we don't act on stray bytes
    while (movy.input.get() catch null) |_| {}

    if (result) |_| ed.notify("BACK FROM PLAY") else |_| ed.notify("PLAY FAILED");
}

fn editLoop(allocator: std.mem.Allocator, screen: *movy.Screen, frame: *movy.Frame, dout: *movy.DiffOutput, ed: *Editor) !void {
    ed.want_back = false;
    var next_deadline: i128 = std.time.nanoTimestamp();
    while (!ed.want_back and !ed.want_quit) {
        next_deadline += cfg.FRAME_NS;
        while (try movy.input.get()) |ev| ed.handleEvent(ev);
        if (ed.want_back or ed.want_quit) break;
        if (ed.want_playtest) {
            ed.want_playtest = false;
            runPlaytest(allocator, ed);
            dout.force_full = true; // the child clobbered the screen — repaint all
            next_deadline = std.time.nanoTimestamp();
            continue;
        }
        ed.update();
        frame.glow_decay = glowFor(ed.glow_wipe);
        frame.beginFrame();
        ed.render(frame);
        frame.composite();
        try screen.renderInit();
        try screen.addRenderSurface(allocator, frame.surface);
        screen.render();
        ed.drawTtyOverlay(screen);
        try dout.output(screen);
        pace(&next_deadline);
    }
}

fn browseLoop(allocator: std.mem.Allocator, screen: *movy.Screen, frame: *movy.Frame, dout: *movy.DiffOutput, br: *Browser) !void {
    br.chosen = null;
    br.want_quit = false;
    var next_deadline: i128 = std.time.nanoTimestamp();
    while (br.chosen == null and !br.want_quit) {
        next_deadline += cfg.FRAME_NS;
        while (try movy.input.get()) |ev| br.handleEvent(ev);
        if (br.chosen != null or br.want_quit) break;
        br.tick +%= 1;
        if (br.notice_t > 0) br.notice_t -= 1;
        frame.glow_decay = 0; // browser is static — crisp, no trails
        frame.beginFrame();
        br.render(frame);
        frame.composite();
        try screen.renderInit();
        try screen.addRenderSurface(allocator, frame.surface);
        screen.render();
        br.drawTty(screen);
        try dout.output(screen);
        pace(&next_deadline);
    }
}

fn openTerminal(allocator: std.mem.Allocator) !?struct { screen: movy.Screen, view_rows: usize } {
    const ts = try movy.terminal.getSize();
    if (ts.width < cfg.MIN_TERM_COLS or ts.height < cfg.MIN_TERM_ROWS) {
        std.debug.print(
            "phaze-edit needs a terminal of at least {d}x{d} cells (yours is {d}x{d}).\n",
            .{ cfg.MIN_TERM_COLS, cfg.MIN_TERM_ROWS, ts.width, ts.height },
        );
        return null;
    }
    cfg.view_w = std.math.clamp(@as(i32, @intCast(ts.width)), cfg.MIN_VIEW_W, cfg.MAX_VIEW_W);
    const view_rows: usize = @intCast(@divTrunc(cfg.VIEW_H, 2));
    var screen = try movy.Screen.init(allocator, @intCast(cfg.view_w), view_rows);
    screen.setScreenMode(movy.Screen.Mode.bgcolor);
    screen.bg_color = .{ .r = 0, .g = 0, .b = 0 };
    const off_cols = @as(i32, @intCast(ts.width)) - cfg.view_w;
    const off_rows = @as(i32, @intCast(ts.height)) - @as(i32, @intCast(view_rows));
    screen.setXY(@divTrunc(off_cols, 2), @divTrunc(off_rows, 2) * 2);
    // movy's Screen.init paints a dark-gray rect (its default bg 0x20) at the
    // terminal's top-left before we set bg_color=black; wipe to true-black so the
    // margins around the centered viewport aren't gray.
    _ = try std.posix.write(std.posix.STDOUT_FILENO, "\x1b[48;2;0;0;0m\x1b[2J\x1b[H");
    return .{ .screen = screen, .view_rows = view_rows };
}

/// Interactive single-file mode: `phaze-edit <file>`.
pub fn run(allocator: std.mem.Allocator, path: []const u8) !void {
    try movy.terminal.beginRawMode();
    defer movy.terminal.endRawMode();
    try movy.terminal.beginAlternateScreen();
    defer movy.terminal.endAlternateScreen();
    _ = try std.posix.write(std.posix.STDOUT_FILENO, "\x1b[?1003l\x1b[?1006l\x1b[?1000l");

    var t = (try openTerminal(allocator)) orelse return;
    defer t.screen.deinit(allocator);

    const frame = try movy.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    const dout = try movy.DiffOutput.init(allocator, &t.screen, .threaded);
    defer dout.deinit();

    var ed = try Editor.init(allocator, path);
    defer ed.deinit();
    try editLoop(allocator, &t.screen, frame, dout, &ed);
}

/// Interactive pack mode: `phaze-edit <dir>` — browser ⇄ editor.
pub fn runPack(allocator: std.mem.Allocator, dir: []const u8) !void {
    try movy.terminal.beginRawMode();
    defer movy.terminal.endRawMode();
    try movy.terminal.beginAlternateScreen();
    defer movy.terminal.endAlternateScreen();
    _ = try std.posix.write(std.posix.STDOUT_FILENO, "\x1b[?1003l\x1b[?1006l\x1b[?1000l");

    var t = (try openTerminal(allocator)) orelse return;
    defer t.screen.deinit(allocator);

    const frame = try movy.Frame.init(allocator, cfg.view_w, cfg.VIEW_H);
    defer frame.deinit();
    const dout = try movy.DiffOutput.init(allocator, &t.screen, .threaded);
    defer dout.deinit();

    var br = Browser.init(allocator, dir);
    while (true) {
        try browseLoop(allocator, &t.screen, frame, dout, &br);
        if (br.want_quit) break;
        const path = br.chosen orelse break;

        var ed = Editor.init(allocator, path) catch {
            br.notify("LOAD FAILED");
            continue;
        };
        try editLoop(allocator, &t.screen, frame, dout, &ed);
        const hard_quit = ed.want_quit;
        ed.deinit();
        if (hard_quit) break;
        br.rescan(); // pick up new / renamed files + saved metadata
    }
}
