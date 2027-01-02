; SPDX-License-Identifier: MIT
; 入力で動く図形4個の負荷プログラム。条件は docs/pc8001mkiisr-toolchain.ja.md の #4363 による。
; 製品には含めない。#4380 の測定に使う。
;
; 起動すると描く図形を作り、負荷の種類をキーで選ばせる。D は描画だけ、S は発音だけ、B は同時。
; D では音量を0にして、同じ発音の処理を行う。S では図形を止める。
; 選ぶと基準画面を表示し、60秒後に LOAD END を表示して止まる。やり直すときは GC000。
;
; 描画、発音、入力は、製品の語を ITC のスレッドから呼ぶ。製品にまだない語は、このファイルと helpers.asm
; に置く。各スレッドの前に、Forth で書いた場合の形を示す。
;
; 図形は毎回2ドット動く。自動の A、B、C は横に往復し、端に着いた次の回に向きを変える。入力の M は、
; 最後に押した方向へ進み続け、範囲の端で止まる。同時に押した方向は足し合わせ、反対どうしは
; 打ち消す。決定は無視する。重なったときは A、B、C、M の順に上になる。
;
; 音はチャネル0で、NOTES の4つの音程を0.5秒ごとに繰り返す。
;
; 描画先のページには、表示中の1回前の図形が残っている。そこで、表示中の位置（MX など）のほかに
; その1回前の位置（MX1 など）を覚えておき、まずそこを消してから、位置を進めて描く。
;
; 測定で使う目印。スレッドのセルの番地で、next に入ったときに BC がこの値になる
;   mark_start   基準画面を表示した直後。基準画面は、続く最初のフレームから見える
;   mark_input   1回の更新の始まり。入力を読み始める
;   mark_done    描画と発音の処理の終わり。続けて GSHOW が帰線を待つ
;   mark_end     60秒が過ぎた。この後に終わりの表示をする

        INCLUDE "../../platform/pc8001mkiisr/memory.inc"

        ORG RESIDENT_BASE

LOAD_MSEC       EQU 60000
TUNE_MSEC       EQU 500                         ; 音程を変える間隔
LOAD_DRAW       EQU 1                           ; MODE のビット
LOAD_SOUND      EQU 2
SIZE            EQU 16                          ; 図形の幅と高さ
STEP            EQU 2
AUTO_RIGHT      EQU GFX_WIDTH - SIZE            ; 自動の図形の x の最大
A_Y             EQU 24
B_Y             EQU 56
C_Y             EQU 160
M_LEFT          EQU 88                          ; 入力の図形の範囲
M_RIGHT         EQU 216
M_TOP           EQU 76
M_BOTTOM        EQU 140

image_start:
        INCLUDE "../../platform/pc8001mkiisr/interrupt.asm"

main:
        call io_reset
        call con_init
        call dict_reset
        xor a
        ld (compiling), a
        ld bc, load
        jp forth_start

        MACRO LITERAL value
        DW xt_lit, value
        ENDM

        MACRO FETCH variable                    ; 変数 @
        DW variable, xt_fetch
        ENDM

        MACRO STORE variable                    ; 変数 !
        DW variable, xt_store
        ENDM

        MACRO IF_ZERO target                    ; 0なら飛ぶ。IF と UNTIL に当たる
        DW xt_0branch, target
        ENDM

; LOAD  PICTURES SELECT READY MODE @ 2 AND IF 15 ELSE 0 THEN 0 VOL
;       MSEC DUP T0 ! 500 - TS ! 0 NI !
;       BEGIN KEYS PAD ! TUNE
;         MODE @ 1 AND IF ERASE MOVE DRAW THEN
;         GSHOW MSEC T0 @ - 60000 U< 0= UNTIL 0 QUIET
load:
        DW pictures, xt_select, ready
        FETCH mode
        LITERAL LOAD_SOUND
        DW xt_and
        IF_ZERO .mute
        LITERAL 15
        DW xt_branch, .volume
.mute:
        LITERAL 0
.volume:
        LITERAL 0
        DW xt_vol
mark_start:
        DW xt_msec, xt_dup
        STORE t0
        LITERAL TUNE_MSEC
        DW xt_minus
        STORE ts                                ; 最初の音は、最初の更新で鳴らす
        LITERAL 0
        STORE ni
mark_input:
        DW xt_keys
        STORE pad
        DW tune
        FETCH mode
        LITERAL LOAD_DRAW
        DW xt_and
        IF_ZERO mark_done
        DW erase, move, draw
mark_done:
        DW xt_gshow, xt_msec
        FETCH t0
        DW xt_minus
        LITERAL LOAD_MSEC
        DW xt_u_less, xt_0equal
        IF_ZERO mark_input
mark_end:
        LITERAL 0
        DW xt_quiet, xt_finish

