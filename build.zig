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
    const compat_module = hostModule(b, "tools/compat.zig");
    const words_module = hostModule(b, "core/words.zig");
    dict_module.addImport("words", words_module);
    compat_module.addImport("words", words_module);
    const tools: Tools = .{
        .sjasmplus = sjasmplus,
        .dict = b.addExecutable(.{ .name = "dict", .root_module = dict_module }),
        .cmt = b.addExecutable(.{ .name = "cmt", .root_module = cmt_module }),
    };

    const compat_tool = b.addExecutable(.{ .name = "compat", .root_module = compat_module });
    // 1つのイメージに収まり、並列に試験できるように分ける。
    const compat_cases = addCases(b, compat_tool, "compat", &.{
        .{ "--available", "tests/compat/common.txt" },
        .{ "--available", "tests/compat/octo.txt" },
        .{ "--all", "tests/core/interpreter.txt" },
    });
    const definition_cases = addCases(b, compat_tool, "definition", &.{
        .{ "--all", "tests/core/definition.txt" },
    });
    const limits_cases = addCases(b, compat_tool, "limits", &.{
        .{ "--all", "tests/core/limits.txt" },
    });

    const graphics_cases = addCases(b, compat_tool, "graphics", &.{
        .{ "--all", "tests/core/graphics.txt" },
    });
    const shape_cases = addCases(b, compat_tool, "shape", &.{
        .{ "--all", "tests/core/shape.txt" },
    });

    const test_step = b.step("test", "ROM不要の公開試験（初期辞書、配置、CMT生成の検査）");
    for ([_]*std.Build.Module{ cmt_module, dict_module, compat_module }) |module| {
        test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = module })).step);
    }
    for ([_]Image{
        .{ .source = "platform/pc8001mkiisr/main.asm", .output = "pc8001mkiisr/octo", .dictionary = true },
        .{ .source = "tests/pc8001mkiisr/kernel.asm", .output = "pc8001mkiisr/test/kernel", .dictionary = false },
        .{ .source = "tests/pc8001mkiisr/dictionary.asm", .output = "pc8001mkiisr/test/dictionary", .dictionary = true },
        .{ .source = "tests/pc8001mkiisr/number.asm", .output = "pc8001mkiisr/test/number", .dictionary = false },
        .{ .source = "tests/pc8001mkiisr/compat.asm", .output = "pc8001mkiisr/test/compat", .dictionary = true, .data = compat_cases },
        .{ .source = "tests/pc8001mkiisr/compat.asm", .output = "pc8001mkiisr/test/definition", .dictionary = true, .data = definition_cases },
        .{ .source = "tests/pc8001mkiisr/compat.asm", .output = "pc8001mkiisr/test/limits", .dictionary = true, .data = limits_cases },
        .{ .source = "tests/pc8001mkiisr/graphics.asm", .output = "pc8001mkiisr/test/graphics", .dictionary = true, .data = graphics_cases },
        .{ .source = "tests/pc8001mkiisr/graphics.asm", .output = "pc8001mkiisr/test/shape", .dictionary = true, .data = shape_cases },
    }) |image| test_step.dependOn(addImage(b, tools, image));
}

/// 試験ファイルを対象機用のデータに変換し、実行と対象外の一覧を `name`.txt に置く。
fn addCases(
    b: *std.Build,
    tool: *std.Build.Step.Compile,
    name: []const u8,
    files: []const [2][]const u8,
) std.Build.LazyPath {
    const convert = b.addRunArtifact(tool);
    const cases = convert.addOutputFileArg("cases.bin");
    const report = convert.addOutputFileArg("report.txt");
    for (files) |file| {
        convert.addArg(file[0]);
        convert.addFileArg(b.path(file[1]));
    }
    b.getInstallStep().dependOn(&b.addInstallFile(report, b.fmt("pc8001mkiisr/test/{s}.txt", .{name})).step);
    return cases;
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
    /// ソースが INCBIN で読む生成ファイル
    data: ?std.Build.LazyPath = null,
};

/// アセンブルし、必要なら初期辞書を付け、CMT に変換して配置する。
fn addImage(b: *std.Build, tools: Tools, image: Image) *std.Build.Step {
    const name = std.fs.path.basename(image.output);
    const assemble = b.addSystemCommand(&.{ tools.sjasmplus, "--nologo", "--nofakes", "-Wno-backslash" });
    var binary = assemble.addPrefixedOutputFileArg("--raw=", b.fmt("{s}.bin", .{name}));
    var symbols = assemble.addPrefixedOutputFileArg("--sym=", b.fmt("{s}.sym", .{name}));
    const listing = assemble.addPrefixedOutputFileArg("--lst=", b.fmt("{s}.lst", .{name}));
    if (image.data) |data| assemble.addPrefixedDirectoryArg("--inc=", data.dirname());
    assemble.addFileArg(b.path(image.source));
    for ([_][]const u8{
        "platform/pc8001mkiisr/memory.inc",
        "platform/pc8001mkiisr/console.asm",
        "platform/pc8001mkiisr/graphics.asm",
        "cpu/z80/kernel.asm",
        "cpu/z80/dictionary.asm",
        "cpu/z80/number.asm",
        "cpu/z80/interpreter.asm",
        "cpu/z80/graphics.asm",
        "tests/pc8001mkiisr/compat.asm",
        "tests/pc8001mkiisr/helpers.asm",
        "tests/pc8001mkiisr/pattern.inc",
        "tests/pc8001mkiisr/stub.asm",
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
