; SPDX-License-Identifier: MIT
; 描画と発音の試験に要るが、まだ製品にない語。試験イメージだけに置く。

; 初期辞書の後に補助の語をつなぐ。ケースの始めに、起動の直後だけ呼ばれる。BC、DE、HL を壊す。
add_helpers:
        ld hl, (dict_latest)
        ld (helper_first), hl
        ld hl, helper_last
        ld (dict_latest), hl
        ret

helper_first:   DW 0, xt_here
        DB 0, 4, "HERE"
helper_c:       DW helper_first, xt_c_comma
        DB 1 << DICT_NEEDS_SHIFT, 2, "C,"
helper_minus:   DW helper_c, xt_minus
        DB 2 << DICT_NEEDS_SHIFT, 1, "-"
helper_less:    DW helper_minus, xt_less
        DB 2 << DICT_NEEDS_SHIFT, 1, "<"
helper_spin:    DW helper_less, xt_spin
        DB 1 << DICT_NEEDS_SHIFT, 4, "SPIN"
helper_ssg:     DW helper_spin, xt_ssg
        DB 1 << DICT_NEEDS_SHIFT, 3, "SSG"
helper_last:    DW helper_ssg, xt_frame
        DB 1 << DICT_NEEDS_SHIFT, 5, "FRAME"

; HERE ( -- 番地 )
xt_here:        DW code_here
code_here:
        ld hl, (dict_here)
        push hl
        jp next

; C, ( c -- )
xt_c_comma:     DW code_c_comma
code_c_comma:
        pop de
        ld hl, (dict_here)
        ld (hl), e
        inc hl
        ld (dict_here), hl
        jp next

; - ( a b -- a-b )
xt_minus:       DW code_minus
code_minus:
        pop de
        pop hl
        or a
        sbc hl, de
        push hl
        jp next

; < ( a b -- f ) 符号付きで比べ、真なら1
xt_less:        DW code_less
code_less:
        pop de
        pop hl
        ld a, h
        xor $80
        ld h, a
        ld a, d
        xor $80
        ld d, a
        or a
        sbc hl, de
        ld hl, 0
        rl l
        push hl
        jp next

; SPIN ( n -- ) n 回の空の繰返し。DO と LOOP の代わりに使う
xt_spin:        DW code_spin
code_spin:
        pop hl
.loop:
        dec hl
        ld a, h
        or l
        jr nz, .loop
        jp next

; SSG ( 番号 -- n ) 音源のレジスタを読む。NOTE の音が残っていないときに使う
xt_ssg:         DW code_ssg
code_ssg:
        pop hl
        ld a, l
        out (PORT_SSG_REG), a
        nop
        in a, (PORT_SSG_DATA)
        ld l, a
        ld h, 0
        push hl
        jp next

; FRAME ( n -- ) 垂直帰線の始まりを n 回待つ
xt_frame:       DW code_frame
code_frame:
        pop hl
.active:
        in a, (PORT_STATUS)
        bit STATUS_VBLANK, a
        jr nz, .active
.blank:
        in a, (PORT_STATUS)
        bit STATUS_VBLANK, a
        jr z, .blank
        dec hl
        ld a, h
        or l
        jr nz, .active
        jp next
