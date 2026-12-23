//! Audio manager — miniaudio behind a tiny C shim.
//!
//! The whole module is compiled out when built with `-Daudio=false`:
//! then `enabled` is comptime-false, the C shim is never imported, and
//! every call is a no-op (so the game stays dependency-free).
//!
//! Always safe to call even when audio failed to start (e.g. headless,
//! no device, or `--mute`): `start()` flips `live`, every play()/music
//! call early-returns until then.

const std = @import("std");
const build_options = @import("build_options");

pub const enabled = build_options.audio;

const c = if (enabled) @cImport({
    @cInclude("ma_shim.h");
}) else struct {};

pub const Sound = enum {
    pulse,
    disc,
    rail,
    explosion,
    explosion_big,
    jump,
    land,
    stomp,
    cube,
    cell,
    checkpoint,
    portal,
    death,
    bolt,
    hit,
    hurt,
    teleport,
    flip,
    seeker,
    roto,
    roto_open,
    slam,
    powerup,
    shield_up,
    shield_down,
    bonus,
    tally,

    fn file(self: Sound) [:0]const u8 {
        return switch (self) {
            .pulse => "assets/sounds/pulse.wav",
            .disc => "assets/sounds/disc.wav",
            .rail => "assets/sounds/rail.wav",
            .explosion => "assets/sounds/explosion.wav",
            .explosion_big => "assets/sounds/explosion_big.wav",
            .jump => "assets/sounds/jump.wav",
            .land => "assets/sounds/land.wav",
            .stomp => "assets/sounds/stomp.wav",
            .cube => "assets/sounds/cube.wav",
            .cell => "assets/sounds/cell.wav",
            .checkpoint => "assets/sounds/checkpoint.wav",
            .portal => "assets/sounds/portal.wav",
            .death => "assets/sounds/death.wav",
            .bolt => "assets/sounds/bolt.wav",
            .hit => "assets/sounds/hit.wav",
            .hurt => "assets/sounds/hurt.wav",
            .teleport => "assets/sounds/teleport.wav",
            .flip => "assets/sounds/flip.wav",
            .seeker => "assets/sounds/seeker.wav",
            .roto => "assets/sounds/roto.wav",
            .roto_open => "assets/sounds/roto_open.wav",
            .slam => "assets/sounds/slam.wav",
            .powerup => "assets/sounds/powerup.wav",
            .shield_up => "assets/sounds/shield_up.wav",
            .shield_down => "assets/sounds/shield_down.wav",
            .bonus => "assets/sounds/bonus.wav",
            .tally => "assets/sounds/tally.wav",
        };
    }

    fn baseVolume(self: Sound) f32 {
        return switch (self) {
            .pulse => 0.35,
            .bolt => 0.4,
            .hit => 0.4,
            .hurt => 0.5,
            .teleport => 0.6,
            .flip => 0.5,
            .seeker => 0.32,
            .roto => 0.45,
            .roto_open => 0.7,
            .slam => 0.85,
            .powerup => 0.8,
            .shield_up => 0.6,
            .shield_down => 0.55,
            .land => 0.45,
            .jump => 0.5,
            .disc => 0.55,
            .stomp => 0.6,
            .cube => 0.5,
            .cell => 0.7,
            .checkpoint => 0.7,
            .explosion => 0.7,
            .explosion_big => 0.85,
            .death => 0.85,
            .portal => 0.9,
            .rail => 0.9,
            .bonus => 0.75,
            .tally => 0.4,
        };
    }
};

/// Background-music volume when on (0 = off). Toggled by M / toggleMusic.
const MUSIC_VOL: f32 = 0.55;
/// Crossfade between two music zones.
const FADE_MS = 900;

