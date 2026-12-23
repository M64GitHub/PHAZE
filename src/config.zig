//! PHAZE — RUN · GUN · FLIP
//! All tuning constants in one place. Tweak freely.

const std = @import("std");

// ---------------------------------------------------------------- view
/// Viewport width adapts to the terminal at startup (handled in main).
pub var view_w: i32 = 150; // logical pixels (terminal columns)
/// Player sprite style: false = current humanoid, true = original v0.1.0.
/// Set once from the cmdline (`--player original` / `--classic`).
pub var player_classic: bool = false;
pub const MIN_VIEW_W: i32 = 110;
pub const MAX_VIEW_W: i32 = 160;
pub const VIEW_H: i32 = 74; // logical pixel rows (37 terminal lines)
pub const HUD_H: i32 = 4; // top HUD strip, in pixels
pub const PLAY_H: i32 = VIEW_H - HUD_H; // 70 px = 14 tiles
// HUD shield zone: x-offset from the right edge for the shield bar and its
// "SHIELD xN" label. Shared by game.renderHud (the bar) and main's text lane
// (the label) so the word sits directly over its bar.
pub const HUD_SHIELD_RX: i32 = 36;

pub const MIN_TERM_COLS: usize = @intCast(MIN_VIEW_W);
pub const MIN_TERM_ROWS: usize = 38;

// Game speed is frame-locked: at 30 the whole game runs in slow motion.
// Keep 60 — terminal stalls are handled by the writer thread instead.
pub const FPS: u64 = 60;
pub const FRAME_NS: u64 = std.time.ns_per_s / FPS;

// ---------------------------------------------------------------- polarity
// FIREWALL sector mechanic. Rule: SAME phase = intangible & safe (pass
// through your-color blocks & bolts, bolts charge rail); OPPOSITE phase =
// solid & dangerous.
pub const Phase = enum(u1) {
    blue,
    red,
    pub inline fn opposite(self: Phase) Phase {
        return if (self == .blue) .red else .blue;
    }
};
pub const FLIP_COOLDOWN: u32 = 7; // frames between phase flips (anti-spam)
pub const FLIP_EASE: f32 = 0.34; // palette-swap lerp speed (snappy)

// ---------------------------------------------------------------- world
pub const TILE: i32 = 5; // tile size in pixels

// subpixel fixed point: SUB units per pixel
pub const SUB: i32 = 256;

// ---------------------------------------------------------------- moving / texture tiles
// Trams (moving platforms / elevators) ride on a per-level spec; these are
// the texture-tile knobs. Crumble: stand on it and it shakes, drops, then
// respawns. Conveyor: a shove while you're grounded on it.
pub const CONV_PUSH: i32 = 96; // subpx/frame conveyor shove (~0.38 px)
pub const CRUMBLE_SHAKE: i16 = 32; // frames a crumble shakes before it drops
pub const CRUMBLE_RESPAWN: i16 = 150; // frames a fallen crumble stays gone

// LASER gate: a telegraphed blinking beam, lethal only during its ON window.
// Cycle = OFF .. WARN (telegraph) .. ON (lethal). ON is the tail of the cycle.
pub const LASER_CYCLE: u32 = 156; // full loop (~2.6s)
pub const LASER_WARN: u32 = 28; // telegraph window before ON
pub const LASER_ON: u32 = 46; // lethal window

// ---------------------------------------------------------------- player
pub const P_W: i32 = 4; // hitbox width px
pub const P_H: i32 = 8; // hitbox height px
pub const P_ACCEL: i32 = 46; // sub-px/frame^2, ground
pub const P_AIR_ACCEL: i32 = 32;
pub const P_MAX_RUN: i32 = 346; // ~1.35 px/frame
pub const P_FRICTION_NUM: i32 = 210; // vel *= 210/256 when no input
// Air drag with NO direction held: how fast a mid-air tap's drift dies.
// Held-direction jumps are unaffected. Higher = floatier (max 256).
pub const P_AIR_DRAG_NUM: i32 = 238;
// ~2.4 px/frame up. Rises 19 px (3 tiles) on every frame. At -616 the sub-pixel
// rest position decided between 19 and 20 px, so 2 of 3 jumps cleared 4 tiles.
pub const P_JUMP_V: i32 = -611;
pub const P_GRAV_UP: i32 = 41; // rising gravity
pub const P_GRAV_DOWN: i32 = 52; // falling gravity (heavier = snappy)
pub const P_MAX_FALL: i32 = 717; // ~2.8 px/frame
pub const COYOTE_FRAMES: u8 = 6;
pub const JUMP_BUFFER_FRAMES: u8 = 7;
pub const STOMP_BOUNCE_V: i32 = -460; // hop after stomping an enemy
pub const RESPAWN_FRAMES: u32 = 50;
pub const INVULN_FRAMES: u32 = 90; // after shield break / respawn

