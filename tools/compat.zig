// SPDX-License-Identifier: MIT
//! tests/compat の書式の試験ファイルを、対象機上で実行・照合するデータに変換する。
//! 使い方: compat 出力.bin 報告.txt [--available|--all ファイル]...
//! 報告には、ファイルごとの実行と対象外の一覧と、出力の大きさを書く。
//!
//! --available は互換試験で、各ケースの最初に `: ZP . CR ;` を入力する。語の一覧
//! （core/words.zig）にある語、数、ケースの中で定義した名前だけを使うケースを選び、残りを
//! 対象外として数える。未定義と表示されることを期待する語は、あってもよい。数は、対話で
//! 実行した HEX、DEC、OCT の基数で判定する。
//! --all は Forth Octo だけの試験で、全ケースをそのまま実行する。次の行も使える。
//!   ! FREE n   辞書の空きを n バイトにする
//!   ! LEFT n   辞書の空きが n バイトであることを調べる
//!   ! MARK     空き領域の先頭と最新の見出しを記録する
//!   ! SAME     その2つが記録した値と同じであることを調べる
//!   ! EMPTY    空き領域の先頭が初めの位置にあることを調べる
//!
//! 出力の並び。2バイトの値は下位バイトが先
//!   ケースの総数（2バイト）
//!   1、表題、0                 ファイルの始まり
//!   2、ID、0                   ケースの始まり。起動直後の状態に戻す
//!   3、長さ、入力の1行、長さ、期待する出力
//!   4、n（2バイト）            FREE。以下 5、n は LEFT、6 は MARK、7 は SAME
//!   8                          `: ZP . CR ;` を入力する。応答が「  OK」だけであることも調べる
//!   9                          EMPTY
//!   0                          終わり
//! 期待する出力の改行は13とする。行の実行後に出る「  OK」と改行は含めず、対象機側で調べる。
const std = @import("std");
const core = @import("words");

const line_max = 160;
const output_max = 255;

const Line = struct { input: []const u8, output: []const u8 };
const Step = union(enum) {
    line: Line,
    free: u16,
    left: u16,
    mark,
    same,
    empty,
};
const Case = struct {
    id: []const u8,
    steps: []const Step,
    /// INPUT への応答を含む
    responds: bool,
};

const ParseError = error{ InvalidLine, MissingCase, MissingInput, EmptyCase, LineTooLong, OutputTooLong, OutOfMemory };

