//! Windows backend — extern bindings to user32 / gdi32 / kernel32.
//!
//! We declare the surface manually rather than via @cImport so the build
//! stays portable (per pi-zig convention in `core/win_job_object.zig`).

const std = @import("std");
const platform = @import("platform.zig");
const Point = platform.Point;
const Size = platform.Size;
const Rect = platform.Rect;
const MouseButton = platform.MouseButton;
const WindowInfo = platform.WindowInfo;
const PlatformError = platform.PlatformError;

// ---------------------------------------------------------------------------
// Win32 type aliases (we keep them tight — only what we actually call).
// ---------------------------------------------------------------------------

const BOOL = c_int;
const HWND = ?*opaque {};
const HDC = ?*opaque {};
const HBITMAP = ?*opaque {};
const HGDIOBJ = ?*opaque {};
const HINSTANCE = ?*opaque {};
const LPARAM = isize;
const WPARAM = usize;
const LRESULT = isize;
const DWORD = u32;
const UINT = u32;
const WORD = u16;
const LONG = i32;
const SHORT = i16;
const USHORT = u16;
const ULONG_PTR = usize;
const LPCWSTR = ?[*:0]const u16;

const RECT_W = extern struct {
    left: LONG,
    top: LONG,
    right: LONG,
    bottom: LONG,
};

const POINT_W = extern struct { x: LONG, y: LONG };

// SendInput structures.
const INPUT_MOUSE: DWORD = 0;
const INPUT_KEYBOARD: DWORD = 1;

const MOUSEEVENTF_MOVE: DWORD = 0x0001;
const MOUSEEVENTF_LEFTDOWN: DWORD = 0x0002;
const MOUSEEVENTF_LEFTUP: DWORD = 0x0004;
const MOUSEEVENTF_RIGHTDOWN: DWORD = 0x0008;
const MOUSEEVENTF_RIGHTUP: DWORD = 0x0010;
const MOUSEEVENTF_MIDDLEDOWN: DWORD = 0x0020;
const MOUSEEVENTF_MIDDLEUP: DWORD = 0x0040;
const MOUSEEVENTF_ABSOLUTE: DWORD = 0x8000;

const KEYEVENTF_EXTENDEDKEY: DWORD = 0x0001;
const KEYEVENTF_KEYUP: DWORD = 0x0002;
const KEYEVENTF_UNICODE: DWORD = 0x0004;
const KEYEVENTF_SCANCODE: DWORD = 0x0008;

const MOUSEINPUT = extern struct {
    dx: LONG,
    dy: LONG,
    mouseData: DWORD,
    dwFlags: DWORD,
    time: DWORD,
    dwExtraInfo: ULONG_PTR,
};

const KEYBDINPUT = extern struct {
    wVk: WORD,
    wScan: WORD,
    dwFlags: DWORD,
    time: DWORD,
    dwExtraInfo: ULONG_PTR,
};

const HARDWAREINPUT = extern struct {
    uMsg: DWORD,
    wParamL: WORD,
    wParamH: WORD,
};

const INPUT_UNION = extern union {
    mi: MOUSEINPUT,
    ki: KEYBDINPUT,
    hi: HARDWAREINPUT,
};

const INPUT = extern struct {
    type: DWORD,
    _pad: u32 = 0, // anon union 8-byte alignment on x64/aarch64
    DUMMYUNIONNAME: INPUT_UNION,
};

// SM_* indexes for GetSystemMetrics.
const SM_CXSCREEN: c_int = 0;
const SM_CYSCREEN: c_int = 1;
const SM_XVIRTUALSCREEN: c_int = 76;
const SM_YVIRTUALSCREEN: c_int = 77;
const SM_CXVIRTUALSCREEN: c_int = 78;
const SM_CYVIRTUALSCREEN: c_int = 79;

// BitBlt constants.
const SRCCOPY: DWORD = 0x00CC0020;
const CAPTUREBLT: DWORD = 0x40000000;

