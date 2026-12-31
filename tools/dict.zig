// SPDX-License-Identifier: MIT
//! アセンブル済みのイメージの末尾に、初期辞書を付ける。
//! 使い方: dict little|big 入力.bin 入力.sym 出力.bin 出力.sym
//!
//! 初期辞書は、最新の見出しの番地を入れる1セルと、見出しの並びからなる。先頭の番地は
//! ラベル dict_initial で、アセンブラ側ではイメージの終わりに当たる。見出しの形は
//! cpu/z80/dictionary.asm に記す。番地はアセンブルの後に決まるため、再アセンブルは要らない。
const std = @import("std");
const symbols = @import("symbols.zig");
const core = @import("words");
const Word = core.Word;

const length_max = 160; // 対話の1行
const name_keep = 5;
const needs_shift = 5;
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

/// words の見出しを作る。誤りがあれば、原因の語を failed に残す。
fn build(
    gpa: std.mem.Allocator,
    words: []const Word,
    symbol_text: []const u8,
    endian: std.builtin.Endian,
    failed: *?Word,
) (DictError || error{OutOfMemory})![]u8 {
    const image_start = try symbols.find(symbol_text, "image_start");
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
        if (xt < image_start or xt >= base) return error.XtOutsideImage;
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
    if (base + out.items.len > 0x10000) return error.AddressOverflow;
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
    const endian: ?std.builtin.Endian = if (args.len == 6) std.meta.stringToEnum(std.builtin.Endian, args[1]) else null;
    if (endian == null) {
        std.debug.print("usage: dict little|big input.bin input.sym output.bin output.sym\n", .{});
        return error.InvalidArguments;
    }
    const cwd = std.Io.Dir.cwd();
    const image = try cwd.readFileAlloc(io, args[2], arena, .limited(0x10000));
    const symbol_text = try cwd.readFileAlloc(io, args[3], arena, .limited(1 << 20));

    const start = try symbols.find(symbol_text, "image_start");
    const base = try symbols.find(symbol_text, "dict_initial");
    if (start + image.len != base) {
        std.debug.print("dict_initial (0x{X}) がイメージの終わり (0x{X}) と一致しません\n", .{ base, start + image.len });
        return error.LengthMismatch;
    }
    var failed: ?Word = null;
    const dictionary = build(arena, &core.words, symbol_text, endian.?, &failed) catch |err| {
        if (failed) |word| std.debug.print("語 {s}（{s}）: {t}\n", .{ word.name, word.xt, err });
        return err;
    };
    const end = base + dictionary.len;
    try cwd.writeFile(io, .{ .sub_path = args[4], .data = try std.mem.concat(arena, u8, &.{ image, dictionary }) });
    try cwd.writeFile(io, .{
        .sub_path = args[5],
        .data = try std.fmt.allocPrint(arena, "{s}image_end: EQU 0x{X:0>8}\n", .{ symbol_text, end }),
    });
}

const testing = std.testing;

const test_symbols =
    \\image_start: EQU 0x0000C000
    \\xt_a: EQU 0x0000C012
    \\xt_b: EQU 0x0000C134
    \\xt_low: EQU 0x0000BFFF
    \\xt_high: EQU 0x0000C200
    \\dict_initial: EQU 0x0000C200
    \\
;

fn expectFailure(expected: DictError, words: []const Word) !void {
    var failed: ?Word = null;
    try testing.expectError(expected, build(testing.allocator, words, test_symbols, .little, &failed));
    try testing.expectEqualStrings(words[words.len - 1].name, failed.?.name);
}

const sample = [_]Word{
    .{ .name = "+", .xt = "xt_a" },
    .{ .name = "ABCDEF", .xt = "xt_b", .needs = 3, .immediate = true },
};

test "下位バイト先行の見出しを作る" {
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &sample, test_symbols, .little, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqualSlices(u8, &([_]u8{ 0x09, 0xC2 } ++
        [_]u8{ 0x00, 0x00, 0x12, 0xC0, 0x00, 0x01 } ++ "+".* ++
        [_]u8{ 0x02, 0xC2, 0x34, 0xC1, 0xE0, 0x06 } ++ "ABCDE".*), bytes);
    try testing.expectEqual(null, failed);
}

test "上位バイト先行の見出しを作る" {
    var failed: ?Word = null;
    const bytes = try build(testing.allocator, &sample, test_symbols, .big, &failed);
    defer testing.allocator.free(bytes);
    try testing.expectEqualSlices(u8, &([_]u8{ 0xC2, 0x09 } ++
        [_]u8{ 0x00, 0x00, 0xC0, 0x12, 0x00, 0x01 } ++ "+".* ++
        [_]u8{ 0xC2, 0x02, 0xC1, 0x34, 0xE0, 0x06 } ++ "ABCDE".*), bytes);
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
