//! Manages the embedded Neovim child process.

const std = @import("std");
const Allocator = std.mem.Allocator;
const ChildProcess = std.process.Child;

pub const NeovimProcess = struct {
    const Self = @This();

    alloc: Allocator,
    child: ChildProcess,
    stdin: std.fs.File,
    stdout: std.fs.File,
    stderr: std.fs.File,

    pub fn spawn(alloc: Allocator, working_dir: ?[]const u8) !Self {
        var argv = std.ArrayList([]const u8).init(alloc);
        defer argv.deinit();

        try argv.appendSlice(&.{
            "nvim",
            "--embed",        // Required for UI embedding
            // "--headless" is NOT used - we want UI mode
        });

        var child = ChildProcess.init(argv.items, alloc);
        child.stdin_behavior = .Pipe;
        child.stdout_behavior = .Pipe;
        child.stderr_behavior = .Pipe;

        if (working_dir) |wd| {
            child.cwd = wd;
        }

        try child.spawn();

        return Self{
            .alloc = alloc,
            .child = child,
            .stdin = child.stdin.?,
            .stdout = child.stdout.?,
            .stderr = child.stderr.?,
        };
    }

    pub fn deinit(self: *Self) void {
        // Send SIGTERM for graceful shutdown
        _ = std.posix.kill(self.child.id, std.posix.SIG.TERM) catch {};
        _ = self.child.wait() catch {};
    }

    pub fn isAlive(self: *Self) bool {
        const result = std.posix.waitpid(self.child.id, .{ .NOHANG = true });
        return result.pid == 0;
    }
};
