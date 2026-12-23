//! Parallax background. Back-to-front depth: sky gradient, a colossal
//! far machine (the world's "subject"), slow search-beams, horizon haze,
//! drifting motes, a per-sector skyline (transit city / firewall light-bar
//! wall), the wire-grid floor with streaming data-packets — and a separate
//! foreground pass (thin near cables) drawn AFTER the play layer for depth.
//!
//! Animation clocks are time-stepped (@floor(t*N)/N) so that when the camera
//! is still, visually-static rows stay byte-identical for the dirty-row diff.

const std = @import("std");
const cfg = @import("config.zig");
const pal = @import("pal.zig");
const movy = @import("movy");
const level = @import("level.zig");

const HORIZON_Y: i32 = 46; // screen px

inline fn hash(n: u32) u32 {
    var x = n;
    x ^= x >> 16;
    x *%= 0x7feb352d;
    x ^= x >> 15;
    x *%= 0x846ca68b;
    x ^= x >> 16;
    return x;
}

inline fn hashf(n: u32) f32 {
    return @as(f32, @floatFromInt(hash(n) & 0xffff)) / 65535.0;
}

inline fn ff(i: i32) f32 {
    return @floatFromInt(i);
}
inline fn fi(x: f32) i32 {
    return @intFromFloat(x);
}

// ============================================================ back pass

pub fn draw(f: *movy.Frame, cam_x: f32, cam_y: f32, t: f32, theme: level.Theme) void {
    if (theme == .core) {
        drawCoreBg(f, cam_x, cam_y, t);
        return;
    }
    if (theme == .undernet) {
        drawUndernetBg(f, cam_x, cam_y, t);
        return;
    }
    const firewall = theme == .firewall;

    // ---- sky gradient (covers whole frame; everything draws over it)
    const tq = @floor(t * 2.0) / 2.0;
    const breath = 0.85 + 0.15 * @sin(tq * 0.23);
    var y: i32 = 0;
    while (y < f.h) : (y += 1) {
        const ty = ff(y) / ff(f.h - 1);
        f.hline(0, y, f.w, pal.BG_TOP.lerp(pal.BG_BOT, ty * ty).scale(breath));
    }

    drawMega(f, cam_x, t); // far landmark (parallax 0.10)
    drawSearchBeams(f, cam_x, t); // sweeping recognizer beams (0.15)
    drawHaze(f); // horizon atmosphere

    // ---- FIREWALL: slow vertical scan bars sweeping across (data wall)
    if (firewall) {
        const tb = @floor(t * 6.0) / 6.0;
        var b: u32 = 0;
        while (b < 5) : (b += 1) {
            const fb = ff(@intCast(b));
            const span = ff(cfg.view_w + 40);
            const bx = @mod(fb * 47.0 + tb * 7.0, span) - 20.0;
            const ix: i32 = fi(bx);
            f.gvline(ix, 0, f.h, pal.GATE_GLOW.scale(0.10));
            f.vline(ix, 0, f.h, pal.GATE_GLOW.scale(0.18));
        }
    }

    // ---- drifting data motes (parallax 0.25)
    var i: u32 = 0;
    while (i < 42) : (i += 1) {
        const fidx = ff(@intCast(i));
        const speed = 0.15 + hashf(i * 7 + 1) * 0.35;
        const span = ff(cfg.view_w + 20);
        var mx = hashf(i * 3) * span + t * speed * 8.0 - cam_x * 0.25;
        mx = @mod(mx, span) - 10.0;
        const my = 5.0 + hashf(i * 5 + 2) * 38.0 + @sin(t * 0.4 + fidx) * 1.5;
        const b = 0.25 + 0.6 * hashf(i * 11 + 3);
        f.gpx(fi(mx), fi(my), pal.MOTE.scale(b * 0.16));
    }

    // ---- skyline (parallax 0.5) — themed
    if (firewall) drawSkylineFirewall(f, cam_x, t) else drawSkylineCity(f, cam_x, t);

    drawFloor(f, cam_x, t);
}

