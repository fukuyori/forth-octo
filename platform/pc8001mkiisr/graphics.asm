; SPDX-License-Identifier: MIT
; N80SR の 320×200、8色、2ページの描画。cpu/z80/graphics.asm から呼ばれる。
;
; 青、赤、緑の3プレーンを、ポート $5C～$5E で1つずつ $8000～$BFFF に出して読み書きし、$5F で
; 主RAMに戻す。これらのポートは書く値を見ない。プレーンを選んでいる間は $C000 以降の
; コード、変数、スタックだけを使うので、途中で割り込まれてもよい。
; 各プレーンでページ0は $8000、ページ1は $A000 から始まり、1行は40バイト、左が上位ビット。
;
; 図形データは、左から16ドット幅の帯ごと、その中は上から1行ごとに、青、赤、緑のプレーンの順に
; 2バイトずつ並ぶ。幅の端数は0で埋める。

GFX_WIDTH       EQU 320
GFX_HEIGHT      EQU 200
GFX_STRIDE      EQU GFX_WIDTH / 8
        ASSERT GFX_HEIGHT < 256

cap_table:
        DW 1                                    ; APIの版
        DW GFX_WIDTH, GFX_HEIGHT, 8, 2
        DW 1, 1                                 ; 1ドットごとに色を選べる
        DW 1                                    ; GPUT はどの x でも同じ手順で描く
        DW 1                                    ; 文字の画面を重ねて表示する
        DW 6146
        DW FRAME_MSEC + 1                       ; MSEC は垂直帰線ごとに進む
        DW SND_CHANNELS, SND_LOWEST, SND_HIGHEST, SND_VOLUMES
        DW 1                                    ; NOISE が使える
CAP_COUNT       EQU ($ - cap_table) / 2

gfx_active:     DB 0
draw_page:      DB 0                            ; 描画先のページの先頭番地の上位バイト

gfx_open:
        call text_mode
        in a, (PORT_MODE2)                      ; プレーンを直接選び、文字を手前に出す
        and $FF - MODE2_ALU - MODE2_GRAPH_FRONT - MODE2_PAGE1_FRONT
        out (PORT_MODE2), a
        ld bc, $800 + PORT_PALETTE              ; 色番号とプレーンのビットを一致させる
        xor a
.palette:
        out (c), a
        inc c
        inc a
        djnz .palette
        xor a
        ld (gfx_color), a
        ld a, high PAGE0
        ld (draw_page), a
        call gfx_clear
        ld a, high PAGE1
        ld (draw_page), a
        call gfx_clear
        ld a, HIDE_PAGE1
        out (PORT_HIDE), a
        ld a, MODE1_GRAPHICS
        out (PORT_MODE1), a
        ld hl, 1
        ld a, l
        ld (gfx_active), a
        ret

gfx_close:
        ld a, (gfx_active)
        or a
        ret z
text_mode:
        xor a
        ld (gfx_active), a
        ld a, MODE1_TEXT
        out (PORT_MODE1), a
        xor a
        out (PORT_HIDE), a
        ret

; 帰線の始まりを待って切り替えるので、続けて呼んでも1画面に1回しか切り替わらない。
gfx_show:
        in a, (PORT_STATUS)
        bit STATUS_VBLANK, a
        jr nz, gfx_show
.wait:
        in a, (PORT_STATUS)
        bit STATUS_VBLANK, a
        jr z, .wait
        ld a, (draw_page)
        cp high PAGE0
        ld a, HIDE_PAGE1
        jr z, .switch
        ld a, HIDE_PAGE0
.switch:
        out (PORT_HIDE), a
        ld a, (draw_page)
        xor high (PAGE0 ^ PAGE1)
        ld (draw_page), a
        ret

; y＝A の行の左端の番地を HL に返す。AF、DE を壊す。
gfx_row:
        ld l, a
        ld h, 0
        add hl, hl
        add hl, hl
        add hl, hl
        ld d, h
        ld e, l
        add hl, hl
        add hl, hl
        add hl, de
        ld a, (draw_page)
        add a, h
        ld h, a
        ret
        ASSERT GFX_STRIDE == 40

; x＝HL、y＝DE の点の番地を HL に、ビットを C に返す。AF、B、DE を壊す。
gfx_point:
        ld a, l
        and 7
        ld b, a
        inc b
        ld a, 1
