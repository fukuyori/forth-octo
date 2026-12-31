// SPDX-License-Identifier: MIT
//! 初期辞書に登録する、利用者向けの語の一覧。並びの後ろの語ほど先に検索される。
//! xt は各CPUのカーネルで共通に使うラベル。内部の語（xt_lit、xt_exit など）は載せない。

pub const Word = struct {
    name: []const u8,
    xt: []const u8,
    immediate: bool = false,
};

pub const words = [_]Word{
    .{ .name = "DROP", .xt = "xt_drop" },
    .{ .name = "DUP", .xt = "xt_dup" },
    .{ .name = "SWAP", .xt = "xt_swap" },
    .{ .name = "OVER", .xt = "xt_over" },
    .{ .name = "ROT", .xt = "xt_rot" },
    .{ .name = ">R", .xt = "xt_to_r" },
    .{ .name = "R>", .xt = "xt_r_from" },
    .{ .name = "+", .xt = "xt_plus" },
};
