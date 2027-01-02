// SPDX-License-Identifier: MIT
//! 初期辞書に登録する、利用者向けの語の一覧。並びの後ろの語ほど先に検索される。
//! xt は各CPUのカーネルで共通に使うラベル。内部の語（xt_lit、xt_exit など）は載せない。

pub const Word = struct {
    name: []const u8,
    xt: []const u8,
    /// 実行に必要なデータスタックの個数。対話ループがスタックの不足を調べるのに使う
    needs: u3 = 0,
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
    .{ .name = "FORGET", .xt = "xt_forget" },
    .{ .name = "BASE", .xt = "xt_base" },
    .{ .name = "HEX", .xt = "xt_hex" },
    .{ .name = "DEC", .xt = "xt_dec" },
    .{ .name = "OCT", .xt = "xt_oct" },
    .{ .name = "@", .xt = "xt_fetch", .needs = 1 },
    .{ .name = "!", .xt = "xt_store", .needs = 2 },
    // docs/graphics-sound-api.ja.md の語
    .{ .name = "CAP", .xt = "xt_cap", .needs = 1 },
    .{ .name = "GOPEN", .xt = "xt_gopen" },
    .{ .name = "GEND", .xt = "xt_gend" },
    .{ .name = "GCLR", .xt = "xt_gclr", .needs = 1 },
    .{ .name = "GDOT", .xt = "xt_gdot", .needs = 3 },
    .{ .name = "GLINE", .xt = "xt_gline", .needs = 5 },
    .{ .name = "GBOX", .xt = "xt_gbox", .needs = 5 },
    .{ .name = "SHAPE", .xt = "xt_shape", .needs = 3 },
    .{ .name = "GPUT", .xt = "xt_gput", .needs = 3 },
    .{ .name = "GSHOW", .xt = "xt_gshow" },
    .{ .name = "GGET", .xt = "xt_gget", .needs = 2 },
    .{ .name = "MSEC", .xt = "xt_msec" },
    .{ .name = "KEYS", .xt = "xt_keys" },
    .{ .name = "TONE", .xt = "xt_tone", .needs = 2 },
    .{ .name = "QUIET", .xt = "xt_quiet", .needs = 1 },
    .{ .name = "NOTE", .xt = "xt_note", .needs = 3 },
    .{ .name = "VOL", .xt = "xt_vol", .needs = 2 },
    .{ .name = "NOISE", .xt = "xt_noise", .needs = 1 },
};
