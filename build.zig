// SPDX-License-Identifier: MIT
const std = @import("std");

pub fn build(b: *std.Build) void {
    const sjasmplus = b.option([]const u8, "sjasmplus", "SjASMPlus の実行ファイル（既定: PATH の sjasmplus）") orelse "sjasmplus";

    const cmt_module = b.createModule(.{
        .root_source_file = b.path("tools/cmt.zig"),
        .target = b.graph.host,
        .optimize = .safe,
    });
    const cmt_tool = b.addExecutable(.{ .name = "cmt", .root_module = cmt_module });

    const assemble = b.addSystemCommand(&.{ sjasmplus, "--nologo", "--nofakes", "-Wno-backslash" });
    const binary = assemble.addPrefixedOutputFileArg("--raw=", "octo.bin");
    const symbols = assemble.addPrefixedOutputFileArg("--sym=", "octo.sym");
    const listing = assemble.addPrefixedOutputFileArg("--lst=", "octo.lst");
    assemble.addFileArg(b.path("platform/pc8001mkiisr/main.asm"));
    for ([_][]const u8{ "memory.inc", "console.asm" }) |name| {
        assemble.addFileInput(b.path(b.fmt("platform/pc8001mkiisr/{s}", .{name})));
    }

    const convert = b.addRunArtifact(cmt_tool);
    convert.addFileArg(binary);
    convert.addFileArg(symbols);
    const tape = convert.addOutputFileArg("octo.cmt");

    const install = b.getInstallStep();
    for ([_]struct { std.Build.LazyPath, []const u8 }{
        .{ binary, "octo.bin" }, .{ symbols, "octo.sym" }, .{ listing, "octo.lst" }, .{ tape, "octo.cmt" },
    }) |item| {
        install.dependOn(&b.addInstallFile(item[0], b.fmt("pc8001mkiisr/{s}", .{item[1]})).step);
    }

    const tests = b.addRunArtifact(b.addTest(.{ .root_module = cmt_module }));
    const test_step = b.step("test", "ROM不要の公開試験（配置とCMT生成の検査）");
    test_step.dependOn(&tests.step);
    test_step.dependOn(&convert.step);
}
