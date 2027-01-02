// SPDX-License-Identifier: MIT
const std = @import("std");

const Tools = struct {
    sjasmplus: []const u8,
    dict: *std.Build.Step.Compile,
    cmt: *std.Build.Step.Compile,
    /// 初期辞書の大きさを書いた initial-dict.inc のあるディレクトリ
    initial: std.Build.LazyPath,
};

pub fn build(b: *std.Build) void {
    const sjasmplus = b.option([]const u8, "sjasmplus", "SjASMPlus の実行ファイル（既定: PATH の sjasmplus）") orelse "sjasmplus";

    const cmt_module = hostModule(b, "tools/cmt.zig");
    const dict_module = hostModule(b, "tools/dict.zig");
    const compat_module = hostModule(b, "tools/compat.zig");
    const words_module = hostModule(b, "core/words.zig");
    dict_module.addImport("words", words_module);
    compat_module.addImport("words", words_module);
    const dict_tool = b.addExecutable(.{ .name = "dict", .root_module = dict_module });
    const measure = b.addRunArtifact(dict_tool);
    measure.addArg("size");
    const tools: Tools = .{
        .sjasmplus = sjasmplus,
        .dict = dict_tool,
        .cmt = b.addExecutable(.{ .name = "cmt", .root_module = cmt_module }),
        .initial = measure.addOutputFileArg("initial-dict.inc").dirname(),
    };

    const compat_tool = b.addExecutable(.{ .name = "compat", .root_module = compat_module });
    // 試験データは $9000 からイメージの手前までに読み込むので、収まる大きさの群に分ける。群ごとに
    // 試験イメージと起動スクリプト（tests/pc8001mkiisr/群の名前.boot）を1つずつ持つ。
    const compat_cases = addCases(b, compat_tool, "compat", &.{
        .{ "--available", "tests/compat/common.txt" },
        .{ "--available", "tests/compat/octo.txt" },
    });
    const core_cases = addCases(b, compat_tool, "core", &.{
        .{ "--all", "tests/core/interpreter.txt" },
        .{ "--all", "tests/core/definition.txt" },
    });
    const limits_cases = addCases(b, compat_tool, "limits", &.{
        .{ "--all", "tests/core/limits.txt" },
    });
    const base_cases = addCases(b, compat_tool, "base", &.{
        .{ "--all", "tests/core/base.txt" },
    });
    const graphics_cases = addCases(b, compat_tool, "graphics", &.{
        .{ "--all", "tests/core/graphics.txt" },
        .{ "--all", "tests/core/shape.txt" },
        .{ "--all", "tests/core/time.txt" },
        .{ "--all", "tests/core/sound.txt" },
    });
    // 描画の語も使う、描画以外の試験
    const helpers_cases = addCases(b, compat_tool, "helpers", &.{
        .{ "--all", "tests/core/forget.txt" },
    });
    const memory_cases = addCases(b, compat_tool, "memory", &.{
        .{ "--all", "tests/core/memory.txt" },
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
        .{ .source = "tests/pc8001mkiisr/compat.asm", .output = "pc8001mkiisr/test/core", .dictionary = true, .data = core_cases },
        .{ .source = "tests/pc8001mkiisr/compat.asm", .output = "pc8001mkiisr/test/limits", .dictionary = true, .data = limits_cases },
        .{ .source = "tests/pc8001mkiisr/compat.asm", .output = "pc8001mkiisr/test/base", .dictionary = true, .data = base_cases },
        .{ .source = "tests/pc8001mkiisr/compat.asm", .output = "pc8001mkiisr/test/memory", .dictionary = true, .data = memory_cases },
        .{ .source = "tests/pc8001mkiisr/graphics.asm", .output = "pc8001mkiisr/test/graphics", .dictionary = true, .data = graphics_cases },
        .{ .source = "tests/pc8001mkiisr/graphics.asm", .output = "pc8001mkiisr/test/helpers", .dictionary = true, .data = helpers_cases },
        .{ .source = "tests/pc8001mkiisr/load.asm", .output = "pc8001mkiisr/test/load", .dictionary = true },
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
    /// 先頭に初期辞書を付ける
    dictionary: bool,
    /// イメージより先に $9000 から読み込むデータ。`output`-data.cmt にする。イメージと重ならないこと
    data: ?std.Build.LazyPath = null,
};

/// アセンブルし、必要なら初期辞書を前に付け、CMT に変換して配置する。初期辞書を付けるイメージは、
/// 非常駐部の大きさを求めるアセンブルと、本番のアセンブルの2回を行う。
fn addImage(b: *std.Build, tools: Tools, image: Image) *std.Build.Step {
    const name = std.fs.path.basename(image.output);
    const assemble = b.addSystemCommand(&.{ tools.sjasmplus, "--nologo", "--nofakes", "-Wno-backslash" });
    var binary = assemble.addPrefixedOutputFileArg("--raw=", b.fmt("{s}.bin", .{name}));
    const symbols = assemble.addPrefixedOutputFileArg("--sym=", b.fmt("{s}.sym", .{name}));
    const listing = assemble.addPrefixedOutputFileArg("--lst=", b.fmt("{s}.lst", .{name}));
    if (image.dictionary) {
        // 非常駐部の先頭は共通語のコードの大きさで決まるので、先に大きさだけを求める。
        const measure = b.addSystemCommand(&.{ tools.sjasmplus, "--nologo", "--nofakes", "-Wno-backslash", "-DMEASURE" });
        _ = measure.addPrefixedOutputFileArg("--raw=", b.fmt("{s}-measure.bin", .{name}));
        const measured = measure.addPrefixedOutputFileArg("--sym=", b.fmt("{s}-measure.sym", .{name}));
        measure.addPrefixedDirectoryArg("--inc=", tools.initial);
        measure.addFileArg(b.path(image.source));
        addSources(b, measure);
        const size = b.addRunArtifact(tools.dict);
        size.addArg("code-size");
        size.addFileArg(measured);
        assemble.addPrefixedDirectoryArg("--inc=", tools.initial);
        assemble.addPrefixedDirectoryArg("--inc=", size.addOutputFileArg("nonresident-size.inc").dirname());
    }
    assemble.addFileArg(b.path(image.source));
    addSources(b, assemble);

    if (image.dictionary) {
        const attach = b.addRunArtifact(tools.dict);
        attach.addArg("little"); // Z80 のバイト順
        attach.addFileArg(binary);
        attach.addFileArg(symbols);
        binary = attach.addOutputFileArg(b.fmt("{s}.bin", .{name}));
    }

    const convert = b.addRunArtifact(tools.cmt);
    convert.addFileArg(binary);
    convert.addFileArg(symbols);
    const tape = convert.addOutputFileArg(b.fmt("{s}.cmt", .{name}));
    if (image.data) |data| {
        const convert_data = b.addRunArtifact(tools.cmt);
        convert_data.addArg("--data");
        convert_data.addFileArg(data);
        convert_data.addFileArg(symbols);
        const data_tape = convert_data.addOutputFileArg(b.fmt("{s}-data.cmt", .{name}));
        b.getInstallStep().dependOn(&b.addInstallFile(data_tape, b.fmt("{s}-data.cmt", .{image.output})).step);
        convert.step.dependOn(&convert_data.step);
    }

    for ([_]struct { std.Build.LazyPath, []const u8 }{
        .{ binary, "bin" }, .{ symbols, "sym" }, .{ listing, "lst" }, .{ tape, "cmt" },
    }) |item| {
        b.getInstallStep().dependOn(&b.addInstallFile(item[0], b.fmt("{s}.{s}", .{ image.output, item[1] })).step);
    }
    return &convert.step;
}

/// INCLUDE で読むファイルが変わったら、アセンブルをやり直す。
fn addSources(b: *std.Build, assemble: *std.Build.Step.Run) void {
    for ([_][]const u8{
        "platform/pc8001mkiisr/memory.inc",
        "platform/pc8001mkiisr/nonresident.asm",
        "platform/pc8001mkiisr/console.asm",
        "platform/pc8001mkiisr/graphics.asm",
        "platform/pc8001mkiisr/interrupt.asm",
        "platform/pc8001mkiisr/sound.asm",
        "cpu/z80/kernel.asm",
        "cpu/z80/dictionary.asm",
        "cpu/z80/number.asm",
        "cpu/z80/interpreter.asm",
        "cpu/z80/graphics.asm",
        "cpu/z80/time.asm",
        "cpu/z80/sound.asm",
        "cpu/z80/words.asm",
        "tests/pc8001mkiisr/compat.asm",
        "tests/pc8001mkiisr/helpers.asm",
        "tests/pc8001mkiisr/pattern.inc",
        "tests/pc8001mkiisr/stub.asm",
        "tests/pc8001mkiisr/testlib.inc",
    }) |path| assemble.addFileInput(b.path(path));
}
