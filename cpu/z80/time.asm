; SPDX-License-Identifier: MIT
; 時間と入力の語。語の意味は docs/graphics-sound-api.ja.md に記す。
;
; platform の interrupt.asm で定義するもの
;   msec_count  経過時間（ミリ秒）。割り込み処理が進める
;   keys_read   押しているキーの和を HL に返す。AF を壊す

; MSEC ( -- u )
xt_msec:        DW code_msec
code_msec:
        ld hl, (msec_count)                     ; 1命令なので、途中で割り込まれない
        push hl
        jp next

; KEYS ( -- u )
xt_keys:        DW code_keys
code_keys:
        call keys_read
        push hl
        jp next