const BITMAPINFOHEADER = extern struct {
    biSize: DWORD,
    biWidth: LONG,
    biHeight: LONG,
    biPlanes: WORD,
    biBitCount: WORD,
    biCompression: DWORD,
    biSizeImage: DWORD,
    biXPelsPerMeter: LONG,
    biYPelsPerMeter: LONG,
    biClrUsed: DWORD,
    biClrImportant: DWORD,
};

const RGBQUAD = extern struct { rgbBlue: u8, rgbGreen: u8, rgbRed: u8, rgbReserved: u8 };

const BITMAPINFO = extern struct {
    bmiHeader: BITMAPINFOHEADER,
    bmiColors: [1]RGBQUAD,
};

const BI_RGB: DWORD = 0;
const DIB_RGB_COLORS: UINT = 0;

// SW_* for ShowWindow.
const SW_RESTORE: c_int = 9;
const SW_SHOW: c_int = 5;
const SW_MINIMIZE: c_int = 6;
const SW_MAXIMIZE: c_int = 3;

// EnumWindows callback type.
const WNDENUMPROC = *const fn (HWND, LPARAM) callconv(.winapi) BOOL;

// ---------------------------------------------------------------------------
// Extern declarations.
// ---------------------------------------------------------------------------

extern "user32" fn GetSystemMetrics(nIndex: c_int) callconv(.winapi) c_int;
extern "user32" fn SendInput(cInputs: UINT, pInputs: [*]INPUT, cbSize: c_int) callconv(.winapi) UINT;
extern "user32" fn SetCursorPos(X: c_int, Y: c_int) callconv(.winapi) BOOL;
extern "user32" fn GetCursorPos(lpPoint: *POINT_W) callconv(.winapi) BOOL;
extern "user32" fn EnumWindows(lpEnumFunc: WNDENUMPROC, lParam: LPARAM) callconv(.winapi) BOOL;
extern "user32" fn IsWindowVisible(hWnd: HWND) callconv(.winapi) BOOL;
extern "user32" fn GetWindowTextW(hWnd: HWND, lpString: [*]u16, nMaxCount: c_int) callconv(.winapi) c_int;
extern "user32" fn GetWindowTextLengthW(hWnd: HWND) callconv(.winapi) c_int;
extern "user32" fn GetWindowRect(hWnd: HWND, lpRect: *RECT_W) callconv(.winapi) BOOL;
extern "user32" fn GetForegroundWindow() callconv(.winapi) HWND;
extern "user32" fn SetForegroundWindow(hWnd: HWND) callconv(.winapi) BOOL;
extern "user32" fn ShowWindow(hWnd: HWND, nCmdShow: c_int) callconv(.winapi) BOOL;
extern "user32" fn IsIconic(hWnd: HWND) callconv(.winapi) BOOL;
extern "user32" fn AttachThreadInput(idAttach: DWORD, idAttachTo: DWORD, fAttach: BOOL) callconv(.winapi) BOOL;
extern "user32" fn GetWindowThreadProcessId(hWnd: HWND, lpdwProcessId: ?*DWORD) callconv(.winapi) DWORD;
extern "user32" fn BringWindowToTop(hWnd: HWND) callconv(.winapi) BOOL;
extern "user32" fn VkKeyScanW(ch: u16) callconv(.winapi) SHORT;
extern "user32" fn GetDC(hWnd: HWND) callconv(.winapi) HDC;
extern "user32" fn ReleaseDC(hWnd: HWND, hDC: HDC) callconv(.winapi) c_int;

extern "gdi32" fn CreateCompatibleDC(hdc: HDC) callconv(.winapi) HDC;
extern "gdi32" fn CreateCompatibleBitmap(hdc: HDC, cx: c_int, cy: c_int) callconv(.winapi) HBITMAP;
extern "gdi32" fn SelectObject(hdc: HDC, h: HGDIOBJ) callconv(.winapi) HGDIOBJ;
extern "gdi32" fn DeleteObject(ho: HGDIOBJ) callconv(.winapi) BOOL;
extern "gdi32" fn DeleteDC(hdc: HDC) callconv(.winapi) BOOL;
extern "gdi32" fn BitBlt(hdc: HDC, x: c_int, y: c_int, cx: c_int, cy: c_int, hdcSrc: HDC, x1: c_int, y1: c_int, rop: DWORD) callconv(.winapi) BOOL;
extern "gdi32" fn GetDIBits(hdc: HDC, hbm: HBITMAP, start: UINT, cLines: UINT, lpvBits: ?*anyopaque, lpbmi: *BITMAPINFO, usage: UINT) callconv(.winapi) c_int;

