//! Platform abstraction layer.
//!
//! Dispatches per-OS via `builtin.os.tag`. Windows is the primary target;
//! Linux and macOS expose stubs that return `error.NotImplemented` so the
//! same build runs everywhere and surfaces missing coverage cleanly.

const std = @import("std");
const builtin = @import("builtin");

const win = if (builtin.os.tag == .windows) @import("windows.zig") else struct {};

pub const Point = struct { x: i32, y: i32 };
pub const Size = struct { width: i32, height: i32 };
pub const Rect = struct {
    x: i32,
    y: i32,
    width: i32,
    height: i32,
};

pub const MouseButton = enum { left, right, middle };

pub const WindowInfo = struct {
    /// Stable OS-level window handle (HWND on Windows, X11 Window id elsewhere).
    handle: u64,
    /// Owner process id (or 0 if unknown).
    pid: u32,
    title: []const u8,
    rect: Rect,
    is_active: bool,
};

pub const PlatformError = error{
    NotImplemented,
    Unsupported,
    Win32CallFailed,
    OutOfMemory,
    InvalidArgument,
};

/// Return the size of the primary display.
pub fn getScreenSize() PlatformError!Size {
    if (builtin.os.tag == .windows) return win.getScreenSize();
    return PlatformError.NotImplemented;
}

/// Synchronously sleep for `ms` milliseconds. Surfaces both as `wait` (MCP)
/// and as the throttle between input events.
pub fn sleepMs(ms: u32) void {
    if (builtin.os.tag == .windows) {
        win.sleepMs(ms);
    } else {
        std.Thread.sleep(@as(u64, ms) * std.time.ns_per_ms);
    }
}

/// Move the mouse cursor to absolute screen coordinates.
pub fn mouseMoveAbs(x: i32, y: i32) PlatformError!void {
    if (builtin.os.tag == .windows) return win.mouseMoveAbs(x, y);
    return PlatformError.NotImplemented;
}

/// Click `count` times at the current cursor position. Use `mouseMoveAbs`
/// first if you need an explicit position.
pub fn mouseClick(button: MouseButton, count: u32) PlatformError!void {
    if (builtin.os.tag == .windows) return win.mouseClick(button, count);
    return PlatformError.NotImplemented;
}

pub fn mouseDown(button: MouseButton) PlatformError!void {
    if (builtin.os.tag == .windows) return win.mouseDown(button);
    return PlatformError.NotImplemented;
}

pub fn mouseUp(button: MouseButton) PlatformError!void {
    if (builtin.os.tag == .windows) return win.mouseUp(button);
    return PlatformError.NotImplemented;
}

/// Type a UTF-8 string, emitting Unicode keystrokes (SendInput KEYEVENTF_UNICODE
/// on Windows). Does NOT honor key chords — use `pressKey` for those.
pub fn typeText(text: []const u8) PlatformError!void {
    if (builtin.os.tag == .windows) return win.typeText(text);
    return PlatformError.NotImplemented;
}

/// Press a single named key (e.g. "Enter", "F5", "Tab"). For chords, call
/// keyDown/keyUp directly.
pub fn pressKey(name: []const u8) PlatformError!void {
    if (builtin.os.tag == .windows) return win.pressKey(name);
    return PlatformError.NotImplemented;
}

pub fn keyDown(name: []const u8) PlatformError!void {
    if (builtin.os.tag == .windows) return win.keyDown(name);
    return PlatformError.NotImplemented;
}

pub fn keyUp(name: []const u8) PlatformError!void {
    if (builtin.os.tag == .windows) return win.keyUp(name);
    return PlatformError.NotImplemented;
}

/// Return a heap-allocated list of all top-level windows. Caller owns
/// memory — call `freeWindowList` to release.
pub fn listWindows(allocator: std.mem.Allocator) PlatformError![]WindowInfo {
    if (builtin.os.tag == .windows) return win.listWindows(allocator);
    return PlatformError.NotImplemented;
}

pub fn freeWindowList(allocator: std.mem.Allocator, list: []WindowInfo) void {
    for (list) |w| allocator.free(w.title);
    allocator.free(list);
}

/// Activate (focus + raise) a window by its OS handle. On Windows additionally
/// verifies via GetForegroundWindow and retries once to work around focus-steal
/// restrictions.
pub fn activateWindow(handle: u64) PlatformError!void {
    if (builtin.os.tag == .windows) return win.activateWindow(handle);
    return PlatformError.NotImplemented;
}

/// Capture the entire primary display. Returns a BGRA pixel buffer that the
/// caller owns; width/height in `out_size` reflect the captured frame.
pub fn screenshot(allocator: std.mem.Allocator, out_size: *Size) PlatformError![]u8 {
    if (builtin.os.tag == .windows) return win.screenshot(allocator, out_size);
    return PlatformError.NotImplemented;
}

test "PlatformError compiles" {
    try std.testing.expect(@sizeOf(WindowInfo) > 0);
}
