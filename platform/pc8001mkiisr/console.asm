; SPDX-License-Identifier: MIT
; 40桁20行のテキスト画面とキーボード。割り込み処理と BASIC の ROM は使わない。
;
; 公開する入口（特に記さない限り BC、DE、HL、IX、IY を保つ。AF は壊す）
;   con_init     画面と入力の状態を初期化する。BC、DE、HL を壊す
;   con_emit     A の文字を出力する。13 は改行、8 は1文字戻る、ほかの32未満は無視する
;   con_key      1文字入力するまで待ち、A に返す
;   con_poll     キー行列を1回読む。新しい文字があれば A に返し、なければ A=0。
;                同じ状態を2回続けて読んだときに確定するので、1フレームおきに呼ぶ
;   con_getline  HL の領域に最大 B 文字の1行を入力し、A に長さを返す。RETURN は
;                反響せず、領域にも入れない

con_init:
        ld hl, con_state
        ld de, con_state + 1
        ld bc, con_state_end - con_state - 1
        ld (hl), 0
        ldir
        ld hl, TEXT_VRAM + TEXT_CELLS           ; 先頭行の属性を全行に写す
        ld de, TEXT_VRAM + TEXT_CELLS + TEXT_STRIDE
        ld a, TEXT_ROWS - 1
.attr:
        push de
        ld bc, TEXT_ATTRS
        ldir
        pop hl                                  ; 書いた行を次の写し元にする
        ld de, TEXT_STRIDE
        push hl
        add hl, de
        ex de, hl
        pop hl
        dec a
        jr nz, .attr
        ld hl, TEXT_VRAM
        ld (con_line), hl
        ld a, TEXT_ROWS
.clear:
        push hl
        call con_blank_row
        pop hl
        ld de, TEXT_STRIDE
        add hl, de
        dec a
        jr nz, .clear
        ret

; HL の行の文字を空白にする。A を保ち、BC、HL を壊す。
con_blank_row:
        ld b, TEXT_COLS
.cell:
        ld (hl), ' '
        inc hl
        ld (hl), 0
        inc hl
        djnz .cell
        ret
        ASSERT TEXT_STEP == 2

con_emit:
        push bc
        push de
        push hl
        cp 13
        jr z, .newline
        cp 8
        jr z, .back
        cp ' '
        jr c, .done
        ld c, a
        ld a, (con_col)
        cp TEXT_COLS
        call nc, con_newline                    ; 行末の折返しは次の文字まで遅らせる
        call con_address
        ld (hl), c
        ld hl, con_col
        inc (hl)
        jr .done
.newline:
        call con_newline
        jr .done
.back:
        ld a, (con_col)
        or a
        jr nz, .same_row
        ld a, (con_row)
        or a
        jr z, .done
        dec a
        ld (con_row), a
        ld hl, (con_line)
        ld de, -TEXT_STRIDE
        add hl, de
        ld (con_line), hl
        ld a, TEXT_COLS
.same_row:
        dec a
        ld (con_col), a
.done:
        pop hl
        pop de
        pop bc
        ret

; カーソル位置の番地を HL に返す。AF、DE を壊す。桁は TEXT_COLS 未満であること。
con_address:
        ld a, (con_col)
        add a, a
        ld e, a
        ld d, 0
        ld hl, (con_line)
        add hl, de
        ret

; 次の行の先頭へ移る。最下行では1行巻き上げる。C を保つ。
con_newline:
        push bc
        xor a
        ld (con_col), a
        ld a, (con_row)
        cp TEXT_ROWS - 1
        jr z, .scroll
        inc a
        ld (con_row), a
        ld hl, (con_line)
        ld de, TEXT_STRIDE
        add hl, de
        ld (con_line), hl
        pop bc
        ret
.scroll:
        ld hl, TEXT_VRAM + TEXT_STRIDE
        ld de, TEXT_VRAM
        ld bc, TEXT_STRIDE * (TEXT_ROWS - 1)
        ldir
        ld hl, (con_line)
        call con_blank_row
        pop bc
        ret

