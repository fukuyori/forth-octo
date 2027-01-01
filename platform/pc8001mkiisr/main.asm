; SPDX-License-Identifier: MIT
; Forth Octo PC-8001mkIISR 版の起動イメージ。

        INCLUDE "memory.inc"

        ORG RESIDENT_BASE

image_start:
        INCLUDE "interrupt.asm"                 ; 先頭に、G で実行を始める番地 cold がある

; 何度実行しても同じ初期状態から始まる。
main            EQU forth_cold

boot_message:   DB "FORTH OCTO PC-8001MKIISR", 13, 0

        INCLUDE "console.asm"
        INCLUDE "../../cpu/z80/kernel.asm"
        INCLUDE "../../cpu/z80/dictionary.asm"
        INCLUDE "../../cpu/z80/number.asm"
        INCLUDE "../../cpu/z80/interpreter.asm"
        INCLUDE "graphics.asm"
        INCLUDE "sound.asm"
        INCLUDE "../../cpu/z80/graphics.asm"
        INCLUDE "../../cpu/z80/time.asm"
        INCLUDE "../../cpu/z80/sound.asm"

; tools/dict.zig がこの番地に初期辞書を付け、image_end を決める。以後に何も置かない。
; スタックと重ならないことは、付けた後に tools/cmt.zig が調べる。
dict_initial:

        ASSERT cold >= RESIDENT_BASE && cold < OCTO_LIMIT
