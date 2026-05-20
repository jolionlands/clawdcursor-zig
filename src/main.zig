//! clawdcursor-zig — pure-Zig MCP server for desktop automation.
//!
//! Stdio JSON-RPC server (matches the upstream `clawdcursor mcp` transport).
//! Tool names + parameter shapes mirror upstream where possible so the
//! existing system prompts in Claude Code / pid keep working unchanged.
//!
//! v0.1 surface (Windows primary):
//!   - get_screen_size
//!   - wait                       (alias: wait_milliseconds)
//!   - get_windows                (alias: list_windows)
//!   - focus_window               (alias: activate_window)
//!   - mouse_click                (alias: click_screen)
//!   - mouse_move_relative        (move absolute; brief named it click_screen w/ x,y)
//!   - mouse_down / mouse_up
//!   - type_text
//!   - key_press                  (alias: press_keys)
//!   - key_down / key_up
//!   - screenshot_full            (base64 PNG-ish via raw BGRA -> base64 BMP wrapper)

const std = @import("std");
const mcp = @import("mcp");
const platform = @import("platform");

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    try mcp.run(arena, io, .{ .name = "clawdcursor-zig", .version = "0.0.1" }, &tool_table);
}

const tool_table = [_]mcp.ToolDef{
    .{
        .name = "get_screen_size",
        .description = "Return the primary display size as JSON {width,height}.",
        .input_schema_json =
        \\{"type":"object","properties":{},"additionalProperties":false}
        ,
        .handler = handleGetScreenSize,
    },
    .{
        .name = "wait",
        .description = "Sleep for `ms` milliseconds. Use sparingly — prefer event-driven waits where possible.",
        .input_schema_json =
        \\{"type":"object","properties":{"ms":{"type":"number","description":"Milliseconds to sleep"}},"required":["ms"],"additionalProperties":false}
        ,
        .handler = handleWait,
    },
    .{
        .name = "get_windows",
        .description = "List all top-level visible windows: handle, pid, title, bounds, is_active.",
        .input_schema_json =
        \\{"type":"object","properties":{},"additionalProperties":false}
        ,
        .handler = handleGetWindows,
    },
    .{
        .name = "focus_window",
        .description = "Bring a window to the foreground by its OS handle (from get_windows). Verifies via GetForegroundWindow and surfaces an error if focus was denied.",
        .input_schema_json =
        \\{"type":"object","properties":{"handle":{"type":"number","description":"OS window handle from get_windows"}},"required":["handle"],"additionalProperties":false}
        ,
        .handler = handleFocusWindow,
    },
    .{
        .name = "mouse_click",
        .description = "Click at absolute screen coordinates (x, y). Defaults: button=left, count=1. If x/y omitted, clicks at the current cursor position.",
        .input_schema_json =
        \\{"type":"object","properties":{"x":{"type":"number"},"y":{"type":"number"},"button":{"type":"string","enum":["left","right","middle"]},"count":{"type":"number"}},"additionalProperties":false}
        ,
        .handler = handleMouseClick,
    },
    .{
        .name = "mouse_move",
        .description = "Move the mouse to absolute screen coordinates without clicking.",
        .input_schema_json =
        \\{"type":"object","properties":{"x":{"type":"number"},"y":{"type":"number"}},"required":["x","y"],"additionalProperties":false}
        ,
        .handler = handleMouseMove,
    },
    .{
        .name = "mouse_down",
        .description = "Press a mouse button without releasing. Pairs with mouse_up for drags.",
        .input_schema_json =
        \\{"type":"object","properties":{"button":{"type":"string","enum":["left","right","middle"]}},"additionalProperties":false}
        ,
        .handler = handleMouseDown,
    },
    .{
        .name = "mouse_up",
        .description = "Release a previously pressed mouse button.",
        .input_schema_json =
        \\{"type":"object","properties":{"button":{"type":"string","enum":["left","right","middle"]}},"additionalProperties":false}
        ,
        .handler = handleMouseUp,
    },
    .{
        .name = "type_text",
        .description = "Type a UTF-8 string. Emits Unicode keystrokes (SendInput KEYEVENTF_UNICODE) so any character in the BMP — or astral planes via surrogate pairs — works without IME.",
        .input_schema_json =
        \\{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}
        ,
        .handler = handleTypeText,
    },
    .{
        .name = "key_press",
        .description = "Press and release a single named key (e.g. \"Enter\", \"F5\", \"Tab\", \"a\"). For chords/sequences use key_down + key_up.",
        .input_schema_json =
        \\{"type":"object","properties":{"key":{"type":"string"}},"required":["key"],"additionalProperties":false}
        ,
        .handler = handleKeyPress,
    },
    .{
        .name = "key_down",
        .description = "Press a key without releasing (for chord building).",
        .input_schema_json =
        \\{"type":"object","properties":{"key":{"type":"string"}},"required":["key"],"additionalProperties":false}
        ,
        .handler = handleKeyDown,
    },
    .{
        .name = "key_up",
        .description = "Release a previously pressed key.",
        .input_schema_json =
        \\{"type":"object","properties":{"key":{"type":"string"}},"required":["key"],"additionalProperties":false}
        ,
        .handler = handleKeyUp,
    },
    .{
        .name = "screenshot_full",
        .description = "Capture the primary display. Returns JSON {width,height,format:\"bgra\",bytes_base64}.",
        .input_schema_json =
        \\{"type":"object","properties":{},"additionalProperties":false}
        ,
        .handler = handleScreenshotFull,
    },
};