; TUNE  MSEC TS @ - 500 U< 0= IF
;         500 TS +! NOTES NI @ + @ 0 TONE NI @ 2 + 6 AND NI ! THEN
tune:
        DW do_colon, xt_msec
        FETCH ts
        DW xt_minus
        LITERAL TUNE_MSEC
        DW xt_u_less, xt_0equal
        IF_ZERO .done
        LITERAL TUNE_MSEC
        DW ts, xt_plus_store, notes
        FETCH ni
        DW xt_plus, xt_fetch
        LITERAL 0
        DW xt_tone
        FETCH ni
        LITERAL 2
        DW xt_plus
        LITERAL 6
        DW xt_and
        STORE ni
.done:
        DW xt_exit

; PICTURES  図形を作る。SHAPE の名前は、対話の行の代わりに xt_name で与える
pictures:
        DW do_colon
        LITERAL art_a
        LITERAL SIZE
        LITERAL SIZE
        DW xt_name, name_a, xt_shape
        LITERAL art_b
        LITERAL SIZE
        LITERAL SIZE
        DW xt_name, name_b, xt_shape
        LITERAL art_c
        LITERAL SIZE
        LITERAL SIZE
        DW xt_name, name_c, xt_shape
        LITERAL art_m
        LITERAL SIZE
        LITERAL SIZE
        DW xt_name, name_m, xt_shape, xt_exit

; READY  位置を初めの値にし、両方のページに同じ基準画面を描いて表示する
ready:
        DW do_colon
        LITERAL 0
        STORE ax
        LITERAL 102
        STORE bx
        LITERAL 204
        STORE cx
        LITERAL STEP
        STORE ad
        LITERAL -STEP
        STORE bd
        LITERAL STEP
        STORE cd
        LITERAL 152
        STORE mx
        LITERAL 92
        STORE my
        LITERAL 0
        STORE dir
        DW remember
        DW xt_gopen, xt_drop, draw, xt_gshow, draw, xt_gshow, xt_exit

; REMEMBER  AX @ AX1 !  （B、C、M も同じ）
remember:
        DW do_colon
        FETCH ax
        STORE ax1
        FETCH bx
        STORE bx1
        FETCH cx
        STORE cx1
        FETCH mx
        STORE mx1
        FETCH my
        STORE my1
        DW xt_exit

; MOVE  REMEMBER
;       AX @ AD @ + 305 U< 0= IF 0 AD @ - AD ! THEN AD @ AX +!  （B、C も同じ）
;       PAD @ 15 AND DUP IF DIR ! ELSE DROP THEN
;       DIR @ 1 AND IF MY @ 2 - 76 MAX MY ! THEN  （下、左、右も同じ）
        MACRO MOVE_AUTO place, speed
        FETCH place
        FETCH speed
        DW xt_plus
        LITERAL AUTO_RIGHT + 1
        DW xt_u_less, xt_0equal
        IF_ZERO .inside
        LITERAL 0
        FETCH speed
        DW xt_minus
        STORE speed
.inside:
        FETCH speed
        DW place, xt_plus_store
        ENDM

        MACRO MOVE_INPUT bit, place, operator, limit, choose
        FETCH dir
        LITERAL bit
        DW xt_and
        IF_ZERO .skip
        FETCH place
        LITERAL STEP
        DW operator
        LITERAL limit
        DW choose
        STORE place
.skip:
        ENDM
move:
        DW do_colon, remember
move_a: MOVE_AUTO ax, ad
move_b: MOVE_AUTO bx, bd
move_c: MOVE_AUTO cx, cd
move_m:
        FETCH pad
        LITERAL 15
        DW xt_and, xt_dup
        IF_ZERO .none
        STORE dir
        DW xt_branch, move_up
.none:
        DW xt_drop
move_up:
        MOVE_INPUT 1, my, xt_minus, M_TOP, xt_max
move_down:
        MOVE_INPUT 2, my, xt_plus, M_BOTTOM, xt_min
move_left:
        MOVE_INPUT 4, mx, xt_minus, M_LEFT, xt_max
move_right:
        MOVE_INPUT 8, mx, xt_plus, M_RIGHT, xt_min
        DW xt_exit

; ERASE  AX1 @ 24 16 16 0 GBOX  （B、C も同じ）  MX1 @ MY1 @ 16 16 0 GBOX
        MACRO CLEAR_BOX
        LITERAL SIZE
        LITERAL SIZE
        LITERAL 0
        DW xt_gbox
        ENDM
erase:
        DW do_colon
        FETCH ax1
        LITERAL A_Y
        CLEAR_BOX
        FETCH bx1
        LITERAL B_Y
        CLEAR_BOX
        FETCH cx1
        LITERAL C_Y
        CLEAR_BOX
        FETCH mx1
        FETCH my1
        CLEAR_BOX
        DW xt_exit

