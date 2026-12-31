; SPDX-License-Identifier: MIT
; 辞書の見出しと検索。機種に依存する処理は置かない。
;
; 見出しの形（セルは下位バイトが先）
;   +0  前の見出しの番地。最初の見出しは0
;   +2  xt
;   +4  情報。下位5ビットは名前の長さ（1～31）、次の2ビットは実行に必要なデータスタックの
;       個数（0～3）、最上位ビットは即時の属性。個数は対話ループが実行前に調べる
;   +5  名前の先頭。長さが5以下なら全体、6以上なら先頭の5文字
; 対象機上で作る語は、見出しの直後にコードフィールドを置く。初期辞書の見出しは
; tools/dict.zig が同じ形で作る。
;
; 番地
;   dict_initial  初期辞書の最新の見出しの番地を入れたセル。イメージの末尾にあり、変えない
; 変数
;   dict_latest  最新の見出しの番地
;   dict_here    空き領域の先頭。DICT_BASE から DICT_LIMIT へ伸びる

DICT_XT         EQU 2
DICT_INFO       EQU 4
DICT_NAME       EQU 5
DICT_LENGTH_MASK EQU $1F
DICT_NEEDS_SHIFT EQU 5
DICT_NEEDS_MASK EQU 3 << DICT_NEEDS_SHIFT
DICT_IMMEDIATE  EQU $80
DICT_KEEP       EQU 5           ; 見出しに残す文字数

dict_latest:    DW 0
dict_here:      DW DICT_BASE

; 辞書を初期辞書だけの状態にする。HL を壊す。
dict_reset:
        ld hl, (dict_initial)
        ld (dict_latest), hl
        ld hl, DICT_BASE
        ld (dict_here), hl
        ret

; DE の番地から A 文字の名前を、新しい定義から順に探す。
; 見つかれば HL に見出しの番地を返し、Z=0。なければ HL=0、Z=1。
; BC、DE、IX、IY を保つ。AF を壊す。スタックを8バイト使う（戻り番地を含む）。
dict_find:
        push bc
        ld c, a
        ld hl, (dict_latest)
.entry:
        ld a, h
        or l
        jr z, .done
        push hl
        inc hl
        inc hl
        inc hl
        inc hl
        ld a, (hl)
        and DICT_LENGTH_MASK
        cp c
        jr nz, .next
        cp DICT_KEEP
        jr c, .count
        ld a, DICT_KEEP
.count:
        ld b, a
        push de
.char:
        inc hl
        ld a, (de)
        cp (hl)
        jr nz, .differ
        inc de
        djnz .char
        pop de
        pop hl
        ld a, h                                 ; 見出しは0番地にないので Z=0 になる
        or l
.done:
        pop bc
        ret
.differ:
        pop de
.next:
        pop hl
        ld a, (hl)
        inc hl
        ld h, (hl)
        ld l, a
        jr .entry
        ASSERT DICT_INFO == 4 && DICT_NAME == DICT_INFO + 1
