; SPDX-License-Identifier: MIT
; Forth Octo PC-8001mkIISR 版の起動イメージ。

        INCLUDE "memory.inc"

        ORG RESIDENT_BASE

image_start:
; モニターの G で実行を始める番地。割り込みは禁止したままにする。
cold:
        di
        ld sp, RSTACK_TOP
        call text_clear
        ld hl, boot_message
        ld de, TEXT_VRAM
        call text_put
.halted:
        jr .halted

; 文字だけを消し、属性は変えない。
text_clear:
        ld hl, TEXT_VRAM
        ld c, TEXT_ROWS
        ld de, TEXT_STRIDE - TEXT_CELLS
.row:
        ld b, TEXT_CELLS
        xor a
.cell:
        ld (hl), a
        inc hl
        djnz .cell
        add hl, de
        dec c
        jr nz, .row
        ret

; HL の0終端文字列を DE の画面位置に書く。
text_put:
        ld a, (hl)
        or a
        ret z
        ld (de), a
        inc hl
    DUP TEXT_STEP
        inc de
    EDUP
        jr text_put

boot_message:
        DB "FORTH OCTO PC-8001MKIISR", 0
image_end:

        ASSERT cold >= RESIDENT_BASE && cold < OCTO_LIMIT
        ASSERT image_end <= RSTACK_LIMIT
