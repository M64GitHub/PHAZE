//! Terminal-friendly input: terminals have no key-release events, so each
//! key gets a hold-window that is refreshed by autorepeat. A fresh press
//! gets a long window (covers the OS initial-repeat delay), repeats get a
//! short one (repeats arrive fast), so "release" is detected quickly once
//! the stream stops.

const std = @import("std");
const movy = @import("movy");
const cfg = @import("config.zig");

pub const Input = struct {
    // held timers (frames remaining)
    left: u8 = 0,
    right: u8 = 0,
    down: u8 = 0,
    jump_hold: u8 = 0,
    fire: u8 = 0,

    // edges / one-shot
    jump_buf: u8 = 0, // jump press buffer (consumed by player)
    weapon: ?u8 = null, // 0/1/2 selected this frame
    cycle: bool = false,
    pause: bool = false,
    restart: bool = false,
    god: bool = false,
    quit: bool = false,
    confirm: bool = false, // space/enter on menus
    perf: bool = false, // F1: toggle perf overlay

    /// Call once per frame BEFORE feeding events.
    pub fn newFrame(self: *Input) void {
        self.left -|= 1;
        self.right -|= 1;
        self.down -|= 1;
        self.jump_hold -|= 1;
        self.fire -|= 1;
        self.jump_buf -|= 1;
        self.weapon = null;
        self.cycle = false;
        self.pause = false;
        self.restart = false;
        self.god = false;
        self.confirm = false;
        self.perf = false;
    }

    fn hold(timer: *u8) void {
        timer.* = if (timer.* > 0)
            cfg.KEY_REPEAT_FRAMES
        else
            cfg.KEY_FRESH_FRAMES;
    }

    fn pressJump(self: *Input) void {
        if (self.jump_hold == 0) {
            self.jump_buf = cfg.JUMP_BUFFER_FRAMES;
        }
        hold(&self.jump_hold);
    }

    pub fn feed(self: *Input, ev: movy.input.InputEvent) void {
        switch (ev) {
            .key => |key| switch (key.type) {
                .Escape, .CtrlC => self.quit = true,
                .Left => hold(&self.left),
                .Right => hold(&self.right),
                .Down => hold(&self.down),
                .Up => self.pressJump(),
                .Tab => self.cycle = true,
                .Enter => self.confirm = true,
                .F1 => self.perf = true,
                .Char => {
                    if (key.sequence.len == 0) return;
                    switch (key.sequence[0]) {
                        'a', 'A' => hold(&self.left),
                        'd', 'D' => hold(&self.right),
                        's', 'S' => hold(&self.down),
                        'w', 'W', 'k', 'K' => self.pressJump(),
                        ' ' => {
                            hold(&self.fire);
                            self.confirm = true;
                        },
                        'j', 'J' => hold(&self.fire),
                        '1' => self.weapon = 0,
                        '2' => self.weapon = 1,
                        '3' => self.weapon = 2,
                        'p', 'P' => self.pause = true,
                        'r', 'R' => self.restart = true,
                        'g', 'G' => self.god = true,
                        'q', 'Q' => self.quit = true,
                        else => {},
                    }
                },
                else => {},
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
