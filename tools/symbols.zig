// SPDX-License-Identifier: MIT
//! SjASMPlus の --sym が出すシンボル表を読む。
const std = @import("std");

/// `名前: EQU 0x0000C000` の行から値を取る。
pub fn find(text: []const u8, name: []const u8) error{MissingSymbol}!u32 {
    var lines = std.mem.tokenizeAny(u8, text, "\r\n");
    while (lines.next()) |line| {
        var fields = std.mem.tokenizeAny(u8, line, ": \t");
        const label = fields.next() orelse continue;
        if (!std.mem.eql(u8, label, name)) continue;
        const equ = fields.next() orelse continue;
        if (!std.ascii.eqlIgnoreCase(equ, "EQU")) continue;
        const value = fields.next() orelse continue;
        return std.fmt.parseInt(u32, value, 0) catch continue;
    }
    return error.MissingSymbol;
}

test "名前が完全に一致する行だけを読む" {
    const text = "cold.halted: EQU 0x0000C010\r\ncold: EQU 0x0000C000\r\n";
    try std.testing.expectEqual(0xC000, try find(text, "cold"));
    try std.testing.expectEqual(0xC010, try find(text, "cold.halted"));
    try std.testing.expectError(error.MissingSymbol, find(text, "col"));
}
