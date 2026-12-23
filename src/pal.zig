//! TRON palette. The float color TYPE + math live in movy now
//! (`movy.color.V3` / `movy.color.v3`); this re-exports them and defines the
//! named colors. Discipline: friendly = cyan/white, hostile = orange,
//! world = deep teal-blue.

const movy = @import("movy");

pub const Rgb = movy.core.types.Rgb;
pub const V3 = movy.color.V3;
pub const v3 = movy.color.v3;

/// Kept as free fns (movy exposes these as V3 methods).
pub inline fn toRgb(c: V3) Rgb {
    return c.toRgb();
}
pub inline fn fromRgb(c: Rgb) V3 {
    return V3.fromRgb(c);
}

// ------------------------------------------------------------ background
pub const BG_TOP = v3(0.008, 0.016, 0.045);
pub const BG_BOT = v3(0.030, 0.075, 0.130);
pub const GRID_LINE = v3(0.040, 0.160, 0.200);
pub const GRID_LINE_FAR = v3(0.020, 0.080, 0.105);
pub const TOWER = v3(0.018, 0.070, 0.095);
pub const TOWER_EDGE = v3(0.050, 0.220, 0.280);
pub const MOTE = v3(0.10, 0.45, 0.55);

// --- deep background: the great machine, search-beams, haze, packets, fg
pub const MEGA = v3(0.012, 0.050, 0.075); // colossal machine body (far)
pub const MEGA_TRACE = v3(0.035, 0.135, 0.175); // circuit strata on it
pub const MEGA_NODE = v3(0.22, 0.74, 0.88); // pulsing energy nodes
pub const BEAM = v3(0.10, 0.42, 0.56); // slow search-beam (glow-led)
pub const HAZE = v3(0.05, 0.24, 0.32); // horizon atmosphere glow
pub const PACKET = v3(0.50, 0.96, 1.00); // data packets on the grid floor
pub const FG_OCCLUDE = v3(0.006, 0.030, 0.044); // foreground cables (dark)
pub const FG_EDGE = v3(0.07, 0.30, 0.38); // rim light on foreground cables
// FIREWALL skyline: a receding wall of vertical light-bars (replaces the
// transit city silhouette in the polarity sector).
pub const FW_BAR = v3(0.040, 0.135, 0.200);
pub const FW_BAR_HOT = v3(0.16, 0.46, 0.62);

// CORE — the upward ascent sector: a vertical magenta/pink reactor shaft.
pub const CORE_TOP = v3(0.075, 0.012, 0.090); // brighter glow above (the goal)
pub const CORE_BOT = v3(0.012, 0.004, 0.022); // dark below
pub const CORE_COLUMN = v3(0.060, 0.014, 0.085); // far data columns
pub const CORE_COLUMN_HOT = v3(0.55, 0.16, 0.62); // column node glow
pub const CORE_RAIL = v3(0.85, 0.30, 0.80); // near vertical rails
pub const CORE_MOTE = v3(0.90, 0.45, 0.95); // rising energy sparks
pub const CORE_HAZE = v3(0.45, 0.10, 0.40); // ascension glow band
// CORE grade (global tint): a static magenta optic. CORE is a NO-PHASE theme
// (magenta is invariant under the R<->B phase swap, so phase levels stay gold).
pub const CORE_TINT = v3(1.00, 0.72, 1.00);
// ... and the open night above it: violet blue, with the core's light far below
pub const NIGHT_TOP = v3(0.008, 0.012, 0.052);
pub const NIGHT_MID = v3(0.030, 0.020, 0.092);
pub const NIGHT_LOW = v3(0.115, 0.024, 0.120);
pub const NIGHT_TINT = v3(0.96, 0.95, 1.05);
// The first thing a C64 shows: colour 14 on colour 6, border in 14
pub const C64_BLUE = v3(0.150, 0.130, 0.500);
pub const C64_LIGHT = v3(0.470, 0.440, 0.930);
pub const MOONLIGHT = v3(0.62, 0.72, 1.00);

