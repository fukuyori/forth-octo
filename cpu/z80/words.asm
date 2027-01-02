; SPDX-License-Identifier: MIT
; 非常駐部に置く共通語。機種に依存する処理は置かない。
;
; ここの語は、kernel.asm などの常駐部のルーチンを呼んでよい。逆に、描画の処理と割り込み処理
; からは呼ばず、データも参照させない（機種によっては、描画中にこの領域が見えなくなる）。
; 語を加えるときは、xt のラベルと本体をここに書き、core/words.zig に名前を登録する。

; BASE ( -- 番地 ) 基数の格納先
xt_base:        DW code_base
code_base:
        ld hl, base
        push hl
        jp next

; HEX DEC OCT ( -- ) 基数を 16、10、8 にする
xt_hex:         DW code_hex
code_hex:
        ld hl, 16
        jr set_base

xt_oct:         DW code_oct
code_oct:
        ld hl, 8
        jr set_base

xt_dec:         DW code_dec
code_dec:
        ld hl, 10
set_base:
        ld (base), hl
        jp next

; @ ( 番地 -- n ) セルを読む
xt_fetch:       DW code_fetch
code_fetch:
        pop hl
        ld e, (hl)
        inc hl
        ld d, (hl)
        push de
        jp next

; ! ( n 番地 -- ) セルに書く
xt_store:       DW code_store
code_store:
        pop hl
        pop de
        ld (hl), e
        inc hl
        ld (hl), d
        jp next

; C@ ( 番地 -- b ) 1バイトを読む。上位バイトは0
xt_c_fetch:     DW code_c_fetch
code_c_fetch:
        pop hl
        ld l, (hl)
        ld h, 0
        push hl
        jp next

; C! ( b 番地 -- ) 下位バイトを1バイトに書く
xt_c_store:     DW code_c_store
code_c_store:
        pop hl
        pop de
        ld (hl), e
        jp next

; 1+! 1-! ( 番地 -- ) セルに1を加える、引く
xt_inc_store:   DW code_inc_store
code_inc_store:
        ld de, 1
        jr add_to_cell

xt_dec_store:   DW code_dec_store
code_dec_store:
        ld de, -1
add_to_cell:
        pop hl
        jr add_cell

; +! ( n 番地 -- ) セルに加える。16ビットで折り返す
xt_plus_store:  DW code_plus_store
code_plus_store:
        pop hl
        pop de
add_cell:
        ld a, (hl)
        add a, e
        ld (hl), a
        inc hl
        ld a, (hl)
        adc a, d
        ld (hl), a
        jp next

; 0SET ( 番地 -- ) セルを0にする
xt_zero_set:    DW code_zero_set
code_zero_set:
        pop hl
        xor a
        ld (hl), a
        inc hl
        ld (hl), a
        jp next

; ? ( 番地 -- ) セルを . と同じ形で表示する
xt_question:    DW code_question
code_question:
        pop hl
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        push hl
        jp code_dot

; HERE ( -- 番地 ) 空き領域の先頭
xt_here:        DW code_here
code_here:
        ld hl, (dict_here)
        push hl
        jp next

; , ( n -- ) 空き領域に1セル書いて進める。入らなければ辞書の満杯のエラーにする
xt_comma:       DW code_comma
code_comma:
        pop hl
        call dict_append
        jp c, dictionary_full
        jp next

; C, ( b -- ) 空き領域に下位バイトを1バイト書いて進める。入らなければ同じエラーにする
xt_c_comma:     DW code_c_comma
code_c_comma:
        pop de
        push bc
        ld bc, 1
        call dict_allot
        pop bc
        jp c, dictionary_full
        ld (hl), e
        jp next

; - ( a b -- a-b ) 16ビットで折り返す
xt_minus:       DW code_minus
code_minus:
        pop de
        pop hl
        or a
        sbc hl, de
        push hl
        jp next