; DRAW  PA AX @ 24 GPUT  （B、C も同じ）  PM MX @ MY @ GPUT
draw:
        DW do_colon
        DW picture_a
        FETCH ax
        LITERAL A_Y
        DW xt_gput, picture_b
        FETCH bx
        LITERAL B_Y
        DW xt_gput, picture_c
        FETCH cx
        LITERAL C_Y
        DW xt_gput, picture_m
        FETCH mx
        FETCH my
        DW xt_gput, xt_exit

; 図形は定義領域の先頭から順に作られるので、xt の番地は前もって決まる。
PICTURE_NAME    EQU 2                           ; 名前の長さ
PICTURE_BYTES   EQU DICT_NAME + PICTURE_NAME + 2 + 4 + SIZE * SIZE / 8 * 3
picture_a       EQU DICT_BASE + DICT_NAME + PICTURE_NAME
picture_b       EQU picture_a + PICTURE_BYTES
picture_c       EQU picture_b + PICTURE_BYTES
picture_m       EQU picture_c + PICTURE_BYTES
name_a:         DB "PA"
name_b:         DB "PB"
name_c:         DB "PC"
name_m:         DB "PM"

; 変数。VARIABLE 名前 で作る語と同じ形にする
mode:           DW do_body, 0
t0:             DW do_body, 0
ts:             DW do_body, 0                   ; 今の音を鳴らし始めるはずだった時刻
ni:             DW do_body, 0                   ; 次の音の、NOTES の中の位置
notes:          DW do_body, 2616, 3296, 3920, 5233
pad:            DW do_body, 0                   ; この回に読んだ KEYS の値
dir:            DW do_body, 0                   ; 進んでいる方向
ax:             DW do_body, 0
ax1:            DW do_body, 0                   ; 表示中の画面の1回前の位置
ad:             DW do_body, 0                   ; 1回の移動量
bx:             DW do_body, 0
bx1:            DW do_body, 0
bd:             DW do_body, 0
cx:             DW do_body, 0
cx1:            DW do_body, 0
cd:             DW do_body, 0
mx:             DW do_body, 0
mx1:            DW do_body, 0
my:             DW do_body, 0
my1:            DW do_body, 0

; 準備と終わりの処理。60秒の間は使わない

; ( -- ) 直後のセルが指す2文字を、次に parse_word が読む名前にする
xt_name:        DW code_name
code_name:
        ld a, (bc)
        ld l, a
        inc bc
        ld a, (bc)
        ld h, a
        inc bc
        ld (line_next), hl
        ld a, PICTURE_NAME
        ld (line_left), a
        jp next

; ( -- ) 負荷の種類をキーで選び、MODE に入れる
xt_select:      DW code_select
code_select:
        ld hl, select_text
        call put_text
.key:
        call con_key
        ld l, LOAD_DRAW
        cp 'D'
        jr z, .chosen
        ld l, LOAD_SOUND
        cp 'S'
        jr z, .chosen
        ld l, LOAD_DRAW + LOAD_SOUND
        cp 'B'
        jr nz, .key
.chosen:
        call con_emit
        ld a, l
        ld (mode + 2), a
        jp next

; ( -- ) 両スタックが空であることを調べ、結果を示して止まる
xt_finish:      DW code_finish
code_finish:
        ld hl, DSTACK_TOP
        or a
        sbc hl, sp
        jr nz, .bad
        push ix
        pop de
        ld hl, RSTACK_TOP
        or a
        sbc hl, de
        ld hl, end_text
        jr z, .show
.bad:
        ld hl, bad_text
.show:
        call put_text
.halt:
        jr .halt

boot_message:                                   ; エラーで対話に戻ったときのために置く
select_text:    DB "LOAD D:DRAW S:SOUND B:BOTH ? ", 0
end_text:       DB 13, "LOAD END", 13, 0
bad_text:       DB 13, "LOAD STACK NG", 13, 0

; 図形。1ドットを1文字で表す。SHAPE は下位3ビットだけを使うので、数字のまま色番号になる
art_a:
        DB "7777777777777777"
        DB "7666666666666667"
        DB "7655555555555567"
        DB "7654444444444567"
        DB "7654333333334567"
        DB "7654322222234567"
        DB "7654321111234567"
        DB "7654321001234567"
        DB "7654321001234567"
        DB "7654321111234567"
        DB "7654322222234567"
        DB "7654333333334567"
        DB "7654444444444567"
        DB "7655555555555567"
        DB "7666666666666667"
        DB "7777777777777777"