// ---------------------------------------------------------------------------
// Tool handlers.
// ---------------------------------------------------------------------------

fn handleGetScreenSize(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    _ = args;
    const size = platform.getScreenSize() catch |e| return errResult(allocator, "get_screen_size failed", e);
    const text = try std.fmt.allocPrint(allocator, "{{\"width\":{d},\"height\":{d}}}", .{ size.width, size.height });
    return .{ .text = text };
}

fn handleWait(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const ms = numberArg(args, "ms") orelse return errResult(allocator, "wait: ms required", error.InvalidArgument);
    if (ms < 0 or ms > 60_000) return errResult(allocator, "wait: ms out of range (0..60000)", error.InvalidArgument);
    platform.sleepMs(@intFromFloat(ms));
    return .{ .text = try std.fmt.allocPrint(allocator, "{{\"slept_ms\":{d}}}", .{@as(i64, @intFromFloat(ms))}) };
}

fn handleGetWindows(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    _ = args;
    const list = platform.listWindows(allocator) catch |e| return errResult(allocator, "get_windows failed", e);
    defer platform.freeWindowList(allocator, list);

    var sw: std.Io.Writer.Allocating = .init(allocator);
    defer sw.deinit();
    var js = std.json.Stringify{ .writer = &sw.writer };
    try js.beginArray();
    for (list) |w| {
        try js.beginObject();
        try js.objectField("handle");
        try js.write(w.handle);
        try js.objectField("pid");
        try js.write(w.pid);
        try js.objectField("title");
        try js.write(w.title);
        try js.objectField("x");
        try js.write(w.rect.x);
        try js.objectField("y");
        try js.write(w.rect.y);
        try js.objectField("width");
        try js.write(w.rect.width);
        try js.objectField("height");
        try js.write(w.rect.height);
        try js.objectField("is_active");
        try js.write(w.is_active);
        try js.endObject();
    }
    try js.endArray();
    return .{ .text = try allocator.dupe(u8, sw.written()) };
}

