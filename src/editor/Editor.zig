//! EditorSurface: A surface that embeds Neovim instead of a PTY.
//! Reuses Ghostty's GPU renderer for consistent appearance.

const std = @import("std");
const Allocator = std.mem.Allocator;
const build_config = @import("../build_config.zig");
const Renderer = @import("../renderer.zig").Renderer;
const font = @import("../font/main.zig");

const NeovimProcess = @import("NeovimProcess.zig");
const MsgpackRpc = @import("MsgpackRpc.zig");
const UIProtocol = @import("UIProtocol.zig");
const Grid = @import("Grid.zig");
const InputTranslator = @import("InputTranslator.zig");

pub const Editor = struct {
    const Self = @This();

    alloc: Allocator,

    // Neovim connection
    nvim_process: NeovimProcess,
    rpc: MsgpackRpc,

    // UI state
    grid: Grid,
    highlights: UIProtocol.HighlightTable,
    mode: UIProtocol.Mode,
    cursor: UIProtocol.Cursor,

    // Rendering (reuse Ghostty's renderer)
    renderer: Renderer,
    font_grid: *font.SharedGrid,

    // Size
    grid_size: Size,
    pixel_size: Size,

    // Threading
    io_thread: ?std.Thread = null,
    needs_render: bool = false,

    const Size = struct { cols: u32, rows: u32 };

    pub fn init(
        alloc: Allocator,
        renderer: Renderer,
        font_grid: *font.SharedGrid,
        config: *const EditorConfig,
    ) !*Self {
        const self = try alloc.create(Self);
        errdefer alloc.destroy(self);

        // Calculate initial grid size from pixel size and font metrics
        const cell_width = font_grid.cell_width;
        const cell_height = font_grid.cell_height;
        const cols = config.width / cell_width;
        const rows = config.height / cell_height;

        // Spawn Neovim process
        self.nvim_process = try NeovimProcess.spawn(alloc, config.working_dir);
        errdefer self.nvim_process.deinit();

        // Initialize msgpack-rpc connection over stdin/stdout
        self.rpc = try MsgpackRpc.init(
            alloc,
            self.nvim_process.stdin,
            self.nvim_process.stdout,
        );

        // Initialize grid and highlight tables
        self.grid = try Grid.init(alloc, cols, rows);
        self.highlights = UIProtocol.HighlightTable.init(alloc);
        self.mode = .normal;
        self.cursor = .{};

        self.renderer = renderer;
        self.font_grid = font_grid;
        self.grid_size = .{ .cols = cols, .rows = rows };
        self.pixel_size = .{ .cols = config.width, .rows = config.height };

        // Attach UI to Neovim
        try self.attachUI(cols, rows);

        // Start I/O thread for reading Neovim events
        self.io_thread = try std.Thread.spawn(.{}, ioThreadMain, .{self});

        return self;
    }

    fn attachUI(self: *Self, cols: u32, rows: u32) !void {
        // Call nvim_ui_attach with recommended options
        const options = .{
            .rgb = true,
            .ext_linegrid = true,
            .ext_multigrid = false, // Start simple with single grid
        };

        _ = try self.rpc.call("nvim_ui_attach", .{ cols, rows, options });
    }

    fn ioThreadMain(self: *Self) void {
        while (true) {
            const notification = self.rpc.readNotification() catch |err| {
                if (err == error.EndOfStream) break;
                continue;
            };

            if (std.mem.eql(u8, notification.method, "redraw")) {
                self.handleRedraw(notification.params);
            }
        }
    }

    fn handleRedraw(self: *Self, events: []const UIProtocol.Event) void {
        for (events) |event| {
            switch (event) {
                .grid_line => |gl| self.grid.updateLine(gl),
                .grid_cursor_goto => |gc| self.cursor.update(gc),
                .hl_attr_define => |hl| self.highlights.define(hl),
                .mode_change => |mc| self.mode = UIProtocol.Mode.fromString(mc.mode),
                .flush => self.requestRender(),
                else => {}, // Ignore unknown events for forward compat
            }
        }
    }

    pub fn handleKeyInput(self: *Self, key: input.Key, mods: input.Mods) !void {
        const nvim_key = InputTranslator.translate(key, mods);
        try self.rpc.notify("nvim_input", .{nvim_key});
    }

    pub fn handleMouseInput(self: *Self, button: InputTranslator.Mouse.Button, action: InputTranslator.Mouse.Action, pos: Pos) !void {
        try self.rpc.notify("nvim_input_mouse", .{
            button.toNvim(),
            action.toNvim(),
            "",  // modifiers
            0,   // grid (0 = global)
            pos.row,
            pos.col,
        });
    }

    pub fn resize(self: *Self, width: u32, height: u32) !void {
        const cols = width / self.font_grid.cell_width;
        const rows = height / self.font_grid.cell_height;

        try self.grid.resize(cols, rows);
        try self.rpc.notify("nvim_ui_try_resize", .{ cols, rows });

        self.grid_size = .{ .cols = cols, .rows = rows };
        self.pixel_size = .{ .cols = width, .rows = height };
    }

    fn requestRender(self: *Self) void {
        // Signal renderer that grid has updated
        // This integrates with Ghostty's render loop
        @atomicStore(bool, &self.needs_render, true, .release);
    }

    pub fn draw(self: *Self) void {
        // Copy grid cells to renderer's cell buffer
        // This reuses Ghostty's exact rendering pipeline
        // TODO: Implement syncCells method
        // self.renderer.syncCells(&self.grid.cells, &self.highlights);
        // self.renderer.draw();
        _ = self;
    }

    pub fn deinit(self: *Self) void {
        // Graceful shutdown
        self.rpc.notify("nvim_command", .{":qa!"}) catch {};
        self.nvim_process.deinit();
        self.grid.deinit();
        self.highlights.deinit();
        self.alloc.destroy(self);
    }
};

pub const EditorConfig = struct {
    width: u32,
    height: u32,
    working_dir: ?[]const u8 = null,
    file_to_open: ?[]const u8 = null,
};

const input = @import("../input/key.zig");

pub const Pos = struct {
    row: u32,
    col: u32,
};
