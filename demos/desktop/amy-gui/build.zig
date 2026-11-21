// amy-gui: the Zig program over cimgui's C API. The C++ (Dear ImGui, cimgui,
// the backends) is a static library the recipe compiles first:
//   zig build -Dcimgui=LIBCIMGUI.A -Dinclude=DIR[:DIR...] -Dlibs=NAME[:NAME...]
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const cimgui = b.option([]const u8, "cimgui", "libcimgui.a") orelse "libcimgui.a";
    const include = b.option([]const u8, "include", "include directories, separated by colons") orelse "";
    const libs = b.option([]const u8, "libs", "libraries to link, separated by colons") orelse "";

    const translated = b.addTranslateC(.{ .root_source_file = b.path("amy-gui.h"), .target = target, .optimize = optimize });
    const module = b.createModule(.{ .root_source_file = b.path("amy-gui.zig"), .target = target, .optimize = optimize, .link_libc = true });
    var directories = std.mem.tokenizeScalar(u8, include, ':');
    while (directories.next()) |directory| translated.addIncludePath(.{ .cwd_relative = directory });
    module.addImport("c", translated.createModule());
    module.addObjectFile(.{ .cwd_relative = cimgui });
    var names = std.mem.tokenizeScalar(u8, libs, ':');
    while (names.next()) |name| module.linkSystemLibrary(name, .{});
    b.installArtifact(b.addExecutable(.{ .name = "amy-gui", .root_module = module }));
}
