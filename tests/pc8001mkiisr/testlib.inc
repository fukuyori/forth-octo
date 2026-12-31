; SPDX-License-Identifier: MIT
; 対象機上の試験イメージの共通部分。ORG の直後で読み込む。
; 各ケースのスレッドを実行し、出力（xt_out が受け取った値）と、終了時のデータスタックの
; 値・順序・深さ、戻りスタックの深さを照合する。失敗したケースは NG と名前を表示する。
;
; 読み込む側で定義するもの
;   cases、CASE_TOTAL        ケースの並びと個数。並びは名前の代わりの0で終わる
;   pass_text、fail_text     最後に表示する文字列
;   PATTERN_LOW、PATTERN_HIGH  $BFFF まで、DSTACK_LIMIT の手前までの、変わってはならない
;                            領域の先頭

image_start:
cold:
        di
        ld sp, test_stack_top
        call con_init
        ld hl, PATTERN_LOW                      ; イメージの外に番地から決まる値を書いておく
        ld bc, RESIDENT_BASE - PATTERN_LOW
        call fill_pattern
        ld hl, PATTERN_HIGH
        ld bc, DSTACK_LIMIT - PATTERN_HIGH
        call fill_pattern
        ld hl, cases
        ld (case_ptr), hl

; ケースの並び: 名前,0／スレッドの番地／出力の個数と値／スタックの深さと値（最上段から）
next_case:
        ld hl, log
        ld (log_ptr), hl
        ld hl, (case_ptr)
        ld a, (hl)
        or a
        jp z, finish
        ld (case_name), hl
.name:
        ld a, (hl)
        inc hl
        or a
        jr nz, .name
        ld c, (hl)
        inc hl
        ld b, (hl)
        inc hl
        ld (case_ptr), hl
        jp forth_start

; スレッドの最後に置く。製品のスタックを離れて結果を調べる。
xt_end:         DW code_end
code_end:
        ld (got_sp), sp
        ld (got_ix), ix
        ld sp, test_stack_top
        ld ix, 0                                ; forth_start が毎回初期化することも調べる
        xor a
        ld (case_bad), a

        ld hl, (log_ptr)                        ; 出力
        ld de, log
        or a
        sbc hl, de
        ex de, hl                               ; DE＝バイト数、HL＝実際の値
        call compare_cells

        ld hl, DSTACK_TOP                       ; データスタック
        ld de, (got_sp)
        or a
        sbc hl, de
        ex de, hl
        call compare_cells

        ld hl, (got_ix)
        ld de, RSTACK_TOP
        or a
        sbc hl, de
        call nz, mark_bad

        ld a, (case_bad)
        or a
        ld hl, case_count
        jr z, .good
        ld hl, ng_text
        call put_text
        ld hl, (case_name)
        call put_text
        ld a, 13
        call con_emit
        ld hl, bad_count
.good:
        inc (hl)
        jr next_case

; HL の DE バイトを、case_ptr の「個数、値の並び」と比べ、case_ptr を進める。
; 個数が FULL_STACK なら値の並びはなく、DSTACK_CELLS、…、2、1 と比べる。
FULL_STACK      EQU $FF
compare_cells:
        push hl
        ld hl, (case_ptr)
        ld a, (hl)
        inc hl
        cp FULL_STACK
        jr z, .full
        add a, a
        ld c, a
        ld b, 0                                 ; BC＝期待するバイト数
        push hl
        add hl, bc
        ld (case_ptr), hl
        pop hl
        ex (sp), hl                             ; HL＝実際の値、(SP)＝期待する値
        ld a, d
        cp b
        jr nz, .length
        ld a, e
        cp c
        jr nz, .length
        pop de
.byte:
        ld a, b
        or c
        ret z
        ld a, (de)
        cpi                                     ; HL を進め、BC を減らす
        jr nz, mark_bad
        inc de
        jr .byte
.full:
        ld (case_ptr), hl
        ld hl, -DSTACK_CELLS * 2
        add hl, de
        ld a, h
        or l
        jr nz, .length
        pop hl
        ld b, DSTACK_CELLS
.cell:
        ld a, (hl)
        cp b
        jr nz, mark_bad
        inc hl
        ld a, (hl)
        or a
        jr nz, mark_bad
        inc hl
        djnz .cell
        ret
.length:
        pop de
mark_bad:
        ld a, 1
        ld (case_bad), a
        ret

finish:
        ld hl, PATTERN_LOW
        ld bc, RESIDENT_BASE - PATTERN_LOW
        call check_pattern
        ld hl, PATTERN_HIGH
        ld bc, DSTACK_LIMIT - PATTERN_HIGH
        call check_pattern
        ld a, (bad_count)
        or a
        ld hl, fail_text
        jr nz, .result
        ld a, (case_count)
        cp CASE_TOTAL
        jr nz, .result
        ld hl, pass_text
.result:
        call put_text
.halt:
        jr .halt

; HL から BC バイトに、番地の上位と下位の排他的論理和を書く。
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

; fill_pattern の値が残っていなければ、番地によらず1件の失敗として数える。
check_pattern:
        ld a, h
        xor l
        cp (hl)
        jr nz, .changed
        inc hl
        dec bc
        ld a, b
        or c
        jr nz, check_pattern
        ret
.changed:
        ld hl, bad_count
        inc (hl)
        ld hl, memory_text
        jp put_text

put_text:
        ld a, (hl)
        or a
        ret z
        inc hl
        call con_emit
        jr put_text

; ( n -- ) 出力として記録する。仕様書の ZP の代わりに使う
xt_out:         DW code_out
code_out:
        pop de
        ld hl, (log_ptr)
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        ld (log_ptr), hl
        jp next

; ( -- 1 2 … DSTACK_CELLS-1 ) あと1個で満杯になるまで積む
xt_fill:        DW code_fill
code_fill:
        ld hl, 1
.push:
        push hl
        inc l
        ld a, l
        cp DSTACK_CELLS
        jr nz, .push
        jp next

        MACRO TO_PAGE_END bytes                 ; 次のページの bytes 前まで空ける
        DS (0 - bytes - $) & $FF
        ENDM

ng_text:        DB "NG ", 0
memory_text:    DB "NG MEMORY", 13, 0

case_ptr:       DW 0
case_name:      DW 0
got_sp:         DW 0
got_ix:         DW 0
log_ptr:        DW 0
case_bad:       DB 0
case_count:     DB 0                            ; 合格したケースの数
bad_count:      DB 0
log:            DS 128
                DS 64
test_stack_top:
