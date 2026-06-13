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

    const dep_movy = b.dependency("movy", .{});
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
        .name = "smb",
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
    b.step("run", "Run SUPER MEGA BLASTER").dependOn(&run_cmd.step);
}