.bit:
        rrca
        djnz .bit
        ld c, a
        ld a, e
        srl h
        rr l
        srl l
        srl l
        push hl
        call gfx_row
        pop de
        add hl, de
        ret
        ASSERT GFX_WIDTH <= 512

gfx_dot:
        call gfx_point
        ld a, (gfx_color)
        ld b, a
        out (PORT_PLANE + 0), a
        call .plane
        out (PORT_PLANE + 1), a
        call .plane
        out (PORT_PLANE + 2), a
        call .plane
        out (PORT_MAIN_RAM), a
        ret
.plane:
        ld a, (hl)
        or c
        srl b
        jr c, .write
        xor c
.write:
        ld (hl), a
        ret

gfx_get:
        call gfx_point
        ld b, 0
        out (PORT_PLANE + 2), a
        call .plane
        out (PORT_PLANE + 1), a
        call .plane
        out (PORT_PLANE + 0), a
        call .plane
        out (PORT_MAIN_RAM), a
        ld a, b
        ret
.plane:
        ld a, (hl)
        and c
        add a, $FF                              ; 0でなければ C=1
        rl b
        ret

gfx_clear:
        ld hl, 0
        ld (box_x), hl
        ld (box_y), hl
        ld hl, GFX_WIDTH
        ld (box_width), hl
        ld hl, GFX_HEIGHT
        ld (box_height), hl

; 1行は、左端のバイト、全ドットを塗るバイトの並び、右端のバイトの順に書く。両端では範囲外の
; ドットを残す。残すドットと飛び先は、塗る前に命令へ書き込む。
gfx_box:
        ld hl, (box_x)
        ld a, l
        and 7
        call right_ones
        ld b, a                                 ; B＝左端で塗るドット
        ld de, (box_width)
        dec de
        ex de, hl
        add hl, de                              ; HL＝右端の x
        ld a, l
        and 7
        inc a
        call right_ones
        cpl
        ld c, a                                 ; C＝右端で塗るドット
        call .column
        ex de, hl
        call .column                            ; E＝右端、L＝左端の桁
        ld a, e
        sub l
        ld h, 0
        ex de, hl                               ; E＝左端の桁
        jr nz, .wide
        ld a, b                                 ; 1バイトに収まる
        and c
        ld b, a
        xor a
        ld hl, .next_row
        jr .patch
.wide:
        push af
        neg
        add a, GFX_STRIDE - 1
        add a, a                                ; 使わない (GFX_STRIDE－1－差) 組を飛ばす
        ld l, a
        ld h, 0
        push de
        ld de, .middle
        add hl, de
        pop de
        ld a, c
        ld (.right_bits), a
        pop af
.patch:
        ld (.enter + 1), hl
        ld h, a
        ld a, b
        ld (.left_bits), a
        ld a, GFX_STRIDE
        sub h
        ld (.advance), a
        ld a, (box_y)
        push de
        call gfx_row
        pop de
        ld d, 0
        add hl, de
        ld (.address), hl
        ld a, (gfx_color)
        out (PORT_PLANE + 0), a
        call .plane
        ld a, (gfx_color)
        rrca
        out (PORT_PLANE + 1), a
        call .plane
        ld a, (gfx_color)
        rrca
        rrca
        out (PORT_PLANE + 2), a
        call .plane
        out (PORT_MAIN_RAM), a
        ret

; HL の x（0～319）を桁の番号 L にする。
.column:
        srl h
        rr l
        srl l
        srl l
        ret

; A の最下位ビットに従い、選んでいるプレーンの矩形を1か0で塗る。両端の命令は、1なら OR、0なら
; 残すドットとの AND にする。
.plane:
        rrca
        sbc a, a
        ld c, a
        and $F6 ^ $E6
        xor $E6                                 ; AND n。1なら OR n
        ld e, a
        ld a, (.left_bits)
        xor c
        cpl
        ld d, a
        ld (.left), de
        ld a, (.right_bits)
        xor c
        cpl
        ld d, a
        ld (.right), de
        ld a, (box_height)
        ld b, a
        ld hl, (.advance)
        ex de, hl
        ld hl, (.address)
.row:
        ld a, (hl)
.left:
        and 0
        ld (hl), a
.enter:
        jp .middle