// UNDERNET — the deep data-sprawl (L5). A NO-PHASE sector: a vast green
// labyrinth beneath the system, distinct from cyan/gold/magenta. (The warmth
// swap is firewall-only, so this green never gets scrambled.)
pub const UNDERNET_TOP = v3(0.012, 0.046, 0.028); // dark green-black (top)
pub const UNDERNET_BOT = v3(0.003, 0.012, 0.008); // near-black (depths)
pub const UNDERNET_SLAB = v3(0.016, 0.060, 0.038); // colossal far data-blocks
pub const UNDERNET_SLAB_EDGE = v3(0.07, 0.28, 0.17);
pub const UNDERNET_GRID_FAR = v3(0.020, 0.105, 0.062); // receding lattice
pub const UNDERNET_MOTE = v3(0.32, 0.90, 0.48); // drifting data fragments
pub const UNDERNET_NODE = v3(0.55, 1.00, 0.60); // bright glints / card colour
// global optic: a green wash mild enough to keep cyan-player/orange-foe legible
pub const UNDERNET_TINT = v3(0.80, 1.04, 0.82);

// ------------------------------------------------------------ world tiles
pub const TILE_BODY = v3(0.014, 0.105, 0.135);
pub const TILE_BODY_DARK = v3(0.008, 0.062, 0.082);
pub const TILE_EDGE = v3(0.10, 0.55, 0.66); // exposed faces
pub const RIBBON = v3(0.62, 0.97, 1.00); // walkable top line
pub const RIBBON_GLOW = v3(0.06, 0.30, 0.36);
pub const DESTRUCT_BODY = v3(0.115, 0.075, 0.150); // violet-ish blocks
pub const DESTRUCT_EDGE = v3(0.46, 0.32, 0.78);
pub const HAZARD = v3(1.00, 0.30, 0.05);

// phased gate blocks (FIREWALL). Drawn cool; the global warmth swap
// recolors them in red phase. Filled = solid now, wireframe = passable.
pub const GATE_FILL = v3(0.12, 0.30, 0.52);
pub const GATE_EDGE = v3(0.52, 0.93, 1.00);
pub const GATE_GLOW = v3(0.07, 0.28, 0.44);
pub const GATE_HATCH = v3(0.26, 0.55, 0.72);

// ------------------------------------------------------------ moving / texture tiles
pub const TRAM_BODY = v3(0.022, 0.115, 0.150); // moving platform body
pub const TRAM_EDGE = v3(0.20, 0.78, 0.96);
pub const TRAM_RAIL = v3(0.50, 0.96, 1.00); // bright clamp/rail accents
pub const CONV_ARROW = v3(0.40, 0.95, 1.00); // animated conveyor chevrons
pub const CRUMBLE_BODY = v3(0.090, 0.082, 0.066); // unstable, desaturated
pub const CRUMBLE_EDGE = v3(0.52, 0.50, 0.40);
pub const CRUMBLE_WARN = v3(1.00, 0.64, 0.22); // brightens as it shakes

// ------------------------------------------------------------ keys & doors
// Quest gating. Swap-stable-ish hues so a key reads as the same colour in both
// polarity phases (violet stays purple-family; amber<->blue but stays distinct
// from violet in both phases). Doors use a neutral dark body + key-colour trim.
pub const KEY_VIOLET = v3(0.74, 0.42, 1.00);
pub const KEY_AMBER = v3(1.00, 0.72, 0.22);
pub const DOOR_BODY = v3(0.090, 0.080, 0.130);

// ------------------------------------------------------------ player
pub const PLAYER_CORE = v3(0.92, 1.00, 1.00);
pub const PLAYER_BODY = v3(0.10, 0.78, 0.92);
pub const PLAYER_DARK = v3(0.03, 0.30, 0.40);
pub const PLAYER_TRAIL = v3(0.020, 0.140, 0.170);
pub const PLAYER_LED = v3(1.00, 0.22, 0.30); // red LED — contrasts the cyan
pub const PLAYER_ARC = v3(0.85, 0.95, 1.00); // orbiting energy arc
pub const PLAYER_GLOW = v3(0.05, 0.27, 0.34); // cyan bloom halo (cf. ENEMY_GLOW)

// ------------------------------------------------------------ hostiles
pub const ENEMY_BODY = v3(0.95, 0.52, 0.08);
pub const ENEMY_CORE = v3(1.00, 0.85, 0.55);
pub const ENEMY_DARK = v3(0.38, 0.17, 0.02);
pub const ENEMY_GLOW = v3(0.30, 0.12, 0.01);
pub const BOLT = v3(1.00, 0.45, 0.05);
pub const BOLT_GLOW = v3(0.45, 0.15, 0.01);

// HUD weapon-slot identity hues — distinct/saturated so the five slots (and
// their reward toasts) read apart at a glance. Separate from the projectile
// colours below, which keep their tuned in-world looks.
pub const HUD_PULSE = v3(0.25, 0.85, 1.00); // cyan
pub const HUD_DISC = v3(1.00, 0.86, 0.22); // yellow
pub const HUD_RAIL = v3(0.74, 0.45, 1.00); // violet
pub const HUD_SEEKER = v3(0.30, 1.00, 0.52); // green
pub const HUD_ROTO = v3(1.00, 0.34, 0.78); // magenta

// ------------------------------------------------------------ weapons fx
pub const PULSE = v3(0.55, 1.00, 1.00);
pub const PULSE_GLOW = v3(0.07, 0.38, 0.45);
pub const DISC = v3(0.85, 1.00, 1.00);
pub const DISC_GLOW = v3(0.10, 0.45, 0.52);
pub const RAIL_CORE = v3(1.00, 1.00, 1.00);
pub const RAIL_HALO = v3(0.18, 0.75, 0.90);

// ------------------------------------------------------------ boss
pub const BOSS_BODY = v3(0.12, 0.16, 0.34); // violet-blue construct
pub const BOSS_EDGE = v3(0.55, 0.72, 1.00);
pub const BOSS_GLOW = v3(0.10, 0.14, 0.32);
pub const BOSS_CORE = v3(1.00, 1.00, 1.00); // hot, exposed core
pub const BOSS_SHIELD = v3(0.30, 0.36, 0.55); // plated, shielded core

// ------------------------------------------------------------ pickups / misc
pub const CUBE = v3(0.75, 1.00, 0.95);
pub const CELL = v3(0.80, 0.65, 1.00);
pub const SEEKER = v3(0.55, 1.00, 0.90); // homing dart
pub const ROTO = v3(1.00, 0.80, 0.35); // sweeping beam (gold)
pub const SEEKER_GLOW = v3(0.10, 0.40, 0.36);
pub const ROTO_GLOW = v3(0.40, 0.28, 0.06);
// the ROTO beam itself: hot pink with a white core + energy wobble
pub const ROTO_BEAM = v3(1.00, 0.30, 0.72);
pub const ROTO_BEAM_GLOW = v3(0.55, 0.10, 0.34);
pub const PORTAL = v3(0.90, 1.00, 1.00);
pub const SHARD = v3(0.45, 0.95, 1.00); // derez shards (collectible)
// SHIELD — picked-up energy flare. Green is the unused 4th hue (reads as
// "shield"), and R~=B keeps it stable across the polarity (R<->B) swap.
pub const SHIELD = v3(0.35, 1.00, 0.30);
pub const SHIELD_GLOW = v3(0.12, 0.45, 0.12);
// HEALTH — the player's hit points. Rose-red reads as "vitality / heart",
// distinct from cyan lives, green shield, and orange hostiles.
pub const HEALTH = v3(1.00, 0.34, 0.42);
pub const WHITE = v3(1, 1, 1);
pub const BLACK = v3(0, 0, 0);
