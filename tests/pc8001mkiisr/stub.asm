; SPDX-License-Identifier: MIT
; 描画と発音を含めない試験イメージで、語の一覧にあるそれらの語の代わりに置く。何もしない。

xt_cap:         DW next
xt_gopen:       DW next
xt_gend:        DW next
xt_gclr:        DW next
xt_gdot:        DW next
xt_gline:       DW next
xt_gbox:        DW next
xt_shape:       DW next
xt_gput:        DW next
xt_gshow:       DW next
xt_gget:        DW next
xt_tone:        DW next
xt_quiet:       DW next
xt_note:        DW next
xt_vol:         DW next
xt_noise:       DW next

snd_notes:      DB 0                            ; 0なら割り込み処理は snd_tick を呼ばない
snd_tick:
io_reset:
        ret
