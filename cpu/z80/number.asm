; SPDX-License-Identifier: MIT
; 数の読取りと表示。基数は変数 base の下位バイトで決まる（2～36）。
; 文字の出力には platform の con_emit を使う。con_emit は BC、DE、HL、IX を保つこと。

base:           DW 10

; DE の番地から A 文字（1以上）を、先頭に - を許す数として読む。範囲を超えた数は
; 下位16ビットを使う。数なら HL に値を返し、C=0。数でなければ C=1。
; 数字は 0～9 と A～Z で、小文字は数字としない。AF、BC、DE を壊す。
parse_number:
        ld b, a                                 ; B は残りの文字数、C は負なら1
        ld c, 0
        ld a, (de)
        cp '-'
        jr nz, .start
        inc c
        inc de
        dec b
        scf
        ret z                                   ; - だけなら数ではない
.start:
        ld hl, 0
.next:
        push bc
        push de
        ex de, hl                               ; HL＝HL×基数
        ld hl, 0
        ld a, (base)
        ld b, 8
.multiply:
        add hl, hl
        rlca
        jr nc, .no_add
        add hl, de
.no_add:
        djnz .multiply
        pop de
        ld a, (de)
        inc de
        sub '0'
        jr c, .bad
        cp 10
        jr c, .digit
        sub 'A' - '0'
        jr c, .bad
        add a, 10
.digit:
        ld c, a
        ld a, (base)
        dec a
        cp c
        jr c, .bad
        ld b, 0
        add hl, bc
        pop bc
        djnz .next
        ld a, c
        or a
        ret z
        jr negate
.bad:
        pop bc
        scf
        ret

negate:                                         ; HL の符号を反転する。C=0 で戻る
        xor a
        sub l
        ld l, a
        sbc a, a
        sub h
        ld h, a
        or a
        ret

; . ( n -- ) 前後に空白を付けず、符号付きで表示する
xt_dot:         DW code_dot
code_dot:
        pop hl
        push bc
        bit 7, h
        jr z, .positive
        ld a, '-'
        call con_emit
        call negate
.positive:
        call print_unsigned
        pop bc
        jp next

; HL を符号なしで表示する。AF、BC、DE、HL を壊す。
print_unsigned:
        ld de, digits_end
.digit:
        ld a, (base)
        ld c, a
        xor a                                   ; HL÷基数。商は HL、余りは A
        ld b, 16
.divide:
        add hl, hl
        rla
        cp c
        jr c, .no_subtract
        sub c
        inc l
.no_subtract:
        djnz .divide
        add a, '0'
        cp '9' + 1
        jr c, .store
        add a, 'A' - '9' - 1
.store:
        dec de
        ld (de), a
        ld a, h
        or l
        jr nz, .digit
.emit:
        ld a, (de)
        call con_emit
        inc de
        ld a, e
        cp low digits_end
        jr nz, .emit
        ret

digits:         DS 16                           ; 基数2のときの桁数
digits_end:
