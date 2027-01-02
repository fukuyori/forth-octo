; SPDX-License-Identifier: MIT
; 内部インタープリターとスタック語の試験イメージ。製品のイメージには含めない。

        INCLUDE "../../platform/pc8001mkiisr/memory.inc"

PATTERN_LOW     EQU OCTO_BASE
PATTERN_LOW_END EQU RESIDENT_BASE
PATTERN_HIGH    EQU image_end
image_start     EQU RESIDENT_BASE               ; 初期辞書を付けない
DICT_LIMIT      EQU RESIDENT_BASE

        ORG RESIDENT_BASE

        INCLUDE "testlib.inc"

; 試験用の機械語の語

; ( -- ) 文字出力とキーの走査を呼ぶ。スタックが満杯でも使える
xt_console:     DW code_console
code_console:
        ld a, '*'
        call con_emit
        ld a, 13
        call con_emit
        call con_poll
        jp next

; ( -- ) 1行の入力を待ち、文字数と先頭の2文字を出力として記録する
xt_getline:     DW code_getline
code_getline:
        ld hl, key_text
.prompt:
        ld a, (hl)
        inc hl
        or a
        jr z, .read
        call con_emit
        jr .prompt
.read:
        push bc
        ld hl, input
        ld b, INPUT_SIZE
        call con_getline
        pop bc
        ld hl, (log_ptr)
        ld (hl), a
        inc hl
        ld (hl), 0
        inc hl
        ld de, (input)
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        ld (log_ptr), hl
        jp next

; ( -- ) nest_left を減らし、0になったら呼出し元の定義を終わる
xt_count_down:  DW code_count_down
code_count_down:
        ld hl, nest_left
        dec (hl)
        jp nz, next
        jp code_exit

        INCLUDE "../../platform/pc8001mkiisr/console.asm"
        INCLUDE "../../cpu/z80/kernel.asm"

; 試験用のコロン定義

zp:             DW do_colon, xt_out, xt_exit                            ; : ZP . CR ;
zr:             DW do_colon, xt_to_r, zp, xt_r_from, zp, xt_exit        ; : ZR >R ZP R> ZP ;
empty:          DW do_colon, xt_exit
double:         DW do_colon, xt_dup, xt_plus, xt_exit
four_times:     DW do_colon, double, double, xt_exit
; 戻りスタックに値を残したまま、別の定義を呼ぶ
add_under:      DW do_colon, xt_to_r, double, xt_r_from, xt_plus, xt_exit
; 戻りスタックが満杯になるまで自分を呼び、戻るときに1ずつ加える
nest:           DW do_colon, xt_count_down, nest, xt_lit, 1, xt_plus, xt_exit

; コードフィールドのセルと、スレッドのセルがページの境界をまたぐ配置。空きが少なくなるように、
; ほかのデータの間に分けて置く（split_colon、t_split、t_split_lit、split_code、page_colon）
        TO_PAGE_END 1
split_colon:    DW do_colon, double, xt_exit
        ASSERT low split_colon == $FF
; スレッド

t_empty:        DW xt_end
t_lit:          DW xt_lit, 0, xt_lit, 1, xt_lit, $00FF, xt_lit, $FF00, xt_lit, $7FFF, xt_lit, $8000, xt_lit, $FFFF, xt_end
t_drop:         DW xt_lit, 901, xt_lit, 1, xt_drop, zp, xt_end
t_dup:          DW xt_lit, 901, xt_lit, 5, xt_dup, zp, zp, zp, xt_end
t_swap:         DW xt_lit, 901, xt_lit, 1, xt_lit, 2, xt_swap, zp, zp, zp, xt_end
t_over:         DW xt_lit, 901, xt_lit, 1, xt_lit, 2, xt_over, zp, zp, zp, zp, xt_end
t_rot:          DW xt_lit, 901, xt_lit, 1, xt_lit, 2, xt_lit, 3, xt_rot, zp, zp, zp, zp, xt_end
t_to_r:         DW xt_lit, 901, xt_lit, 1, xt_lit, 2, zr, zp, xt_end
        TO_PAGE_END 11
t_split:        DW xt_lit, 901, xt_lit, $1234, split_colon, split_code, xt_lit, $ABCD, xt_end
        ASSERT low (t_split + 10) == $FF
; 上位と下位のバイトが違う値で、残る値を直接調べる
t_drop_v:       DW xt_lit, 901, xt_lit, $8001, xt_lit, $7FFE, xt_drop, xt_end
t_dup_v:        DW xt_lit, 901, xt_lit, $8001, xt_dup, xt_end
t_swap_v:       DW xt_lit, 901, xt_lit, $8001, xt_lit, $7FFE, xt_swap, xt_end
t_over_v:       DW xt_lit, 901, xt_lit, $8001, xt_lit, $7FFE, xt_over, xt_end
t_rot_v:        DW xt_lit, 901, xt_lit, $8001, xt_lit, $7FFE, xt_lit, $1234, xt_rot, xt_end
t_rot_3:        DW xt_lit, 901, xt_lit, 1, xt_lit, 2, xt_lit, 3, xt_rot, xt_rot, xt_rot, xt_end
t_r_order:      DW xt_lit, 901, xt_lit, $8001, xt_lit, $7FFE, xt_to_r, xt_to_r, xt_r_from, xt_r_from, xt_end
t_empty_after:  DW xt_lit, 1, xt_drop, xt_lit, 2, xt_to_r, xt_r_from, xt_drop, xt_end

        MACRO ADD_THREAD a, b
        DW xt_lit, 901, xt_lit, a, xt_lit, b, xt_plus, xt_end
        ENDM
t_add_1_2:      ADD_THREAD 1, 2
t_add_2_3:      ADD_THREAD 2, 3
t_add_zero:     ADD_THREAD 0, 0
t_add_wrap:     ADD_THREAD 65535, 1
t_add_sign:     ADD_THREAD 32767, 1
t_add_carry:    ADD_THREAD $00FF, 1
t_add_minus:    ADD_THREAD $FFFF, $FFFF
t_add_min:      ADD_THREAD $8000, $8000
t_add_mixed:    ADD_THREAD $FFFE, 5

t_colon_empty:  DW xt_lit, 901, empty, xt_end
t_nested:       DW xt_lit, 901, xt_lit, 3, four_times, xt_end
t_page_colon:   DW xt_lit, 901, xt_lit, $1234, page_colon, xt_end
t_add_under:    DW xt_lit, 901, xt_lit, 5, xt_lit, 7, add_under, xt_end
        TO_PAGE_END 3
t_split_lit:    DW xt_lit
split_operand:  DW $ABCD, xt_end
        ASSERT low split_operand == $FF
; 最外側のスレッドは戻りスタックを使わない。DSTACK_CELLS 個を積んだ後、
; RSTACK_CELLS 個を移して戻す
t_full:         DW xt_lit, 901, xt_drop, xt_fill, xt_lit, 128
        DUP RSTACK_CELLS - 1
        DW xt_to_r
        EDUP
        DW xt_dup, xt_to_r, xt_r_from, xt_drop
        DUP RSTACK_CELLS - 1
        DW xt_r_from
        EDUP
        DW xt_end
t_nest_full:    DW xt_lit, 0, nest, xt_end
t_console:      DW xt_lit, 901, xt_console, xt_lit, 902, xt_end
t_console_full: DW xt_fill, xt_lit, 128, xt_console, xt_getline, xt_end

