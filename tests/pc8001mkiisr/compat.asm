; SPDX-License-Identifier: MIT
; 試験ファイル（tests/compat、tests/core）を実行し、出力を照合する試験イメージ。試験データの群
; （build.zig）ごとに同じイメージを作り、compat、core、limits、base、memory の名前で配置する。
; 対話ループの文字入出力を差し替え、入力を試験データから与えて、出力を1文字ずつ比べる。
; ケースごとに forth_cold から始める。割り込みは製品と同じ処理で受け付けたまま進める。
;
; データは tools/compat.zig が作り、$9000 から読み込む。定義の領域を空けるため、始めに
; ROM と同じ番地の下位RAMへ写し、終わるまで下位RAMを選んでおく。ROM は使わない。
; やり直すときは、データも読み込み直すこと。
; 非常駐部（初期辞書と共通語）も下位RAMへ写しておき、終わりに変わっていないことを調べる。

        INCLUDE "../../platform/pc8001mkiisr/memory.inc"

PATTERN_LOW     EQU DICT_BASE + $800            ; この前後は試験で定義に使う
PATTERN_LOW_END EQU DICT_LIMIT - $1500
PATTERN_HIGH    EQU image_end

PORT_LOW_RAM    EQU $E2
LOW_RAM         EQU $11                         ; $0000～$7FFF の読出しと書込みを RAM にする
cases           EQU 0
nonresident_copy EQU $4000                      ; 試験データの後ろ
        ASSERT cases + DICT_LIMIT - DICT_BASE <= nonresident_copy
        ASSERT nonresident_copy + RESIDENT_BASE - image_start <= $8000

        INCLUDE "../../platform/pc8001mkiisr/nonresident.asm"

        INCLUDE "../../platform/pc8001mkiisr/interrupt.asm"

main:
        ld a, LOW_RAM
        out (PORT_LOW_RAM), a
        ld hl, DICT_BASE
        ld de, cases
        ld bc, DICT_LIMIT - DICT_BASE
        ldir
        ld hl, image_start
        ld de, nonresident_copy
        ld bc, RESIDENT_BASE - image_start
        ldir
        call screen.con_init
        ld hl, PATTERN_LOW
        ld bc, DICT_LIMIT - PATTERN_LOW
        call fill_pattern
        ld hl, PATTERN_HIGH
        ld bc, DSTACK_LIMIT - PATTERN_HIGH
        call fill_pattern
        ld hl, cases + 2
        ld (case_ptr), hl

next_case:
        ld sp, DSTACK_TOP
        ld hl, (case_ptr)
        ld a, (hl)
        inc hl
        or a
        jr z, finish
        dec a
        jr nz, .case
        call show_text                          ; 表題
        ld (case_ptr), hl
        jr next_case
.case:
        ld (case_name), hl
.name:
        ld a, (hl)
        inc hl
        or a
        jr nz, .name
        ld (case_ptr), hl
        ld (case_bad), a
        ld (checking), a                        ; 起動時の表示は照合しない
        jp forth_cold

finish:
        ld hl, image_start                      ; 辞書の上限を越えた書込みを調べる
        ld de, nonresident_copy
        ld bc, RESIDENT_BASE - image_start
.nonresident:
        ld a, (de)
        cp (hl)
        jr nz, .memory
        inc hl
        inc de
        dec bc
        ld a, b
        or c
        jr nz, .nonresident
        ld hl, PATTERN_LOW
        ld bc, PATTERN_LOW_END - PATTERN_LOW
        call check_pattern
        jr nz, .memory
        ld hl, PATTERN_HIGH
        ld bc, DSTACK_LIMIT - PATTERN_HIGH
        call check_pattern
        jr z, .count
.memory:
        ld hl, memory_text
        call show_text
        jr .failed
.count:
        ld hl, (cases)
        ld de, (passed)
        or a
        sbc hl, de
        ld hl, pass_text
        jr z, .result
.failed:
        ld hl, fail_text
.result:
        call show_text
.halt:
        jr .halt

; 対話ループから見える文字入出力

con_init:
        ret

con_emit:
        push hl
        push af
        ld a, (checking)
        or a
        jr z, .done
        ld a, (expect_left)
        or a
        call z, expect_ok
        jr z, .bad                              ; 期待より長い
        dec a
        ld (expect_left), a
        ld hl, (expect_ptr)
        pop af
        push af
        cp (hl)
        inc hl
        ld (expect_ptr), hl
        jr z, .done
.bad:
        ld a, 1
        ld (case_bad), a
.done:
        pop af
        pop hl
        ret

; 期待する出力の後には「  OK」と改行が続く。A に残りの文字数を返し、照合済みなら Z=1。
expect_ok:
        ld a, (ok_matched)
        xor 1
        ret z
        ld (ok_matched), a
        ld hl, line_ok
        ld (expect_ptr), hl
        ld a, line_ok_end - line_ok
        or a
        ret

; 前の行の出力が終わったことを調べ、次の行を渡す。ケースの終わりなら結果を数える。
con_getline:
        push bc
        push de
        push hl
        ld a, (checking)
        or a
        jr z, .started
        ld a, (ok_matched)
        dec a
        call nz, mark_bad                       ; 期待より短い
        ld a, (expect_left)
        or a
        call nz, mark_bad
        IFDEF GRAPHICS
        jr .continue
