//! Translates Ghostty key events to Neovim input notation.

const std = @import("std");
const input = @import("../input/key.zig");

/// Translate a key event to Neovim's key notation
pub fn translate(key: input.Key, mods: input.Mods) []const u8 {
    var buf: [32]u8 = undefined;
    var fbs = std.io.fixedBufferStream(&buf);
    const writer = fbs.writer();

    const has_mods = mods.ctrl or mods.alt or mods.shift or mods.super;

    // Special keys
    const special = getSpecialKey(key);
    if (special) |sp| {
        if (has_mods) {
            writer.print("<", .{}) catch return "";
            if (mods.ctrl) writer.writeAll("C-") catch {};
            if (mods.alt) writer.writeAll("M-") catch {};
            if (mods.shift) writer.writeAll("S-") catch {};
            if (mods.super) writer.writeAll("D-") catch {};
            writer.writeAll(sp) catch {};
            writer.print(">", .{}) catch {};
        } else {
            writer.print("<{s}>", .{sp}) catch {};
        }
        return fbs.getWritten();
    }

    // Regular character
    if (key.codepoint) |cp| {
        if (has_mods and (mods.ctrl or mods.alt or mods.super)) {
            writer.print("<", .{}) catch return "";
            if (mods.ctrl) writer.writeAll("C-") catch {};
            if (mods.alt) writer.writeAll("M-") catch {};
            if (mods.super) writer.writeAll("D-") catch {};

            var char_buf: [4]u8 = undefined;
            const len = std.unicode.utf8Encode(cp, &char_buf) catch return "";
            writer.writeAll(char_buf[0..len]) catch {};
            writer.print(">", .{}) catch {};
        } else {
            var char_buf: [4]u8 = undefined;
            const len = std.unicode.utf8Encode(cp, &char_buf) catch return "";
            writer.writeAll(char_buf[0..len]) catch {};
        }
        return fbs.getWritten();
    }

    return "";
}

fn getSpecialKey(key: input.Key) ?[]const u8 {
    return switch (key) {
        .enter => "CR",
        .escape => "Esc",
        .backspace => "BS",
        .tab => "Tab",
        .space => "Space",
        .up => "Up",
        .down => "Down",
        .left => "Left",
        .right => "Right",
        .home => "Home",
        .end => "End",
        .page_up => "PageUp",
        .page_down => "PageDown",
        .insert => "Insert",
        .delete => "Del",
        .f1 => "F1",
        .f2 => "F2",
        .f3 => "F3",
        .f4 => "F4",
        .f5 => "F5",
        .f6 => "F6",
        .f7 => "F7",
        .f8 => "F8",
        .f9 => "F9",
        .f10 => "F10",
        .f11 => "F11",
        .f12 => "F12",
        else => null,
    };
}

// Mouse button/action translation
pub const Mouse = struct {
    pub const Button = enum {
        left,
        right,
        middle,
        wheel,

        pub fn toNvim(self: Button) []const u8 {
            return switch (self) {
                .left => "left",
                .right => "right",
                .middle => "middle",
                .wheel => "wheel",
            };
        }
    };

    pub const Action = enum {
        press,
        release,
        drag,
        scroll_up,
        scroll_down,

        pub fn toNvim(self: Action) []const u8 {
            return switch (self) {
                .press => "press",
                .release => "release",
                .drag => "drag",
                .scroll_up => "up",
                .scroll_down => "down",
            };
        }
    };
};