// ---- the great machine: a colossal stepped structure on the horizon,
//      tiled across the world so one is always near; energy pulses up its
//      central core. Parallax 0.10 → it barely moves → reads enormous.
fn drawMega(f: *movy.Frame, cam_x: f32, t: f32) void {
    const period: f32 = 300.0;
    const off = cam_x * 0.10;
    const k0 = fi(@floor((off - period) / period));
    const k1 = fi(@floor((off + ff(f.w) + period) / period));
    var k = k0;
    while (k <= k1) : (k += 1) {
        const sxf = ff(k) * period - off;
        drawMegaOne(f, fi(sxf), @as(u32, @bitCast(k)) +% 9871, t);
    }
}

fn drawMegaOne(f: *movy.Frame, cx: i32, seed: u32, t: f32) void {
    const hw: i32 = 46 + @as(i32, @intCast(hash(seed *% 3 +% 1) % 30));
    const h: i32 = 20 + @as(i32, @intCast(hash(seed *% 5 +% 2) % 16));
    const base_y = HORIZON_Y;
    const top = base_y - h;

    // ziggurat tiers (dark body, narrowing upward) with faint strata
    var tier: i32 = 0;
    while (tier < 3) : (tier += 1) {
        const frac = 1.0 - ff(tier) * 0.26;
        const tw = fi(ff(hw) * frac);
        const ty0 = top + @divFloor(h * tier, 3);
        f.rect(cx - tw, ty0, tw * 2, base_y - ty0, pal.MEGA);
        f.hline(cx - tw, ty0, tw * 2, pal.MEGA_TRACE.scale(0.7));
        var yy = ty0 + 3;
        while (yy < base_y) : (yy += 5) {
            f.hline(cx - tw + 1, yy, tw * 2 - 2, pal.MEGA_TRACE.scale(0.13));
        }
        // vertical circuit risers (break the horizontal banding, read as a die)
        var vv = cx - tw + 4;
        while (vv < cx + tw - 2) : (vv += 9) {
            f.vline(vv, ty0 + 1, base_y - ty0 - 1, pal.MEGA_TRACE.scale(0.16));
        }
    }

    // a few spires rising from the crown
    const nsp: u32 = 2 + (hash(seed *% 7 +% 3) % 3);
    var sp: u32 = 0;
    while (sp < nsp) : (sp += 1) {
        const span: u32 = @intCast(hw);
        const o = @as(i32, @intCast(hash(seed *% 11 +% sp) % span)) - @divFloor(hw, 2);
        const sh = 6 + @as(i32, @intCast(hash(seed *% 13 +% sp) % 12));
        f.vline(cx + o, top - sh, sh, pal.MEGA_TRACE.scale(0.5));
        f.px(cx + o, top - sh, pal.MEGA_NODE.scale(0.55));
    }

    // central core: nodes lighting in sequence (a pulse flowing up). Stepped.
    const tn = @floor(t * 3.0) / 3.0;
    var ny = top + 2;
    var ki: u32 = 0;
    while (ny < base_y - 1) : (ny += 3) {
        const phase = @sin(tn * 1.6 - ff(@intCast(ki)) * 0.7);
        const b = 0.22 + 0.55 * @max(phase, 0.0);
        f.px(cx, ny, pal.MEGA_NODE.scale(b));
        f.gpx(cx, ny, pal.MEGA_NODE.scale(b * 0.45));
        ki += 1;
    }
}

// ---- slow search-beams sweeping up from distant emitters (parallax 0.15)
fn drawSearchBeams(f: *movy.Frame, cam_x: f32, t: f32) void {
    const period: f32 = 230.0;
    const off = cam_x * 0.15;
    const tn = @floor(t * 8.0) / 8.0; // stepped sweep
    const k0 = fi(@floor((off - period) / period));
    const k1 = fi(@floor((off + ff(f.w) + period) / period));
    var k = k0;
    while (k <= k1) : (k += 1) {
        const seed = @as(u32, @bitCast(k)) +% 313;
        const sxf = ff(k) * period - off +
            ff(@as(i32, @intCast(hash(seed) % 120)));
        const ex = fi(sxf);
        const ey = HORIZON_Y - 2 - @as(i32, @intCast(hash(seed *% 7) % 10));
        const ph = ff(@intCast(seed % 7)) * 0.9;
        const ang = 0.55 * @sin(tn * 0.26 + ph); // 0 = straight up
        const dx = @sin(ang);
        const dy = -@cos(ang);
        var i: u32 = 0;
        while (i < 58) : (i += 1) {
            const d = ff(@intCast(i));
            const px = ex + fi(dx * d);
            const py = ey + fi(dy * d);
            if (py < 0) break;
            const fade = (1.0 - d / 58.0) * 0.5;
            f.gpx(px, py, pal.BEAM.scale(fade));
            if (i % 2 == 0) f.px(px, py, pal.BEAM.scale(fade * 0.55));
        }
        f.gpx(ex, ey, pal.BEAM.scale(0.7));
    }
}