/// 誤りがあれば、その行番号を line_number に残す。
fn parse(arena: std.mem.Allocator, text: []const u8, directives: bool, line_number: *usize) ParseError![]const Case {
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
                try steps.append(arena, .{ .line = .{ .input = content, .output = "" } });
            },
            '<' => responds = true,
            '!' => {
                if (!directives) return error.InvalidLine;
                try finishStep(arena, &steps, &output);
                try steps.append(arena, try directive(content));
            },
            '=' => {
                if (steps.items.len == 0 or steps.items[steps.items.len - 1] != .line) return error.MissingInput;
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

fn directive(content: []const u8) error{InvalidLine}!Step {
    var fields = std.mem.tokenizeScalar(u8, content, ' ');
    const name = fields.next() orelse return error.InvalidLine;
    const value = fields.next();
    if (fields.next() != null) return error.InvalidLine;
    if (value) |digits| {
        const number = std.fmt.parseInt(u16, digits, 10) catch return error.InvalidLine;
        if (std.mem.eql(u8, name, "FREE")) return .{ .free = number };
        if (std.mem.eql(u8, name, "LEFT")) return .{ .left = number };
    } else {
        if (std.mem.eql(u8, name, "MARK")) return .mark;
        if (std.mem.eql(u8, name, "SAME")) return .same;
        if (std.mem.eql(u8, name, "EMPTY")) return .empty;
    }
    return error.InvalidLine;
}

fn finishStep(arena: std.mem.Allocator, steps: *std.ArrayList(Step), output: *?std.ArrayList(u8)) ParseError!void {
    if (output.*) |*text| {
        if (text.items.len > output_max) return error.OutputTooLong;
        steps.items[steps.items.len - 1].line.output = try text.toOwnedSlice(arena);
    }
    output.* = null;
}

fn finishCase(arena: std.mem.Allocator, id: []const u8, steps: *std.ArrayList(Step), responds: bool) ParseError!Case {
    if (steps.items.len == 0) return error.EmptyCase;
    return .{ .id = id, .steps = try steps.toOwnedSlice(arena), .responds = responds };
}

/// 実行できない理由になる語や機能。なければ null。
fn obstacle(arena: std.mem.Allocator, case: Case, words: []const core.Word) error{OutOfMemory}!?[]const u8 {
    if (case.responds) return "INPUT への応答";
    var defined: std.ArrayList([]const u8) = .empty;
    try defined.append(arena, "ZP");
    var defining = false;
    var radix: u8 = 10;
    for (case.steps) |step| {
        if (step != .line) continue;
        var naming = false;
        var tokens = std.mem.tokenizeScalar(u8, step.line.input, ' ');
        while (tokens.next()) |token| {
            if (naming) {
                try defined.append(arena, token);
                naming = false;
                continue;
            }
            if (contains(defined.items, token)) continue;
            if (!isWord(token, words)) {
                if (isNumber(token, radix)) continue;
                const message = try std.fmt.allocPrint(arena, "\r{s}  ?", .{token});
                if (!std.mem.endsWith(u8, step.line.output, message)) return token;
                break; // 行の残りは捨てられる
            }
            // 定義の中の : は組み込まれ、名前を取らない
            naming = !defining and std.mem.eql(u8, token, ":");
            if (naming) defining = true;
            if (std.mem.eql(u8, token, ";")) defining = false;
            // 基数を変える語は、対話で実行したときだけ追う
            if (!defining) {
                if (std.mem.eql(u8, token, "HEX")) radix = 16;
                if (std.mem.eql(u8, token, "DEC")) radix = 10;
                if (std.mem.eql(u8, token, "OCT")) radix = 8;
            }
        }
    }
    return null;
}

fn contains(names: []const []const u8, name: []const u8) bool {
    for (names) |item| if (std.mem.eql(u8, item, name)) return true;
    return false;
}

fn isWord(token: []const u8, words: []const core.Word) bool {
    for (words) |word| if (std.mem.eql(u8, word.name, token)) return true;
    return false;
}

fn isNumber(token: []const u8, radix: u8) bool {
    const digits = if (token[0] == '-') token[1..] else token;
    if (digits.len == 0) return false;
    for (digits) |char| {
        const value = std.fmt.charToDigit(char, radix) catch return false;
        if (std.ascii.isLower(char) or value >= radix) return false;
    }
    return true;
}

fn appendCase(gpa: std.mem.Allocator, out: *std.ArrayList(u8), case: Case, preamble: bool) !void {
    try out.append(gpa, 2);
    try out.appendSlice(gpa, case.id);
    try out.append(gpa, 0);
    if (preamble) try out.append(gpa, 8);
    for (case.steps) |step| switch (step) {
        .line => |line| {
            try out.appendSlice(gpa, &.{ 3, @intCast(line.input.len) });
            try out.appendSlice(gpa, line.input);
            try out.append(gpa, @intCast(line.output.len));
            try out.appendSlice(gpa, line.output);
        },
        .free => |count| try appendCount(gpa, out, 4, count),
        .left => |count| try appendCount(gpa, out, 5, count),
        .mark => try out.append(gpa, 6),
        .same => try out.append(gpa, 7),
        .empty => try out.append(gpa, 9),
    };
}

fn appendCount(gpa: std.mem.Allocator, out: *std.ArrayList(u8), kind: u8, count: u16) !void {
    try out.appendSlice(gpa, &.{ kind, @truncate(count), @intCast(count >> 8) });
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
        const cases = parse(arena, text, all, &line_number) catch |err| {
            std.debug.print("{s}:{d}: {t}\n", .{ args[i + 1], line_number, err });
            return err;
        };
        var selected: std.ArrayList(u8) = .empty;
        var details: std.ArrayList(u8) = .empty;
        var count: u16 = 0;
        for (cases) |case| {
            if (if (all) null else try obstacle(arena, case, &core.words)) |reason| {
                try details.print(arena, "  対象外  {s}（{s}）\n", .{ case.id, reason });
                continue;
            }
            try details.print(arena, "  実行    {s}\n", .{case.id});
            try appendCase(arena, &selected, case, !all);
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
    try report.print(arena, "データ: {d} バイト\n", .{data.items.len});
    try cwd.writeFile(io, .{ .sub_path = args[1], .data = data.items });
    try cwd.writeFile(io, .{ .sub_path = args[2], .data = report.items });
}

const testing = std.testing;

fn parseForTest(arena: *std.heap.ArenaAllocator, text: []const u8) ParseError![]const Case {
    var line_number: usize = 0;
    return parse(arena.allocator(), text, true, &line_number);
}

test "入力と、続いた出力行を読む" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const cases = try parseForTest(&arena, "# 注釈\r\n@ A-01 x\r\n> 1 .\r\n= 1\r\n> 2\r\n\r\n> CR 3 . CR\r\n=\r\n= 3\r\n=\r\n@ B\r\n>\r\n>  4 \r\n");
    try testing.expectEqual(2, cases.len);
    try testing.expectEqualStrings("A-01 x", cases[0].id);
    try testing.expectEqual(3, cases[0].steps.len);
    try testing.expectEqualStrings("1", cases[0].steps[0].line.output);
    try testing.expectEqualStrings("", cases[0].steps[1].line.output);
    try testing.expectEqualStrings("\r3\r", cases[0].steps[2].line.output);
    try testing.expectEqualStrings("", cases[1].steps[0].line.input);
    try testing.expectEqualStrings(" 4 ", cases[1].steps[1].line.input);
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

test "辞書を調べる行を読む" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    const cases = try parseForTest(&arena, "@ A\n! FREE 300\n! MARK\n> 1 .\n= 1\n! SAME\n! LEFT 0\n! EMPTY\n");
    try testing.expectEqualDeep(@as([]const Step, &.{
        .{ .free = 300 }, .mark, .{ .line = .{ .input = "1 .", .output = "1" } }, .same, .{ .left = 0 }, .empty,
    }), cases[0].steps);
    for ([_][]const u8{ "!", "! FREE", "! FREE x", "! MARK 1", "! EMPTY 1", "! OTHER", "! LEFT 1 2" }) |line| {
        try testing.expectError(error.InvalidLine, parseForTest(&arena, try std.mem.concat(arena.allocator(), u8, &.{ "@ A\n", line, "\n" })));
    }
    try testing.expectError(error.MissingInput, parseForTest(&arena, "@ A\n! MARK\n= 1\n"));
    var line_number: usize = 0;
    try testing.expectError(error.InvalidLine, parse(arena.allocator(), "@ A\n! MARK\n", false, &line_number));
    try testing.expectEqual(2, line_number);
}

fn expectObstacle(arena: *std.heap.ArenaAllocator, expected: ?[]const u8, text: []const u8) !void {
    const words = [_]core.Word{
        .{ .name = "+", .xt = "a" },   .{ .name = ".", .xt = "b" },   .{ .name = ":", .xt = "c" },   .{ .name = ";", .xt = "d" },
        .{ .name = "HEX", .xt = "e" }, .{ .name = "DEC", .xt = "f" }, .{ .name = "OCT", .xt = "g" },
    };
    const cases = try parseForTest(arena, text);
    const actual = try obstacle(arena.allocator(), cases[0], &words);
    if (expected) |reason| try testing.expectEqualStrings(reason, actual.?) else try testing.expectEqual(null, actual);
}

test "ない語を使うケースを対象外にする" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try expectObstacle(&arena, null, "@ A\n> 1 -2 + .\n");
    try expectObstacle(&arena, "*", "@ A\n> 1 2 *\n");
    try expectObstacle(&arena, "INPUT への応答", "@ A\n> 1\n< 2\n");
    try expectObstacle(&arena, "-", "@ A\n> -\n");
    try expectObstacle(&arena, "{A}", "@ A\n> {A} .\n");
    try expectObstacle(&arena, "FF", "@ A\n> FF .\n");
    try expectObstacle(&arena, "ff", "@ A\n> HEX ff .\n");
    try expectObstacle(&arena, "8", "@ A\n> OCT 17 8 .\n");
    try expectObstacle(&arena, "FF", "@ A\n> HEX FF DEC FF .\n");
    try expectObstacle(&arena, "FF", "@ A\n> : ZX HEX ; FF .\n");
    try expectObstacle(&arena, null, "@ A\n> HEX -FF DEC . OCT 17 .\n");
}

