// SPDX-License-Identifier: MIT
//! 初期辞書に登録する、利用者向けの語の一覧。並びの後ろの語ほど先に検索される。
//! xt は各CPUのカーネルで共通に使うラベル。内部の語（xt_lit、xt_exit など）は載せない。

pub const Word = struct {
    name: []const u8,
    xt: []const u8,
    /// 実行に必要なデータスタックの個数。対話ループがスタックの不足を調べるのに使う
    needs: u2 = 0,
    immediate: bool = false,
};

pub const words = [_]Word{
    .{ .name = "DROP", .xt = "xt_drop", .needs = 1 },
    .{ .name = "DUP", .xt = "xt_dup", .needs = 1 },
    .{ .name = "SWAP", .xt = "xt_swap", .needs = 2 },
    .{ .name = "OVER", .xt = "xt_over", .needs = 2 },
    .{ .name = "ROT", .xt = "xt_rot", .needs = 3 },
    .{ .name = ">R", .xt = "xt_to_r", .needs = 1 },
    .{ .name = "R>", .xt = "xt_r_from" },
    .{ .name = "+", .xt = "xt_plus", .needs = 2 },
    .{ .name = "*", .xt = "xt_star", .needs = 2 },
    .{ .name = ".", .xt = "xt_dot", .needs = 1 },
    .{ .name = "CR", .xt = "xt_cr" },
    .{ .name = ":", .xt = "xt_colon" },
    .{ .name = ";", .xt = "xt_semicolon", .immediate = true },
};
