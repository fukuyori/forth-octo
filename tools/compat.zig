// SPDX-License-Identifier: MIT
//! tests/compat の書式の試験ファイルを、対象機上で実行・照合するデータに変換する。
//! 使い方: compat 出力.bin 報告.txt [--available|--all ファイル]...
//!
//! --available は、語の一覧（core/words.zig）にある語と数だけを使うケースを選び、残りを
//! 対象外として数える。--all は全ケースを実行する。
//!
//! 出力の並び。2バイトの値は下位バイトが先
//!   ケースの総数（2バイト）
//!   1、表題、0                 ファイルの始まり
//!   2、ID、0                   ケースの始まり。起動直後の状態に戻す
//!   3、長さ（1バイト）、入力の1行、長さ（2バイト）、期待する出力
//!   0                          終わり
//! 期待する出力の改行は13とし、行の実行後に出る「  OK」と改行まで含める。
const std = @import("std");
const core = @import("words");

const line_max = 160;
const line_end = "  OK\r";

const Step = struct { input: []const u8, output: []const u8 };
const Case = struct {
    id: []const u8,
    steps: []const Step,
    /// INPUT への応答を含む
    responds: bool,
};

const ParseError = error{ InvalidLine, MissingCase, MissingInput, EmptyCase, LineTooLong, OutOfMemory };

/// 誤りがあれば、その行番号を line_number に残す。
fn parse(arena: std.mem.Allocator, text: []const u8, line_number: *usize) ParseError![]const Case {
    var cases: std.ArrayList(Case) = .empty;
    var steps: std.ArrayList(Step) = .empty;
    var output: ?std.ArrayList(u8) = null; // 直前の入力に対する出力
    var id: ?[]const u8 = null;
    var responds = false;
    line_number.* = 0;
    var lines = std.mem.splitScalar(u8, text, '\n');
    while (lines.next()) |raw| {
        line_number.* += 1;
        const line = std.mem.trimEnd(u8, raw, "\r");
        if (line.len == 0 or line[0] == '#') continue;
        if (line.len > 1 and line[1] != ' ') return error.InvalidLine;
        const content = if (line.len > 2) line[2..] else "";
        if (line[0] == '@') {
            try finishStep(arena, &steps, &output);
            if (id) |name| try cases.append(arena, try finishCase(arena, name, &steps, responds));
            if (content.len == 0) return error.InvalidLine;
            id = content;
            responds = false;
            continue;
        }
        if (id == null) return error.MissingCase;
        switch (line[0]) {
            '>' => {
                if (content.len > line_max) return error.LineTooLong;
                try finishStep(arena, &steps, &output);
                try steps.append(arena, .{ .input = content, .output = "" });
                output = null;
            },
            '<' => responds = true,
            '=' => {
                if (steps.items.len == 0) return error.MissingInput;
                if (output) |*started| {
                    try started.append(arena, '\r');
                } else output = .empty;
                try output.?.appendSlice(arena, content);
            },
            else => return error.InvalidLine,
        }
    }
    try finishStep(arena, &steps, &output);
    if (id) |name| try cases.append(arena, try finishCase(arena, name, &steps, responds));
    return cases.toOwnedSlice(arena);
}

fn finishStep(arena: std.mem.Allocator, steps: *std.ArrayList(Step), output: *?std.ArrayList(u8)) !void {
    if (output.*) |*text| steps.items[steps.items.len - 1].output = try text.toOwnedSlice(arena);
    output.* = null;
}

fn finishCase(arena: std.mem.Allocator, id: []const u8, steps: *std.ArrayList(Step), responds: bool) ParseError!Case {
    if (steps.items.len == 0) return error.EmptyCase;
    return .{ .id = id, .steps = try steps.toOwnedSlice(arena), .responds = responds };
}

/// 実行できない理由になる語や機能。なければ null。
fn obstacle(case: Case, words: []const core.Word) ?[]const u8 {
    if (case.responds) return "INPUT への応答";
    for (case.steps) |step| {
        var tokens = std.mem.tokenizeScalar(u8, step.input, ' ');
        while (tokens.next()) |token| {
            if (!isNumber(token) and !isWord(token, words)) return token;
        }
    }
    return null;
}

fn isWord(token: []const u8, words: []const core.Word) bool {
    for (words) |word| if (std.mem.eql(u8, word.name, token)) return true;
    return false;
}

fn isNumber(token: []const u8) bool {
    const digits = if (token[0] == '-') token[1..] else token;
    if (digits.len == 0) return false;
    for (digits) |char| if (!std.ascii.isDigit(char)) return false;
    return true;
}

