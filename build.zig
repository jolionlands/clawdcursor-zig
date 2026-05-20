const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mcp_mod = b.addModule("mcp", .{
        .root_source_file = b.path("src/mcp.zig"),
        .target = target,
    });

    const platform_mod = b.addModule("platform", .{
        .root_source_file = b.path("src/platform/platform.zig"),
        .target = target,
    });

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "mcp", .module = mcp_mod },
            .{ .name = "platform", .module = platform_mod },
        },
    });

    // Link Windows system libraries when targeting Windows. Module-level link
    // (Zig 0.16 moved this off Compile onto Module).
    if (target.result.os.tag == .windows) {
        platform_mod.linkSystemLibrary("user32", .{});
        platform_mod.linkSystemLibrary("gdi32", .{});
        platform_mod.linkSystemLibrary("kernel32", .{});
    }

    const exe = b.addExecutable(.{
        .name = "clawdcursor-zig",
        .root_module = exe_mod,
    });

    b.installArtifact(exe);

    const run = b.addRunArtifact(exe);
    run.step.dependOn(b.getInstallStep());
    if (b.args) |args| run.addArgs(args);
    const run_step = b.step("run", "Run clawdcursor-zig stdio server");
    run_step.dependOn(&run.step);

    const test_step = b.step("test", "Run all tests");

    const mcp_tests = b.addTest(.{ .root_module = mcp_mod });
    const run_mcp_tests = b.addRunArtifact(mcp_tests);
    test_step.dependOn(&run_mcp_tests.step);

    const platform_tests = b.addTest(.{ .root_module = platform_mod });
    const run_platform_tests = b.addRunArtifact(platform_tests);
    test_step.dependOn(&run_platform_tests.step);

    const exe_tests = b.addTest(.{ .root_module = exe.root_module });
    const run_exe_tests = b.addRunArtifact(exe_tests);
    test_step.dependOn(&run_exe_tests.step);
}