// ---------------------------------------------------------------- input
// Terminals have no key-release events; we simulate "held" keys.
// A fresh press must survive the OS autorepeat initial delay,
// repeats arrive fast so they get a shorter window.
pub const KEY_FRESH_FRAMES: u8 = 32; // ~530ms
pub const KEY_REPEAT_FRAMES: u8 = 13; // ~215ms

// ---------------------------------------------------------------- fx
// Hit-stop (frames the simulation freezes for impact feedback).
pub const HITSTOP_STOMP: u32 = 2;
pub const HITSTOP_KILL: u32 = 3;
pub const HITSTOP_RAIL: u32 = 4;
pub const HITSTOP_DEATH: u32 = 6;
// Non-fatal player hit (an enemy bolt costs 1 HP): a few frames of freeze plus
// brief i-frames so a single bolt stream can't drain the whole bar at once.
pub const HITSTOP_HURT: u32 = 3;
pub const HURT_INVULN: u32 = 45; // ~0.75s i-frames after a survivable hit

pub const FLASH_DECAY: f32 = 0.86;
pub const SHAKE_DECAY: f32 = 0.90;

// ---------------------------------------------------------------- weapons
pub const PULSE_COOLDOWN: u32 = 7; // frames between shots
pub const PULSE_SPEED: i32 = 640; // sub-px/frame
pub const DISC_SPEED: i32 = 520;
pub const DISC_RANGE: i32 = 64; // px before returning
pub const RAIL_CELLS_MAX: u8 = 3;
pub const SHARDS_PER_CELL: u32 = 12; // collected derez shards per rail cell
pub const BOLT_SPEED: i32 = 280; // enemy bolts

// SEEKER — homing dart (collected in FIREWALL). Reaches airborne targets.
pub const SEEKER_COOLDOWN: u32 = 11;
pub const SEEKER_SPEED: i32 = 380; // sub-px/frame cruise speed
pub const SEEKER_LIFE: u16 = 150;
pub const SEEKER_TURN: f32 = 0.30; // homing steer strength 0..1

// ROTO-BEAM — planted rotating beam (collected at the boss arena).
pub const ROTO_METER_MAX: i32 = 240; // ~4s of beam
pub const ROTO_RECHARGE: i32 = 2; // meter regained per idle frame
pub const ROTO_ROT_SPEED: f32 = 0.045; // rad/frame while sweeping
pub const ROTO_LEN: i32 = 190; // px ray length
pub const ROTO_HIT_EVERY: u32 = 4; // frames between damage ticks
pub const ROTO_DMG: i32 = 2; // damage per tick (pierces all on the ray)
pub const ROTO_NODE_CHARGE: i16 = 120; // beam-frames to charge a ROTO node open

// BOSS slam
pub const BOSS_SLAM_EVERY: u32 = 480; // frames between slams (scaled by aggr)
pub const BOSS_TELEGRAPH: u32 = 38;
pub const BOSS_GROUNDED: u32 = 150; // exposed window (~2.5s)

// ---------------------------------------------------------------- shield
// Picked-up energy flare (DOWN toggles it). Blocks ALL damage while up, like
// a player-triggered invuln. Each pickup = one whole shield; they STACK, and
// an active shield chains straight into the next when it runs out. No passive
// regen (that's the difference from the ROTO meter).
pub const SHIELD_DURATION: i32 = 600; // frames one shield lasts (10s @ 60fps)
pub const SHIELD_MAX: u8 = 9; // most shields you can stockpile
pub const SHIELD_DRAIN: i32 = 1; // shield frames spent per active frame

