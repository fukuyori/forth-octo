// SPDX-License-Identifier: MIT
//! アセンブル済みのイメージの前に、初期辞書を付ける。
//! 使い方: dict size 出力.inc
//!         dict code-size 入力.sym 出力.inc
//!         dict little|big 入力.bin 入力.sym 出力.bin
//!
//! 初期辞書は、最新の見出しの番地を入れる1セルと、見出しの並びからなる。大きさは語の一覧
//! だけで決まるので、size で先に `INITIAL_DICT_SIZE EQU 大きさ` の1行を作り、アセンブラは
//! それを読んで、イメージの直前に初期辞書の場所を空ける。先頭の番地はラベル dict_initial、
//! イメージの範囲は nonresident_start から image_end の手前まで。見出しの形は
//! cpu/z80/dictionary.asm に記す。見出しの番地はアセンブルの後に書き込む。
//!
//! code-size は、大きさを求めるためのアセンブルのシンボル表から NONRESIDENT_SIZE を読み、
//! `NONRESIDENT_BYTES EQU 大きさ` の1行を作る。本番のアセンブルは、これで非常駐部の先頭を決める。
const std = @import("std");
const symbols = @import("symbols.zig");
const core = @import("words");
const Word = core.Word;

const length_max = 160; // 対話の1行
const name_keep = 5;
const needs_shift = 4;
const immediate_flag = 0x80;

const DictError = error{ InvalidName, NameTooLong, DuplicateName, MissingSymbol, XtOutsideImage, AddressOverflow };

/// 語名として入力できる、空白以外の表示文字だけを許す。
fn checkName(name: []const u8) DictError!void {
    if (name.len == 0) return error.InvalidName;
    for (name) |char| if (char <= ' ' or char >= 0x7F) return error.InvalidName;
    if (name.len > length_max) return error.NameTooLong;
}

fn kept(name: []const u8) []const u8 {
    return name[0..@min(name.len, name_keep)];
}

fn sameEntry(a: []const u8, b: []const u8) bool {
    return a.len == b.len and std.mem.eql(u8, kept(a), kept(b));
}

/// 初期辞書のバイト数。
fn size(words: []const Word) usize {
    var total: usize = 2;
    for (words) |word| total += 6 + kept(word.name).len;
    return total;
}

/// words の見出しを作る。誤りがあれば、原因の語を failed に残す。
fn build(
    gpa: std.mem.Allocator,
    words: []const Word,
    symbol_text: []const u8,
    endian: std.builtin.Endian,
    failed: *?Word,
) (DictError || error{OutOfMemory})![]u8 {
    const image_start = try symbols.find(symbol_text, "nonresident_start");
    const image_end = try symbols.find(symbol_text, "image_end");
    const base = try symbols.find(symbol_text, "dict_initial");
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    try out.appendNTimes(gpa, 0, 2);
    var latest: u16 = 0;
    for (words, 0..) |word, i| {
        failed.* = word;
        try checkName(word.name);
        for (words[0..i]) |earlier| if (sameEntry(earlier.name, word.name)) return error.DuplicateName;
        const xt = try symbols.find(symbol_text, word.xt);
        if (xt < image_start or xt >= image_end) return error.XtOutsideImage;
        const address = std.math.cast(u16, base + out.items.len) orelse return error.AddressOverflow;
        try appendCell(gpa, &out, latest, endian);
        try appendCell(gpa, &out, @intCast(xt), endian);
        const immediate: u8 = if (word.immediate) immediate_flag else 0;
        const needs = @as(u8, word.needs) << needs_shift;
        try out.append(gpa, immediate | needs);
        try out.append(gpa, @intCast(word.name.len));
        try out.appendSlice(gpa, kept(word.name));
        latest = address;
    }
    failed.* = null;
    std.debug.assert(out.items.len == size(words));
    std.mem.writeInt(u16, out.items[0..2], latest, endian);
    return out.toOwnedSlice(gpa);
}

fn appendCell(gpa: std.mem.Allocator, out: *std.ArrayList(u8), value: u16, endian: std.builtin.Endian) !void {
    var cell: [2]u8 = undefined;
    std.mem.writeInt(u16, &cell, value, endian);
    try out.appendSlice(gpa, &cell);
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    const cwd = std.Io.Dir.cwd();
    if (args.len == 3 and std.mem.eql(u8, args[1], "size")) {
        return cwd.writeFile(io, .{
            .sub_path = args[2],
            .data = try std.fmt.allocPrint(arena, "INITIAL_DICT_SIZE EQU {d}\n", .{size(&core.words)}),
        });
    }
    if (args.len == 4 and std.mem.eql(u8, args[1], "code-size")) {
        const measured = try cwd.readFileAlloc(io, args[2], arena, .limited(1 << 20));
        return cwd.writeFile(io, .{
            .sub_path = args[3],
            .data = try std.fmt.allocPrint(arena, "NONRESIDENT_BYTES EQU {d}\n", .{try symbols.find(measured, "NONRESIDENT_SIZE")}),
        });
    }
    const endian: ?std.builtin.Endian = if (args.len == 5) std.meta.stringToEnum(std.builtin.Endian, args[1]) else null;
    if (endian == null) {
        std.debug.print("usage: dict size output.inc\n       dict code-size input.sym output.inc\n       dict little|big input.bin input.sym output.bin\n", .{});
        return error.InvalidArguments;
    }
    const image = try cwd.readFileAlloc(io, args[2], arena, .limited(0x10000));
    const symbol_text = try cwd.readFileAlloc(io, args[3], arena, .limited(1 << 20));

    const start = try symbols.find(symbol_text, "nonresident_start");
    const end = try symbols.find(symbol_text, "image_end");
    if (start + image.len != end) {
        std.debug.print("image_end (0x{X}) がイメージの終わり (0x{X}) と一致しません\n", .{ end, start + image.len });
        return error.LengthMismatch;
    }
    const base = try symbols.find(symbol_text, "dict_initial");
    if (base + size(&core.words) != start) {
        std.debug.print("dict_initial (0x{X}) から nonresident_start (0x{X}) までが初期辞書の大きさ ({d}) と一致しません\n", .{ base, start, size(&core.words) });
        return error.SizeMismatch;
    }
    var failed: ?Word = null;
    const dictionary = build(arena, &core.words, symbol_text, endian.?, &failed) catch |err| {
        if (failed) |word| std.debug.print("語 {s}（{s}）: {t}\n", .{ word.name, word.xt, err });
        return err;
    };
    try cwd.writeFile(io, .{ .sub_path = args[4], .data = try std.mem.concat(arena, u8, &.{ dictionary, image }) });
}

