// SPDX-License-Identifier: MIT
const std = @import("std");

const Tools = struct {
    sjasmplus: []const u8,
    dict: *std.Build.Step.Compile,
    cmt: *std.Build.Step.Compile,
};

pub fn build(b: *std.Build) void {
    const sjasmplus = b.option([]const u8, "sjasmplus", "SjASMPlus の実行ファイル（既定: PATH の sjasmplus）") orelse "sjasmplus";

    const cmt_module = hostModule(b, "tools/cmt.zig");
    const dict_module = hostModule(b, "tools/dict.zig");
    dict_module.addImport("words", hostModule(b, "core/words.zig"));
    const tools: Tools = .{
        .sjasmplus = sjasmplus,
        .dict = b.addExecutable(.{ .name = "dict", .root_module = dict_module }),
        .cmt = b.addExecutable(.{ .name = "cmt", .root_module = cmt_module }),
    };

    const test_step = b.step("test", "ROM不要の公開試験（初期辞書、配置、CMT生成の検査）");
    for ([_]*std.Build.Module{ cmt_module, dict_module }) |module| {
        test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = module })).step);
    }
    for ([_]Image{
        .{ .source = "platform/pc8001mkiisr/main.asm", .output = "pc8001mkiisr/octo", .dictionary = true },
        .{ .source = "tests/pc8001mkiisr/kernel.asm", .output = "pc8001mkiisr/test/kernel", .dictionary = false },
        .{ .source = "tests/pc8001mkiisr/dictionary.asm", .output = "pc8001mkiisr/test/dictionary", .dictionary = true },
    }) |image| test_step.dependOn(addImage(b, tools, image));
}

fn hostModule(b: *std.Build, path: []const u8) *std.Build.Module {
    return b.createModule(.{ .root_source_file = b.path(path), .target = b.graph.host, .optimize = .safe });
}

const Image = struct {
    source: []const u8,
    /// 配置先のパス。拡張子を除く
    output: []const u8,
    /// 末尾に初期辞書を付ける
    dictionary: bool,
};

/// アセンブルし、必要なら初期辞書を付け、CMT に変換して配置する。
fn addImage(b: *std.Build, tools: Tools, image: Image) *std.Build.Step {
    const name = std.fs.path.basename(image.output);
    const assemble = b.addSystemCommand(&.{ tools.sjasmplus, "--nologo", "--nofakes", "-Wno-backslash" });
    var binary = assemble.addPrefixedOutputFileArg("--raw=", b.fmt("{s}.bin", .{name}));
    var symbols = assemble.addPrefixedOutputFileArg("--sym=", b.fmt("{s}.sym", .{name}));
    const listing = assemble.addPrefixedOutputFileArg("--lst=", b.fmt("{s}.lst", .{name}));
    assemble.addFileArg(b.path(image.source));
    for ([_][]const u8{
        "platform/pc8001mkiisr/memory.inc",
        "platform/pc8001mkiisr/console.asm",
        "cpu/z80/kernel.asm",
        "cpu/z80/dictionary.asm",
        "tests/pc8001mkiisr/testlib.inc",
    }) |path| assemble.addFileInput(b.path(path));

    if (image.dictionary) {
        const attach = b.addRunArtifact(tools.dict);
        attach.addArg("little"); // Z80 のバイト順
        attach.addFileArg(binary);
        attach.addFileArg(symbols);
        binary = attach.addOutputFileArg(b.fmt("{s}.bin", .{name}));
        symbols = attach.addOutputFileArg(b.fmt("{s}.sym", .{name}));
    }

    const convert = b.addRunArtifact(tools.cmt);
    convert.addFileArg(binary);
    convert.addFileArg(symbols);
    const tape = convert.addOutputFileArg(b.fmt("{s}.cmt", .{name}));

    for ([_]struct { std.Build.LazyPath, []const u8 }{
        .{ binary, "bin" }, .{ symbols, "sym" }, .{ listing, "lst" }, .{ tape, "cmt" },
    }) |item| {
        b.getInstallStep().dependOn(&b.addInstallFile(item[0], b.fmt("{s}.{s}", .{ image.output, item[1] })).step);
    }
    return &convert.step;
}