extern "kernel32" fn Sleep(dwMilliseconds: DWORD) callconv(.winapi) void;
extern "kernel32" fn GetCurrentThreadId() callconv(.winapi) DWORD;

// ---------------------------------------------------------------------------
// Public API.
// ---------------------------------------------------------------------------

pub fn sleepMs(ms: u32) void {
    Sleep(ms);
}

pub fn getScreenSize() PlatformError!Size {
    const w = GetSystemMetrics(SM_CXSCREEN);
    const h = GetSystemMetrics(SM_CYSCREEN);
    if (w == 0 or h == 0) return PlatformError.Win32CallFailed;
    return .{ .width = w, .height = h };
}

pub fn mouseMoveAbs(x: i32, y: i32) PlatformError!void {
    // SetCursorPos is simpler than SendInput-with-absolute and avoids the
    // 0..65535 normalization quirks. SendInput-move is preferred when we
    // need event-stream coherence; SetCursorPos is fine for clicks.
    if (SetCursorPos(x, y) == 0) return PlatformError.Win32CallFailed;
}

pub fn mouseClick(button: MouseButton, count: u32) PlatformError!void {
    var i: u32 = 0;
    while (i < count) : (i += 1) {
        try mouseDown(button);
        try mouseUp(button);
    }
}

pub fn mouseDown(button: MouseButton) PlatformError!void {
    const flag: DWORD = switch (button) {
        .left => MOUSEEVENTF_LEFTDOWN,
        .right => MOUSEEVENTF_RIGHTDOWN,
        .middle => MOUSEEVENTF_MIDDLEDOWN,
    };
    try sendMouseInput(flag);
}

pub fn mouseUp(button: MouseButton) PlatformError!void {
    const flag: DWORD = switch (button) {
        .left => MOUSEEVENTF_LEFTUP,
        .right => MOUSEEVENTF_RIGHTUP,
        .middle => MOUSEEVENTF_MIDDLEUP,
    };
    try sendMouseInput(flag);
}

fn sendMouseInput(flags: DWORD) PlatformError!void {
    var input = INPUT{
        .type = INPUT_MOUSE,
        .DUMMYUNIONNAME = .{ .mi = .{
            .dx = 0,
            .dy = 0,
            .mouseData = 0,
            .dwFlags = flags,
            .time = 0,
            .dwExtraInfo = 0,
        } },
    };
    var arr = [_]INPUT{input};
    _ = &input;
    const sent = SendInput(1, &arr, @sizeOf(INPUT));
    if (sent != 1) return PlatformError.Win32CallFailed;
}

pub fn typeText(text: []const u8) PlatformError!void {
    // Walk the UTF-8 string, decode codepoints, emit either one UTF-16
    // unit or a surrogate pair via KEYEVENTF_UNICODE.
    var view = std.unicode.Utf8View.initUnchecked(text);
    var it = view.iterator();
    while (it.nextCodepoint()) |cp| {
        if (cp <= 0xFFFF) {
            try sendUnicodeKey(@intCast(cp), false);
            try sendUnicodeKey(@intCast(cp), true);
        } else {
            // Encode as surrogate pair.
            const adjusted = cp - 0x10000;
            const high: u16 = @intCast(0xD800 + (adjusted >> 10));
            const low: u16 = @intCast(0xDC00 + (adjusted & 0x3FF));
            try sendUnicodeKey(high, false);
            try sendUnicodeKey(low, false);
            try sendUnicodeKey(high, true);
            try sendUnicodeKey(low, true);
        }
    }
}

