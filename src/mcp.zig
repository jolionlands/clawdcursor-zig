//! Tiny MCP server library for stdio JSON-RPC.
//!
//! Implements the line-delimited JSON-RPC framing per the MCP spec:
//!   - one JSON object per line on stdin (\n-terminated)
//!   - one JSON object per line on stdout
//!   - logging goes to stderr, never stdout
//!
//! Surface intentionally small. Each tool defines:
//!   const tools = [_]ToolDef{ .{ .name = "...", .description = "...", .schema = ..., .handler = ... } };
//! and calls `try mcp.run(allocator, io, "<server-name>", "<version>", &tools);`

const std = @import("std");

pub const Io = std.Io;

pub const ToolHandler = *const fn (
    allocator: std.mem.Allocator,
    io: Io,
    args_json: std.json.Value,
) anyerror!ToolResult;

pub const ToolResult = struct {
    /// Plain text result. Owned by allocator passed to handler.
    /// To return an error to the model, set is_error=true and put the
    /// error message in text.
    text: []const u8,
    is_error: bool = false,
};

pub const ToolDef = struct {
    name: []const u8,
    description: []const u8,
    /// JSON Schema string describing the input. Must be a valid JSON object.
    input_schema_json: []const u8,
    handler: ToolHandler,
};

pub const ServerInfo = struct {
    name: []const u8,
    version: []const u8,
};

const ProtocolVersion = "2024-11-05";

/// Run the server until stdin EOF or a fatal error. Returns when the host closes
/// the connection.
pub fn run(
    allocator: std.mem.Allocator,
    io: Io,
    server: ServerInfo,
    tools: []const ToolDef,
) !void {
    var stdin_buf: [16 * 1024]u8 = undefined;
    var stdin_file_reader: Io.File.Reader = .init(.stdin(), io, &stdin_buf);
    const stdin = &stdin_file_reader.interface;

    var stdout_buf: [16 * 1024]u8 = undefined;
    var stdout_file_writer: Io.File.Writer = .init(.stdout(), io, &stdout_buf);
    const stdout = &stdout_file_writer.interface;

    var line: std.ArrayList(u8) = .empty;
    defer line.deinit(allocator);

    while (true) {
        line.clearRetainingCapacity();
        readLine(stdin, allocator, &line) catch |err| switch (err) {
            error.EndOfStream => return,
            else => return err,
        };
        if (line.items.len == 0) continue;

        try handleLine(allocator, line.items, server, tools, stdout);
        try stdout.flush();
    }
}

fn readLine(
    reader: *Io.Reader,
    allocator: std.mem.Allocator,
    out: *std.ArrayList(u8),
) !void {
    while (true) {
        const byte = reader.takeByte() catch |err| switch (err) {
            error.EndOfStream => {
                if (out.items.len == 0) return error.EndOfStream;
                return;
            },
            else => return err,
        };
        if (byte == '\n') {
            // strip optional trailing \r
            if (out.items.len > 0 and out.items[out.items.len - 1] == '\r') {
                _ = out.pop();
            }
            return;
        }
        try out.append(allocator, byte);
    }
}

fn handleLine(
    allocator: std.mem.Allocator,
    line: []const u8,
    server: ServerInfo,
    tools: []const ToolDef,
    stdout: *Io.Writer,
) !void {
    var parsed = std.json.parseFromSlice(std.json.Value, allocator, line, .{}) catch |err| {
        try writeErrorResponse(allocator, stdout, .null, -32700, "parse error", @errorName(err));
        return;
    };
    defer parsed.deinit();

    const root = parsed.value;
    const method_v = root.object.get("method") orelse return; // notification with no method - skip
    const method = method_v.string;
    const id = root.object.get("id") orelse .null;
    const params = root.object.get("params") orelse std.json.Value{ .null = {} };

    if (std.mem.eql(u8, method, "initialize")) {
        try writeInitializeResponse(allocator, stdout, id, server);
    } else if (std.mem.eql(u8, method, "initialized") or std.mem.eql(u8, method, "notifications/initialized")) {
        // notification, no response
    } else if (std.mem.eql(u8, method, "tools/list")) {
        try writeToolsList(allocator, stdout, id, tools);
    } else if (std.mem.eql(u8, method, "tools/call")) {
        try handleToolCall(allocator, stdout, id, params, tools);
    } else if (std.mem.eql(u8, method, "ping")) {
        try writeEmptyResponse(allocator, stdout, id);
    } else {
        try writeErrorResponse(allocator, stdout, id, -32601, "method not found", method);
    }
}

fn writeInitializeResponse(
    allocator: std.mem.Allocator,
    stdout: *Io.Writer,
    id: std.json.Value,
    server: ServerInfo,
) !void {
    var sw: std.Io.Writer.Allocating = .init(allocator);
    defer sw.deinit();
    var js = std.json.Stringify{ .writer = &sw.writer };

    try js.beginObject();
    try js.objectField("jsonrpc");
    try js.write("2.0");
    try js.objectField("id");
    try js.write(id);
    try js.objectField("result");
    try js.beginObject();
    try js.objectField("protocolVersion");
    try js.write(ProtocolVersion);
    try js.objectField("capabilities");
    try js.beginObject();
    try js.objectField("tools");
    try js.beginObject();
    try js.endObject();
    try js.endObject();
    try js.objectField("serverInfo");
    try js.beginObject();
    try js.objectField("name");
    try js.write(server.name);
    try js.objectField("version");
    try js.write(server.version);
    try js.endObject();
    try js.endObject();
    try js.endObject();

    try stdout.writeAll(sw.written());
    try stdout.writeByte('\n');
}