// ---------------------------------------------------------------- game
// A new music zone must hold the player this long before its tune fades in
// (longer than the fade itself, so a border never flickers).
pub const ZONE_DWELL: u32 = 66;
pub const START_LIVES: u8 = 4; // NORMAL; easy/hard scale in Difficulty.params
// Frames the "SECTOR CLEARED" card holds on the portal before the next sector
// auto-loads (its own title card then takes over). Long enough to read.
pub const LEVEL_DONE_DWELL: u32 = 110;
pub const SCORE_STRIDER: u32 = 100;
pub const SCORE_DRONE: u32 = 150;
pub const SCORE_TURRET: u32 = 250;
pub const SCORE_CRAWLER: u32 = 150;
pub const SCORE_WALKER: u32 = 300; // armored, 2 stomps or rail
pub const SCORE_SPLITTER: u32 = 120; // plus the minis it sheds
pub const SCORE_CUBE: u32 = 50;
// every this-many points crossed fires a celebratory "milestone" pop at the
// player (a bigger pickup-pop + a flashed score toast).
pub const SCORE_MILESTONE: u32 = 2500;
// end-of-run debrief bonuses (added to the final score on victory).
pub const BONUS_NODEATH: u32 = 5000; // cleared the whole chapter without dying
pub const BONUS_PER_LIFE: u32 = 200; // for each life still in reserve

// ---------------------------------------------------------------- difficulty
// Runtime game configuration, parsed from the command line (see cli.zig) and
// optionally chosen on the title screen. NORMAL reproduces the baseline
// constants above; EASY / HARD scale them. The chosen config is stored once
// at startup into `active` and read wherever gameplay needs a value that
// depends on difficulty.

pub const KittyArg = enum { auto, on, off };

pub const Difficulty = enum {
    easy,
    normal,
    hard,

    pub fn label(self: Difficulty) []const u8 {
        return switch (self) {
            .easy => "EASY",
            .normal => "NORMAL",
            .hard => "HARD",
        };
    }

    /// Title-menu navigation (clamped, no wrap).
    pub fn prev(self: Difficulty) Difficulty {
        return switch (self) {
            .easy => .easy,
            .normal => .easy,
            .hard => .normal,
        };
    }
    pub fn next(self: Difficulty) Difficulty {
        return switch (self) {
            .easy => .normal,
            .normal => .hard,
            .hard => .hard,
        };
    }

    pub fn params(self: Difficulty) DiffParams {
        return switch (self) {
            .easy => .{
                .start_lives = 6,
                .hp_max = 5,
                .invuln_frames = 130,
                .enemy_hp_mul = 1.0,
                .boss_hp_mul = 0.75,
                .boss_aggro_base = 0.85,
                .boss_aggro_gain = 1.30,
                .roto_meter_max = 320,
                .roto_recharge = 3,
            },
            .normal => .{
                .start_lives = START_LIVES,
                .hp_max = 3,
                .invuln_frames = INVULN_FRAMES,
                .enemy_hp_mul = 1.0,
                .boss_hp_mul = 1.0,
                .boss_aggro_base = 1.0,
                .boss_aggro_gain = 1.60,
                .roto_meter_max = ROTO_METER_MAX,
                .roto_recharge = ROTO_RECHARGE,
            },
            .hard => .{
                .start_lives = 3,
                .hp_max = 2,
                .invuln_frames = 60,
                .enemy_hp_mul = 1.5,
                .boss_hp_mul = 1.40,
                .boss_aggro_base = 1.25,
                .boss_aggro_gain = 1.90,
                .roto_meter_max = 200,
                .roto_recharge = 1,
            },
        };
    }
};

/// Difficulty-scaled gameplay values. NORMAL == the baseline constants.
pub const DiffParams = struct {
    start_lives: u8,
    hp_max: u8,
    invuln_frames: u32,
    enemy_hp_mul: f32,
    boss_hp_mul: f32,
    boss_aggro_base: f32,
    boss_aggro_gain: f32,
    roto_meter_max: i32,
    roto_recharge: i32,
};

/// Full runtime configuration (difficulty + flags) produced by cli.parse.
pub const GameConfig = struct {
    difficulty: Difficulty = .normal,
    classic: bool = false,
    kitty: KittyArg = .auto,
    mute: bool = false,
    start_level: usize = 0,
    /// `--levels <dir>`: play a custom pack instead of the baked-in LEVELS.
    /// Points into argv (valid for the whole run); null = the shipped game.
    levels_dir: ?[]const u8 = null,
};

/// The live configuration for this run. Set once in main() before the game
/// starts; read globally (like `player_classic`) so deep modules don't need
/// it threaded through every call.
pub var active: GameConfig = .{};

/// Round `base * mul` to an integer >= 1. Used to scale enemy/boss HP by
/// difficulty (callers @intCast down to i8 where needed).
pub fn scaleHp(base: i32, mul: f32) i32 {
    const v: i32 = @intFromFloat(@round(@as(f32, @floatFromInt(base)) * mul));
    return @max(@as(i32, 1), v);
}
