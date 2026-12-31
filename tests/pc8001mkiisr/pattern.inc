; SPDX-License-Identifier: MIT
; 変わってはならない領域の検査。番地の上位と下位の排他的論理和を書いておき、後で照合する。

; HL から BC バイトに書く。
fill_pattern:
        ld a, h
        xor l
        ld (hl), a
        inc hl
        dec bc
        ld a, b
        or c
        jr nz, fill_pattern
        ret

; HL から BC バイトに fill_pattern の値が残っていれば Z=1、変わっていれば Z=0。
check_pattern:
        ld a, h
        xor l
        cp (hl)
        ret nz
        inc hl
        dec bc
        ld a, b
        or c
        jr nz, check_pattern
        ret
