; SPDX-License-Identifier: MIT
; 描画の語を試験するイメージ。試験の仕組みは compat.asm と同じで、描画を実際に行う。
; 試験データの群（build.zig）ごとに同じイメージを作り、graphics、helpers の名前で配置する。

        DEFINE GRAPHICS
        INCLUDE "compat.asm"
