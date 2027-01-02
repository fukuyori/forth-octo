// SPDX-License-Identifier: MIT
//! 生バイナリを、PC-8001 系モニターの L で読める CMT に変換する。
//! 使い方: cmt 入力.bin シンボル表.sym 出力.cmt
//!         cmt --data 入力.bin シンボル表.sym 出力.cmt
//! イメージは image_start から image_end の手前まで。$C000 より前（非常駐部）から始まってよく、
//! 実行を始める番地 cold は $C000 以降に置く。
//! --data は、試験イメージが使うデータを $9000 から読み込むテープにする。後から読むイメージと
//! 重ならないことを、そのイメージのシンボル表で調べる。
const std = @import("std");
const symbols = @import("symbols.zig");

const octo_base = 0x9000;
const resident_base = 0xC000;
const octo_limit = 0xE000;
const record_size = 128;

const Layout = struct { start: u32, end: u32, entry: u32, limit: u32 };

const LayoutError = error{ MissingSymbol, LengthMismatch, OutsideOctoArea, StackOverlap, DataTooLong, EntryOutsideImage, EntryNotResident };

/// limit はスタックの下端で、イメージはそこまでに収める。
fn readLayout(symbol_text: []const u8) LayoutError!Layout {
    return .{
        .start = try symbols.find(symbol_text, "image_start"),
        .end = try symbols.find(symbol_text, "image_end"),
        .entry = try symbols.find(symbol_text, "cold"),
        .limit = try symbols.find(symbol_text, "DSTACK_LIMIT"),
    };
}

fn checkLayout(layout: Layout, length: usize) LayoutError!void {
    if (layout.end <= layout.start or layout.end - layout.start != length) return error.LengthMismatch;
    if (layout.start < octo_base or layout.end > octo_limit) return error.OutsideOctoArea;
    if (layout.end > layout.limit) return error.StackOverlap;
    if (layout.entry < layout.start or layout.entry >= layout.end) return error.EntryOutsideImage;
    if (layout.entry < resident_base) return error.EntryNotResident;
}

/// データはイメージの手前までに収める。
fn checkData(length: usize, image_start: u32) LayoutError!void {
    if (octo_base + length > image_start) return error.DataTooLong;
}

/// 対象のバイトと合わせて 256 を法に 0 になる値。
fn checksum(bytes: []const u8) u8 {
    var sum: u8 = 0;
    for (bytes) |byte| sum +%= byte;
    return 0 -% sum;
}

/// 先頭レコード（番地）、データレコード（最大128バイト）、終わりの順に並べる。
fn encode(gpa: std.mem.Allocator, address: u16, data: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(gpa);
    const head = [2]u8{ @intCast(address >> 8), @truncate(address) };
    try out.append(gpa, ':');
    try out.appendSlice(gpa, &head);
    try out.append(gpa, checksum(&head));
    var rest = data;
    while (rest.len > 0) {
        const part = rest[0..@min(rest.len, record_size)];
        const length: u8 = @intCast(part.len);
        try out.appendSlice(gpa, &.{ ':', length });
        try out.appendSlice(gpa, part);
        try out.append(gpa, checksum(part) -% length);
        rest = rest[part.len..];
    }
    try out.appendSlice(gpa, &.{ ':', 0, ':' });
    return out.toOwnedSlice(gpa);
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    const for_data = args.len == 5 and std.mem.eql(u8, args[1], "--data");
    if (args.len != 4 and !for_data) {
        std.debug.print("usage: cmt input.bin symbols.sym output.cmt\n       cmt --data input.bin symbols.sym output.cmt\n", .{});
        return error.InvalidArguments;
    }
    const cwd = std.Io.Dir.cwd();
    if (for_data) {
        const data = try cwd.readFileAlloc(io, args[2], arena, .limited(0x10000));
        const image = try readLayout(try cwd.readFileAlloc(io, args[3], arena, .limited(1 << 20)));
        checkData(data.len, image.start) catch |err| {
            std.debug.print("データ {d} バイトが、イメージの先頭 0x{X} までの {d} バイトに収まりません\n", .{ data.len, image.start, image.start -| octo_base });
            return err;
        };
        return cwd.writeFile(io, .{ .sub_path = args[4], .data = try encode(arena, octo_base, data) });
    }
    const binary = try cwd.readFileAlloc(io, args[1], arena, .limited(0x10000));
    const symbol_text = try cwd.readFileAlloc(io, args[2], arena, .limited(1 << 20));
    const layout = try readLayout(symbol_text);
    try checkLayout(layout, binary.len);
    try cwd.writeFile(io, .{ .sub_path = args[3], .data = try encode(arena, @intCast(layout.start), binary) });
}

