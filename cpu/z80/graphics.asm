; SPDX-License-Identifier: MIT
; 描画の語。引数の取出し、範囲の切取り、線の計算、図形の定義を行う。語の意味は
; docs/graphics-sound-api.ja.md に記す。
;
; platform の graphics.asm で定義するもの。BC、DE、HL、AF を壊してよい。IX は保つ
;   GFX_WIDTH、GFX_HEIGHT  画面の幅と高さ（ドット）
;   cap_table、CAP_COUNT   CAP が返す値の並びと個数。並びの外の番号は0になる
;   gfx_active  描画中なら1
;   gfx_open    描画を始める。HL に結果を返す
;   io_reset    描画中なら文字の画面に戻す。エラーで対話に戻るときにも呼ばれる
;   gfx_clear   描画先のページを gfx_color で塗る
;   gfx_dot     画面内の x＝HL、y＝DE に gfx_color の点を描く
;   gfx_get     画面内の x＝HL、y＝DE の点の色を A に返す
;   gfx_box     box_ の変数が示す、画面内の矩形を gfx_color で塗る
;   gfx_show    次の垂直帰線で表示を切り替える
;   gfx_shape_size  shape_width × shape_height の図形データのバイト数を BC に返す
;   gfx_convert     shape_ の変数が示す色番号の並びを、HL から始まる図形データにする
;   gfx_put         put_ の変数が示す図形を描く。横方向は自分で切り取る
;
; IY と裏レジスタを作業用に使う。割り込み処理で使うなら、退避して戻すこと。
; 図形の本体は、幅、高さ（各1セル）、機種の形式のデータの順に並ぶ。

; CAP ( 番号 -- n )
xt_cap:         DW code_cap
code_cap:
        pop hl
        ld de, 0
        ld a, h
        or a
        jr nz, .done
        ld a, l
        cp CAP_COUNT
        jr nc, .done
        add hl, hl
        ld de, cap_table
        add hl, de
        ld e, (hl)
        inc hl
        ld d, (hl)
.done:
        push de
        jp next

; GOPEN ( -- f )
xt_gopen:       DW code_gopen
code_gopen:
        push bc
        call gfx_open
        pop bc
        push hl
        jp next

; GEND ( -- )
xt_gend:        DW code_gend
code_gend:
        push bc
        call io_reset
        pop bc
        jp next

; GSHOW ( -- )
xt_gshow:       DW code_gshow
code_gshow:
        ld a, (gfx_active)
        or a
        jp z, next
        push bc
        call gfx_show
        pop bc
        jp next

; GCLR ( c -- )
xt_gclr:        DW code_gclr
code_gclr:
        pop hl
        ld a, l
        ld (gfx_color), a
        ld a, (gfx_active)
        or a
        jp z, next
        push bc
        call gfx_clear
        pop bc
        jp next

; GDOT ( x y c -- )
xt_gdot:        DW code_gdot
code_gdot:
        pop hl
        ld a, l
        ld (gfx_color), a
        pop de
        pop hl
        ld a, (gfx_active)
        or a
        jp z, next
        push bc
        call dot_inside
        pop bc
        jp next

; GGET ( x y -- c )
xt_gget:        DW code_gget
code_gget:
        pop de
        pop hl
        push bc
        ld a, (gfx_active)
        or a
        jr z, .outside
        call gfx_inside
        jr nc, .outside
        call gfx_get
        ld l, a
        ld h, 0
        jr .done
.outside:
        ld hl, -1
.done:
        pop bc
        push hl
        jp next

; x＝HL、y＝DE が画面の中なら点を描く。
dot_inside:
        call gfx_inside
        ret nc
        jp gfx_dot

; x＝HL、y＝DE が画面の中なら C=1。HL、DE を保つ。負の値は符号なしの大きな値として外になる。
gfx_inside:
        push hl
        ld bc, GFX_WIDTH
        or a
        sbc hl, bc
        pop hl
        ret nc
        ex de, hl
        push hl
        ld bc, GFX_HEIGHT
        or a
        sbc hl, bc
        pop hl
        ex de, hl
        ret

; 1つの軸で、位置 HL、長さ DE（ともに符号付き）を0以上 BC 未満に切り取る。残りがあれば C=0 で、
; HL に位置、DE に長さ、gfx_skip に手前で切った長さを返す。なければ C=1。
gfx_clip:
        push hl
        ld hl, 0
        ld (gfx_skip), hl
        pop hl
        ld a, d
        or e
        jr z, .empty
        bit 7, d
        jr nz, .empty
        bit 7, h
        jr z, .inside
        ex de, hl
        add hl, de                              ; 長さ＋負の位置
        jr nc, .empty
        ld a, h
        or l
        jr z, .empty
        ex de, hl
        call negate
        ld (gfx_skip), hl
        ld hl, 0
.inside:
        ld a, c                                 ; BC＝位置から端までの長さ
        sub l
        ld c, a
        ld a, b
        sbc a, h
        ld b, a
        jr c, .empty
        or c
        jr z, .empty
        ld a, c
        sub e
        ld a, b
        sbc a, d
        ret nc
        ld d, b
        ld e, c
        or a
        ret
.empty:
        scf
        ret

; GBOX ( x y w h c -- )
xt_gbox:        DW code_gbox
code_gbox:
        pop hl
        ld a, l
        ld (gfx_color), a
        pop de
        pop hl
        ld (box_width), hl
        pop hl
        ex (sp), hl
        ld (box_x), hl
        pop hl
        ld a, (gfx_active)
        or a
        jp z, next
        push bc
        ld bc, GFX_HEIGHT
        call gfx_clip
        jr c, .done
        ld (box_y), hl
        ld (box_height), de
        ld hl, (box_x)
        ld de, (box_width)
        ld bc, GFX_WIDTH
        call gfx_clip
        jr c, .done
        ld (box_x), hl
        ld (box_width), de
        call gfx_box
.done:
        pop bc
        jp next

; GLINE ( x1 y1 x2 y2 c -- ) 差の大きい軸を1ドットずつ進め、もう一方の軸は i 番目の点で
; 始点から (i×小さい差＋大きい差÷2)÷大きい差 だけ進める（÷は切捨て）。
xt_gline:       DW code_gline
code_gline:
        pop hl
        ld a, l
        ld (gfx_color), a
        pop hl
        ld (line_y2), hl
        pop hl
        ld (line_x2), hl
        pop hl
        ld (line_y1), hl
        pop hl
        ld (line_x1), hl
        ld a, (gfx_active)
        or a
        jp z, next
        push bc
        ld de, (line_x2)                        ; 両端が同じ側の外なら何も見えない
        ld bc, GFX_WIDTH
        call line_outside
        jr c, .done
        ld hl, (line_y1)
        ld de, (line_y2)
        ld bc, GFX_HEIGHT
        call line_outside
        jr c, .done
        ld hl, (line_y1)
        ld de, (line_y2)
        call line_delta
        sub $10                                 ; INC HL、DEC HL を INC DE、DEC DE に変える
        ld c, a
        push hl
        ld hl, (line_x1)
        ld de, (line_x2)
        call line_delta
        ld b, a
        pop de
        or a                                    ; HL＝xの差、DE＝yの差、B、C＝進める命令
        sbc hl, de
        add hl, de
        jr nc, .wide
        ex de, hl
        ld a, b
        ld b, c
        ld c, a
.wide:
        ld a, b
        ld (.major), a
        ld a, c
        ld (.minor), a
        push hl
        pop iy                                  ; IY＝残りの点の数
        push hl
        push de
        exx
        pop de                                  ; DE'＝小さい差、BC'＝大きい差、HL'＝端数
        pop bc
        ld h, b
        ld l, c
        srl h
        rr l
        exx
        ld hl, (line_x1)
        ld de, (line_y1)
.dot:
        push hl
        push de
        call dot_inside
        pop de
        pop hl
        ld a, iyh
        or iyl
        jr z, .done
        dec iy
.major:
        nop                                     ; 実行時に決める
        exx
        add hl, de
        jr c, .over
        or a
        sbc hl, bc
        jr nc, .turn
        add hl, bc
        exx
        jr .dot
.over:
        or a
        sbc hl, bc
.turn:
        exx
.minor:
        nop                                     ; 実行時に決める
        jr .dot
.done:
        pop bc
        jp next

; HL と DE がともに負か、ともに BC 以上なら C=1。
line_outside:
        ld a, h
        and d
        rla
        ret c
        call .beyond
        ret nc
        ex de, hl
.beyond:
        ld a, h
        rla
        ccf
        ret nc
        or a
        sbc hl, bc
        ccf
        ret

; HL から DE までの差の絶対値（0～65535）を HL に、進める命令を A に返す。DE を壊す。
line_delta:
        ex de, hl
        or a
        sbc hl, de
        ld a, $23                               ; INC HL
        jp pe, .overflow
        ret p
.down:
        call negate
        ld a, $2B                               ; DEC HL
        ret
.overflow:
        ret m
        jr .down

; SHAPE 名前 ( addr w h -- ) 名前の扱いは : と同じ
xt_shape:       DW code_shape
code_shape:
        pop de
        ld (shape_height), de
        pop hl
        ld (shape_width), hl
        ex (sp), hl
        ld (shape_source), hl
        pop hl
        push bc
        dec hl                                  ; 1～GFX_WIDTH、1～GFX_HEIGHT だけを受け付ける
        ld bc, GFX_WIDTH
        or a
        sbc hl, bc
        jr nc, .bad_size
        ex de, hl
        dec hl
        ld bc, GFX_HEIGHT
        or a
        sbc hl, bc
        jr nc, .bad_size
        call begin_definition
        ld hl, do_body
        call define_cell
        ld hl, (shape_width)
        call define_cell
        ld hl, (shape_height)
        call define_cell
        call gfx_shape_size
        call dict_allot
        jp c, dictionary_full
        call gfx_convert
        call end_definition
        pop bc
        jp next
.bad_size:
        ld hl, shape_size_text
        jp abort_message

; GPUT ( 図形 x y -- )
xt_gput:        DW code_gput
code_gput:
        pop de
        pop hl
        ld (put_x), hl
        pop hl
        ld a, (gfx_active)
        or a
        jp z, next
        push bc
        ld c, (hl)
        inc hl
        ld b, (hl)
        inc hl
        ld (put_width), bc
        ld c, (hl)
        inc hl
        ld b, (hl)
        inc hl
        ld (put_height), bc
        ld (put_source), hl
        ex de, hl
        ld d, b
        ld e, c
        ld bc, GFX_HEIGHT
        call gfx_clip
        jr c, .done
        ld (put_y), hl
        ld (put_rows), de
        call gfx_put
.done:
        pop bc
        jp next

shape_size_text:
        DB " SHAPE SIZE ERROR ! ", 0

gfx_color:      DB 0                            ; 下位3ビットだけを使う
gfx_skip:       DW 0
box_x:          DW 0
box_y:          DW 0
box_width:      DW 0
box_height:     DW 0
line_x1:        DW 0
line_y1:        DW 0
line_x2:        DW 0
line_y2:        DW 0
shape_source:   DW 0
shape_width:    DW 0
shape_height:   DW 0
put_source:     DW 0
put_x:          DW 0
put_y:          DW 0
put_width:      DW 0
put_height:     DW 0                            ; 図形全体の高さ
put_rows:       DW 0                            ; 描く行数。上で切った行数は gfx_skip
