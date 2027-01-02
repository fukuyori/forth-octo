; SPDX-License-Identifier: MIT
; Forth Octo PC-8001mkIISR 版の起動イメージ。

        INCLUDE "memory.inc"
        INCLUDE "nonresident.asm"

; 常駐部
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

; スタックと重ならないことは tools/cmt.zig が調べる。
image_end:

        ASSERT cold == RESIDENT_BASE && image_end <= DSTACK_LIMIT
