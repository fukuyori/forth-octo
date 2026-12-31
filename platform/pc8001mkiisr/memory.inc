; SPDX-License-Identifier: MIT
; PC-8001mkIISR のメモリ配置とポート。根拠は docs/pc8001mkiisr-toolchain.ja.md。

OCTO_BASE       EQU $9000       ; 試作で使う領域の先頭
RESIDENT_BASE   EQU $C000       ; VRAM の窓の外。描画中も使える領域の先頭
OCTO_LIMIT      EQU $E000       ; 使う領域の終わり（この番地は含まない）

; 両スタックとも低い番地へ伸びる。TOP は空のときの値、LIMIT は使ってよい最下位の番地。
; データスタックを下に置き、空のスタックから取り出した後の書込みを $E000 以降に及ぼさない。
RSTACK_TOP      EQU OCTO_LIMIT  ; 戻りスタック（IX）
RSTACK_CELLS    EQU 128
RSTACK_LIMIT    EQU RSTACK_TOP - RSTACK_CELLS * 2

DSTACK_TOP      EQU RSTACK_LIMIT ; データスタック（SP）
DSTACK_CELLS    EQU 128
DSTACK_RESERVE  EQU 64          ; 満杯のときも CALL と割り込みに使えるバイト数
DSTACK_LIMIT    EQU DSTACK_TOP - DSTACK_CELLS * 2 - DSTACK_RESERVE

        ASSERT RSTACK_CELLS > 0 && DSTACK_CELLS > 0 && DSTACK_RESERVE > 0
        ASSERT RSTACK_TOP <= OCTO_LIMIT
        ASSERT DSTACK_TOP <= RSTACK_LIMIT
        ASSERT DSTACK_LIMIT > RESIDENT_BASE

; 対象機上で作る定義とデータの領域。初期辞書の見出しはイメージの末尾に置く。
; VRAM の窓に隠れるので、プレーンを選んでいる間は参照できない。
DICT_BASE       EQU OCTO_BASE
DICT_LIMIT      EQU RESIDENT_BASE ; この番地は含まない
        ASSERT DICT_BASE < DICT_LIMIT
        ASSERT DICT_BASE >= OCTO_BASE && DICT_LIMIT <= RESIDENT_BASE

TEXT_VRAM       EQU $F3C8       ; N80SR-BASIC 起動時のテキスト画面
TEXT_STRIDE     EQU 120         ; 1行のバイト数（文字80、属性40）
TEXT_CELLS      EQU 80
TEXT_ATTRS      EQU TEXT_STRIDE - TEXT_CELLS
TEXT_ROWS       EQU 20
TEXT_COLS       EQU 40
TEXT_STEP       EQU TEXT_CELLS / TEXT_COLS ; 40桁表示では1文字おきに置く

KEY_ROWS        EQU 10          ; ポート $00～$09。押したキーのビットが0になる
PORT_STATUS     EQU $40
STATUS_VBLANK   EQU 5           ; 垂直帰線中は1