const testing = std.testing;

test "モニターが保存した形式と同じレコードを作る" {
    // $9000 から 0,1,…,255,0,…,43 の300バイトを、N80SR のモニターの W で保存したときの構造。
    var data: [300]u8 = undefined;
    for (&data, 0..) |*byte, i| byte.* = @truncate(i);
    const tape = try encode(testing.allocator, 0x9000, &data);
    defer testing.allocator.free(tape);
    try testing.expectEqual(316, tape.len);
    try testing.expectEqualSlices(u8, &.{ 0x3A, 0x90, 0x00, 0x70, 0x3A, 0x80, 0x00, 0x01 }, tape[0..8]);
    try testing.expectEqualSlices(u8, &.{ 0x3A, 0x80, 0x80 }, tape[135..138]);
    try testing.expectEqualSlices(u8, &.{ 0x3A, 0x2C, 0x00 }, tape[266..269]);
    try testing.expectEqualSlices(u8, &.{ 0x3A, 0x00, 0x3A }, tape[313..316]);
}

test "各レコードの合計は0になる" {
    const tape = try encode(testing.allocator, 0xC0FF, "octo");
    defer testing.allocator.free(tape);
    try testing.expectEqual(0, checksum(tape[1..4]));
    try testing.expectEqual(0, checksum(tape[5..11]));
}

test "シンボル表から配置を読む" {
    const text = "image_start: EQU 0x0000C000\r\ncold: EQU 0x0000C000\r\ncold.halted: EQU 0x0000C010\r\nimage_end: EQU 0x0000C040\r\nDSTACK_LIMIT: EQU 0x0000DDC0\r\n";
    const layout = try readLayout(text);
    try testing.expectEqual(Layout{ .start = 0xC000, .end = 0xC040, .entry = 0xC000, .limit = 0xDDC0 }, layout);
    try testing.expectError(error.MissingSymbol, readLayout("cold: EQU 0x0000C000\n"));
}

test "配置の誤りを拒否する" {
    try checkLayout(.{ .start = 0x9000, .end = 0xE000, .entry = 0xDFFF, .limit = 0xE000 }, 0x5000);
    try testing.expectError(error.LengthMismatch, checkLayout(.{ .start = 0xC000, .end = 0xC010, .entry = 0xC000, .limit = 0xE000 }, 15));
    try testing.expectError(error.LengthMismatch, checkLayout(.{ .start = 0xC000, .end = 0xC000, .entry = 0xC000, .limit = 0xE000 }, 0));
    try testing.expectError(error.OutsideOctoArea, checkLayout(.{ .start = 0x8FFF, .end = 0xC001, .entry = 0xC000, .limit = 0xE000 }, 0x3002));
    try testing.expectError(error.OutsideOctoArea, checkLayout(.{ .start = 0xC000, .end = 0xE001, .entry = 0xC000, .limit = 0xE000 }, 0x2001));
    try testing.expectError(error.EntryOutsideImage, checkLayout(.{ .start = 0xC000, .end = 0xC010, .entry = 0xC010, .limit = 0xE000 }, 16));
    try testing.expectError(error.EntryNotResident, checkLayout(.{ .start = 0x9000, .end = 0xC010, .entry = 0xBFFF, .limit = 0xE000 }, 0x3010));
    try checkLayout(.{ .start = 0xC000, .end = 0xC010, .entry = 0xC000, .limit = 0xC010 }, 16);
    try checkLayout(.{ .start = 0xBF00, .end = 0xC010, .entry = 0xC000, .limit = 0xE000 }, 0x110);
    try checkData(0x3000, 0xC000);
    try testing.expectError(error.DataTooLong, checkData(0x3001, 0xC000));
    try checkData(0x2F00, 0xBF00);
    try testing.expectError(error.DataTooLong, checkData(0x2F01, 0xBF00));
    try testing.expectError(error.StackOverlap, checkLayout(.{ .start = 0xC000, .end = 0xC010, .entry = 0xC000, .limit = 0xC00F }, 16));
}
