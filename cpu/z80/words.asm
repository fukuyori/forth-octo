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
