; SPDX-License-Identifier: MIT
; 描画を含めない試験イメージで、語の一覧にある描画の語の代わりに置く。何もしない。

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

io_reset:
        ret