const testing = std.testing;

const test_symbols =
    \\dict_initial: EQU 0x0000B200
    \\nonresident_start: EQU 0x0000C000
    \\xt_a: EQU 0x0000C012
    \\xt_b: EQU 0x0000C134
    \\xt_low: EQU 0x0000BFFF
    \\xt_high: EQU 0x0000C200
    \\image_end: EQU 0x0000C200
    \\
;

fn expectFailure(expected: DictError, words: []const Word) !void {
    var failed: ?Word = null;
    try testing.expectError(expected, build(testing.allocator, words, test_symbols, .little, &failed));
    try testing.expectEqualStrings(words[words.len - 1].name, failed.?.name);
}

const sample = [_]Word{
    .{ .name = "+", .xt = "xt_a" },
    .{ .name = "ABCDEF", .xt = "xt_b", .needs = 6, .immediate = true },
};

test "下位バイト先行の見出しを作る" {
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &sample, test_symbols, .little, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqualSlices(u8, &([_]u8{ 0x09, 0xB2 } ++
        [_]u8{ 0x00, 0x00, 0x12, 0xC0, 0x00, 0x01 } ++ "+".* ++
        [_]u8{ 0x02, 0xB2, 0x34, 0xC1, 0xE0, 0x06 } ++ "ABCDE".*), bytes);
    try testing.expectEqual(null, failed);
}

test "上位バイト先行の見出しを作る" {
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &sample, test_symbols, .big, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqualSlices(u8, &([_]u8{ 0xB2, 0x09 } ++
        [_]u8{ 0x00, 0x00, 0xC0, 0x12, 0x00, 0x01 } ++ "+".* ++
        [_]u8{ 0xB2, 0x02, 0xC1, 0x34, 0xE0, 0x06 } ++ "ABCDE".*), bytes);
}

test "語がなければ最新の見出しは0になる" {
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &.{}, test_symbols, .little, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqualSlices(u8, &.{ 0, 0 }, bytes);
}

test "長さと先頭5文字が同じ名前を拒否する" {
    try expectFailure(error.DuplicateName, &.{ .{ .name = "ABCDEF", .xt = "xt_a" }, .{ .name = "ABCDEG", .xt = "xt_b" } });
    try expectFailure(error.DuplicateName, &.{ .{ .name = "A", .xt = "xt_a" }, .{ .name = "B", .xt = "xt_a" }, .{ .name = "A", .xt = "xt_b" } });
}

test "長さ、先頭5文字、大文字と小文字のどれかが違えば別の名前とする" {
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &.{
        .{ .name = "ABCDEF", .xt = "xt_a" },
        .{ .name = "ABCDEFG", .xt = "xt_a" },
        .{ .name = "ABCDE", .xt = "xt_a" },
        .{ .name = "ABCDXF", .xt = "xt_a" },
        .{ .name = "abcdef", .xt = "xt_a" },
    }, test_symbols, .little, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqual(2 + 5 * 11, bytes.len);
}

test "大きさは語の一覧だけで決まり、作った見出しと一致する" {
    try testing.expectEqual(2, size(&.{}));
    try testing.expectEqual(2 + 7 + 11, size(&sample));
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &sample, test_symbols, .little, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqual(size(&sample), bytes.len);
}

test "名前の長さは1行の160文字まで" {
    const long: [161]u8 = @splat('A');
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &.{.{ .name = long[0..160], .xt = "xt_a" }}, test_symbols, .little, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqual(160, bytes[7]);
    try expectFailure(error.NameTooLong, &.{.{ .name = &long, .xt = "xt_a" }});
}

test "入力できない名前を拒否する" {
    try expectFailure(error.InvalidName, &.{.{ .name = "", .xt = "xt_a" }});
    try expectFailure(error.InvalidName, &.{.{ .name = "A B", .xt = "xt_a" }});
    try expectFailure(error.InvalidName, &.{.{ .name = "あ", .xt = "xt_a" }});
}

test "xt の誤りを拒否する" {
    try expectFailure(error.MissingSymbol, &.{.{ .name = "A", .xt = "xt_none" }});
    try expectFailure(error.XtOutsideImage, &.{.{ .name = "A", .xt = "xt_low" }});
    try expectFailure(error.XtOutsideImage, &.{.{ .name = "A", .xt = "xt_high" }});
}

test {
    _ = symbols;
}
