; SPDX-License-Identifier: MIT
; 起動と対話ループ。1行を読み、空白で区切った語を順に実行する。
;
; platform で定義するもの
;   con_init、con_emit、con_getline  文字入出力。レジスタの約束は console.asm に記す
;   boot_message                     起動時に表示する、0で終わる文字列
;
; 語の実行中は、データスタックに利用者の値だけを置く。行の読取り位置は変数に持つ。

LINE_SIZE       EQU 160

; 画面、辞書、基数、両スタックを初期状態にして対話を始める。
forth_cold:
        ld sp, DSTACK_TOP
        call con_init
        call dict_reset
        ld hl, 10
        ld (base), hl
        ld hl, boot_message
        call put_text

; 両スタックを空にして、次の行から対話を続ける。
forth_abort:
        ld bc, quit_thread
        jp forth_start

quit_thread:    DW xt_quit
xt_quit:        DW next_line                    ; 戻らない

next_line:
        ld hl, line_buffer
        ld b, LINE_SIZE
        call con_getline                        ; RETURN は反響しないので、出力が入力に続く
        ld (line_next), hl
        ld (line_left), a
next_word:
        call parse_word
        jr z, .line_end
        ld (word_start), de
        ld (word_length), a
        call dict_find
        jr z, .number
        inc hl
        inc hl
        ld e, (hl)                              ; DE＝xt
        inc hl
        ld d, (hl)
        inc hl
        ld a, (hl)                              ; 必要な個数を調べてから実行する
        and DICT_NEEDS_MASK
        ld c, a
        ld b, 0
        DUP DICT_NEEDS_SHIFT - 1                ; BC＝必要なバイト数
        srl c
        EDUP
        ld hl, DSTACK_TOP
        or a
        sbc hl, sp
        sbc hl, bc
        jr c, underflow
        ex de, hl
        ld bc, resume_thread
        jp run_xt
.number:
        ld a, (word_length)
        call parse_number
        jr c, undefined
        push hl
        jr next_word
.line_end:
        ld hl, ok_text
        call put_text
        jr next_line

resume_thread:  DW xt_resume
xt_resume:      DW code_resume

; 語の実行後に、どちらかのスタックが空より下がっていないか調べる。
code_resume:
        ld hl, DSTACK_TOP
        or a
        sbc hl, sp
        jr c, underflow
        push ix
        pop de
        ld hl, RSTACK_TOP
        or a
        sbc hl, de
        jp nc, next_word

underflow:
        ld sp, DSTACK_TOP
        ld hl, underflow_text
        jr abort_message

; 辞書になく、数でもない語。語名を示し、行の残りを捨てる。
undefined:
        ld a, 13
        call con_emit
        ld hl, (word_start)
        ld a, (word_length)
        ld b, a
.char:
        ld a, (hl)
        inc hl
        call con_emit
        djnz .char
        ld hl, undefined_text
abort_message:
        call put_text
        ld hl, ok_text
        call put_text
        jp forth_abort

; 行の次の語を取り出す。DE に番地、A に長さを返し、Z=0。語がなければ A=0、Z=1。
; BC、HL を壊す。
parse_word:
        ld hl, (line_next)
        ld a, (line_left)
        ld b, a
        inc b
        jr .check
.skip:
        ld a, (hl)
        cp ' '
        jr nz, .found
        inc hl
.check:
        djnz .skip
        xor a
        ld (line_left), a
        ret
.found:
        ld d, h
        ld e, l
        ld c, 0
.scan:
        inc hl
        inc c
        dec b
        jr z, .end
        ld a, (hl)
        cp ' '
        jr nz, .scan
.end:
        ld (line_next), hl
        ld a, b
        ld (line_left), a
        ld a, c
        or a
        ret

; HL の0で終わる文字列を出力する。AF、HL を壊す。
put_text:
        ld a, (hl)
        or a
        ret z
        inc hl
        call con_emit
        jr put_text

; CR ( -- ) 改行する
xt_cr:          DW code_cr
code_cr:
        ld a, 13
        call con_emit
        jp next

ok_text:        DB "  OK", 13, 0
undefined_text: DB "  ?", 0
underflow_text: DB " STACK UNDER FLOW ! ", 0

line_next:      DW 0                            ; 次に読む文字の番地
line_left:      DB 0                            ; 残りの文字数
word_start:     DW 0
word_length:    DB 0
line_buffer:    DS LINE_SIZE
