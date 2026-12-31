; SPDX-License-Identifier: MIT
; ITC（間接スレッデッドコード）の内部インタープリターと、スタックの基本語。
; 機種に依存する処理は置かない。DSTACK_TOP と RSTACK_TOP は platform の memory.inc で決める。
;
; レジスタの割り当て
;   BC   IP。次に実行するセルの番地
;   SP   データスタック。最上段も RAM に置く。CALL と割り込みも同じスタックを使う
;   IX   戻りスタック。最上段のセルを指し、低い番地へ伸びる
;   AF、DE、HL  機械語の語の中で自由に使える
;   IY、裏レジスタ  カーネルは使わない
;
; 語の実行番地（xt）はコードフィールドの番地とする。コードフィールドの1セルに機械語の
; 番地を置き、その直後を本体とする。機械語の語は BC、SP、IX を保って next へ跳ぶ。
; 機械語へ入るとき、HL はその機械語の番地、DE は xt+1 になっている。

; BC の番地から始まるセルの列を実行する。両スタックを空にする。戻らない。
forth_start:
        ld sp, DSTACK_TOP
        ld ix, RSTACK_TOP
        jp next

; コロン定義の実行。IP を退避し、本体の先頭へ移る。
do_colon:
        dec ix
        dec ix
        ld (ix + 1), b
        ld (ix + 0), c
        inc de                                  ; DE は本体の番地になる
        ld b, d
        ld c, e
next:
        ld a, (bc)
        ld l, a
        inc bc
        ld a, (bc)
        ld h, a
        inc bc
run_xt:                                         ; HL の xt を実行する
        ld e, (hl)
        inc hl
        ld d, (hl)
        ex de, hl
        jp (hl)

; コロン定義の終わり。退避した IP に戻る。
xt_exit:        DW code_exit
code_exit:
        ld c, (ix + 0)
        ld b, (ix + 1)
        inc ix
        inc ix
        jp next

; 本体の番地を積む。データを持つ語のコードフィールドに置く。( -- 番地 )
do_body:
        inc de
        push de
        jp next

; 直後のセルの値を積む。( -- n )
xt_lit:         DW code_lit
code_lit:
        ld a, (bc)
        ld l, a
        inc bc
        ld a, (bc)
        ld h, a
        inc bc
        push hl
        jp next

; ( xt -- ) 最上段の xt を実行する。利用者には見せない
xt_execute:     DW code_execute
code_execute:
        pop hl
        jp run_xt

; DROP ( a -- )
xt_drop:        DW code_drop
code_drop:
        pop hl
        jp next

; DUP ( a -- a a )
xt_dup:         DW code_dup
code_dup:
        pop hl
        push hl
        push hl
        jp next

; SWAP ( a b -- b a )
xt_swap:        DW code_swap
code_swap:
        pop hl
        ex (sp), hl
        push hl
        jp next

; OVER ( a b -- a b a )
xt_over:        DW code_over
code_over:
        pop de
        pop hl
        push hl
        push de
        push hl
        jp next

; ROT ( a b c -- b c a )
xt_rot:         DW code_rot
code_rot:
        pop de
        pop hl
        ex (sp), hl
        push de
        push hl
        jp next

; >R ( a -- ) 戻りスタックへ移す
xt_to_r:        DW code_to_r
code_to_r:
        pop hl
        dec ix
        dec ix
        ld (ix + 1), h
        ld (ix + 0), l
        jp next

; R> ( -- a ) 戻りスタックから取り出す
xt_r_from:      DW code_r_from
code_r_from:
        ld l, (ix + 0)
        ld h, (ix + 1)
        inc ix
        inc ix
        push hl
        jp next

; + ( a b -- n ) 16ビットで折り返す
xt_plus:        DW code_plus
code_plus:
        pop hl
        pop de
        add hl, de
        push hl
        jp next

; * ( a b -- n ) 16ビットで折り返す
xt_star:        DW code_star
code_star:
        pop de
        pop hl
        push bc
        ld b, h
        ld c, l
        ld hl, 0
        ld a, 16
.bit:
        add hl, hl
        sla c
        rl b
        jr nc, .next
        add hl, de
.next:
        dec a
        jr nz, .bit
        pop bc
        push hl
        jp next