con_key:
        push hl
        push de
        ld a, (con_col)
        cp TEXT_COLS
        jr nc, .wait                            ; 行末ではカーソルを出す場所がない
        call con_address
        ld (hl), '_'
.wait:
        in a, (PORT_STATUS)                     ; 帰線の始まりを待つ
        bit STATUS_VBLANK, a
        jr nz, .wait
.blank:
        in a, (PORT_STATUS)
        bit STATUS_VBLANK, a
        jr z, .blank
        call con_poll
        or a
        jr z, .wait
        push af
        ld a, (con_col)
        cp TEXT_COLS
        jr nc, .hidden
        call con_address
        ld (hl), ' '
.hidden:
        pop af
        pop de
        pop hl
        ret

con_poll:
        push bc
        push de
        push hl
        ld hl, key_raw
        ld de, key_down
        ld c, 0                                 ; C はキー行の番号とポート番号
.row:
        ld b, 0
        in a, (c)
        cpl
        ld b, a
        ld a, c
        cp 8
        ld a, b
        jr nz, .masked
        and $0F                                 ; SHIFT などは文字キーとして扱わない
.masked:
        ld b, a
        cp (hl)
        ld (hl), a
        jr nz, .next                            ; 前回と違う行は確定しない
        ld a, (de)
        and b                                   ; 離したキーを忘れる
        ld (de), a
        cpl
        and b
        jr nz, .pressed
.next:
        inc hl
        inc de
        inc c
        ld a, c
        cp KEY_ROWS
        jr c, .row
        xor a
        jr .done
.pressed:
        ld b, a                                 ; 新しいキーのうち最下位の1個を選ぶ
        neg
        and b
        ld b, a
        ld a, (de)
        or b
        ld (de), a
        ld a, c
        add a, a
        add a, a
        add a, a
.bit:
        srl b
        jr c, .index
        inc a
        jr .bit
.index:
        ld e, a
        ld d, 0
        ld hl, key_table
        in a, (8)
        bit 6, a
        jr nz, .plain
        ld hl, key_table_shift
.plain:
        add hl, de
        ld a, (hl)
.done:
        pop hl
        pop de
        pop bc
        ret

con_getline:
        push bc
        push hl
        ld c, 0                                 ; C は入力済みの文字数
.next:
        call con_key
        cp 13
        jr z, .end
        cp 8
        jr z, .erase
        ld (con_char), a
        ld a, c
        cp b
        jr nc, .next                            ; 満杯なら無視する
        ld a, (con_char)
        ld (hl), a
        inc hl
        inc c
        call con_emit
        jr .next
.erase:
        ld a, c
        or a
        jr z, .next
        dec c
        dec hl
        ld a, 8
        call con_emit
        ld a, ' '
        call con_emit
        ld a, 8
        call con_emit
        jr .next
.end:
        ld a, c
        pop hl
        pop bc
        ret

; キー番号は 行×8＋ビット。0 は文字を返さないキー。英字は単独で大文字、SHIFT で小文字。
key_table:
        DB "0123456789*+=,.", 13
        DB "@ABCDEFGHIJKLMNOPQRSTUVWXYZ[", $5C, "]^-"
        DB "0123456789:;,./", 0
        DB 0, 0, 0, 8, 0, 0, 0, 0
        DB 0, 0, 0, 0, 0, 0, " ", 0
        ASSERT $ - key_table == KEY_ROWS * 8
key_table_shift:
        DB "0123456789*+=,.", 13
        DB "`abcdefghijklmnopqrstuvwxyz{|}~="
        DB 0, "!", $22, "#$%&'()*+<>?_"
        DB 0, 0, 0, 8, 0, 0, 0, 0
        DB 0, 0, 0, 0, 0, 0, " ", 0
        ASSERT $ - key_table_shift == KEY_ROWS * 8

con_state:
con_line:       DW 0                            ; カーソル行の先頭番地
con_row:        DB 0
con_col:        DB 0                            ; 行末まで書いた直後は TEXT_COLS
con_char:       DB 0
key_raw:        DS KEY_ROWS                     ; 前回読んだ状態。押したビットが1
key_down:       DS KEY_ROWS                     ; 受け付け済みのキー
con_state_end:
