; SPDX-License-Identifier: MIT
; Forth Octo PC-8001mkIISR 版の起動イメージ。

        INCLUDE "memory.inc"

        ORG RESIDENT_BASE

image_start:
; モニターの G で実行を始める番地。割り込みは禁止したままにする。
cold:
        di
        ld bc, boot_thread
        jp forth_start

boot_thread:    DW xt_boot
xt_boot:        DW code_boot                    ; 戻らない
code_boot:
        call con_init
        ld hl, boot_message
        call put_text

; 文字入出力の試験。1行読み、改行して [ ] で囲んで表示する。
echo_loop:
        ld hl, line_buffer
        ld b, LINE_SIZE
        call con_getline
        ld c, a
        ld a, 13
        call con_emit
        ld a, '['
        call con_emit
        ld a, c
        or a
        jr z, .close
        ld b, a
.char:
        ld a, (hl)
        inc hl
        call con_emit
        djnz .char
.close:
        ld hl, close_text
        call put_text
        jr echo_loop

; HL の0終端文字列を出力する。
put_text:
        ld a, (hl)
        or a
        ret z
        inc hl
        call con_emit
        jr put_text

boot_message:   DB "FORTH OCTO PC-8001MKIISR", 13, 0
close_text:     DB "]", 13, 0

        INCLUDE "console.asm"
        INCLUDE "../../cpu/z80/kernel.asm"

LINE_SIZE       EQU 160
line_buffer:    DS LINE_SIZE
image_end:

        ASSERT cold >= RESIDENT_BASE && cold < OCTO_LIMIT
        ASSERT image_end <= DSTACK_LIMIT
