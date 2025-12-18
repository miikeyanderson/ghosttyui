//! MessagePack-RPC client for Neovim communication.
//! Implements the msgpack-rpc protocol over stdin/stdout.

const std = @import("std");
const Allocator = std.mem.Allocator;
const msgpack = @import("msgpack"); // Need to add dependency

pub const MsgpackRpc = struct {
    const Self = @This();

    alloc: Allocator,
    reader: std.fs.File.Reader,
    writer: std.fs.File.Writer,
    msgid_counter: u32 = 0,
    pending_requests: std.AutoHashMap(u32, *Response),
    mutex: std.Thread.Mutex = .{},

    const MessageType = enum(u8) {
        request = 0,
        response = 1,
        notification = 2,
    };

    pub const Response = struct {
        error: ?msgpack.Value,
        result: msgpack.Value,
        event: std.Thread.ResetEvent,
    };

    pub const Notification = struct {
        method: []const u8,
        params: msgpack.Value,
    };

    pub fn init(alloc: Allocator, stdin: std.fs.File, stdout: std.fs.File) !Self {
        return Self{
            .alloc = alloc,
            .reader = stdout.reader(),
            .writer = stdin.writer(),
            .pending_requests = std.AutoHashMap(u32, *Response).init(alloc),
        };
    }

    /// Call an RPC method and wait for response
    pub fn call(self: *Self, method: []const u8, params: anytype) !msgpack.Value {
        const msgid = self.nextMsgId();

        // Create response slot
        var response = Response{
            .error = null,
            .result = undefined,
            .event = .{},
        };

        {
            self.mutex.lock();
            defer self.mutex.unlock();
            try self.pending_requests.put(msgid, &response);
        }
        defer {
            self.mutex.lock();
            defer self.mutex.unlock();
            _ = self.pending_requests.remove(msgid);
        }

        // Send request: [type=0, msgid, method, params]
        try self.sendMessage(.{
            @as(u8, 0),  // request type
            msgid,
            method,
            params,
        });

        // Wait for response
        response.event.wait();

        if (response.error) |err| {
            return error.RpcError; // TODO: propagate error details
        }

        return response.result;
    }

    /// Send a notification (no response expected)
    pub fn notify(self: *Self, method: []const u8, params: anytype) !void {
        // Send notification: [type=2, method, params]
        try self.sendMessage(.{
            @as(u8, 2),  // notification type
            method,
            params,
        });
    }

    fn sendMessage(self: *Self, msg: anytype) !void {
        self.mutex.lock();
        defer self.mutex.unlock();

        var buf = std.ArrayList(u8).init(self.alloc);
        defer buf.deinit();

        try msgpack.encode(msg, buf.writer());
        try self.writer.writeAll(buf.items);
    }

    /// Read next notification from Neovim
    pub fn readNotification(self: *Self) !Notification {
        while (true) {
            const msg = try msgpack.decode(self.alloc, self.reader);

            const msg_type = msg.array[0].uint;

            switch (@as(MessageType, @enumFromInt(msg_type))) {
                .notification => {
                    return Notification{
                        .method = msg.array[1].str,
                        .params = msg.array[2],
                    };
                },
                .response => {
                    const msgid = @as(u32, @intCast(msg.array[1].uint));

                    self.mutex.lock();
                    defer self.mutex.unlock();

                    if (self.pending_requests.get(msgid)) |resp| {
                        resp.error = msg.array[2];
                        resp.result = msg.array[3];
                        resp.event.set();
                    }
                },
                .request => {
                    // Handle requests from Neovim (rare, but possible)
                    // TODO: implement if needed
                },
            }
        }
    }

    fn nextMsgId(self: *Self) u32 {
        return @atomicRmw(u32, &self.msgid_counter, .Add, 1, .monotonic);
    }
};
