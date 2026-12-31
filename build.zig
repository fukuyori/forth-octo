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

    const convert = addImage(b, sjasmplus, cmt_tool, "platform/pc8001mkiisr/main.asm", "pc8001mkiisr/octo");
    const convert_test = addImage(b, sjasmplus, cmt_tool, "tests/pc8001mkiisr/kernel.asm", "pc8001mkiisr/test/kernel");

    const tests = b.addRunArtifact(b.addTest(.{ .root_module = cmt_module }));
    const test_step = b.step("test", "ROM不要の公開試験（配置とCMT生成の検査）");
    test_step.dependOn(&tests.step);
    test_step.dependOn(&convert.step);
    test_step.dependOn(&convert_test.step);
}

/// source をアセンブルして CMT に変換し、`output` に拡張子を付けた名前で配置する。
fn addImage(
    b: *std.Build,
    sjasmplus: []const u8,
    cmt_tool: *std.Build.Step.Compile,
    source: []const u8,
    output: []const u8,
) *std.Build.Step.Run {
    const name = std.fs.path.basename(output);
    const assemble = b.addSystemCommand(&.{ sjasmplus, "--nologo", "--nofakes", "-Wno-backslash" });
    const binary = assemble.addPrefixedOutputFileArg("--raw=", b.fmt("{s}.bin", .{name}));
    const symbols = assemble.addPrefixedOutputFileArg("--sym=", b.fmt("{s}.sym", .{name}));
    const listing = assemble.addPrefixedOutputFileArg("--lst=", b.fmt("{s}.lst", .{name}));
    assemble.addFileArg(b.path(source));
    for ([_][]const u8{
        "platform/pc8001mkiisr/memory.inc",
        "platform/pc8001mkiisr/console.asm",
        "cpu/z80/kernel.asm",
    }) |path| assemble.addFileInput(b.path(path));

    const convert = b.addRunArtifact(cmt_tool);
    convert.addFileArg(binary);
    convert.addFileArg(symbols);
    const tape = convert.addOutputFileArg(b.fmt("{s}.cmt", .{name}));

    for ([_]struct { std.Build.LazyPath, []const u8 }{
        .{ binary, "bin" }, .{ symbols, "sym" }, .{ listing, "lst" }, .{ tape, "cmt" },
    }) |item| {
        b.getInstallStep().dependOn(&b.addInstallFile(item[0], b.fmt("{s}.{s}", .{ output, item[1] })).step);
    }
    return convert;
}
