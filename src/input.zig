//! Input with two modes:
//!
//! Legacy (default): terminals report no key releases, so each key gets a
//! hold-window refreshed by autorepeat — long on a fresh press (covers the
//! OS initial-repeat delay), short on repeats. "Release" is the stream
//! stopping.
//!
//! Kitty (--kitty, requires a kitty-keyboard-protocol terminal + movy
//! support): real Press/Repeat/Release events. Held = until Release, with
//! a ~4s decay as a stuck-key safety net (Repeats keep refreshing it).

const std = @import("std");
const movy = @import("movy");
const cfg = @import("config.zig");

const KITTY_HOLD: u8 = 255; // refreshed by repeats; decays if release lost

pub const Input = struct {
    kitty: bool = false,

    // held timers (frames remaining)
    left: u8 = 0,
    right: u8 = 0,
    down: u8 = 0,
    jump_hold: u8 = 0,
    fire: u8 = 0,

    // edges / one-shot
    jump_buf: u8 = 0, // jump press buffer (consumed by player)
    up_press: bool = false, // fresh Up/W/K press (title menu nav)
    down_press: bool = false, // fresh Down/S press (title menu nav, shield)
    weapon: ?u8 = null, // 0/1/2 selected this frame
    cycle: bool = false,
    pause: bool = false,
    restart: bool = false,
    god: bool = false,
    quit: bool = false,
    confirm: bool = false, // space/enter on menus
    perf: bool = false, // F1: toggle perf overlay
    music: bool = false, // M: toggle background music
    sfx: bool = false, // X: toggle sound effects
    flip: bool = false, // F / Shift: flip polarity phase
    next: bool = false, // N: debug skip to next level
    freeze: bool = false, // undocumented (backtick): halt sim for clean screenshots, no overlay

    /// Call once per frame BEFORE feeding events.
    pub fn newFrame(self: *Input) void {
        self.left -|= 1;
        self.right -|= 1;
        self.down -|= 1;
        self.jump_hold -|= 1;
        self.fire -|= 1;
        self.jump_buf -|= 1;
        self.up_press = false;
        self.down_press = false;
        self.weapon = null;
        self.cycle = false;
        self.pause = false;
        self.restart = false;
        self.god = false;
        self.confirm = false;
        self.perf = false;
        self.music = false;
        self.sfx = false;
        self.flip = false;
        self.next = false;
        self.freeze = false;
    }

    fn hold(timer: *u8) void {
        timer.* = if (timer.* > 0)
            cfg.KEY_REPEAT_FRAMES
        else
            cfg.KEY_FRESH_FRAMES;
    }

    fn holdKey(self: *Input, timer: *u8, release: bool) void {
        if (self.kitty) {
            timer.* = if (release) 0 else KITTY_HOLD;
        } else {
            hold(timer);
        }
    }

    fn jumpKey(self: *Input, release: bool, press: bool) void {
        if (self.kitty) {
            if (release) {
                self.jump_hold = 0;
                return;
            }
            if (press) {
                self.jump_buf = cfg.JUMP_BUFFER_FRAMES;
                self.up_press = true;
            }
            self.jump_hold = KITTY_HOLD;
        } else {
            if (self.jump_hold == 0) {
                self.jump_buf = cfg.JUMP_BUFFER_FRAMES;
                self.up_press = true;
            }
            hold(&self.jump_hold);
        }
    }

    // Down/S: maintains the held timer AND emits a one-shot on a fresh press
    // (title-menu navigation + shield activation). Mirrors jumpKey so terminal
    // autorepeat doesn't double-fire (the FRESH window covers the OS delay).
    fn downKey(self: *Input, release: bool, press: bool) void {
        if (self.kitty) {
            if (release) {
                self.down = 0;
                return;
            }
            if (press) self.down_press = true;
            self.down = KITTY_HOLD;
        } else {
            if (self.down == 0) self.down_press = true;
            hold(&self.down);
        }
    }

    pub fn feed(self: *Input, ev: movy.input.InputEvent) void {
        switch (ev) {
            .key => |key| {
                // one-shot actions trigger on Press only (legacy input
                // is always Press); releases still reach held keys
                const press = !self.kitty or key.event == .Press;
                const release = self.kitty and key.event == .Release;

                switch (key.type) {
                    .Escape, .CtrlC => if (press) {
                        self.quit = true;
                    },
                    .Left => self.holdKey(&self.left, release),
                    .Right => self.holdKey(&self.right, release),
                    .Down => self.downKey(release, press),
                    .Up => self.jumpKey(release, press),
                    .Tab => if (press) {
                        self.cycle = true;
                    },
                    .Enter => if (press) {
                        self.confirm = true;
                    },
                    .F1 => if (press) {
                        self.perf = true;
                    },
                    .Char => {
                        if (key.sequence.len == 0) return;
                        switch (key.sequence[0]) {
                            'a', 'A' => self.holdKey(&self.left, release),
                            'd', 'D' => self.holdKey(&self.right, release),
                            's', 'S' => self.downKey(release, press),
                            'w', 'W', 'k', 'K' => self.jumpKey(release, press),
                            ' ' => {
                                self.holdKey(&self.fire, release);
                                if (press) self.confirm = true;
                            },
                            'j', 'J' => self.holdKey(&self.fire, release),
                            '1' => if (press) {
                                self.weapon = 0;
                            },
                            '2' => if (press) {
                                self.weapon = 1;
                            },
                            '3' => if (press) {
                                self.weapon = 2;
                            },
                            '4' => if (press) {
                                self.weapon = 3;
                            },
                            '5' => if (press) {
                                self.weapon = 4;
                            },
                            'p', 'P' => if (press) {
                                self.pause = true;
                            },
                            'r', 'R' => if (press) {
                                self.restart = true;
                            },
                            'g', 'G' => if (press) {
                                self.god = true;
                            },
                            'm', 'M' => if (press) {
                                self.music = true;
                            },
                            'x', 'X' => if (press) {
                                self.sfx = true;
                            },
                            'f', 'F' => if (press) {
                                self.flip = true;
                            },
                            'n', 'N' => if (press) {
                                self.next = true;
                            },
                            '`' => if (press) {
                                self.freeze = true; // undocumented: clean-screenshot freeze
                            },
                            'q', 'Q' => if (press) {
                                self.quit = true;
                            },
                            else => {},
                        }
                    },
                    else => {},
                }
            },
            .mouse => {},
        }
    }

    pub inline fn leftHeld(self: *const Input) bool {
        return self.left > 0;
    }
    pub inline fn rightHeld(self: *const Input) bool {
        return self.right > 0;
    }
    pub inline fn fireHeld(self: *const Input) bool {
        return self.fire > 0;
    }
};
