// This is the main file for the C API. The C API is used to embed Ghostty
// within other applications. Depending on the build settings some APIs
// may not be available (i.e. embedding into macOS exposes various Metal
// support).
//
// This currently isn't supported as a general purpose embedding API.
// This is currently used only to embed ghostty within a macOS app. However,
// it could be expanded to be general purpose in the future.

const std = @import("std");
const assert = std.debug.assert;
const posix = std.posix;
const builtin = @import("builtin");
const build_config = @import("build_config.zig");
const main = @import("main_ghostty.zig");
const state = &@import("global.zig").state;
const apprt = @import("apprt.zig");
const internal_os = @import("os/main.zig");

// Some comptime assertions that our C API depends on.
comptime {
    assert(apprt.runtime == apprt.embedded);
}

/// Global options so we can log. This is identical to main.
pub const std_options = main.std_options;

comptime {
    // These structs need to be referenced so the `export` functions
    // are truly exported by the C API lib.
    _ = @import("config.zig").CAPI;
    _ = apprt.runtime.CAPI;
}

/// ghostty_info_s
const Info = extern struct {
    mode: BuildMode,
    version: [*]const u8,
    version_len: usize,

    const BuildMode = enum(c_int) {
        debug,
        release_safe,
        release_fast,
        release_small,
    };
};

/// Initialize ghostty global state. It is possible to have more than
/// one global state but it has zero practical benefit.
export fn ghostty_init() c_int {
    assert(builtin.link_libc);

    // Since in the lib we don't go through start.zig, we need
    // to populate argv so that inspecting std.os.argv doesn't
    // touch uninitialized memory.
    var argv: [0][*:0]u8 = .{};
    std.os.argv = &argv;

    state.init() catch |err| {
        std.log.err("failed to initialize ghostty error={}", .{err});
        return 1;
    };

    return 0;
}

/// This is the entrypoint for the CLI version of Ghostty. This
/// is mutually exclusive to ghostty_init. Do NOT run ghostty_init
/// if you are going to run this. This will not return.
export fn ghostty_cli_main(argc: usize, argv: [*][*:0]u8) noreturn {
    std.os.argv = argv[0..argc];
    main.main() catch |err| {
        std.log.err("failed to run ghostty error={}", .{err});
        posix.exit(1);
    };
}

/// Return metadata about Ghostty, such as version, build mode, etc.
export fn ghostty_info() Info {
    return .{
        .mode = switch (builtin.mode) {
            .Debug => .debug,
            .ReleaseSafe => .release_safe,
            .ReleaseFast => .release_fast,
            .ReleaseSmall => .release_small,
        },
        .version = build_config.version_string.ptr,
        .version_len = build_config.version_string.len,
    };
}

/// Translate a string maintained by libghostty into the current
/// application language. This will return the same string (same pointer)
/// if no translation is found, so the pointer must be stable through
/// the function call.
///
/// This should only be used for singular strings maintained by Ghostty.
export fn ghostty_translate(msgid: [*:0]const u8) [*:0]const u8 {
    return internal_os.i18n._(msgid);
}

//-------------------------------------------------------------------
// Editor Surface API - Embedded Neovim
//
// These are stub implementations for the editor surface API.
// Full implementation requires integrating the editor module
// with Ghostty's App and Surface architecture.

/// ghostty_editor_config_s
const EditorConfig = extern struct {
    width: u32,
    height: u32,
    working_directory: ?[*:0]const u8,
    file_to_open: ?[*:0]const u8,
};

/// Create a new editor surface (embeds Neovim)
/// TODO: Implement full integration with editor.Editor module
export fn ghostty_editor_surface_new(
    app: *anyopaque,
    config: *const EditorConfig,
) ?*anyopaque {
    _ = app;
    _ = config;
    std.log.warn("ghostty_editor_surface_new: stub implementation - not yet functional", .{});
    return null;
}

/// Free an editor surface
/// TODO: Implement full cleanup
export fn ghostty_editor_surface_free(surface: *anyopaque) void {
    _ = surface;
    std.log.warn("ghostty_editor_surface_free: stub implementation", .{});
}

/// Open a file in the editor
/// TODO: Send nvim_command via RPC
export fn ghostty_editor_open_file(
    surface: *anyopaque,
    path: [*:0]const u8,
) void {
    _ = surface;
    _ = path;
    std.log.warn("ghostty_editor_open_file: stub implementation", .{});
}

/// Open a directory in the editor
/// TODO: Send nvim_command via RPC
export fn ghostty_editor_open_directory(
    surface: *anyopaque,
    path: [*:0]const u8,
) void {
    _ = surface;
    _ = path;
    std.log.warn("ghostty_editor_open_directory: stub implementation", .{});
}

/// Execute a Neovim command
/// TODO: Send nvim_command via RPC
export fn ghostty_editor_command(
    surface: *anyopaque,
    command: [*:0]const u8,
) void {
    _ = surface;
    _ = command;
    std.log.warn("ghostty_editor_command: stub implementation", .{});
}

/// Draw the editor surface
/// TODO: Implement rendering
export fn ghostty_editor_surface_draw(surface: *anyopaque) void {
    _ = surface;
}

/// Resize the editor surface
/// TODO: Call nvim_ui_try_resize via RPC
export fn ghostty_editor_surface_set_size(
    surface: *anyopaque,
    width: u32,
    height: u32,
) void {
    _ = surface;
    _ = width;
    _ = height;
}

/// Forward key input to the editor
/// TODO: Translate to Neovim notation and send via nvim_input
export fn ghostty_editor_surface_key(
    surface: *anyopaque,
    key: *anyopaque,
) bool {
    _ = surface;
    _ = key;
    return false;
}

/// Forward mouse input to the editor
/// TODO: Send via nvim_input_mouse
export fn ghostty_editor_surface_mouse_button(
    surface: *anyopaque,
    mouse_state: c_int,
    button: c_int,
    mods: c_int,
) void {
    _ = surface;
    _ = mouse_state;
    _ = button;
    _ = mods;
}
