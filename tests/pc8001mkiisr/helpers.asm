; SPDX-License-Identifier: MIT
; 描画の試験に要るが、まだ製品にない語。試験イメージだけに置く。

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
helper_last:    DW helper_c, xt_minus
        DB 2 << DICT_NEEDS_SHIFT, 1, "-"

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