cases:
        DB "INIT", 0
        DW t_empty
        DB 0, 0
        DB "LIT", 0
        DW t_lit
        DB 0, 7
        DW $FFFF, $8000, $7FFF, $FF00, $00FF, 1, 0
        DB "C01-01", 0
        DW t_drop
        DB 1
        DW 901
        DB 0
        DB "C01-02", 0
        DW t_dup
        DB 3
        DW 5, 5, 901
        DB 0
        DB "C01-03", 0
        DW t_swap
        DB 3
        DW 1, 2, 901
        DB 0
        DB "C01-04", 0
        DW t_over
        DB 4
        DW 1, 2, 1, 901
        DB 0
        DB "C01-05", 0
        DW t_rot
        DB 4
        DW 1, 3, 2, 901
        DB 0
        DB "C01-06", 0
        DW t_to_r
        DB 3
        DW 1, 2, 901
        DB 0
        DB "DROP", 0
        DW t_drop_v
        DB 0, 2
        DW $8001, 901
        DB "DUP", 0
        DW t_dup_v
        DB 0, 3
        DW $8001, $8001, 901
        DB "SWAP", 0
        DW t_swap_v
        DB 0, 3
        DW $8001, $7FFE, 901
        DB "OVER", 0
        DW t_over_v
        DB 0, 4
        DW $8001, $7FFE, $8001, 901
        DB "ROT", 0
        DW t_rot_v
        DB 0, 4
        DW $8001, $1234, $7FFE, 901
        DB "ROT-3", 0
        DW t_rot_3
        DB 0, 4
        DW 3, 2, 1, 901
        DB "R-ORDER", 0
        DW t_r_order
        DB 0, 3
        DW $7FFE, $8001, 901
        DB "TO-EMPTY", 0
        DW t_empty_after
        DB 0, 0

        MACRO ADD_CASE name, thread, sum
        DB name, 0
        DW thread
        DB 0, 2
        DW sum, 901
        ENDM
        ADD_CASE "ADD-1-2", t_add_1_2, 3
        ADD_CASE "ADD-2-3", t_add_2_3, 5
        ADD_CASE "ADD-ZERO", t_add_zero, 0
        ADD_CASE "ADD-WRAP", t_add_wrap, 0
        ADD_CASE "ADD-SIGN", t_add_sign, $8000
        ADD_CASE "ADD-CARRY", t_add_carry, $0100
        ADD_CASE "ADD-MINUS", t_add_minus, $FFFE
        ADD_CASE "ADD-MIN", t_add_min, 0
        ADD_CASE "ADD-MIXED", t_add_mixed, 3

        DB "COLON-EMPTY", 0
        DW t_colon_empty
        DB 0, 1
        DW 901
        DB "NESTED", 0
        DW t_nested
        DB 0, 2
        DW 12, 901
        DB "ADD-UNDER", 0
        DW t_add_under
        DB 0, 2
        DW 17, 901
        DB "SPLIT", 0
        DW t_split
        DB 0, 4
        DW $ABCD, $2468, $2468, 901
        DB "PAGE-COLON", 0
        DW t_page_colon
        DB 0, 2
        DW $2468, 901
        DB "SPLIT-LIT", 0
        DW t_split_lit
        DB 0, 1
        DW $ABCD
        DB "FULL", 0
        DW t_full
        DB 0
        DB FULL_STACK
        DB "NEST-FULL", 0
        DW t_nest_full
        DB 0, 1
        DW RSTACK_CELLS - 1
        DB "CONSOLE", 0
        DW t_console
        DB 0, 2
        DW 902, 901
        DB "CONSOLE-FULL", 0                    ; 利用者役が AB と入力する
        DW t_console_full
        DB 2
        DW 2, $4241
        DB FULL_STACK
        DB 0
        TO_PAGE_END 1
split_code:     DW code_dup
        ASSERT low split_code == $FF

CASE_TOTAL      EQU 35

key_text:       DB "INPUT?", 13, 0
pass_text:      DB "KERNEL TEST PASSED", 13, 0
fail_text:      DB "KERNEL TEST FAILED", 13, 0
nest_left:      DB RSTACK_CELLS
INPUT_SIZE      EQU 8
input:          DS INPUT_SIZE

        TO_PAGE_END 2
page_colon:     DW do_colon, double, xt_exit
        ASSERT low page_colon == $FE
image_end:

        ASSERT image_end < DSTACK_LIMIT
        ASSERT DSTACK_CELLS == 128 && RSTACK_CELLS == 128 ; 満杯のケースが前提とする値