fn sendUnicodeKey(unit: u16, key_up: bool) PlatformError!void {
    var flags: DWORD = KEYEVENTF_UNICODE;
    if (key_up) flags |= KEYEVENTF_KEYUP;
    var input = INPUT{
        .type = INPUT_KEYBOARD,
        .DUMMYUNIONNAME = .{ .ki = .{
            .wVk = 0,
            .wScan = unit,
            .dwFlags = flags,
            .time = 0,
            .dwExtraInfo = 0,
        } },
    };
    var arr = [_]INPUT{input};
    _ = &input;
    const sent = SendInput(1, &arr, @sizeOf(INPUT));
    if (sent != 1) return PlatformError.Win32CallFailed;
}

pub fn pressKey(name: []const u8) PlatformError!void {
    try keyDown(name);
    try keyUp(name);
}

pub fn keyDown(name: []const u8) PlatformError!void {
    const vk = resolveVk(name) orelse return PlatformError.InvalidArgument;
    try sendVkInput(vk, false);
}

pub fn keyUp(name: []const u8) PlatformError!void {
    const vk = resolveVk(name) orelse return PlatformError.InvalidArgument;
    try sendVkInput(vk, true);
}

fn sendVkInput(vk: u16, key_up: bool) PlatformError!void {
    var flags: DWORD = 0;
    if (key_up) flags |= KEYEVENTF_KEYUP;
    var input = INPUT{
        .type = INPUT_KEYBOARD,
        .DUMMYUNIONNAME = .{ .ki = .{
            .wVk = vk,
            .wScan = 0,
            .dwFlags = flags,
            .time = 0,
            .dwExtraInfo = 0,
        } },
    };
    var arr = [_]INPUT{input};
    _ = &input;
    const sent = SendInput(1, &arr, @sizeOf(INPUT));
    if (sent != 1) return PlatformError.Win32CallFailed;
}