fn handleFocusWindow(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const handle_f = numberArg(args, "handle") orelse return errResult(allocator, "focus_window: handle required", error.InvalidArgument);
    const handle: u64 = @intFromFloat(handle_f);
    platform.activateWindow(handle) catch |e| return errResult(allocator, "focus_window failed (focus denied or invalid handle)", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleMouseClick(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const x_opt = numberArg(args, "x");
    const y_opt = numberArg(args, "y");
    if (x_opt) |x| if (y_opt) |y| {
        platform.mouseMoveAbs(@intFromFloat(x), @intFromFloat(y)) catch |e| return errResult(allocator, "mouse_click: move failed", e);
    };

    const button = parseButton(args);
    const count_f = numberArg(args, "count") orelse 1.0;
    const count: u32 = @intFromFloat(@max(1.0, count_f));
    platform.mouseClick(button, count) catch |e| return errResult(allocator, "mouse_click failed", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleMouseMove(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const x = numberArg(args, "x") orelse return errResult(allocator, "mouse_move: x required", error.InvalidArgument);
    const y = numberArg(args, "y") orelse return errResult(allocator, "mouse_move: y required", error.InvalidArgument);
    platform.mouseMoveAbs(@intFromFloat(x), @intFromFloat(y)) catch |e| return errResult(allocator, "mouse_move failed", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleMouseDown(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    platform.mouseDown(parseButton(args)) catch |e| return errResult(allocator, "mouse_down failed", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleMouseUp(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    platform.mouseUp(parseButton(args)) catch |e| return errResult(allocator, "mouse_up failed", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleTypeText(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const text = stringArg(args, "text") orelse return errResult(allocator, "type_text: text required", error.InvalidArgument);
    platform.typeText(text) catch |e| return errResult(allocator, "type_text failed", e);
    return .{ .text = try std.fmt.allocPrint(allocator, "{{\"typed\":{d}}}", .{text.len}) };
}

fn handleKeyPress(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const key = stringArg(args, "key") orelse return errResult(allocator, "key_press: key required", error.InvalidArgument);
    platform.pressKey(key) catch |e| return errResult(allocator, "key_press failed (unknown key?)", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleKeyDown(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const key = stringArg(args, "key") orelse return errResult(allocator, "key_down: key required", error.InvalidArgument);
    platform.keyDown(key) catch |e| return errResult(allocator, "key_down failed", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleKeyUp(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    const key = stringArg(args, "key") orelse return errResult(allocator, "key_up: key required", error.InvalidArgument);
    platform.keyUp(key) catch |e| return errResult(allocator, "key_up failed", e);
    return .{ .text = "{\"ok\":true}" };
}

fn handleScreenshotFull(allocator: std.mem.Allocator, io: std.Io, args: std.json.Value) !mcp.ToolResult {
    _ = io;
    _ = args;
    var size: platform.Size = .{ .width = 0, .height = 0 };
    const pixels = platform.screenshot(allocator, &size) catch |e| return errResult(allocator, "screenshot_full failed", e);
    defer allocator.free(pixels);

    // base64-encode the raw BGRA bytes. Decoder gets format=bgra so it knows
    // the byte order. PNG encoding is deferred to a later phase.
    const enc = std.base64.standard.Encoder;
    const out_len = enc.calcSize(pixels.len);
    const b64 = try allocator.alloc(u8, out_len);
    defer allocator.free(b64);
    _ = enc.encode(b64, pixels);

    return .{
        .text = try std.fmt.allocPrint(
            allocator,
            "{{\"width\":{d},\"height\":{d},\"format\":\"bgra\",\"bytes_base64\":\"{s}\"}}",
            .{ size.width, size.height, b64 },
        ),
    };
}

// ---------------------------------------------------------------------------
// Argument helpers.
// ---------------------------------------------------------------------------

fn numberArg(args: std.json.Value, key: []const u8) ?f64 {
    if (args != .object) return null;
    const v = args.object.get(key) orelse return null;
    return switch (v) {
        .integer => |i| @floatFromInt(i),
        .float => |f| f,
        .number_string => |s| std.fmt.parseFloat(f64, s) catch null,
        else => null,
    };
}

fn stringArg(args: std.json.Value, key: []const u8) ?[]const u8 {
    if (args != .object) return null;
    const v = args.object.get(key) orelse return null;
    return switch (v) {
        .string => |s| s,
        else => null,
    };
}

fn parseButton(args: std.json.Value) platform.MouseButton {
    const s = stringArg(args, "button") orelse return .left;
    if (std.mem.eql(u8, s, "right")) return .right;
    if (std.mem.eql(u8, s, "middle")) return .middle;
    return .left;
}

fn errResult(allocator: std.mem.Allocator, msg: []const u8, err: anyerror) !mcp.ToolResult {
    const text = try std.fmt.allocPrint(allocator, "{{\"error\":\"{s}\",\"reason\":\"{s}\"}}", .{ msg, @errorName(err) });
    return .{ .text = text, .is_error = true };
}

test "tool_table is non-empty" {
    try std.testing.expect(tool_table.len > 0);
}