fn writeToolsList(
    allocator: std.mem.Allocator,
    stdout: *Io.Writer,
    id: std.json.Value,
    tools: []const ToolDef,
) !void {
    var sw: std.Io.Writer.Allocating = .init(allocator);
    defer sw.deinit();
    var js = std.json.Stringify{ .writer = &sw.writer };

    try js.beginObject();
    try js.objectField("jsonrpc");
    try js.write("2.0");
    try js.objectField("id");
    try js.write(id);
    try js.objectField("result");
    try js.beginObject();
    try js.objectField("tools");
    try js.beginArray();
    for (tools) |t| {
        try js.beginObject();
        try js.objectField("name");
        try js.write(t.name);
        try js.objectField("description");
        try js.write(t.description);
        try js.objectField("inputSchema");
        try js.beginWriteRaw();
        try js.writer.writeAll(t.input_schema_json);
        js.endWriteRaw();
        try js.endObject();
    }
    try js.endArray();
    try js.endObject();
    try js.endObject();

    try stdout.writeAll(sw.written());
    try stdout.writeByte('\n');
}

fn handleToolCall(
    allocator: std.mem.Allocator,
    stdout: *Io.Writer,
    id: std.json.Value,
    params: std.json.Value,
    tools: []const ToolDef,
) !void {
    if (params != .object) {
        try writeErrorResponse(allocator, stdout, id, -32602, "invalid params", "expected object");
        return;
    }
    const name_v = params.object.get("name") orelse {
        try writeErrorResponse(allocator, stdout, id, -32602, "invalid params", "missing name");
        return;
    };
    const args_v = params.object.get("arguments") orelse std.json.Value{ .null = {} };
    const tool_name = name_v.string;

    const handler = blk: {
        for (tools) |t| {
            if (std.mem.eql(u8, t.name, tool_name)) break :blk t.handler;
        }
        try writeErrorResponse(allocator, stdout, id, -32601, "tool not found", tool_name);
        return;
    };

    // Allocate a small arena for the tool invocation so handlers don't have
    // to track every allocation.
    var arena_state = std.heap.ArenaAllocator.init(allocator);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const result = handler(arena, undefinedIo(), args_v) catch |err| {
        try writeErrorResponse(allocator, stdout, id, -32000, "tool error", @errorName(err));
        return;
    };

    var sw: std.Io.Writer.Allocating = .init(allocator);
    defer sw.deinit();
    var js = std.json.Stringify{ .writer = &sw.writer };

    try js.beginObject();
    try js.objectField("jsonrpc");
    try js.write("2.0");
    try js.objectField("id");
    try js.write(id);
    try js.objectField("result");
    try js.beginObject();
    try js.objectField("content");
    try js.beginArray();
    try js.beginObject();
    try js.objectField("type");
    try js.write("text");
    try js.objectField("text");
    try js.write(result.text);
    try js.endObject();
    try js.endArray();
    if (result.is_error) {
        try js.objectField("isError");
        try js.write(true);
    }
    try js.endObject();
    try js.endObject();

    try stdout.writeAll(sw.written());
    try stdout.writeByte('\n');
}

fn writeEmptyResponse(
    allocator: std.mem.Allocator,
    stdout: *Io.Writer,
    id: std.json.Value,
) !void {
    var sw: std.Io.Writer.Allocating = .init(allocator);
    defer sw.deinit();
    var js = std.json.Stringify{ .writer = &sw.writer };

    try js.beginObject();
    try js.objectField("jsonrpc");
    try js.write("2.0");
    try js.objectField("id");
    try js.write(id);
    try js.objectField("result");
    try js.beginObject();
    try js.endObject();
    try js.endObject();

    try stdout.writeAll(sw.written());
    try stdout.writeByte('\n');
}

fn writeErrorResponse(
    allocator: std.mem.Allocator,
    stdout: *Io.Writer,
    id: std.json.Value,
    code: i64,
    message: []const u8,
    data: []const u8,
) !void {
    var sw: std.Io.Writer.Allocating = .init(allocator);
    defer sw.deinit();
    var js = std.json.Stringify{ .writer = &sw.writer };

    try js.beginObject();
    try js.objectField("jsonrpc");
    try js.write("2.0");
    try js.objectField("id");
    try js.write(id);
    try js.objectField("error");
    try js.beginObject();
    try js.objectField("code");
    try js.write(code);
    try js.objectField("message");
    try js.write(message);
    try js.objectField("data");
    try js.write(data);
    try js.endObject();
    try js.endObject();

    try stdout.writeAll(sw.written());
    try stdout.writeByte('\n');
}

/// Placeholder until handler signature is reconciled with std.Io passing.
/// Tools that need IO should accept it as a parameter from main.zig and not
/// rely on this stub.
fn undefinedIo() Io {
    return undefined;
}

test "ProtocolVersion is non-empty" {
    try std.testing.expect(ProtocolVersion.len > 0);
}
