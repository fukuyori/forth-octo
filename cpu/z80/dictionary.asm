; SPDX-License-Identifier: MIT
; 辞書の見出しと検索。機種に依存する処理は置かない。
;
; 見出しの形（セルは下位バイトが先）
;   +0  前の見出しの番地。最初の見出しは0
;   +2  xt
;   +4  情報。最上位ビットは即時の属性、次の3ビットは実行に必要なデータスタックの個数
;       （0～7）で、対話ループが実行前に調べる。下位4ビットは使わず0にする
;   +5  名前の長さ（1～255）。1行に入る名前はすべて表せる
;   +6  名前の先頭。長さが5以下なら全体、6以上なら先頭の5文字
; 対象機上で作る語は、見出しの直後にコードフィールドを置く。初期辞書の見出しは
; tools/dict.zig が同じ形で作る。
;
; 番地
;   dict_initial  初期辞書の最新の見出しの番地を入れたセル。DICT_LIMIT 以上にあり、変えない
; 変数
;   dict_latest  最新の見出しの番地
;   dict_here    空き領域の先頭。DICT_BASE から DICT_LIMIT へ伸びる
;   dict_new     作りかけの見出しの番地
;
; 語の追加は dict_create、dict_append、dict_link の順に行う。dict_link までは検索に
; 現れないので、途中でやめるときは dict_discard で空き領域の先頭を戻すだけでよい。

DICT_XT         EQU 2
DICT_INFO       EQU 4
DICT_LENGTH     EQU 5
DICT_NAME       EQU 6
DICT_NEEDS_SHIFT EQU 4
DICT_NEEDS_MASK EQU 7 << DICT_NEEDS_SHIFT
DICT_IMMEDIATE  EQU $80
DICT_KEEP       EQU 5           ; 見出しに残す文字数

dict_latest:    DW 0
dict_here:      DW DICT_BASE
dict_new:       DW 0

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
        inc hl
        ld a, (hl)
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
        ASSERT DICT_LENGTH == 5 && DICT_NAME == DICT_LENGTH + 1

; DE の番地から A 文字（1～255）の名前の見出しを、空き領域の先頭に作る。xt は見出しの直後。
; DICT_LIMIT を越えるなら何も書かずに C=1、作れたら C=0 で戻る。BC を保つ。
dict_create:
        push bc
        ld b, a
        ld c, a                                 ; C＝見出しに残す文字数
        cp DICT_KEEP
        jr c, .kept
        ld c, DICT_KEEP
.kept:
        push de
        ld a, c
        add a, DICT_NAME
        ld e, a
        ld d, 0
        ld hl, (dict_here)
        push hl
        add hl, de
        ld de, DICT_LIMIT + 1
        or a
        sbc hl, de
        pop hl
        pop de
        jr nc, .full
        ld (dict_new), hl
        push de
        ld de, (dict_latest)
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        push hl
        ld a, c
        add a, DICT_NAME - DICT_XT
        ld e, a
        ld d, 0
        add hl, de
        ex de, hl
        pop hl
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        ld (hl), 0
        inc hl
        ld (hl), b
        pop de
        ld b, c
.char:
        inc hl
        ld a, (de)
        inc de
        ld (hl), a
        djnz .char
        inc hl
        ld (dict_here), hl
        pop bc
        or a
        ret
.full:
        pop bc
        scf
        ret

; HL の値を空き領域に1セル書いて進める。DICT_LIMIT を越えるなら何も書かずに C=1、
; 書けたら C=0 で戻る。BC を保つ。
dict_append:
        ex de, hl
        ld hl, (dict_here)
        push bc
        ld bc, DICT_LIMIT - 1
        or a
        sbc hl, bc
        jr nc, .full
        add hl, bc
        pop bc
        ld (hl), e
        inc hl
        ld (hl), d
        inc hl
        ld (dict_here), hl
        or a
        ret
.full:
        pop bc
        scf
        ret

; 空き領域を BC バイト取って HL に先頭を返す。DICT_LIMIT を越えるなら何もせずに C=1、
; 取れたら C=0 で戻る。BC、DE を保つ。
dict_allot:
        push de
        ld de, (dict_here)
        ld hl, DICT_LIMIT
        or a
        sbc hl, de
        sbc hl, bc
        ex de, hl
        pop de
        ret c
        push hl
        add hl, bc
        ld (dict_here), hl
        pop hl
        or a
        ret

; 作った語を検索に現れるようにする。HL を壊す。
dict_link:
        ld hl, (dict_new)
        ld (dict_latest), hl
        ret

; 作りかけの語を捨てる。HL を壊す。
dict_discard:
        ld hl, (dict_new)
        ld (dict_here), hl
        ret

; HL の見出しの語と、それより後に作った語、確保した領域を消す。見出しが DICT_BASE から
; DICT_LIMIT の外（初期辞書）なら何もせずに C=1、消したら C=0 で戻る。BC を保つ。
; 消した語の本体とデータは、次に空き領域を使うまで残る。
dict_forget:
        ex de, hl
        ld hl, $10000 - DICT_BASE
        add hl, de
        ccf
        ret c
        ld hl, $10000 - DICT_LIMIT
        add hl, de
        ret c
        ex de, hl
        ld (dict_here), hl
        ld e, (hl)                              ; 作ったときの最新の見出しに戻す
        inc hl
        ld d, (hl)
        ld (dict_latest), de
        ret
        ASSERT DICT_BASE > 0 && DICT_BASE < DICT_LIMIT