// Canonical key name → Windows virtual-key code.
// Mirrors the upstream KEY_ALIASES table at src/platform/keys.ts, focused
// on the v0.1 surface. Case-insensitive comparison.
fn resolveVk(name_in: []const u8) ?u16 {
    if (name_in.len == 0) return null;
    // Single-character literals use VkKeyScan.
    if (name_in.len == 1) {
        const ch = name_in[0];
        if ((ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9')) {
            const sc = VkKeyScanW(ch);
            if (sc == -1) return null;
            return @intCast(sc & 0xFF);
        }
    }

    var lower_buf: [32]u8 = undefined;
    if (name_in.len > lower_buf.len) return null;
    var i: usize = 0;
    while (i < name_in.len) : (i += 1) {
        lower_buf[i] = std.ascii.toLower(name_in[i]);
    }
    const lower = lower_buf[0..name_in.len];

    const table = comptime [_]struct { name: []const u8, vk: u16 }{
        .{ .name = "return", .vk = 0x0D },
        .{ .name = "enter", .vk = 0x0D },
        .{ .name = "space", .vk = 0x20 },
        .{ .name = "spacebar", .vk = 0x20 },
        .{ .name = "tab", .vk = 0x09 },
        .{ .name = "escape", .vk = 0x1B },
        .{ .name = "esc", .vk = 0x1B },
        .{ .name = "backspace", .vk = 0x08 },
        .{ .name = "delete", .vk = 0x2E },
        .{ .name = "up", .vk = 0x26 },
        .{ .name = "down", .vk = 0x28 },
        .{ .name = "left", .vk = 0x25 },
        .{ .name = "right", .vk = 0x27 },
        .{ .name = "home", .vk = 0x24 },
        .{ .name = "end", .vk = 0x23 },
        .{ .name = "pageup", .vk = 0x21 },
        .{ .name = "page_up", .vk = 0x21 },
        .{ .name = "pagedown", .vk = 0x22 },
        .{ .name = "page_down", .vk = 0x22 },
        .{ .name = "shift", .vk = 0x10 },
        .{ .name = "control", .vk = 0x11 },
        .{ .name = "ctrl", .vk = 0x11 },
        .{ .name = "alt", .vk = 0x12 },
        .{ .name = "opt", .vk = 0x12 },
        .{ .name = "option", .vk = 0x12 },
        .{ .name = "meta", .vk = 0x5B },
        .{ .name = "super", .vk = 0x5B },
        .{ .name = "win", .vk = 0x5B },
        .{ .name = "windows", .vk = 0x5B },
        .{ .name = "cmd", .vk = 0x5B },
        .{ .name = "command", .vk = 0x5B },
        .{ .name = "mod", .vk = 0x11 }, // Ctrl on Windows
        .{ .name = "f1", .vk = 0x70 },
        .{ .name = "f2", .vk = 0x71 },
        .{ .name = "f3", .vk = 0x72 },
        .{ .name = "f4", .vk = 0x73 },
        .{ .name = "f5", .vk = 0x74 },
        .{ .name = "f6", .vk = 0x75 },
        .{ .name = "f7", .vk = 0x76 },
        .{ .name = "f8", .vk = 0x77 },
        .{ .name = "f9", .vk = 0x78 },
        .{ .name = "f10", .vk = 0x79 },
        .{ .name = "f11", .vk = 0x7A },
        .{ .name = "f12", .vk = 0x7B },
    };

    inline for (table) |entry| {
        if (std.mem.eql(u8, lower, entry.name)) return entry.vk;
    }
    return null;
}

// ---------------------------------------------------------------------------
// Window enumeration.
// ---------------------------------------------------------------------------

const EnumCtx = struct {
    allocator: std.mem.Allocator,
    list: *std.ArrayList(WindowInfo),
    foreground: HWND,
    err: ?PlatformError = null,
};

fn enumWindowsProc(hwnd: HWND, lparam: LPARAM) callconv(.winapi) BOOL {
    const ctx_int: usize = @intCast(lparam);
    const ctx: *EnumCtx = @ptrFromInt(ctx_int);
    if (ctx.err != null) return 1;

    if (IsWindowVisible(hwnd) == 0) return 1;

    const len = GetWindowTextLengthW(hwnd);
    if (len <= 0) return 1;

    const buf_len: usize = @intCast(len + 1);
    var w_buf = ctx.allocator.alloc(u16, buf_len) catch {
        ctx.err = PlatformError.OutOfMemory;
        return 0;
    };
    defer ctx.allocator.free(w_buf);

    const copied = GetWindowTextW(hwnd, w_buf.ptr, @intCast(buf_len));
    if (copied <= 0) return 1;

    const title_utf16 = w_buf[0..@intCast(copied)];
    const title_utf8 = std.unicode.utf16LeToUtf8Alloc(ctx.allocator, title_utf16) catch {
        ctx.err = PlatformError.OutOfMemory;
        return 0;
    };

    var rect: RECT_W = undefined;
    var bounds: Rect = .{ .x = 0, .y = 0, .width = 0, .height = 0 };
    if (GetWindowRect(hwnd, &rect) != 0) {
        bounds = .{
            .x = rect.left,
            .y = rect.top,
            .width = rect.right - rect.left,
            .height = rect.bottom - rect.top,
        };
    }

    var pid: DWORD = 0;
    _ = GetWindowThreadProcessId(hwnd, &pid);

    const handle_int = @intFromPtr(hwnd);
    ctx.list.append(ctx.allocator, .{
        .handle = @intCast(handle_int),
        .pid = pid,
        .title = title_utf8,
        .rect = bounds,
        .is_active = hwnd == ctx.foreground,
    }) catch {
        ctx.allocator.free(title_utf8);
        ctx.err = PlatformError.OutOfMemory;
        return 0;
    };
    return 1;
}

pub fn listWindows(allocator: std.mem.Allocator) PlatformError![]WindowInfo {
    var list: std.ArrayList(WindowInfo) = .empty;
    errdefer {
        for (list.items) |w| allocator.free(w.title);
        list.deinit(allocator);
    }
    var ctx = EnumCtx{
        .allocator = allocator,
        .list = &list,
        .foreground = GetForegroundWindow(),
    };
    const lparam_val: LPARAM = @intCast(@intFromPtr(&ctx));
    _ = EnumWindows(enumWindowsProc, lparam_val);
    if (ctx.err) |e| return e;
    return list.toOwnedSlice(allocator) catch return PlatformError.OutOfMemory;
}

pub fn activateWindow(handle: u64) PlatformError!void {
    const hwnd: HWND = @ptrFromInt(@as(usize, @intCast(handle)));

    // Restore if minimized.
    if (IsIconic(hwnd) != 0) {
        _ = ShowWindow(hwnd, SW_RESTORE);
    }

    // Use the AttachThreadInput trick to work around focus-steal restrictions.
    const fg = GetForegroundWindow();
    const fg_tid = GetWindowThreadProcessId(fg, null);
    const my_tid = GetCurrentThreadId();
    if (fg_tid != 0 and fg_tid != my_tid) {
        _ = AttachThreadInput(my_tid, fg_tid, 1);
    }

    _ = BringWindowToTop(hwnd);
    _ = SetForegroundWindow(hwnd);

    if (fg_tid != 0 and fg_tid != my_tid) {
        _ = AttachThreadInput(my_tid, fg_tid, 0);
    }

    // Verify via GetForegroundWindow per the failure-mode note in the brief.
    const now_fg = GetForegroundWindow();
    if (now_fg != hwnd) return PlatformError.Win32CallFailed;
}

// ---------------------------------------------------------------------------
// Screenshot via BitBlt + GetDIBits. Returns BGRA bytes.
// ---------------------------------------------------------------------------

pub fn screenshot(allocator: std.mem.Allocator, out_size: *Size) PlatformError![]u8 {
    const w = GetSystemMetrics(SM_CXSCREEN);
    const h = GetSystemMetrics(SM_CYSCREEN);
    if (w <= 0 or h <= 0) return PlatformError.Win32CallFailed;

    const screen_dc = GetDC(null);
    if (screen_dc == null) return PlatformError.Win32CallFailed;
    defer _ = ReleaseDC(null, screen_dc);

    const mem_dc = CreateCompatibleDC(screen_dc);
    if (mem_dc == null) return PlatformError.Win32CallFailed;
    defer _ = DeleteDC(mem_dc);

    const bmp = CreateCompatibleBitmap(screen_dc, w, h);
    if (bmp == null) return PlatformError.Win32CallFailed;
    defer _ = DeleteObject(@ptrCast(bmp));

    const old = SelectObject(mem_dc, @ptrCast(bmp));
    defer _ = SelectObject(mem_dc, old);

    if (BitBlt(mem_dc, 0, 0, w, h, screen_dc, 0, 0, SRCCOPY | CAPTUREBLT) == 0) {
        return PlatformError.Win32CallFailed;
    }

    var bmi: BITMAPINFO = std.mem.zeroes(BITMAPINFO);
    bmi.bmiHeader.biSize = @sizeOf(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = w;
    bmi.bmiHeader.biHeight = -h; // negative = top-down
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;

    const stride: usize = @intCast(w * 4);
    const total: usize = stride * @as(usize, @intCast(h));
    const pixels = allocator.alloc(u8, total) catch return PlatformError.OutOfMemory;
    errdefer allocator.free(pixels);

    const lines_copied = GetDIBits(mem_dc, bmp, 0, @intCast(h), pixels.ptr, &bmi, DIB_RGB_COLORS);
    if (lines_copied == 0) return PlatformError.Win32CallFailed;

    out_size.* = .{ .width = w, .height = h };
    return pixels;
}

test "resolveVk known names" {
    const t = std.testing;
    try t.expectEqual(@as(?u16, 0x0D), resolveVk("Enter"));
    try t.expectEqual(@as(?u16, 0x0D), resolveVk("return"));
    try t.expectEqual(@as(?u16, 0x1B), resolveVk("ESC"));
    try t.expectEqual(@as(?u16, 0x74), resolveVk("f5"));
    try t.expectEqual(@as(?u16, null), resolveVk("notakey"));
}
