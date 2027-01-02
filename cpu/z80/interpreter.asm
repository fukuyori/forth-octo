; SPDX-License-Identifier: MIT
; 起動と対話ループ。1行を読み、空白で区切った語を順に実行するか、定義に加える。
;
; platform で定義するもの
;   con_init、con_emit、con_getline  文字入出力。レジスタの約束は console.asm に記す
;   io_reset                         描画や発音を止め、文字の画面に戻す。何度呼んでもよい
;   boot_message                     起動時に表示する、0で終わる文字列
;
; 語の実行中は、データスタックに利用者の値だけを置く。行の読取り位置は変数に持つ。

LINE_SIZE       EQU 160                         ; 名前の長さを1バイトで表せること
        ASSERT LINE_SIZE <= 255

; 画面、辞書、基数、両スタックを初期状態にして対話を始める。
forth_cold:
        ld sp, DSTACK_TOP
        call con_init
        call dict_reset
        ld hl, 10
        ld (base), hl
        xor a
        ld (compiling), a
        ld hl, boot_message
        call put_text

; 作りかけの定義を捨て、文字の画面に戻し、両スタックを空にして、次の行から対話を続ける。
forth_abort:
        call io_reset
        ld a, (compiling)
        or a
        call nz, dict_discard
        xor a
        ld (compiling), a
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
        ld c, (hl)
        ld a, (compiling)
        or a
        jr z, .execute
        bit 7, c
        jr nz, .execute
        ex de, hl
        jr .compile
.execute:
        ld a, c                                 ; 必要な個数を調べてから実行する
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
        ld a, (compiling)
        or a
        jr z, next_word
        ld hl, xt_lit
        call dict_append
        pop hl
        jr c, dictionary_full
.compile:                                       ; HL の値を定義に加える
        call dict_append
        jr nc, next_word
        jr dictionary_full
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

dictionary_full:
        ld hl, full_text
        jr abort_message

; 辞書になく、数でもない語。語名を示し、行の残りを捨てる。
undefined:
        ld a, 13
        call con_emit
        call put_word
        ld hl, undefined_text
abort_message:                                  ; HL の文字列を示して対話に戻る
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

; word_start と word_length の示す語を出力する。長さは0でもよい。AF、B、HL を壊す。
put_word:
        ld hl, (word_start)
        ld a, (word_length)
        or a
        ret z
        ld b, a
.char:
        ld a, (hl)
        inc hl
        call con_emit
        djnz .char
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

; : 名前 ( -- ) 定義を始める。名前は実行中の行の続きから読む。即時ではないので、定義の中では
; 組み込まれ、その定義を実行したときに働く。対話ループは、呼出し元の残りを実行し終えてから
; 行の続きを定義に加える。すでに定義の途中なら、名前がないときと同じエラーにする
xt_colon:       DW code_colon
code_colon:
        push bc
        call begin_definition
        ld hl, do_colon
        call define_cell
        pop bc
        jp next

; 行の続きから名前を読み、見出しを作って定義の途中にする。同じ名前の語があれば警告する。
; 作れなければエラーを示して対話に戻る。
begin_definition:
        ld hl, compile_error_text
        ld a, (compiling)
        or a
        jp nz, abort_message
        call parse_word
        ld hl, compile_error_text
        jp z, abort_message
        ld (word_start), de
        ld (word_length), a
        call dict_find
        jr z, .new
        ld hl, warning_text
        call put_text
        call put_word
        ld a, 13
        call con_emit
.new:
        ld de, (word_start)
        ld a, (word_length)
        call dict_create
        jp c, dictionary_full
        ld a, 1
        ld (compiling), a
        ret

; HL の値を定義に加える。入らなければエラーを示して対話に戻る。
define_cell:
        call dict_append
        ret nc
        jp dictionary_full

; 定義を終え、検索に現れるようにする。
end_definition:
        call dict_link
        xor a
        ld (compiling), a
        ret

; ; ( -- ) 即時。定義を終え、検索に現れるようにする。定義の途中でなければ何もしない
xt_semicolon:   DW code_semicolon
code_semicolon:
        ld a, (compiling)
        or a
        jp z, next
        ld hl, xt_exit
        call define_cell
        call end_definition
        jp next

; FORGET 名前 ( -- ) 名前で見つかる語と、それより後に作った語、確保した領域を消す。名前は
; 実行中の行の続きから読む。即時ではないので、定義の中では組み込まれ、その定義を実行した
; ときに働く。名前がない、辞書にない、初期辞書の語のどれかなら、未定義語と同じエラーにする。
; 定義の途中なら : と同じエラーにする。実行中の語を消しても、本体は次の定義まで残る
xt_forget:      DW code_forget
code_forget:
        ld hl, compile_error_text
        ld a, (compiling)
        or a
        jp nz, abort_message
        push bc
        call parse_word
        ld (word_start), de
        ld (word_length), a
        call dict_find                          ; 名前がなければ長さ0で、見つからない
        scf
        call nz, dict_forget
        jp c, undefined
        pop bc
        jp next

ok_text:        DB "  OK", 13, 0
undefined_text: DB "  ?", 0
underflow_text: DB " STACK UNDER FLOW ! ", 0
warning_text:   DB " WARNING:MULTI DEFINITION ", 0
compile_error_text:
        DB "COMPILE MODE ERROR !! ", 0
full_text:      DB " DICTIONARY FULL ! ", 0

compiling:      DB 0                            ; 定義の途中なら1
line_next:      DW 0                            ; 次に読む文字の番地
line_left:      DB 0                            ; 残りの文字数
word_start:     DW 0
word_length:    DB 0
line_buffer:    DS LINE_SIZE
