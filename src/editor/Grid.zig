//! Grid state management for the editor surface.
//! Maps Neovim's grid cells to Ghostty's renderer cell format.

const std = @import("std");
const Allocator = std.mem.Allocator;
const renderer_cell = @import("../renderer/cell.zig");
const UIProtocol = @import("UIProtocol.zig");

pub const Grid = struct {
    const Self = @This();

    alloc: Allocator,
    cells: [][]Cell,
    width: u32,
    height: u32,
    dirty_rows: std.DynamicBitSet,

    pub const Cell = struct {
        /// UTF-8 encoded character (up to 4 bytes for single codepoint)
        char: [4]u8 = .{ ' ', 0, 0, 0 },
        char_len: u8 = 1,
        /// Highlight attribute ID (maps to HighlightTable)
        hl_id: u32 = 0,
        /// Wide character continuation marker
        is_continuation: bool = false,
    };

    pub fn init(alloc: Allocator, width: u32, height: u32) !Self {
        var cells = try alloc.alloc([]Cell, height);
        for (cells) |*row| {
            row.* = try alloc.alloc(Cell, width);
            @memset(row.*, Cell{});
        }

        return Self{
            .alloc = alloc,
            .cells = cells,
            .width = width,
            .height = height,
            .dirty_rows = try std.DynamicBitSet.initEmpty(alloc, height),
        };
    }

    pub fn resize(self: *Self, new_width: u32, new_height: u32) !void {
        if (new_width == self.width and new_height == self.height) return;

        // Allocate new grid
        var new_cells = try self.alloc.alloc([]Cell, new_height);
        for (new_cells, 0..) |*row, y| {
            row.* = try self.alloc.alloc(Cell, new_width);

            // Copy existing content where possible
            if (y < self.height) {
                const copy_width = @min(new_width, self.width);
                @memcpy(row.*[0..copy_width], self.cells[y][0..copy_width]);
                if (new_width > self.width) {
                    @memset(row.*[copy_width..], Cell{});
                }
            } else {
                @memset(row.*, Cell{});
            }
        }

        // Free old grid
        for (self.cells) |row| {
            self.alloc.free(row);
        }
        self.alloc.free(self.cells);

        self.cells = new_cells;
        self.width = new_width;
        self.height = new_height;

        // Resize dirty tracking
        self.dirty_rows.deinit();
        self.dirty_rows = try std.DynamicBitSet.initFull(self.alloc, new_height);
    }

    pub fn updateLine(self: *Self, line: UIProtocol.GridLine) void {
        if (line.row >= self.height) return;

        var col = line.col_start;
        const row = self.cells[line.row];

        for (line.cells) |cell| {
            const repeat = cell.repeat;
            var i: u32 = 0;
            while (i < repeat and col < self.width) : (i += 1) {
                var grid_cell = &row[col];

                // Copy character bytes
                const text = cell.text;
                if (text.len > 0) {
                    @memset(&grid_cell.char, 0);
                    const copy_len = @min(text.len, grid_cell.char.len);
                    @memcpy(grid_cell.char[0..copy_len], text[0..copy_len]);
                    grid_cell.char_len = @intCast(copy_len);
                    grid_cell.is_continuation = false;
                } else {
                    // Empty string means continuation of previous wide char
                    grid_cell.is_continuation = true;
                }

                // Apply highlight
                if (cell.hl_id) |hl| {
                    grid_cell.hl_id = hl;
                }

                col += 1;
            }
        }

        self.dirty_rows.set(line.row);
    }

    pub fn clear(self: *Self) void {
        for (self.cells) |row| {
            @memset(row, Cell{});
        }
        self.dirty_rows.setRangeValue(.{ .start = 0, .end = self.height }, true);
    }

    pub fn scroll(self: *Self, scroll: UIProtocol.GridScroll) void {
        if (scroll.rows == 0) return;

        const top = scroll.top;
        const bot = scroll.bot;
        const rows = scroll.rows;

        if (rows > 0) {
            // Scroll up: move rows up, clear bottom
            var y = top;
            while (y < bot - rows) : (y += 1) {
                std.mem.swap([]Cell, &self.cells[y], &self.cells[y + @as(usize, @intCast(rows))]);
            }
            // Clear newly exposed rows at bottom
            while (y < bot) : (y += 1) {
                @memset(self.cells[y], Cell{});
            }
        } else {
            // Scroll down: move rows down, clear top
            const abs_rows: u32 = @intCast(@abs(rows));
            var y = bot - 1;
            while (y >= top + abs_rows) : (y -= 1) {
                std.mem.swap([]Cell, &self.cells[y], &self.cells[y - abs_rows]);
            }
            // Clear newly exposed rows at top
            y = top;
            while (y < top + abs_rows) : (y += 1) {
                @memset(self.cells[y], Cell{});
            }
        }

        self.dirty_rows.setRangeValue(.{ .start = top, .end = bot }, true);
    }

    /// Convert to renderer cell format for drawing
    pub fn toRendererCells(
        self: *const Self,
        highlights: *const UIProtocol.HighlightTable,
    ) []renderer_cell.Cell {
        // TODO: Implement conversion to Ghostty's cell format
        // This bridges the Neovim grid to the GPU renderer
        _ = self;
        _ = highlights;
        return &.{};
    }

    pub fn deinit(self: *Self) void {
        for (self.cells) |row| {
            self.alloc.free(row);
        }
        self.alloc.free(self.cells);
        self.dirty_rows.deinit();
    }
};
