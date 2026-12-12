const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.option(
        std.builtin.OptimizeMode,
        "optimize",
        "optimization mode (default: ReleaseFast)",
    ) orelse .ReleaseFast;

    const enable_audio = b.option(
        bool,
        "audio",
        "build with miniaudio sound (default: true)",
    ) orelse true;

    const macos_sdk = b.option([]const u8, "macos-sdk", "macOS SDK path for explicit macOS targets (default: xcrun)");

    const dep_movy = b.dependency("movy", .{ .target = target, .optimize = optimize });
    const mod_movy = dep_movy.module("movy");

    const exe_mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    exe_mod.addImport("movy", mod_movy);

    // build_options.audio drives comptime compile-out of the audio module
    const opts = b.addOptions();
    opts.addOption(bool, "audio", enable_audio);
    exe_mod.addOptions("build_options", opts);

    const exe = b.addExecutable(.{
        .name = "phaze",
        .root_module = exe_mod,
    });
    exe.linkLibC();

    if (enable_audio) {
        exe_mod.addIncludePath(b.path("vendor/miniaudio"));
        exe_mod.addIncludePath(b.path("src/audio"));
        exe_mod.addCSourceFile(.{
            .file = b.path("src/audio/ma_shim.c"),
            .flags = &.{"-std=c99"},
        });
        if (target.result.os.tag == .macos) {
            // An explicit macOS target (`-Dtarget=aarch64-macos.13.0`, used by
            // tools/release.sh to set the minimum OS + cross-arch) makes zig
            // skip the native SDK lookup, so point it at the frameworks.
            // `-Dmacos-sdk=<path>` picks the SDK: the macOS 26 SDK's .tbd stubs
            // list only arm64e, which zig's linker won't match to arm64, so
            // release.sh passes a 15.x SDK (they list arm64-macos).
            if (!target.query.isNative() and b.graph.host.result.os.tag == .macos) {
                const sdk = macos_sdk orelse std.mem.trimRight(u8, b.run(&.{ "xcrun", "--show-sdk-path" }), "\n");
                exe_mod.addSystemFrameworkPath(.{ .cwd_relative = b.pathJoin(&.{ sdk, "System/Library/Frameworks" }) });
                exe_mod.addSystemIncludePath(.{ .cwd_relative = b.pathJoin(&.{ sdk, "usr/include" }) });
                exe_mod.addLibraryPath(.{ .cwd_relative = b.pathJoin(&.{ sdk, "usr/lib" }) });
            }
            exe.linkFramework("CoreFoundation");
            exe.linkFramework("CoreAudio");
            exe.linkFramework("AudioToolbox");
            exe.linkFramework("AudioUnit");
        } else if (target.result.os.tag == .linux) {
            exe.linkSystemLibrary("pthread");
            exe.linkSystemLibrary("m");
            exe.linkSystemLibrary("dl");
        }
    }

    b.installArtifact(exe);

    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    if (b.args) |args| run_cmd.addArgs(args);
    b.step("run", "Run PHAZE").dependOn(&run_cmd.step);

    // ---- level editor (phaze-edit) ---------------------------------------
    // A second executable that REUSES the level/render modules (level, camera,
    // card, pal, config, leveldata) plus the new levelfile parser. No audio, so
    // there are no frameworks to link — it stays lean.
    const edit_mod = b.createModule(.{
        .root_source_file = b.path("src/editor_main.zig"),
        .target = target,
        .optimize = optimize,
    });
    edit_mod.addImport("movy", mod_movy);

    const edit_exe = b.addExecutable(.{
        .name = "phaze-edit",
        .root_module = edit_mod,
    });
    edit_exe.linkLibC();
    b.installArtifact(edit_exe);

    const edit_run = b.addRunArtifact(edit_exe);
    edit_run.step.dependOn(b.getInstallStep());
    if (b.args) |args| edit_run.addArgs(args);
    b.step("edit", "Run the PHAZE level editor").dependOn(&edit_run.step);
}