/// Cue sheet for `--export-video`: headless there is no audio device, so the
/// Manager instead logs every music switch and SFX trigger with the frame it
/// happens on (the exporter keeps `frame` current). `save()` writes it as a
/// text file the video pipeline can mix from. Lines:
///   FRAME music NAME FILE vol V
///   FRAME sfx NAME FILE vol V pitch P
pub const Recorder = struct {
    allocator: std.mem.Allocator,
    buf: std.ArrayList(u8) = .{},
    frame: u32 = 0,
    fps: f32 = 60.0,
    // start of the last line when it was a music switch, so a second switch on
    // the same frame (restartLevel then devGoto) replaces it instead of piling up
    last_music: ?struct { frame: u32, at: usize } = null,

    pub fn deinit(self: *Recorder) void {
        self.buf.deinit(self.allocator);
    }

    fn music(self: *Recorder, path: []const u8, vol: f32) void {
        if (self.last_music) |lm| {
            if (lm.frame == self.frame and lm.at <= self.buf.items.len) self.buf.shrinkRetainingCapacity(lm.at);
        }
        const at = self.buf.items.len;
        self.buf.print(self.allocator, "{d:0>6} music {s} {s} vol {d:.2}\n", .{
            self.frame, std.fs.path.stem(path), path, vol,
        }) catch return;
        self.last_music = .{ .frame = self.frame, .at = at };
    }

    fn sfx(self: *Recorder, s: Sound, pitch: f32) void {
        self.buf.print(self.allocator, "{d:0>6} sfx {s} {s} vol {d:.2} pitch {d:.3}\n", .{
            self.frame, @tagName(s), s.file(), s.baseVolume(), pitch,
        }) catch return;
        self.last_music = null;
    }

    pub fn save(self: *const Recorder, path: []const u8, frames: u32) !void {
        var f = try std.fs.cwd().createFile(path, .{});
        defer f.close();
        var cwd_buf: [std.fs.max_path_bytes]u8 = undefined;
        const root = std.process.getCwd(&cwd_buf) catch ".";
        var hb: [512]u8 = undefined;
        const head = try std.fmt.bufPrint(&hb,
            \\# PHAZE --export-video audio cue sheet
            \\# frames {d} at {d} fps (frame N starts at N / fps seconds)
            \\# files are relative to {s}
            \\# music loops until the next music line; master volume 0.9
            \\# FRAME music NAME FILE vol V | FRAME sfx NAME FILE vol V pitch P
            \\
        , .{ frames, self.fps, root });
        try f.writeAll(head);
        try f.writeAll(self.buf.items);
    }
};

/// Where `assets/` lives. null = the cwd (dev: `zig build run` from the repo).
/// A release unpacks to a dir holding the binary + `assets/`; when the cwd has
/// no `assets/sounds` but the executable's dir does, every relative asset path
/// is resolved against that dir, so `~/phaze/phaze` works from anywhere.
/// Only audio opens asset files, so this is the one place paths get rooted.
var asset_root_buf: [std.fs.max_path_bytes]u8 = undefined;
var asset_root: ?[]const u8 = null;

fn findAssetRoot() void {
    if (std.fs.cwd().access("assets/sounds", .{})) |_| return else |_| {}
    const exe_dir = std.fs.selfExeDirPath(&asset_root_buf) catch return;
    var d = std.fs.openDirAbsolute(exe_dir, .{}) catch return;
    defer d.close();
    d.access("assets/sounds", .{}) catch return;
    asset_root = exe_dir;
}

/// Root a relative asset path at `asset_root` (if set) into `buf`.
fn resolve(path: [:0]const u8, buf: []u8) [:0]const u8 {
    const root = asset_root orelse return path;
    if (std.fs.path.isAbsolute(path)) return path;
    return std.fmt.bufPrintZ(buf, "{s}/{s}", .{ root, path }) catch path;
}

/// `--audio-test` diagnostic: where assets resolve + whether the files open.
pub fn report(music_path: [:0]const u8) void {
    std.debug.print("assets: {s}\n", .{asset_root orelse "(current dir)"});
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    for ([_][:0]const u8{ music_path, Sound.pulse.file() }) |p| {
        const r = resolve(p, &buf);
        const ok = if (std.fs.cwd().access(r, .{})) |_| true else |_| false;
        std.debug.print("  {s} {s}\n", .{ if (ok) "ok     " else "MISSING", r });
    }
}

pub const Manager = struct {
    live: bool = false,
    muted: bool = false,
    music_on: bool = true,
    sfx_on: bool = true,
    rng: std.Random.DefaultPrng = std.Random.DefaultPrng.init(0x5717),
    /// `--export-video` only: log music/SFX here (works without a device).
    rec: ?*Recorder = null,

    /// Bring audio up and (optionally) start music. Safe to call when
    /// audio is disabled at build time or muted — becomes a no-op.
    pub fn start(self: *Manager, music_path: ?[:0]const u8) void {
        if (!enabled) return;
        if (c.smb_audio_init() != 0) return;
        self.live = true;
        findAssetRoot();
        c.smb_audio_set_master_volume(0.9);
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        if (music_path) |p| _ = c.smb_audio_music_play(resolve(p, &buf).ptr, MUSIC_VOL);
    }

    pub fn deinit(self: *Manager) void {
        if (!enabled) return;
        if (self.live) c.smb_audio_uninit();
        self.live = false;
    }

    /// Switch the looping background track (per level / boss). No-op if audio
    /// is disabled; respects the music on/off toggle so a swap stays muted.
    pub fn playMusic(self: *Manager, path: [:0]const u8) void {
        if (self.rec) |r| if (self.music_on and !self.muted) r.music(path, MUSIC_VOL);
        if (!enabled) return;
        if (!self.live) return;
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        _ = c.smb_audio_music_play(resolve(path, &buf).ptr, if (self.music_on) MUSIC_VOL else 0.0);
    }

    /// Crossfade to `path` (a music zone). A track faded out earlier in this
    /// sector goes on where it was. No-op if it is already playing.
    pub fn fadeMusic(self: *Manager, path: [:0]const u8) void {
        if (self.rec) |r| if (self.music_on and !self.muted) r.music(path, MUSIC_VOL);
        if (!enabled) return;
        if (!self.live) return;
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        _ = c.smb_audio_music_fade(resolve(path, &buf).ptr, if (self.music_on) MUSIC_VOL else 0.0, FADE_MS);
    }

    pub fn play(self: *Manager, s: Sound) void {
        if (self.rec) |rec| if (!self.muted and self.sfx_on) {
            const r = self.rng.random().float(f32);
            rec.sfx(s, 0.94 + r * 0.12);
        };
        if (!enabled) return;
        if (!self.live or self.muted or !self.sfx_on) return;
        // small random pitch wobble so rapid repeats don't sound robotic
        const r = self.rng.random().float(f32);
        const pitch = 0.94 + r * 0.12;
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        c.smb_audio_play(resolve(s.file(), &buf).ptr, s.baseVolume(), pitch);
    }

    /// Same sound, exact pitch (no wobble) — for UI/confirmation blips.
    pub fn playFlat(self: *Manager, s: Sound) void {
        if (self.rec) |rec| if (!self.muted and self.sfx_on) rec.sfx(s, 1.0);
        if (!enabled) return;
        if (!self.live or self.muted or !self.sfx_on) return;
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        c.smb_audio_play(resolve(s.file(), &buf).ptr, s.baseVolume(), 1.0);
    }

    /// Exact `pitch` multiplier — for the debrief tally roll (rising blips).
    pub fn playPitched(self: *Manager, s: Sound, pitch: f32) void {
        if (self.rec) |rec| if (!self.muted and self.sfx_on) rec.sfx(s, pitch);
        if (!enabled) return;
        if (!self.live or self.muted or !self.sfx_on) return;
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        c.smb_audio_play(resolve(s.file(), &buf).ptr, s.baseVolume(), pitch);
    }

    pub fn toggleMute(self: *Manager) void {
        if (!enabled) return;
        self.muted = !self.muted;
        if (self.live) {
            c.smb_audio_set_master_volume(if (self.muted) 0.0 else 0.9);
        }
    }

    /// M key: turn the looping background music on/off, independent of SFX.
    pub fn toggleMusic(self: *Manager) void {
        if (!enabled) return;
        self.music_on = !self.music_on;
        if (self.live) {
            c.smb_audio_music_set_volume(if (self.music_on) MUSIC_VOL else 0.0);
        }
    }

    /// X key: turn sound effects on/off (independent of music and master).
    pub fn toggleSfx(self: *Manager) void {
        self.sfx_on = !self.sfx_on;
    }
};
