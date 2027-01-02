; SPDX-License-Identifier: MIT
; 非常駐部。イメージの先頭に置き、RESIDENT_BASE の直前で終わる。memory.inc の次に読み込み、
; 続けて常駐部を置く。語が増えると先頭が下へ伸び、利用者の定義領域がその分だけ減る。
;
;   DICT_BASE          利用者の定義とデータ。DICT_LIMIT の手前まで
;   dict_initial       初期辞書（最新の見出しの番地のセルと見出し）。tools/dict.zig が付ける
;   nonresident_start  共通語のコード（cpu/z80/words.asm）。アセンブラの出力はここから始まる
;   RESIDENT_BASE      常駐部。image_end の手前まで
;
; $8000～$BFFF は、グラフィックのプレーンを選んでいる間は VRAM に切り替わる。その間に動く
; 描画の処理と割り込み処理は、非常駐部のコードもデータも使ってはならない。
;
; 先頭の番地は大きさで決まるので、ビルドは2回アセンブルする。1回目は MEASURE を定義して
; 共通語のコードの大きさ（NONRESIDENT_SIZE）だけを求め、2回目はそれを NONRESIDENT_BYTES と
; して受け取り、始めから正しい番地で組み立てる。後ろのラベルの値で ORG を決めると、1回目の
; パスの番地がずれ、EQU で別名を付けたラベルに古い値が残ることがある。
;
;   initial-dict.inc      INITIAL_DICT_SIZE。初期辞書のバイト数。語の一覧から決まる
;   nonresident-size.inc  NONRESIDENT_BYTES。1回目のアセンブルで求めた大きさ
; どちらも tools/dict.zig が作る。HEADERS_ONLY を定義すると共通語を含めない（対話ループの
; ない試験イメージ用）。

        INCLUDE "initial-dict.inc"
        IFDEF MEASURE
NONRESIDENT_BYTES EQU 0
        ELSE
        INCLUDE "nonresident-size.inc"
        ENDIF

        ORG RESIDENT_BASE - NONRESIDENT_BYTES
nonresident_start:
        IFNDEF HEADERS_ONLY
        INCLUDE "../../cpu/z80/words.asm"
        ENDIF
NONRESIDENT_SIZE EQU $ - nonresident_start

dict_initial    EQU nonresident_start - INITIAL_DICT_SIZE
image_start     EQU dict_initial
DICT_LIMIT      EQU image_start

        IFDEF MEASURE
        ORG RESIDENT_BASE                       ; 大きさを求めるだけなので、重ねて続ける
        ELSE
        ASSERT NONRESIDENT_SIZE == NONRESIDENT_BYTES && $ == RESIDENT_BASE
        ENDIF
        ASSERT DICT_LIMIT >= OCTO_BASE && DICT_BASE < DICT_LIMIT