.middle:
        DUP GFX_STRIDE - 2
        inc hl
        ld (hl), c
        EDUP
        inc hl
        ld a, (hl)
.right:
        and 0
        ld (hl), a
.next_row:
        add hl, de
        djnz .row
        ret

.left_bits:     DB 0                            ; 左端で塗るドット
.right_bits:    DB 0
.address:       DW 0
.advance:       DW 0                            ; 右端から次の行の左端まで

; 右側の (8－A) 個のビットが1の値を A に返す。A は0～8。F を壊す。
right_ones:
        push hl
        ld hl, .values
        add a, l
        ld l, a
        ld a, (hl)
        pop hl
        ret
        IF low $ > $100 - 9                     ; 表がページをまたがないように詰める
        ALIGN 256
        ENDIF
.values:        DB $FF, $7F, $3F, $1F, $0F, $07, $03, $01, $00
        ASSERT high .values == high ($ - 1)

; 図形の形式への変換

gfx_shape_size:
        ld hl, (shape_width)
        ld de, 15
        add hl, de
        ld a, l
        and $F0
        rr h
        rra                                     ; A＝帯の数×8
        ASSERT GFX_WIDTH + 15 < 512
        rrca
        rrca                                    ; ×2
        ld b, a
        add a, a
        add a, b
        ld b, a                                 ; ×6
        ld hl, 0
        ld de, (shape_height)
.add:
        add hl, de
        djnz .add
        ld b, h
        ld c, l
        ret

gfx_convert:
        push hl
        pop iy
        ld hl, (shape_width)
        ld (.left), hl
.strip:
        ld hl, (.left)
        ld de, 16
        or a
        sbc hl, de
        ld a, e
        jr nc, .full
        add a, l
.full:
        ld (.count), a
        ld hl, (shape_source)
        ld a, (shape_height)
.row:
        push af
        ld a, 1
.plane:
        ld (.color_bit + 1), a
        push hl
        ld a, (.count)
        ld c, a
        ld b, 16
.dot:
        ld a, c
        or a
        jr z, .pad                              ; 幅の外は0
        dec c
        ld a, (hl)
        inc hl
.color_bit:
        and 0
        add a, $FF
.pad:
        rl e
        rl d
        djnz .dot
        ld (iy + 0), d
        ld (iy + 1), e
        inc iy
        inc iy
        pop hl
        ld a, (.color_bit + 1)
        add a, a
        cp 8
        jr nz, .plane
        ld de, (shape_width)
        add hl, de
        pop af
        dec a
        jr nz, .row
        ld hl, (shape_source)
        ld de, 16
        add hl, de
        ld (shape_source), hl
        ld hl, (.left)
        or a
        sbc hl, de
        ld (.left), hl
        ret z
        ret c
        jr .strip

.left:          DW 0                            ; この帯から右の幅
.count:         DB 0                            ; この帯の幅

; 図形の転送。1行ごとに、主RAMで2バイトを読んでレジスタの中で x に合わせてずらし、プレーンを
; 選んで3バイトに書く。中継の領域は使わない。
;
; 帯の16ドットがすべて画面の中にあれば、put_fast_ の本体で、1行の3プレーンを続けて描く。画面の
; 端にかかる帯と、幅の端数の帯は、プレーンごとに描く本体で、描くドットを切り取りながら描く。

gfx_put:
        ld a, (put_x)
        and 7
        ld (put_shift), a
        ld hl, put_left
        sub 5
        jr nc, .left                            ; 5～7ドットは左へずらす方が速い
        ld hl, put_right
        neg
        dec a
        call .times_5
        ld (put_right_skip + 1), a
        jr .head
.left:
        call .times_5
        ld (put_left_skip + 1), a
.head:
        ld (put_head + 1), hl
        call put_fast_prepare
        ld hl, (gfx_skip)
        call .times_6
        ld de, (put_source)
        add hl, de
        ld (put_source), hl
        ld hl, (put_height)
        call .times_6
        ld (put_strip_size), hl
        ld a, (put_y)
        call gfx_row
        ld (put_row), hl
.strip:
        ld hl, (put_width)
        ld de, 16
        or a
        sbc hl, de
        jr c, .partial
        ld hl, (put_x)
        ld de, GFX_WIDTH - 16 + 1
        or a
        sbc hl, de
        jr nc, .partial                         ; 左の外は、符号なしの大きな値になる
        add hl, de
        srl h
        rr l
        srl l
        srl l
        ld de, (put_row)
        add hl, de
        ex de, hl
        ld iy, (put_source)
        ld a, (put_rows)
        ld b, a
.fast:
        call put_fast_aligned
        out (PORT_MAIN_RAM), a
        jp .next_strip
.partial:
        ld hl, (put_x)
        ld de, 15
        add hl, de
        ld de, GFX_WIDTH + 15
        or a
        sbc hl, de
        jp nc, .next_strip                      ; 帯の全体が画面の外
        ld hl, (put_width)
        ld de, 16
        or a
        sbc hl, de
        ex de, hl
        ld hl, $FFFF
        jr nc, .shift_mask
        ld a, e                                 ; 幅の端数。－(16－幅)
.pad:
        add hl, hl
        inc a
        jr nz, .pad
.shift_mask:
        ld c, 0
        ld a, (put_shift)
        or a
        jr z, .shifted
        ld b, a
.mask_bit:
        srl h
        rr l
        rr c
        djnz .mask_bit
.shifted:                                       ; H、L、C＝各バイトで描くドット
        ld de, (put_x)
        sra d
        rr e
        sra d
        rr e
        sra d
        rr e                                    ; DE＝左のバイトの桁。－2～39
        ld a, e
        cp GFX_STRIDE
        jr c, .in_first
        ld h, 0                                 ; 画面の外のバイトは読み書きしない
.in_first:
        inc a
        cp GFX_STRIDE
        jr c, .in_second
        ld l, 0
.in_second:
        inc a
        cp GFX_STRIDE
        jr c, .in_third
        ld c, 0
.in_third:
        push hl
        ld hl, (put_row)
        add hl, de
        inc hl
        inc hl
        ld (put_address), hl
        ld a, c
        or a
        ld hl, $0318                            ; JR +3
        jr z, .third
        ld (put_third + 2), a
        ld hl, $E6AE                            ; XOR (HL)、AND n
.third:
        ld (put_third), hl
        pop de
        ld a, e
        ld c, 1
        ld hl, put_second
        call .patch
        ld a, d
        ld c, 0
        ld hl, put_first
        call .patch
        ld de, (put_source)
        ld a, PORT_PLANE + 0
        call .plane
        ld a, PORT_PLANE + 1
        call .plane
        ld a, PORT_PLANE + 2
        call .plane
        out (PORT_MAIN_RAM), a
.next_strip:
        ld hl, (put_source)
        ld de, (put_strip_size)
        add hl, de
        ld (put_source), hl
        ld hl, (put_x)
        ld de, 16
        add hl, de
        ld (put_x), hl
        ld hl, (put_width)
        or a
        sbc hl, de
        ld (put_width), hl
        ret z
        ret c
        jp .strip

.times_6:                                       ; HL を6倍する。DE を壊す
        add hl, hl
        ld d, h
        ld e, l
        add hl, hl
        add hl, de
        ret

.times_5:
        ld b, a
        add a, a
        add a, a
        add a, b
        ret

; DE から始まる1プレーンの行を、ポート A のプレーンへ描く。DE を次のプレーンへ進める。
.plane:
        ld (put_port + 1), a
        push de
        ld a, (put_rows)
        ld iyl, a
        ld hl, (put_address)
        call .run
        pop de
        inc de
        inc de
        ret
.run:
        ld bc, (put_head + 1)
        push bc
        ret

; HL の5バイトの命令を、A が示すドットだけを書くように変える。C はデータが C なら1、B なら0。
;   0なら飛ばす、$FF ならそのまま書く、ほかは残すドットを読んで合わせる
; 図形データの幅の外は0なので、データのほうは AND しなくてよい。
.patch:
        or a
        jr z, .none
        inc a
        jr z, .all
        dec a
        cpl
        ld b, a
        ld (hl), $7E                            ; LD A,(HL)
        inc hl
        ld (hl), $E6                            ; AND n
        inc hl
        ld (hl), b
        inc hl
        ld a, $B0                               ; OR r
        or c
        ld (hl), a
        ret
.none:
        ld (hl), $18                            ; JR +3
        inc hl
        ld (hl), 3
        ret
.all:
        ld a, $70                               ; LD (HL),r、JR +2
        or c
        ld (hl), a
        inc hl
        ld (hl), $18
        inc hl
        ld (hl), 2
        ret

