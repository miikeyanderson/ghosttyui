//! Parses Neovim UI redraw events.

const std = @import("std");
const msgpack = @import("msgpack");

pub const Event = union(enum) {
    grid_line: GridLine,
    grid_cursor_goto: GridCursorGoto,
    grid_clear: GridClear,
    grid_resize: GridResize,
    grid_scroll: GridScroll,
    hl_attr_define: HlAttrDefine,
    default_colors_set: DefaultColorsSet,
    mode_info_set: ModeInfoSet,
    mode_change: ModeChange,
    flush: void,
    option_set: OptionSet,
    // Add more as needed
    unknown: []const u8,
};

pub const GridLine = struct {
    grid: u32,
    row: u32,
    col_start: u32,
    cells: []const Cell,
    wrap: bool,

    pub const Cell = struct {
        text: []const u8,
        hl_id: ?u32 = null,
        repeat: u32 = 1,
    };
};

pub const GridCursorGoto = struct {
    grid: u32,
    row: u32,
    col: u32,
};

pub const GridClear = struct {
    grid: u32,
};

pub const GridResize = struct {
    grid: u32,
    width: u32,
    height: u32,
};

pub const GridScroll = struct {
    grid: u32,
    top: u32,
    bot: u32,
    left: u32,
    right: u32,
    rows: i32,  // positive = scroll up
    cols: i32,
};

pub const HlAttrDefine = struct {
    id: u32,
    rgb_attr: RgbAttr,
    cterm_attr: CtermAttr,
    info: []const HlInfo,

    pub const RgbAttr = struct {
        foreground: ?u32 = null,
        background: ?u32 = null,
        special: ?u32 = null,
        reverse: bool = false,
        italic: bool = false,
        bold: bool = false,
        strikethrough: bool = false,
        underline: bool = false,
        undercurl: bool = false,
        underdouble: bool = false,
        underdotted: bool = false,
        underdashed: bool = false,
        blend: u8 = 0,
    };

    pub const CtermAttr = struct {
        foreground: ?u8 = null,
        background: ?u8 = null,
    };

    pub const HlInfo = struct {
        kind: []const u8,
        hi_name: ?[]const u8 = null,
    };
};

pub const DefaultColorsSet = struct {
    rgb_fg: u32,
    rgb_bg: u32,
    rgb_sp: u32,
    cterm_fg: u8,
    cterm_bg: u8,
};

pub const ModeInfoSet = struct {
    cursor_style_enabled: bool,
    mode_info: []const ModeInfo,

    pub const ModeInfo = struct {
        name: []const u8,
        cursor_shape: CursorShape = .block,
        cell_percentage: u8 = 0,
        blinkwait: u32 = 0,
        blinkon: u32 = 0,
        blinkoff: u32 = 0,
        attr_id: u32 = 0,
    };
};

pub const ModeChange = struct {
    mode: []const u8,
    mode_idx: u32,
};

pub const OptionSet = struct {
    name: []const u8,
    value: msgpack.Value,
};

pub const Mode = enum {
    normal,
    insert,
    visual,
    visual_line,
    visual_block,
    command,
    replace,
    terminal,
    unknown,

    pub fn fromString(s: []const u8) Mode {
        if (std.mem.eql(u8, s, "normal")) return .normal;
        if (std.mem.eql(u8, s, "insert")) return .insert;
        if (std.mem.eql(u8, s, "visual")) return .visual;
        if (std.mem.startsWith(u8, s, "cmdline")) return .command;
        if (std.mem.eql(u8, s, "replace")) return .replace;
        if (std.mem.eql(u8, s, "terminal")) return .terminal;
        return .unknown;
    }
};

pub const Cursor = struct {
    grid: u32 = 0,
    row: u32 = 0,
    col: u32 = 0,
    shape: CursorShape = .block,
    blink: bool = false,

    pub fn update(self: *Cursor, goto: GridCursorGoto) void {
        self.grid = goto.grid;
        self.row = goto.row;
        self.col = goto.col;
    }
};

pub const CursorShape = enum {
    block,
    horizontal,
    vertical,
};

pub const HighlightTable = struct {
    alloc: std.mem.Allocator,
    attrs: std.AutoHashMap(u32, HlAttrDefine.RgbAttr),
    default_fg: u32 = 0xFFFFFF,
    default_bg: u32 = 0x000000,
    default_sp: u32 = 0xFF0000,

    pub fn init(alloc: std.mem.Allocator) HighlightTable {
        return .{
            .alloc = alloc,
            .attrs = std.AutoHashMap(u32, HlAttrDefine.RgbAttr).init(alloc),
        };
    }

    pub fn define(self: *HighlightTable, hl: HlAttrDefine) void {
        self.attrs.put(hl.id, hl.rgb_attr) catch {};
    }

    pub fn get(self: *const HighlightTable, id: u32) HlAttrDefine.RgbAttr {
        return self.attrs.get(id) orelse .{};
    }

    pub fn deinit(self: *HighlightTable) void {
        self.attrs.deinit();
    }
};

/// Parse a batch of redraw events from msgpack
pub fn parseRedrawBatch(alloc: std.mem.Allocator, params: msgpack.Value) ![]Event {
    var events = std.ArrayList(Event).init(alloc);
    errdefer events.deinit();

    for (params.array) |event_group| {
        const event_name = event_group.array[0].str;

        // Each event can have multiple instances
        for (event_group.array[1..]) |event_data| {
            const parsed = try parseEvent(event_name, event_data);
            try events.append(parsed);
        }
    }

    return events.toOwnedSlice();
}

fn parseEvent(name: []const u8, data: msgpack.Value) !Event {
    if (std.mem.eql(u8, name, "grid_line")) {
        return .{ .grid_line = try parseGridLine(data) };
    } else if (std.mem.eql(u8, name, "grid_cursor_goto")) {
        return .{ .grid_cursor_goto = .{
            .grid = @intCast(data.array[0].uint),
            .row = @intCast(data.array[1].uint),
            .col = @intCast(data.array[2].uint),
        }};
    } else if (std.mem.eql(u8, name, "flush")) {
        return .{ .flush = {} };
    } else if (std.mem.eql(u8, name, "hl_attr_define")) {
        return .{ .hl_attr_define = try parseHlAttrDefine(data) };
    } else if (std.mem.eql(u8, name, "mode_change")) {
        return .{ .mode_change = .{
            .mode = data.array[0].str,
            .mode_idx = @intCast(data.array[1].uint),
        }};
    }
    // Add more event parsers...

    return .{ .unknown = name };
}

fn parseGridLine(data: msgpack.Value) !GridLine {
    // [grid, row, col_start, cells, wrap]
    var cells = std.ArrayList(GridLine.Cell).init(std.heap.page_allocator);

    for (data.array[3].array) |cell_data| {
        var cell = GridLine.Cell{
            .text = cell_data.array[0].str,
        };
        if (cell_data.array.len > 1) {
            cell.hl_id = @intCast(cell_data.array[1].uint);
        }
        if (cell_data.array.len > 2) {
            cell.repeat = @intCast(cell_data.array[2].uint);
        }
        try cells.append(cell);
    }

    return .{
        .grid = @intCast(data.array[0].uint),
        .row = @intCast(data.array[1].uint),
        .col_start = @intCast(data.array[2].uint),
        .cells = try cells.toOwnedSlice(),
        .wrap = if (data.array.len > 4) data.array[4].bool else false,
    };
}

fn parseHlAttrDefine(data: msgpack.Value) !HlAttrDefine {
    // [id, rgb_attr, cterm_attr, info]
    var rgb_attr = HlAttrDefine.RgbAttr{};

    if (data.array[1].map) |attrs| {
        for (attrs) |kv| {
            const key = kv.key.str;
            if (std.mem.eql(u8, key, "foreground")) {
                rgb_attr.foreground = @intCast(kv.value.uint);
            } else if (std.mem.eql(u8, key, "background")) {
                rgb_attr.background = @intCast(kv.value.uint);
            } else if (std.mem.eql(u8, key, "bold")) {
                rgb_attr.bold = kv.value.bool;
            } else if (std.mem.eql(u8, key, "italic")) {
                rgb_attr.italic = kv.value.bool;
            }
            // ... parse other attributes
        }
    }

    return .{
        .id = @intCast(data.array[0].uint),
        .rgb_attr = rgb_attr,
        .cterm_attr = .{},
        .info = &.{},
    };
}
