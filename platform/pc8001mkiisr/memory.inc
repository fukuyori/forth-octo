; SPDX-License-Identifier: MIT
; PC-8001mkIISR のメモリ配置。根拠は docs/pc8001mkiisr-toolchain.ja.md の #4362。

OCTO_BASE       EQU $9000       ; 試作で使う領域の先頭
RESIDENT_BASE   EQU $C000       ; VRAM の窓の外。描画中も使える領域の先頭
OCTO_LIMIT      EQU $E000       ; 使う領域の終わり（この番地は含まない）

RSTACK_TOP      EQU OCTO_LIMIT  ; Z80 の SP の初期値
RSTACK_SIZE     EQU 256
RSTACK_LIMIT    EQU RSTACK_TOP - RSTACK_SIZE

TEXT_VRAM       EQU $F3C8       ; N80SR-BASIC 起動時のテキスト画面
TEXT_STRIDE     EQU 120         ; 1行のバイト数（文字80、属性40）
TEXT_CELLS      EQU 80
TEXT_ROWS       EQU 20
TEXT_STEP       EQU 2           ; 40桁表示では1文字おきに置く