test "ケースの中で定義した名前と ZP は使える" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try expectObstacle(&arena, null, "@ A\n> : ZX 1 ; ZX ZP\n> : ZY ZX + ;\n> ZY\n");
    try expectObstacle(&arena, "ZX", "@ A\n> ZX\n> : ZX 1 ;\n");
    try expectObstacle(&arena, "ZB", "@ A\n> 1 ZB\n");
    try expectObstacle(&arena, null, "@ A\n> : ZX : ; : ZY ;\n> ZX\n");
    try expectObstacle(&arena, "ZY", "@ A\n> : ZX : ZY ;\n");
}

test "未定義と表示されることを期待する語は使える" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    defer arena.deinit();
    try expectObstacle(&arena, null, "@ A\n> zx * .\n=\n= zx  ?\n");
    try expectObstacle(&arena, "zy", "@ A\n> zy\n=\n= zx  ?\n");
}

test "ケースを対象機用の並びにする" {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(testing.allocator);
    const case: Case = .{ .id = "A", .responds = false, .steps = &.{
        .{ .line = .{ .input = "1 .", .output = "1" } }, .{ .free = 300 }, .{ .left = 2 }, .mark, .same, .empty,
    } };
    const steps = "\x03\x031 .\x011\x04\x2C\x01\x05\x02\x00\x06\x07\x09";
    try appendCase(testing.allocator, &out, case, false);
    try testing.expectEqualSlices(u8, "\x02A\x00" ++ steps, out.items);
    out.clearRetainingCapacity();
    try appendCase(testing.allocator, &out, case, true);
    try testing.expectEqualSlices(u8, "\x02A\x00\x08" ++ steps, out.items);
}