art_b:
        DB "7777777777777777"
        DB "7112233445566777"
        DB "7122334455667707"
        DB "7223344556677007"
        DB "7233445566770017"
        DB "7334455667700117"
        DB "7344556677001127"
        DB "7445566770011227"
        DB "7455667700112237"
        DB "7556677001122337"
        DB "7566770011223347"
        DB "7667700112233447"
        DB "7677001122334457"
        DB "7770011223344557"
        DB "7700112233445567"
        DB "7777777777777777"
art_c:
        DB "2222222006666666"
        DB "2222220770666666"
        DB "2222207667066666"
        DB "2222076556706666"
        DB "2220765445670666"
        DB "2207654334567066"
        DB "2076543223456706"
        DB "0765432112345670"
        DB "0765432112345670"
        DB "6076543223456702"
        DB "6607654334567022"
        DB "6660765445670222"
        DB "6666076556702222"
        DB "6666607667022222"
        DB "6666660770222222"
        DB "6666666002222222"
art_m:
        DB "1111111771111111"
        DB "1111777777771111"
        DB "1117712223377111"
        DB "1177445556667711"
        DB "1774445556667771"
        DB "1734445556667771"
        DB "1767770001112271"
        DB "7767770001112277"
        DB "7767770001112277"
        DB "1712223334445571"
        DB "1712223334445571"
        DB "1772223334445771"
        DB "1177556667777711"
        DB "1117756667777111"
        DB "1111777777771111"
        DB "1111111771111111"

; 製品にまだない語

; @ ( 番地 -- n )
xt_fetch:       DW code_fetch
code_fetch:
        pop hl
        ld e, (hl)
        inc hl
        ld d, (hl)
        push de
        jp next

; ! ( n 番地 -- )
xt_store:       DW code_store
code_store:
        pop hl
        pop de
        ld (hl), e
        inc hl
        ld (hl), d
        jp next

; +! ( n 番地 -- )
xt_plus_store:  DW code_plus_store
code_plus_store:
        pop hl
        pop de
        ld a, (hl)
        add a, e
        ld (hl), a
        inc hl
        ld a, (hl)
        adc a, d
        ld (hl), a
        jp next

; AND ( a b -- n )
xt_and:         DW code_and
code_and:
        pop de
        pop hl
        ld a, l
        and e
        ld l, a
        ld a, h
        and d
        ld h, a
        push hl
        jp next

; U< ( a b -- f ) 符号なしで比べ、真なら1
xt_u_less:      DW code_u_less
code_u_less:
        pop de
        pop hl
        or a
        sbc hl, de
        ld hl, 0
        rl l
        push hl
        jp next

; 0= ( n -- f )
xt_0equal:      DW code_0equal
code_0equal:
        pop hl
        ld a, h
        or l
        ld hl, 0
        jr nz, .push
        inc l
.push:
        push hl
        jp next

; MAX ( a b -- n ) 符号付き
xt_max:         DW code_max
code_max:
        pop de
        pop hl
        call signed_less
        jr nc, .push
        ex de, hl
.push:
        push hl
        jp next

; MIN ( a b -- n ) 符号付き
xt_min:         DW code_min
code_min:
        pop de
        pop hl
        call signed_less
        jr c, .push
        ex de, hl
.push:
        push hl
        jp next

; HL＜DE（符号付き）なら C=1。HL、DE を保つ。
signed_less:
        ld a, l
        sub e
        ld a, h
        sbc a, d
        jp po, .sign
        xor $80
.sign:
        rla
        ret

; 直後のセルの番地へ跳ぶ。ELSE が作る
xt_branch:      DW code_branch
code_branch:
        ld a, (bc)
        ld l, a
        inc bc
        ld a, (bc)
        ld b, a
        ld c, l
        jp next

; ( f -- ) 0なら直後のセルの番地へ跳ぶ。IF と UNTIL が作る
xt_0branch:     DW code_0branch
code_0branch:
        pop hl
        ld a, h
        or l
        jr z, code_branch
        inc bc
        inc bc
        jp next

        INCLUDE "../../platform/pc8001mkiisr/console.asm"
        INCLUDE "../../cpu/z80/kernel.asm"
        INCLUDE "../../cpu/z80/dictionary.asm"
        INCLUDE "../../cpu/z80/number.asm"
        INCLUDE "../../cpu/z80/interpreter.asm"
        INCLUDE "../../platform/pc8001mkiisr/graphics.asm"
        INCLUDE "../../platform/pc8001mkiisr/sound.asm"
        INCLUDE "../../cpu/z80/graphics.asm"
        INCLUDE "../../cpu/z80/time.asm"
        INCLUDE "../../cpu/z80/sound.asm"
        INCLUDE "helpers.asm"

; 語は番地で呼ぶので、初期辞書は付けない。付けるとスタックまでの領域に収まらない。
dict_initial:   DW 0
image_end:
