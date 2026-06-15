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

pub const Manager = struct {
    live: bool = false,
    muted: bool = false,
    music_on: bool = true,
    sfx_on: bool = true,
    rng: std.Random.DefaultPrng = std.Random.DefaultPrng.init(0x5717),

    /// Bring audio up and (optionally) start music. Safe to call when
    /// audio is disabled at build time or muted — becomes a no-op.
    pub fn start(self: *Manager, music_path: ?[:0]const u8) void {
        if (!enabled) return;
        if (c.smb_audio_init() != 0) return;
        self.live = true;
        c.smb_audio_set_master_volume(0.9);
        if (music_path) |p| _ = c.smb_audio_music_play(p, MUSIC_VOL);
    }

    pub fn deinit(self: *Manager) void {
        if (!enabled) return;
        if (self.live) c.smb_audio_uninit();
        self.live = false;
    }

    /// Switch the looping background track (per level / boss). No-op if audio
    /// is disabled; respects the music on/off toggle so a swap stays muted.
    pub fn playMusic(self: *Manager, path: [:0]const u8) void {
        if (!enabled) return;
        if (!self.live) return;
        _ = c.smb_audio_music_play(path, if (self.music_on) MUSIC_VOL else 0.0);
    }

    pub fn play(self: *Manager, s: Sound) void {
        if (!enabled) return;
        if (!self.live or self.muted or !self.sfx_on) return;
        // small random pitch wobble so rapid repeats don't sound robotic
        const r = self.rng.random().float(f32);
        const pitch = 0.94 + r * 0.12;
        c.smb_audio_play(s.file().ptr, s.baseVolume(), pitch);
    }

    /// Same sound, exact pitch (no wobble) — for UI/confirmation blips.
    pub fn playFlat(self: *Manager, s: Sound) void {
        if (!enabled) return;
        if (!self.live or self.muted or !self.sfx_on) return;
        c.smb_audio_play(s.file().ptr, s.baseVolume(), 1.0);
    }

    /// Exact `pitch` multiplier — for the debrief tally roll (rising blips).
    pub fn playPitched(self: *Manager, s: Sound, pitch: f32) void {
        if (!enabled) return;
        if (!self.live or self.muted or !self.sfx_on) return;
        c.smb_audio_play(s.file().ptr, s.baseVolume(), pitch);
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
