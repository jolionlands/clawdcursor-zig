# clawdcursor-zig — roadmap

A pure-Zig 0.16 port of [`AmrDab/clawdcursor`](https://github.com/AmrDab/clawdcursor) for use as an MCP server by Claude Code and pid. Goals:

- single static binary, sub-10 MB, sub-100 MB RSS
- stdio MCP transport (matches upstream `clawdcursor mcp`)
- per-OS backends gated on `builtin.os.tag`, Windows first
- no `@cImport` — manual extern declarations (per pi-zig + zmcp convention)
- preserve upstream attribution: TypeScript source kept under `legacy/typescript/`, MIT LICENSE retained, README links upstream

## Phase 0 — Investigation (DONE)

- [x] Located the upstream package via the launcher at `C:\Users\kalli\bin\clawdcursor-x64.cmd` → `~/clawdcursor/dist/surface/cli.js`
- [x] Identified upstream: `github.com/AmrDab/clawdcursor` (MIT, by Amr Dabbas)
- [x] Audited tool surface — 97 unique tools across categories: a11y, browser/CDP, desktop, OCR, orchestration, scheduler, mouse, keyboard, screenshot, window, app introspection, clipboard, shortcuts, system. See `legacy/typescript/schema.snapshot.json` for the canonical reference.
- [x] Per-OS audit — upstream uses `@nut-tree-fork/libnut-win32` (native node addon), `sharp` for images, Playwright for CDP, AppleScript via PowerShell shell-out on macOS, X11/wlroots fallbacks on Linux. Our replacement bypasses the entire node + native-addon stack by going straight to user32/gdi32 extern bindings.

## Phase 1 — Bootstrap (DONE)

- [x] Fork created: `github.com/jolionlands/clawdcursor-zig` (default branch `master`, work branch `feat/zig-port`)
- [x] TypeScript source archived under `legacy/typescript/` instead of deleted (per memory: never-delete-anything)
- [x] `build.zig`, `build.zig.zon`, `src/main.zig`, `src/mcp.zig`, `src/platform/platform.zig`, `src/platform/windows.zig`
- [x] Per-OS module dispatch via `builtin.os.tag` — non-Windows targets compile but return `NotImplemented`
- [x] `linkSystemLibrary` set on the `platform` module (Zig 0.16 moved this off Compile onto Module)

## Phase 2 — v0.1 tool surface (DONE on Windows)

| Tool | Upstream name | Shipped | Notes |
|------|---------------|---------|-------|
| `get_screen_size` | same | yes | `GetSystemMetrics(SM_CX/CYSCREEN)` |
| `wait` | same | yes | bounded 0..60000 ms |
| `get_windows` | same | yes | `EnumWindows` + `GetWindowTextW` + `GetWindowRect` |
| `focus_window` | same | yes | `SetForegroundWindow` with `AttachThreadInput` workaround + `GetForegroundWindow` verification |
| `mouse_click` | same | yes | optional x/y, button enum, count |
| `mouse_move` | `mouse_move_relative` (we go absolute) | yes | absolute coordinates |
| `mouse_down`/`mouse_up` | same | yes | SendInput MOUSEEVENTF_* |
| `type_text` | same | yes | Unicode via SendInput KEYEVENTF_UNICODE (surrogate-pair aware) |
| `key_press` | same | yes | named keys + single literals via VkKeyScan |
| `key_down`/`key_up` | same | yes | same key resolution |
| `screenshot_full` | same | yes | BitBlt + GetDIBits, returns base64 BGRA + width/height |

### v0.1 — failure-mode mitigations

- **Focus not granted**: `activateWindow` verifies via `GetForegroundWindow` and returns `Win32CallFailed` if the OS denied the request. Caller can retry or surface to user.
- **pyautogui FAILSAFE**: not applicable — no FAILSAFE behavior. Cursor can move to corners freely.
- **WGC stale frames**: not yet — Phase 2.5 BitBlt-only.

## Phase 2.5 — extensions (NEXT)

- `mouse_drag` (combine down+move+up at OS layer, not a sequence of MCP calls)
- `mouse_scroll` / `mouse_scroll_horizontal` (SendInput MOUSEEVENTF_WHEEL)
- `mouse_double_click` / `mouse_triple_click` (count=2/3 shortcuts)
- `desktop_screenshot_region` (BitBlt subrect)
- `read_clipboard` / `write_clipboard` (`OpenClipboard`, `GetClipboardData`, `SetClipboardData(CF_UNICODETEXT)`)
- `list_displays` (`EnumDisplayMonitors`)
- `screenshot_full` upgrade — emit PNG instead of raw BGRA (write a tiny PNG encoder or vendor in stb_image_write)

## Phase 3 — OCR (FUTURE)

`ocr_read_screen` requires Tesseract. Options:
1. shell out to `tesseract.exe` (simplest)
2. ship `libtesseract` as a static lib (heavy; ~30 MB+)
3. bundle a tiny model — onnxruntime + DocTR (out-of-scope for stdlib-only)

Recommendation: option 1 with a `TESSERACT_PATH` env override, defer to a real OCR if it's missing.

## Phase 4 — Browser (CDP) (FUTURE)

Upstream uses Playwright. For Zig we want a tiny CDP client:
- websocket connect to `ws://127.0.0.1:9222/devtools/...`
- enumerate tabs via HTTP `/json`
- subset of CDP: `Page.navigate`, `Page.captureScreenshot`, `Runtime.evaluate`, `DOM.querySelector`, `Input.dispatchMouseEvent`, `Input.dispatchKeyEvent`
- driver-launch helper for Chrome/Edge with `--remote-debugging-port=9222`

## Phase 5 — Accessibility (FUTURE)

- Windows: UI Automation (`UIAutomationCore.dll` COM interface). Significant work — at least 8-10 wrapper structs + the `IUIAutomation`, `IUIAutomationElement`, pattern interfaces.
- macOS: `AXUIElementCreateApplication` via AppKit + dynamic resolve.
- Linux: AT-SPI over D-Bus (multi-week investment; not common in this stack).

Recommendation: keep upstream `legacy/typescript/src/platform/accessibility.ts` reachable as a fallback for users who care about a11y — wire it as an optional `a11y-helper` subprocess.

## Phase 6 — Orchestration tools

`agent_status`, `submit_task`, `submit_report`, `classify_task`, `delegate_to_agent`, `task_logs_*`, `scheduled_task_*`. These are app-layer features over an LLM. They're orthogonal to the platform shim — port last, or leave to upstream's daemon.

## Phase 7 — Wire to consumers

- Update `C:\Users\kalli\.claude.json` → swap `clawdcursor` entry from the `.cmd` launcher to the Zig binary
- pid: write `~/.pi/agent/extensions/clawdcursor-zig/mcp.json` pointing at the binary
- Build matrix:
  - `x86_64-windows` (this box's running target)
  - `aarch64-windows` (Snapdragon native — cross-compile from x86_64)
  - `x86_64-linux-gnu` + `aarch64-linux-gnu` (stubs only)
  - `x86_64-macos` + `aarch64-macos` (stubs only)

## Exit criteria per phase

| Phase | Exit criterion |
|-------|----------------|
| 0 | upstream URL + tool inventory committed |
| 1 | `zig build` succeeds, `zig build test` green, single binary < 10 MB |
| 2 | 12 tools respond to MCP `tools/call` end-to-end on Windows |
| 2.5 | full mouse/clipboard/display surface; PNG screenshot |
| 3 | `ocr_read_screen` returns text for at least one known image |
| 4 | `cdp_*` tools work against a manually-launched Chromium :9222 |
| 5 | UIA element listing works on a known control (e.g. Calculator) |
| 7 | both Claude Code and pid invoke at least 3 tools successfully via the Zig binary |

## Risks

- **Per-OS coverage gap**: Linux/macOS are not free — stubs only. If pid users need Linux, we owe an X11 + Wayland backend (~1-2 weeks).
- **UIA cost**: Phase 5 is the biggest single chunk of work. May be more pragmatic to keep upstream TS as a sidecar for a11y forever.
- **OCR licensing**: tesseract is Apache-2.0 (fine). Bundled language models are also Apache. Safe to ship.
- **Focus-steal restrictions**: Windows 10+ throttles `SetForegroundWindow` aggressively. The `AttachThreadInput` workaround works most of the time but is fundamentally fragile.
- **WGC vs BitBlt**: BitBlt fails on protected DRM surfaces (Netflix, banking apps) and on some hardware-accelerated overlays. WGC requires Windows 10 1903+ but is the correct long-term choice.

## Reference invariants

- Pure Zig 0.16 — no C source files, no `@cImport`
- Module-level `linkSystemLibrary` (not on Compile step)
- mcp.zig copied verbatim from `C:\Users\kalli\zmcp\src\mcp.zig`; keep in sync when zmcp gains features
- Never delete upstream files — move to `legacy/`
- Build with `C:\zig\zig-x86_64-windows-0.16.0\zig.exe` (aarch64-windows zig is broken on this box per `dev_zig_aarch64_broken`)
