; SPDX-License-Identifier: MIT
; 数の読取りと表示。基数は変数 base のセルで決まる。値が 2～36 の外なら10進として扱う。
; 文字の出力には platform の con_emit を使う。con_emit は BC、DE、HL、IX を保つこと。

base:           DW 10

; 読取りと表示に使う基数を A に返す。base のセルは書き換えない。ほかのレジスタを保つ。
radix:
        ld a, (base + 1)
        or a
        jr nz, .decimal
        ld a, (base)
        cp 2
        jr c, .decimal
        cp 36 + 1
        ret c
.decimal:
        ld a, 10
        ret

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
        call radix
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
        call radix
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

; . ( n -- ) 前後に空白を付けずに表示する。16進は符号なしで4桁、8進は符号なしで6桁に
; 0で埋める。ほかの基数は符号付きで、桁を埋めない
xt_dot:         DW code_dot
code_dot:
        pop hl
        push bc
        call radix
        ld b, 4
        cp 16
        jr z, .print
        ld b, 6
        cp 8
        jr z, .print
        ld b, 1
        bit 7, h
        jr z, .print
        ld a, '-'
        call con_emit
        call negate
.print:
        call print_padded
        pop bc
        jp next

; HL を符号なしで表示する。AF、BC、DE、HL を壊す。
print_unsigned:
        ld b, 1
; HL を符号なしで、B 桁（1以上）に満たなければ0で埋めて表示する。AF、BC、DE、HL を壊す。
print_padded:
        call radix
        ld c, a
        ld de, digits_end
.digit:
        push bc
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
        pop bc
        add a, '0'
        cp '9' + 1
        jr c, .store
        add a, 'A' - '9' - 1
.store:
        dec de
        ld (de), a
        djnz .digit                             ; 桁数に満たない間は続ける
        inc b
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