; 転送の本体。DE＝図形データ、HL＝3バイト目の番地、IYL＝行数。
put_right:                                      ; 右へ0～4ドット
        out (PORT_MAIN_RAM), a
        ld a, (de)
        ld b, a
        inc de
        ld a, (de)
        ld c, a
        inc de
        xor a
put_right_skip:
        jr put_right_bits
put_right_bits:
        DUP 4
        srl b
        rr c
        rra
        EDUP
        ASSERT $ - put_right_bits == 4 * 5
put_tail:                                       ; B、C、A＝左から3バイト
put_port:
        out (PORT_PLANE), a
put_third:
        xor (hl)
        and 0
        xor (hl)
        ld (hl), a
        ASSERT $ - put_third == 5
        dec hl
put_second:
        ld a, (hl)
        and 0
        or c
        ld (hl), a
        ASSERT $ - put_second == 5
        dec hl
put_first:
        ld a, (hl)
        and 0
        or b
        ld (hl), a
        ld bc, GFX_STRIDE + 2
        add hl, bc
        inc de                                  ; ほかの2プレーンを飛ばす
        inc de
        inc de
        inc de
        dec iyl
put_head:
        jp nz, put_right
        ret
put_left:                                       ; 左へ3～1ドット。右へ5～7ドットに当たる
        out (PORT_MAIN_RAM), a
        ld b, 0
        ld a, (de)
        ld c, a
        inc de
        ld a, (de)
        inc de
put_left_skip:
        jr put_left_bits
put_left_bits:
        DUP 3
        add a, a
        rl c
        rl b
        EDUP
        ASSERT $ - put_left_bits == 3 * 5
        jp put_tail

; 帯の全体が画面の中にあるときの本体。DE＝左端の番地、IY＝図形データ、B＝行数。
; 往復の無駄を省くため、赤のプレーンだけ右から左へ書く。AF、BC、DE、HL、IY を壊す。

; 現在の x の端数に合わせて本体を選び、ずらす量と、両端で残すドットを書き込む。
put_fast_prepare:
        ld a, (put_shift)
        or a
        ld hl, put_fast_aligned
        jr z, .select
        ld c, a
        call right_ones
        ld b, a                                 ; 右端で残すドット。左端では反対になる
        ld h, 0
        ld l, c
        add hl, hl
        ld de, .shifts - 2
        add hl, de
        ld e, (hl)
        inc hl
        ld d, (hl)
        ex de, hl
        ld a, c
        cp 4
        ld a, b
        jr nc, .left
        ld (put_fast_right.shift_b), hl
        ld (put_fast_right.shift_r), hl
        ld (put_fast_right.shift_g), hl
        ld (put_fast_right.last_b), a
        ld (put_fast_right.last_r), a
        ld (put_fast_right.last_g), a
        cpl
        ld (put_fast_right.first_b), a
        ld (put_fast_right.first_r), a
        ld (put_fast_right.first_g), a
        ld hl, put_fast_right
        jr .select
.left:
        ld (put_fast_left.shift_b), hl
        ld (put_fast_left.shift_r), hl
        ld (put_fast_left.shift_g), hl
        ld (put_fast_left.last_b), a
        ld (put_fast_left.last_r), a
        ld (put_fast_left.last_g), a
        cpl
        ld (put_fast_left.first_b), a
        ld (put_fast_left.first_r), a
        ld (put_fast_left.first_g), a
        ld hl, put_fast_left
.select:
        ld (gfx_put.fast + 1), hl
        ret
; ずらす命令の並びの先頭2バイト。余る組を飛ばす JR か、飛ばさないときの元の命令
.shifts:
        DB $18, 2 * 5 - 2                       ; 右へ1～3
        DB $18, 1 * 5 - 2
        DB $CB, $3C                             ; SRL H
        DB $29, $17                             ; 右へ4～7。左へ4～1ずらす。ADD HL,HL、RLA
        DB $18, 1 * 2 - 2
        DB $18, 2 * 2 - 2
        DB $18, 3 * 2 - 2

        MACRO FAST_READ offset
        out (PORT_MAIN_RAM), a
        ld h, (iy + offset)
        ld l, (iy + offset + 1)
        ENDM

        MACRO FAST_NEXT_ROW width               ; HL＝最後に書いた番地
        ld de, 6
        add iy, de
        ld e, GFX_STRIDE - width
        add hl, de
        ex de, hl
        dec b
        ENDM

        MACRO FAST_SHIFT_RIGHT                  ; HL を右へずらし、出たドットを A に入れる
        DUP 3
        srl h
        rr l
        rra
        EDUP
        ENDM

        MACRO FAST_SHIFT_LEFT                   ; HL を左へずらし、出たドットを A に入れる
        DUP 4
        add hl, hl
        rla
        EDUP
        ENDM

put_fast_right:
        FAST_READ 0
        xor a
.shift_b:
        FAST_SHIFT_RIGHT
        ld c, a
        ex de, hl
        out (PORT_PLANE + 0), a
        ld a, (hl)
.first_b: EQU $ + 1
        and 0
        or d
        ld (hl), a
        inc hl
        ld (hl), e
        inc hl
        ld a, (hl)
.last_b: EQU $ + 1
        and 0
        or c
        ld (hl), a
        ex de, hl
        FAST_READ 2
        xor a
.shift_r:
        FAST_SHIFT_RIGHT
        ld c, a
        ex de, hl
        out (PORT_PLANE + 1), a
        ld a, (hl)
.last_r: EQU $ + 1
        and 0
        or c
        ld (hl), a
        dec hl
        ld (hl), e
        dec hl
        ld a, (hl)
.first_r: EQU $ + 1
        and 0
        or d
        ld (hl), a
        ex de, hl
        FAST_READ 4
        xor a
.shift_g:
        FAST_SHIFT_RIGHT
        ld c, a
        ex de, hl
        out (PORT_PLANE + 2), a
        ld a, (hl)
.first_g: EQU $ + 1
        and 0
        or d
        ld (hl), a
        inc hl
        ld (hl), e
        inc hl
        ld a, (hl)
.last_g: EQU $ + 1
        and 0
        or c
        ld (hl), a
        FAST_NEXT_ROW 2
        jp nz, put_fast_right
        ret

put_fast_left:
        FAST_READ 0
        xor a
.shift_b:
        FAST_SHIFT_LEFT
        ld c, a
        ex de, hl
        out (PORT_PLANE + 0), a
        ld a, (hl)
.first_b: EQU $ + 1
        and 0
        or c
        ld (hl), a
        inc hl
        ld (hl), d
        inc hl
        ld a, (hl)
.last_b: EQU $ + 1
        and 0
        or e
        ld (hl), a
        ex de, hl
        FAST_READ 2
        xor a
.shift_r:
        FAST_SHIFT_LEFT
        ld c, a
        ex de, hl
        out (PORT_PLANE + 1), a
        ld a, (hl)
.last_r: EQU $ + 1
        and 0
        or e
        ld (hl), a
        dec hl
        ld (hl), d
        dec hl
        ld a, (hl)
.first_r: EQU $ + 1
        and 0
        or c
        ld (hl), a
        ex de, hl
        FAST_READ 4
        xor a
.shift_g:
        FAST_SHIFT_LEFT
        ld c, a
        ex de, hl
        out (PORT_PLANE + 2), a
        ld a, (hl)
.first_g: EQU $ + 1
        and 0
        or c
        ld (hl), a
        inc hl
        ld (hl), d
        inc hl
        ld a, (hl)
.last_g: EQU $ + 1
        and 0
        or e
        ld (hl), a
        FAST_NEXT_ROW 2
        jp nz, put_fast_left
        ret

put_fast_aligned:                               ; ずらさない
        FAST_READ 0
        out (PORT_PLANE + 0), a
        ld a, h
        ld (de), a
        inc de
        ld a, l
        ld (de), a
        FAST_READ 2
        out (PORT_PLANE + 1), a
        ld a, l
        ld (de), a
        dec de
        ld a, h
        ld (de), a
        FAST_READ 4
        out (PORT_PLANE + 2), a
        ld a, h
        ld (de), a
        inc de
        ld a, l
        ld (de), a
        ex de, hl
        FAST_NEXT_ROW 1
        jp nz, put_fast_aligned
        ret

put_shift:      DB 0
put_strip_size: DW 0                            ; 1つの帯のバイト数
put_row:        DW 0                            ; 描き始める行の左端
put_address:    DW 0