// ---- horizon haze: a soft glow band so distant structures fade into it
fn drawHaze(f: *movy.Frame) void {
    var dy: i32 = 0;
    while (dy < 10) : (dy += 1) {
        const b = 1.0 - ff(dy) / 10.0;
        f.ghline(0, HORIZON_Y - dy, f.w, pal.HAZE.scale(b * 0.28));
    }
    f.ghline(0, HORIZON_Y, f.w, pal.HAZE.scale(0.34));
}

// ---- TRANSIT skyline: silhouette city of towers (parallax 0.5)
fn drawSkylineCity(f: *movy.Frame, cam_x: f32, t: f32) void {
    var k: u32 = 0;
    while (k < 24) : (k += 1) {
        const wx = ff(@intCast(k)) * 64.0 + hashf(k * 13 + 5) * 40.0;
        const sx = fi(wx - cam_x * 0.5);
        const tw = 8 + @as(i32, @intCast(hash(k * 17 + 7) % 12));
        if (sx + tw < 0 or sx > f.w) continue;
        const th = 10 + @as(i32, @intCast(hash(k * 23 + 11) % 28));
        const top = HORIZON_Y - th;
        f.rect(sx, top, tw, th, pal.TOWER);
        f.hline(sx, top, tw, pal.TOWER_EDGE);
        f.vline(sx, top, th, pal.TOWER_EDGE.scale(0.6));
        f.vline(sx + tw - 1, top, th, pal.TOWER_EDGE.scale(0.6));
        var wy: i32 = top + 2;
        while (wy < HORIZON_Y - 2) : (wy += 3) {
            var wx2: i32 = sx + 2;
            while (wx2 < sx + tw - 2) : (wx2 += 3) {
                const hsh = hash(@as(u32, @intCast(wx2 + wy * 977)) + k * 131);
                if (hsh % 13 == 0) {
                    const tb = @floor(t * 4.0) / 4.0;
                    const blink = 0.5 + 0.5 * @sin(tb * 0.8 + ff(@intCast(hsh % 7)));
                    f.px(wx2, wy, pal.MOTE.scale(0.5 + 0.5 * blink));
                }
            }
        }
    }
}

// ---- FIREWALL skyline: a receding palisade of vertical light-bars; the
//      sector's namesake wall, glowing crowns pulsing (parallax 0.5)
fn drawSkylineFirewall(f: *movy.Frame, cam_x: f32, t: f32) void {
    const par = cam_x * 0.5;
    const spacing: f32 = 6.0;
    const tb = @floor(t * 4.0) / 4.0;
    const lo = fi(@floor((par - spacing) / spacing));
    const hi = fi(@floor((par + ff(f.w) + spacing) / spacing));
    var wi = lo;
    while (wi <= hi) : (wi += 1) {
        const ix = fi(ff(wi) * spacing - par);
        const seed = @as(u32, @bitCast(wi)) +% 4242;
        const bh = 8 + @as(i32, @intCast(hash(seed) % 30));
        const top = HORIZON_Y - bh;
        f.vline(ix, top, bh, pal.FW_BAR.scale(0.85));
        f.vline(ix, top, 2, pal.FW_BAR_HOT.scale(0.55));
        const puls = 0.35 + 0.55 * @max(@sin(tb * 0.6 + ff(@intCast(seed % 11))), 0.0);
        f.px(ix, top, pal.FW_BAR_HOT.scale(0.4 + 0.6 * puls));
        f.gpx(ix, top, pal.FW_BAR_HOT.scale(0.5 * puls));
    }
}

// ---- wire-grid floor below the horizon + streaming data-packets
fn drawFloor(f: *movy.Frame, cam_x: f32, t: f32) void {
    f.hline(0, HORIZON_Y, f.w, pal.GRID_LINE);
    f.ghline(0, HORIZON_Y, f.w, pal.GRID_LINE.scale(0.25));

    const rows = [_]i32{ 2, 5, 9, 14, 20, 27 };
    for (rows, 0..) |dy, ri| {
        const fade = 1.0 - ff(@intCast(ri)) * 0.13;
        f.hline(0, HORIZON_Y + dy, f.w, pal.GRID_LINE_FAR.scale(fade));
    }

    const spacing: f32 = 14.0;
    const off = @mod(-cam_x * 0.7, spacing);
    var vx: f32 = off - spacing;
    while (vx < ff(f.w) + spacing) : (vx += spacing) {
        f.vline(fi(vx), HORIZON_Y + 1, f.h - HORIZON_Y - 1, pal.GRID_LINE_FAR);
    }

    // data-packets flowing along the near floor band (parallax 0.7)
    const prows = [_]i32{ 0, 2, 5, 9 };
    const tp = @floor(t * 12.0) / 12.0;
    var i: u32 = 0;
    while (i < 10) : (i += 1) {
        const yrow = HORIZON_Y + prows[i % prows.len];
        const speed = 14.0 + hashf(i * 5 + 1) * 22.0;
        const span = ff(f.w) + 24.0;
        var px = hashf(i * 3) * span + tp * speed - cam_x * 0.7;
        px = @mod(px, span) - 12.0;
        const ix = fi(px);
        const b = 0.4 + 0.4 * hashf(i * 7 + 2);
        f.px(ix, yrow, pal.PACKET.scale(b * 0.5));
        f.gpx(ix, yrow, pal.PACKET.scale(b * 0.25));
        f.px(ix - 1, yrow, pal.PACKET.scale(b * 0.22));
    }
}

// ============================================================ CORE (vertical)
// The upward sector's background: a magenta reactor shaft. Glow above (the
// goal), dark below; far data columns + near rails scroll with cam_y so the
// ascent reads as vertical motion; energy motes rise. Parallaxes in Y, unlike
// the horizon worlds.
fn drawCoreBg(f: *movy.Frame, cam_x: f32, cam_y: f32, t: f32) void {
    // vertical gradient — brighter at the top (ascend toward the light)
    var y: i32 = 0;
    while (y < f.h) : (y += 1) {
        const ty = ff(y) / ff(f.h - 1);
        f.hline(0, y, f.w, pal.CORE_TOP.lerp(pal.CORE_BOT, ty * ty));
    }

    // far data columns (parallax 0.3) with pulsing nodes scrolling vertically
    const cpx = cam_x * 0.3;
    const cpy = cam_y * 0.3;
    const period: f32 = 44.0;
    const tn = @floor(t * 3.0) / 3.0;
    var k = fi(@floor((cpx - period) / period));
    const k1 = fi(@floor((cpx + ff(f.w) + period) / period));
    while (k <= k1) : (k += 1) {
        const seed = @as(u32, @bitCast(k)) +% 555;
        const sx = fi(ff(k) * period - cpx + ff(@as(i32, @intCast(hash(seed) % 22))));
        f.vline(sx, 0, f.h, pal.CORE_COLUMN);
        var ny = @mod(-cpy, 6.0) - 6.0;
        var idx: u32 = 0;
        while (ny < ff(f.h)) : (ny += 6.0) {
            const b = 0.25 + 0.55 * @max(@sin(tn * 1.4 + ff(@intCast(seed % 7)) + ff(@intCast(idx)) * 0.6), 0.0);
            f.px(sx, fi(ny), pal.CORE_COLUMN_HOT.scale(b * 0.35));
            f.gpx(sx, fi(ny), pal.CORE_COLUMN_HOT.scale(b * 0.5));
            idx += 1;
        }
    }

    // rising energy motes (move UP over time + cam_y parallax)
    var i: u32 = 0;
    while (i < 40) : (i += 1) {
        const spanv = ff(f.h) + 20.0;
        const speed = 8.0 + hashf(i * 7 + 1) * 16.0;
        var my = hashf(i * 3) * spanv - t * speed - cam_y * 0.5;
        my = @mod(my, spanv) - 10.0;
        const mx = @mod(hashf(i * 5 + 2) * ff(f.w) - cam_x * 0.4, ff(f.w));
        const b = 0.3 + 0.6 * hashf(i * 11 + 3);
        f.gpx(fi(mx), fi(my), pal.CORE_MOTE.scale(b * 0.18));
    }

    // near vertical rails (parallax 0.7) with a bright pulse rising up each
    const rp = cam_x * 0.7;
    const rper: f32 = 72.0;
    const tp = @floor(t * 10.0) / 10.0;
    var rk = fi(@floor((rp - rper) / rper));
    const rk1 = fi(@floor((rp + ff(f.w) + rper) / rper));
    while (rk <= rk1) : (rk += 1) {
        const sx = fi(ff(rk) * rper - rp + ff(@as(i32, @intCast(hash(@as(u32, @bitCast(rk)) +% 9) % 44))));
        f.vline(sx, 0, f.h, pal.CORE_RAIL.scale(0.10));
        const pp = @mod(-tp * 30.0 - cam_y + ff(@as(i32, @intCast(hash(@as(u32, @bitCast(rk))) % 50))), ff(f.h));
        f.px(sx, fi(pp), pal.CORE_RAIL.scale(0.8));
        f.gpx(sx, fi(pp), pal.CORE_RAIL.scale(0.6));
    }

    // ascension haze glowing at the top of the view
    var dy: i32 = 0;
    while (dy < 14) : (dy += 1) {
        const b = 1.0 - ff(dy) / 14.0;
        f.ghline(0, dy, f.w, pal.CORE_HAZE.scale(b * 0.16));
    }
}

/// The night sky over CORE, blended over what is there: `s` 0..1. Clocks are
/// stepped so that a still picture stays still between two steps (terminal rows).
/// `sparkle` 0..1 lets the stars flare up (0 in the game; made for videos).
pub fn drawNight(f: *movy.Frame, cam_x: f32, cam_y: f32, t: f32, s: f32, sparkle: f32) void {
    const w: usize = @intCast(f.w);
    var y: i32 = 0;
    while (y < f.h) : (y += 1) {
        const ty = ff(y) / ff(f.h - 1);
        const base = if (ty < 0.55) pal.NIGHT_TOP.lerp(pal.NIGHT_MID, ty / 0.55) else pal.NIGHT_MID.lerp(pal.NIGHT_LOW, (ty - 0.55) / 0.45);
        for (0..w) |x| {
            // drifting veils, very faint
            const wx = ff(@intCast(x)) + cam_x * 0.10;
            const wy = ff(y) + cam_y * 0.10;
            const veil = @max(0, @sin(wx * 0.045 + @sin(wy * 0.09) * 1.3) * @sin(wy * 0.075 - wx * 0.018));
            const c = base.add(pal.v3(0.020, 0.010, 0.040).scale(veil));
            const o = @as(usize, @intCast(y)) * w + x;
            f.solid[o] = f.solid[o].lerp(c, s);
        }
    }
    const ts = @floor(t * 6.0) / 6.0;
    const layers = [_][3]f32{ .{ 0.05, 8, 0.30 }, .{ 0.12, 13, 0.55 }, .{ 0.24, 21, 1.00 } }; // parallax, spacing, light
    for (layers, 0..) |l, li| {
        const ox = cam_x * l[0];
        const oy = cam_y * l[0];
        var gy = fi(@floor(oy / l[1])) - 1;
        while (ff(gy) * l[1] < oy + ff(f.h)) : (gy += 1) {
            var gx = fi(@floor(ox / l[1])) - 1;
            while (ff(gx) * l[1] < ox + ff(f.w)) : (gx += 1) {
                const seed = hash(@as(u32, @bitCast(gx)) *% 7919 +% @as(u32, @bitCast(gy)) *% 104729 +% @as(u32, @intCast(li)) *% 31);
                if (seed % 100 > 62) continue;
                const px = fi(ff(gx) * l[1] - ox + hashf(seed +% 1) * l[1]);
                const py = fi(ff(gy) * l[1] - oy + hashf(seed +% 2) * l[1]);
                const tw = 0.62 + 0.38 * @sin(ts * (0.8 + 2.2 * hashf(seed +% 3)) + hashf(seed +% 4) * 6.28);
                const hue = switch (seed % 7) {
                    0 => pal.v3(1.0, 0.72, 0.92),
                    1, 2 => pal.v3(0.70, 0.82, 1.0),
                    else => pal.v3(0.95, 0.96, 1.0),
                };
                const b = l[2] * tw * s * (0.8 + 0.7 * sparkle);
                addSolid(f, px, py, hue.scale(b));
                if (li == 2) {
                    f.gpx(px, py, hue.scale(b * 0.30));
                    if (seed % 5 == 0) for ([_][2]i32{ .{ 1, 0 }, .{ -1, 0 }, .{ 0, 1 }, .{ 0, -1 } }) |d| // a few big ones
                        addSolid(f, px + d[0], py + d[1], hue.scale(b * 0.35));
                }
            }
        }
    }
    // now and then a shooting star
    const every: f32 = 8.0;
    const k = @floor(t / every);
    const p = (t - k * every) / 0.85;
    if (p < 1) {
        const seed = hash(@as(u32, @intFromFloat(k)) *% 97 +% 5);
        const x0 = 12 + hashf(seed) * (ff(f.w) - 70);
        const y0 = 5 + hashf(seed +% 1) * 16;
        const fade = @sin(p * std.math.pi) * s;
        for (0..18) |i| {
            const back = p * 62 - ff(@intCast(i)) * 1.5;
            if (back < 0) continue;
            const a = fade * (1 - ff(@intCast(i)) / 18);
            const hx = fi(x0 + back);
            const hy = fi(y0 + back * 0.38);
            addSolid(f, hx, hy, pal.WHITE.scale(a * 0.9));
            if (i < 5) f.gpx(hx, hy, pal.MOONLIGHT.scale(a * 0.5));
        }
    }
}

/// Turn what has been drawn so far into a C64 screen: two colours by brightness.
pub fn bootScreen(f: *movy.Frame, s: f32) void {
    for (f.solid, f.glow) |*c, *g| {
        const l = @max(c.r, @max(c.g, c.b));
        const k = std.math.clamp((l - 0.10) / 0.45, 0, 1);
        c.* = c.lerp(pal.C64_BLUE.lerp(pal.C64_LIGHT, k * k * (3 - 2 * k)), s);
        const gl = @max(g.r, @max(g.g, g.b));
        g.* = g.lerp(pal.C64_LIGHT.scale(gl * 0.55), s);
    }
}

/// ... and its border, sliding in from the edges.
pub fn bootBorder(f: *movy.Frame, top: i32, s: f32) void {
    const side = fi(@round(7 * s));
    const flat = fi(@round(4 * s));
    f.rect(0, top, side, f.h - top, pal.C64_LIGHT);
    f.rect(f.w - side, top, side, f.h - top, pal.C64_LIGHT);
    f.rect(0, top, f.w, flat, pal.C64_LIGHT);
    f.rect(0, f.h - flat, f.w, flat, pal.C64_LIGHT);
}

/// Light around a moon, behind the level. Screen coordinates, radius in px.
pub fn drawMoonlight(f: *movy.Frame, cx: i32, cy: i32, r: f32, s: f32) void {
    var y: i32 = @max(0, cy - fi(r));
    while (y < @min(f.h, cy + fi(r))) : (y += 1) {
        var x: i32 = @max(0, cx - fi(r));
        while (x < @min(f.w, cx + fi(r))) : (x += 1) {
            const dx = ff(x - cx);
            const dy = ff(y - cy);
            const d = @sqrt(dx * dx + dy * dy) / r;
            if (d < 1) addSolid(f, x, y, pal.MOONLIGHT.scale((1 - d) * (1 - d) * 0.42 * s));
        }
    }
}

fn addSolid(f: *movy.Frame, x: i32, y: i32, c: pal.V3) void {
    if (x < 0 or y < 0 or x >= f.w or y >= f.h) return;
    const o = @as(usize, @intCast(y)) * @as(usize, @intCast(f.w)) + @as(usize, @intCast(x));
    f.solid[o] = f.solid[o].add(c);
}

// ============================================================ UNDERNET (sprawl)
// L5's background: a vast green data-labyrinth seen from deep inside. A receding
// lattice scrolls in BOTH axes (it's a wide AND tall maze), colossal far slabs
// give cavern scale, and green data-fragments drift through. No horizon.
fn drawUndernetBg(f: *movy.Frame, cam_x: f32, cam_y: f32, t: f32) void {
    // deep green vertical gradient
    var y: i32 = 0;
    while (y < f.h) : (y += 1) {
        const ty = ff(y) / ff(f.h - 1);
        f.hline(0, y, f.w, pal.UNDERNET_TOP.lerp(pal.UNDERNET_BOT, ty));
    }

    // colossal far slabs (parallax 0.12) — distant data-blocks for scale
    const period: f32 = 150.0;
    const ox = cam_x * 0.12;
    const oy = cam_y * 0.12;
    const k0 = fi(@floor((ox - period) / period));
    const k1 = fi(@floor((ox + ff(f.w) + period) / period));
    var k = k0;
    while (k <= k1) : (k += 1) {
        const seed = @as(u32, @bitCast(k)) +% 2027;
        const sx = fi(ff(k) * period - ox + ff(@as(i32, @intCast(hash(seed) % 40))));
        const sw = 40 + @as(i32, @intCast(hash(seed *% 3) % 50));
        const sh = 46 + @as(i32, @intCast(hash(seed *% 5) % 80));
        const sy = fi(ff(@as(i32, @intCast(hash(seed *% 7) % 36))) - oy);
        f.rect(sx, sy, sw, sh, pal.UNDERNET_SLAB);
        f.rectOutline(sx, sy, sw, sh, pal.UNDERNET_SLAB_EDGE.scale(0.5));
        var yy = sy + 6;
        while (yy < sy + sh) : (yy += 9) {
            f.hline(sx + 1, yy, sw - 2, pal.UNDERNET_SLAB_EDGE.scale(0.16));
        }
    }

    // receding lattice in both axes (parallax 0.3)
    const gx = cam_x * 0.3;
    const gy = cam_y * 0.3;
    const sp: f32 = 18.0;
    var vx = @mod(-gx, sp) - sp;
    while (vx < ff(f.w) + sp) : (vx += sp) {
        f.vline(fi(vx), 0, f.h, pal.UNDERNET_GRID_FAR);
    }
    var hy = @mod(-gy, sp) - sp;
    while (hy < ff(f.h) + sp) : (hy += sp) {
        f.hline(0, fi(hy), f.w, pal.UNDERNET_GRID_FAR);
    }

    // drifting data fragments (parallax 0.25), moving in both axes
    var i: u32 = 0;
    while (i < 46) : (i += 1) {
        const fidx = ff(@intCast(i));
        const speed = 0.2 + hashf(i * 7 + 1) * 0.5;
        const spanx = ff(f.w) + 20.0;
        const spany = ff(f.h) + 20.0;
        var mx = hashf(i * 3) * spanx + t * speed * 6.0 - cam_x * 0.25;
        mx = @mod(mx, spanx) - 10.0;
        var my = hashf(i * 5 + 2) * spany - cam_y * 0.25 + @sin(t * 0.5 + fidx) * 2.0;
        my = @mod(my, spany) - 10.0;
        const b = 0.2 + 0.6 * hashf(i * 11 + 3);
        f.gpx(fi(mx), fi(my), pal.UNDERNET_MOTE.scale(b * 0.18));
    }
}

// ============================================================ front pass
// Thin near "data cables" passing IN FRONT of the play layer (parallax 1.3)
// for real depth. Kept thin + dark so they never obscure gameplay; a bright
// data-pulse runs down each. Drawn after the world, before the HUD.

pub fn drawFg(f: *movy.Frame, cam_x: f32, t: f32, theme: level.Theme) void {
    _ = theme;
    const period: f32 = 170.0;
    const par = cam_x * 1.3;
    const tp = @floor(t * 10.0) / 10.0;
    const k0 = fi(@floor((par - period) / period));
    const k1 = fi(@floor((par + ff(f.w) + period) / period));
    var k = k0;
    while (k <= k1) : (k += 1) {
        const seed = @as(u32, @bitCast(k)) +% 77;
        const sxf = ff(k) * period - par + ff(@as(i32, @intCast(hash(seed) % 70)));
        const ix = fi(sxf);
        if (ix < -2 or ix > f.w + 2) continue;
        f.vline(ix, 0, f.h, pal.FG_OCCLUDE);
        f.vline(ix + 1, 0, f.h, pal.FG_OCCLUDE.scale(0.6));
        // a data-pulse running down the cable + faint rim light
        const plen = ff(f.h);
        const pp = @mod(tp * 24.0 + ff(@as(i32, @intCast(seed % 13))) * 9.0, plen);
        const py = fi(pp);
        f.px(ix, py, pal.FG_EDGE.scale(0.9));
        f.gpx(ix, py, pal.FG_EDGE.scale(0.7));
        f.px(ix, py + 1, pal.FG_EDGE.scale(0.5));
    }
}
