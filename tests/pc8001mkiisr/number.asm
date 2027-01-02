; SPDX-License-Identifier: MIT
; 基数を変えた数の読取りと表示の試験イメージ。製品のイメージには含めない。
; 基数10の対話での動作は tests/core/interpreter.txt で調べる。

        INCLUDE "../../platform/pc8001mkiisr/memory.inc"

PATTERN_LOW     EQU OCTO_BASE
PATTERN_LOW_END EQU RESIDENT_BASE
PATTERN_HIGH    EQU image_end
image_start     EQU RESIDENT_BASE               ; 初期辞書を付けない
DICT_LIMIT      EQU RESIDENT_BASE

        ORG RESIDENT_BASE

        INCLUDE "testlib.inc"

; 表示を画面に出す代わりに、文字を出力として記録できるようにする
con_init        EQU screen.con_init
con_emit:
        push af
        ld a, (capturing)
        or a
        jr nz, .record
        pop af
        jp screen.con_emit
.record:
        pop af
        push hl
        ld hl, (log_ptr)
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ld (log_ptr), hl
        pop hl
        ret

; BC の指すセルを HL に読み、BC を進める。
inline_cell:
        ld a, (bc)
        ld l, a
        inc bc
        ld a, (bc)
        ld h, a
        inc bc
        ret

; ( -- ) 直後のセルの値を基数にする
xt_base:        DW code_base
code_base:
        call inline_cell
        ld (base), hl
        jp next

; ( -- ) 直後のセルが指す文字列を数として読み、値と1を記録する。数でなければ0だけを記録する
xt_parse:       DW code_parse
code_parse:
        call inline_cell
        push bc
        ld a, (hl)
        inc hl
        ex de, hl
        call parse_number
        ex de, hl
        ld hl, (log_ptr)
        jr c, .bad
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        ld a, 1
        jr .flag
.bad:
        xor a
.flag:
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ld (log_ptr), hl
        pop bc
        jp next

; ( -- ) 直後のセルの値を符号なしで表示し、文字を記録する
xt_print:       DW code_print
code_print:
        call inline_cell
        push bc
        ld a, 1
        ld (capturing), a
        call print_unsigned
        xor a
        ld (capturing), a
        pop bc
        jp next

        MODULE screen
        INCLUDE "../../platform/pc8001mkiisr/console.asm"
        ENDMODULE
        INCLUDE "../../cpu/z80/kernel.asm"
        INCLUDE "../../cpu/z80/number.asm"

s_ff:           DB 2, "FF"
s_low_ff:       DB 2, "ff"
s_1g:           DB 2, "1G"
s_7fff:         DB 4, "7FFF"
s_10000:        DB 5, "10000"
s_abcd:         DB 5, "-ABCD"
s_colon:        DB 1, ":"
s_at:           DB 1, "@"
s_slash:        DB 1, "/"
s_1010:         DB 4, "1010"
s_2:            DB 1, "2"
s_ones:         DB 16, "1111111111111111"
s_17:           DB 2, "17"
s_8:            DB 1, "8"
s_z:            DB 1, "Z"
s_zz:           DB 2, "ZZ"
s_low_z:        DB 1, "z"
s_bracket:      DB 1, "["
s_minus:        DB 1, "-"
s_9:            DB 1, "9"
s_a:            DB 1, "A"

t_parse_10:     DW xt_base, 10, xt_parse, s_9, xt_parse, s_a, xt_parse, s_slash, xt_parse, s_colon, xt_parse, s_minus, xt_parse, s_10000, xt_end
t_parse_16:     DW xt_base, 16, xt_parse, s_ff, xt_parse, s_low_ff, xt_parse, s_1g, xt_parse, s_7fff, xt_parse, s_10000, xt_parse, s_abcd, xt_parse, s_colon, xt_parse, s_at, xt_end
t_parse_2:      DW xt_base, 2, xt_parse, s_1010, xt_parse, s_ones, xt_parse, s_2, xt_end
t_parse_8:      DW xt_base, 8, xt_parse, s_17, xt_parse, s_8, xt_end
t_parse_36:     DW xt_base, 36, xt_parse, s_z, xt_parse, s_zz, xt_parse, s_low_z, xt_parse, s_bracket, xt_parse, s_colon, xt_end
t_print_10:     DW xt_base, 10, xt_print, 0, xt_print, 9, xt_print, 10, xt_print, 2560, xt_print, 65535, xt_end
t_print_16:     DW xt_base, 16, xt_print, 0, xt_print, 255, xt_print, 4096, xt_print, 43981, xt_end
t_print_2:      DW xt_base, 2, xt_print, 65535, xt_print, 1, xt_end
t_print_8:      DW xt_base, 8, xt_print, 65535, xt_print, 8, xt_end
t_print_36:     DW xt_base, 36, xt_print, 35, xt_print, 1295, xt_end

cases:
        DB "PARSE-10", 0
        DW t_parse_10
        DB 8
        DW 9, 1, 0, 0, 0, 0, 10000, 1
        DB 0
        DB "PARSE-16", 0
        DW t_parse_16
        DB 12
        DW 255, 1, 0, 0, 32767, 1, 0, 1, 21555, 1, 0, 0
        DB 0
        DB "PARSE-2", 0
        DW t_parse_2
        DB 5
        DW 10, 1, 65535, 1, 0
        DB 0
        DB "PARSE-8", 0
        DW t_parse_8
        DB 3
        DW 15, 1, 0
        DB 0
        DB "PARSE-36", 0
        DW t_parse_36
        DB 7
        DW 35, 1, 1295, 1, 0, 0, 0
        DB 0
        DB "PRINT-10", 0
        DW t_print_10
        DB 13
        DW '0', '9', '1', '0', '2', '5', '6', '0', '6', '5', '5', '3'
        DW '5'
        DB 0
        DB "PRINT-16", 0
        DW t_print_16
        DB 11
        DW '0', 'F', 'F', '1', '0', '0', '0', 'A', 'B', 'C', 'D'
        DB 0
        DB "PRINT-2", 0
        DW t_print_2
        DB 17
        DW '1', '1', '1', '1', '1', '1', '1', '1', '1', '1', '1', '1'
        DW '1', '1', '1', '1', '1'
        DB 0
        DB "PRINT-8", 0
        DW t_print_8
        DB 8
        DW '1', '7', '7', '7', '7', '7', '1', '0'
        DB 0
        DB "PRINT-36", 0
        DW t_print_36
        DB 3
        DW 'Z', 'Z', 'Z'
        DB 0
        DB 0
CASE_TOTAL      EQU 10

pass_text:      DB "NUMBER TEST PASSED", 13, 0
fail_text:      DB "NUMBER TEST FAILED", 13, 0
capturing:      DB 0
image_end:
        ASSERT image_end < DSTACK_LIMIT
