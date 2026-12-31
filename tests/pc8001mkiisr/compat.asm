; SPDX-License-Identifier: MIT
; 試験ファイル（tests/compat、tests/core）を実行し、出力を照合する試験イメージ。
; 対話ループの文字入出力を差し替え、入力を試験データから与えて、出力を1文字ずつ比べる。
; ケースごとに forth_cold から始める。データは tools/compat.zig が作る。

        INCLUDE "../../platform/pc8001mkiisr/memory.inc"

PATTERN_LOW     EQU DICT_BASE
PATTERN_HIGH    EQU dict_initial + 1024         ; 初期辞書の分を空ける

        ORG RESIDENT_BASE

image_start:
cold:
        di
        ld sp, DSTACK_TOP
        call screen.con_init
        ld hl, PATTERN_LOW
        ld bc, RESIDENT_BASE - PATTERN_LOW
        call fill_pattern
        ld hl, PATTERN_HIGH
        ld bc, DSTACK_LIMIT - PATTERN_HIGH
        call fill_pattern
        ld hl, cases + 2
        ld (case_ptr), hl

next_case:
        ld sp, DSTACK_TOP
        ld hl, (case_ptr)
        ld a, (hl)
        inc hl
        or a
        jr z, finish
        dec a
        jr nz, .case
        call show_text                          ; 表題
        ld (case_ptr), hl
        jr next_case
.case:
        ld (case_name), hl
.name:
        ld a, (hl)
        inc hl
        or a
        jr nz, .name
        ld (case_ptr), hl
        ld (case_bad), a
        ld (checking), a                        ; 起動時の表示は照合しない
        jp forth_cold

finish:
        ld hl, PATTERN_LOW
        ld bc, RESIDENT_BASE - PATTERN_LOW
        call check_pattern
        jr nz, .memory
        ld hl, PATTERN_HIGH
        ld bc, DSTACK_LIMIT - PATTERN_HIGH
        call check_pattern
        jr z, .count
.memory:
        ld hl, memory_text
        call show_text
        jr .failed
.count:
        ld hl, (cases)
        ld de, (passed)
        or a
        sbc hl, de
        ld hl, pass_text
        jr z, .result
.failed:
        ld hl, fail_text
.result:
        call show_text
.halt:
        jr .halt

; 対話ループから見える文字入出力

con_init:
        ret

con_emit:
        push hl
        push af
        ld a, (checking)
        or a
        jr z, .done
        ld hl, (expect_left)
        ld a, h
        or l
        jr z, .bad                              ; 期待より長い
        dec hl
        ld (expect_left), hl
        ld hl, (expect_ptr)
        pop af
        push af
        cp (hl)
        inc hl
        ld (expect_ptr), hl
        jr z, .done
.bad:
        ld a, 1
        ld (case_bad), a
.done:
        pop af
        pop hl
        ret

; 前の行の出力が終わったことを調べ、次の行を渡す。ケースの終わりなら結果を数える。
con_getline:
        push bc
        push de
        push hl
        ld a, (checking)
        or a
        jr z, .started
        ld hl, (expect_left)
        ld a, h
        or l
        jr z, .started
        ld a, 1                                 ; 期待より短い
        ld (case_bad), a
.started:
        ld hl, (case_ptr)
        ld a, (hl)
        cp 3
        jr nz, .case_end
        pop de                                  ; DE＝行の領域
        push de
        push de
        ld a, '7'                               ; 行の後ろを読む誤りが結果に出るようにする
.junk:
        ld (de), a
        inc de
        djnz .junk
        pop de
        inc hl
        ld c, (hl)
        inc hl
        ld a, c
        or a
        jr z, .copied
        ldir
.copied:
        ld c, (hl)
        inc hl
        ld b, (hl)
        inc hl
        ld (expect_ptr), hl
        ld (expect_left), bc
        add hl, bc
        ld (case_ptr), hl
        ld l, a
        ld a, 1
        ld (checking), a
        ld a, l
        pop hl
        pop de
        pop bc
        ret
.case_end:
        ld a, (case_bad)
        or a
        jr nz, .failed
        ld hl, passed
        inc (hl)
        jp nz, next_case
        inc hl
        inc (hl)
        jp next_case
.failed:
        ld hl, ng_text
        call show_text
        ld hl, (case_name)
        call show_text
        ld a, 13
        call screen.con_emit
        jp next_case

; HL の0で終わる文字列を画面に表示し、HL を0の次へ進める。
show_text:
        ld a, (hl)
        inc hl
        or a
        ret z
        call screen.con_emit
        jr show_text

boot_message:   DB "BOOT", 13, 0
ng_text:        DB "NG ", 0
memory_text:    DB "NG MEMORY", 13, 0
pass_text:      DB "COMPAT TEST PASSED", 13, 0
fail_text:      DB "COMPAT TEST FAILED", 13, 0

case_ptr:       DW 0
case_name:      DW 0
expect_ptr:     DW 0
expect_left:    DW 0
passed:         DW 0
checking:       DB 0
case_bad:       DB 0

        INCLUDE "pattern.inc"
        MODULE screen
        INCLUDE "../../platform/pc8001mkiisr/console.asm"
        ENDMODULE
        INCLUDE "../../cpu/z80/kernel.asm"
        INCLUDE "../../cpu/z80/dictionary.asm"
        INCLUDE "../../cpu/z80/number.asm"
        INCLUDE "../../cpu/z80/interpreter.asm"

cases:
        INCBIN "cases.bin"

dict_initial:                                   ; 初期辞書が付く。以後に何も置かない
        ASSERT PATTERN_HIGH < DSTACK_LIMIT