fn appendCase(gpa: std.mem.Allocator, out: *std.ArrayList(u8), case: Case) !void {
    try out.append(gpa, 2);
    try out.appendSlice(gpa, case.id);
    try out.append(gpa, 0);
    for (case.steps) |step| {
        try out.appendSlice(gpa, &.{ 3, @intCast(step.input.len) });
        try out.appendSlice(gpa, step.input);
        var length: [2]u8 = undefined;
        std.mem.writeInt(u16, &length, @intCast(step.output.len + line_end.len), .little);
        try out.appendSlice(gpa, &length);
        try out.appendSlice(gpa, step.output);
        try out.appendSlice(gpa, line_end);
    }
}

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const io = init.io;
    const args = try init.minimal.args.toSlice(arena);
    if (args.len < 5 or args.len % 2 == 0) {
        std.debug.print("usage: compat output.bin report.txt [--available|--all file]...\n", .{});
        return error.InvalidArguments;
    }
    const cwd = std.Io.Dir.cwd();
    var data: std.ArrayList(u8) = .empty;
    var report: std.ArrayList(u8) = .empty;
    var total: u16 = 0;
    try data.appendNTimes(arena, 0, 2);
    var i: usize = 3;
    while (i < args.len) : (i += 2) {
        const all = std.mem.eql(u8, args[i], "--all");
        if (!all and !std.mem.eql(u8, args[i], "--available")) return error.InvalidArguments;
        const text = try cwd.readFileAlloc(io, args[i + 1], arena, .limited(1 << 20));
        var line_number: usize = 0;
        const cases = parse(arena, text, &line_number) catch |err| {
            std.debug.print("{s}:{d}: {t}\n", .{ args[i + 1], line_number, err });
            return err;
        };
        var selected: std.ArrayList(u8) = .empty;
        var details: std.ArrayList(u8) = .empty;
        var count: u16 = 0;
        for (cases) |case| {
            if (if (all) null else obstacle(case, &core.words)) |reason| {
                try details.print(arena, "  対象外  {s}（{s}）\n", .{ case.id, reason });
                continue;
            }
            try details.print(arena, "  実行    {s}\n", .{case.id});
            try appendCase(arena, &selected, case);
            count += 1;
        }
        total += count;
        const name = std.fs.path.basename(args[i + 1]);
        const excluded = cases.len - count;
        const title = try std.ascii.allocUpperString(arena, name);
        try data.print(arena, "\x01{s} RUN {d} EXCLUDED {d}\r\x00", .{ title, count, excluded });
        try data.appendSlice(arena, selected.items);
        try report.print(arena, "{s}: 全{d}件、実行 {d}件、対象外 {d}件\n{s}", .{ name, cases.len, count, excluded, details.items });
    }
    try data.append(arena, 0);
    std.mem.writeInt(u16, data.items[0..2], total, .little);
    try cwd.writeFile(io, .{ .sub_path = args[1], .data = data.items });
    try cwd.writeFile(io, .{ .sub_path = args[2], .data = report.items });
}

const testing = std.testing;

fn parseForTest(arena: *std.heap.ArenaAllocator, text: []const u8) ParseError![]const Case {
    var line_number: usize = 0;
    return parse(arena.allocator(), text, &line_number);
}

test "入力と、続いた出力行を読む" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const cases = try parseForTest(&arena, "# 注釈\r\n@ A-01 x\r\n> 1 .\r\n= 1\r\n> 2\r\n\r\n> CR 3 . CR\r\n=\r\n= 3\r\n=\r\n@ B\r\n>\r\n>  4 \r\n");
    try testing.expectEqual(2, cases.len);
    try testing.expectEqualStrings("A-01 x", cases[0].id);
    try testing.expectEqual(3, cases[0].steps.len);
    try testing.expectEqualStrings("1", cases[0].steps[0].output);
    try testing.expectEqualStrings("", cases[0].steps[1].output);
    try testing.expectEqualStrings("\r3\r", cases[0].steps[2].output);
    try testing.expectEqualStrings("", cases[1].steps[0].input);
    try testing.expectEqualStrings(" 4 ", cases[1].steps[1].input);
}

test "書式の誤りを拒否する" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try testing.expectError(error.MissingCase, parseForTest(&arena, "> 1\n"));
    try testing.expectError(error.MissingInput, parseForTest(&arena, "@ A\n= 1\n"));
    try testing.expectError(error.EmptyCase, parseForTest(&arena, "@ A\n@ B\n> 1\n"));
    try testing.expectError(error.EmptyCase, parseForTest(&arena, "@ A\n"));
    try testing.expectError(error.InvalidLine, parseForTest(&arena, "@ A\n? 1\n"));
    try testing.expectError(error.InvalidLine, parseForTest(&arena, "@ A\n>1\n"));
    const long: [161]u8 = @splat('1');
    try testing.expectError(error.LineTooLong, parseForTest(&arena, "@ A\n> " ++ long ++ "\n"));
}

test "ない語を使うケースを対象外にする" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const words = [_]core.Word{ .{ .name = "+", .xt = "a" }, .{ .name = ".", .xt = "b" } };
    const cases = try parseForTest(&arena, "@ A\n> 1 -2 + .\n@ B\n> 1 2 *\n@ C\n> 1\n< 2\n@ D\n> -\n@ E\n> {A} .\n");
    try testing.expectEqual(null, obstacle(cases[0], &words));
    try testing.expectEqualStrings("*", obstacle(cases[1], &words).?);
    try testing.expect(obstacle(cases[2], &words) != null);
    try testing.expectEqualStrings("-", obstacle(cases[3], &words).?);
    try testing.expectEqualStrings("{A}", obstacle(cases[4], &words).?);
}

test "ケースを対象機用の並びにする" {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    try appendCase(testing.allocator, &out, .{ .id = "A", .steps = &.{.{ .input = "1 .", .output = "1" }}, .responds = false });
    try testing.expectEqualSlices(u8, "\x02A\x00\x03\x031 .\x06\x001  OK\r", out.items);
}