.started:
        call add_helpers
.continue:
        ELSE
.started:
.continue:
        ENDIF
        ld hl, (case_ptr)
        ld a, (hl)
        cp 3
        jr z, .line
        cp 8
        jr nz, .not_preamble
        inc hl
        ld (case_ptr), hl
        ld hl, preamble
        ld b, LINE_SIZE
        jr .line
.not_preamble:
        cp 4
        jp c, .case_end
        inc hl
        call directive
        ld (case_ptr), hl
        jr .continue
.line:
        pop de                                  ; DE＝行の領域
        push de
        push de
        ld a, '7'                               ; 行の後ろを読む誤りが結果に出るようにする
.junk:
        ld (de), a
        inc de
        djnz .junk
        pop de
        inc hl
        ld c, (hl)
        inc hl
        ld a, c
        or a
        jr z, .copied
        ldir
.copied:
        ld c, (hl)
        ld b, 0
        inc hl
        ld (expect_ptr), hl
        push af
        ld a, c
        ld (expect_left), a
        add hl, bc
        ld de, preamble_end
        or a
        sbc hl, de
        jr z, .shared                           ; case_ptr は次のデータを指している
        add hl, de
        ld (case_ptr), hl
.shared:
        xor a
        ld (ok_matched), a
        inc a
        ld (checking), a
        pop af
        pop hl
        pop de
        pop bc
        ret
.case_end:
        ld a, (case_bad)
        or a
        jr nz, .failed
        ld hl, passed
        inc (hl)
        jp nz, next_case
        inc hl
        inc (hl)
        jp next_case
.failed:
        ld hl, ng_text
        call show_text
        ld hl, (case_name)
        call show_text
        ld a, 13
        call screen.con_emit
        jp next_case

; 種類 A（4～7、9）の辞書の操作を行う。HL は種類の次を指し、その操作の次まで進む。
directive:
        cp 9
        jr z, .empty
        cp 6
        jr z, .mark
        jr nc, .same
        ld e, (hl)
        inc hl
        ld d, (hl)
        inc hl
        push hl
        ld hl, DICT_LIMIT
        or a
        sbc hl, de
        ex de, hl                               ; DE＝空きが n になる空き領域の先頭
        pop hl
        cp 5
        jr z, .left
        ld (dict_here), de
        ret
.left:
        push hl
        ld hl, (dict_here)
        jr .compare
.empty:
        push hl
        ld hl, (dict_here)
        ld de, DICT_BASE
        jr .compare
.mark:
        ld de, (dict_here)
        ld (marked_here), de
        ld de, (dict_latest)
        ld (marked_latest), de
        ret
.same:
        push hl
        ld hl, (dict_latest)
        ld de, (marked_latest)
        or a
        sbc hl, de
        call nz, mark_bad
        ld hl, (dict_here)
        ld de, (marked_here)
.compare:
        or a
        sbc hl, de
        call nz, mark_bad
        pop hl
        ret

mark_bad:
        ld a, 1
        ld (case_bad), a
        ret

; HL の0で終わる文字列を画面に表示し、HL を0の次へ進める。
show_text:
        ld a, (hl)
        inc hl
        or a
        ret z
        call screen.con_emit
        jr show_text

boot_message:   DB "BOOT", 13, 0
ng_text:        DB "NG ", 0
memory_text:    DB "NG MEMORY", 13, 0
pass_text:      DB "TEXT TEST PASSED", 13, 0
fail_text:      DB "TEXT TEST FAILED", 13, 0

line_ok:        DB "  OK", 13
line_ok_end:
preamble:       DB 3, .input_end - .input
.input:         DB ": ZP . CR ;"
.input_end:     DB 0
preamble_end:

case_ptr:       DW 0
case_name:      DW 0
expect_ptr:     DW 0
expect_left:    DB 0
ok_matched:     DB 0                            ; 「  OK」の照合に入ったら1
marked_here:    DW 0
marked_latest:  DW 0
passed:         DW 0
checking:       DB 0
case_bad:       DB 0

        INCLUDE "pattern.inc"
        MODULE screen
        INCLUDE "../../platform/pc8001mkiisr/console.asm"
        ENDMODULE
        INCLUDE "../../cpu/z80/kernel.asm"
        INCLUDE "../../cpu/z80/dictionary.asm"
        INCLUDE "../../cpu/z80/number.asm"
        INCLUDE "../../cpu/z80/interpreter.asm"
        IFDEF GRAPHICS
        INCLUDE "../../platform/pc8001mkiisr/graphics.asm"
        INCLUDE "../../platform/pc8001mkiisr/sound.asm"
        INCLUDE "../../cpu/z80/graphics.asm"
        INCLUDE "../../cpu/z80/sound.asm"
        INCLUDE "helpers.asm"
        ELSE
        INCLUDE "stub.asm"
        ENDIF
        INCLUDE "../../cpu/z80/time.asm"

image_end:
        ASSERT image_end < DSTACK_LIMIT
