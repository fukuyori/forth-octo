; SPDX-License-Identifier: MIT
; 割り込みによる時間の管理と、押しているキーの読取り。RESIDENT_BASE で読み込む。
; 割り込みは垂直帰線の始まりごとに1回受け付け、経過時間を進めて、長さを決めた音を止める。
;
; IM 2 のベクターの番地は、上位が I、下位がレベルの2倍になる。表の先頭はレベル0（USART）の
; 欄だが、レベル0はポート $E6 で常に禁止するので、起動用の命令を置く。
; 受け付けるとほかの割り込みもすべて止まるので、戻る前に毎回ポート $E4 で許可し直す。
;
; 割り込み処理は、使うレジスタをすべて退避し、終わるまで次の割り込みを受け付けない。戻り番地と
; 退避はデータスタックに積むので、DSTACK_RESERVE に収めること。描画中にも割り込むので、
; $C000 以降の領域だけを使う。帰線期間（約15,000 T）より十分短く終えること。

irq_vectors:
cold:                                           ; モニターの G で実行を始める番地
        jr irq_start
        DW irq_frame                            ; レベル1。垂直帰線
        DW irq_ignore                           ; レベル2～7は許可しない
        DW irq_ignore
        DW irq_ignore
        DW irq_ignore
        DW irq_ignore
        DW irq_ignore
        ASSERT low irq_vectors == 0 && $ - irq_vectors == 16

; 前の実行や BASIC が残した要求を捨て、経過時間を0にしてから割り込みを許可し、main へ進む。
irq_start:
        di
        ld sp, DSTACK_TOP
        xor a
        out (PORT_IRQ_ENABLE), a
        ld (msec_part), a
        ld h, a
        ld l, a
        ld (msec_count), hl
        ld a, high irq_vectors
        ld i, a
        im 2
        ld a, IRQ_ENABLE_FRAME
        out (PORT_IRQ_ENABLE), a
        ld a, IRQ_LEVELS
        out (PORT_IRQ_LEVEL), a
        ei
        jp main

; 1フレームは FRAME_MSEC ミリ秒と、その FRAME_PART/100。端数も足し合わせるので、誤差はたまらない。
irq_frame:
        push af
        push hl
        ld a, (msec_part)
        add a, 256 - 100 + FRAME_PART
        jr c, .carry                            ; 端数が1ミリ秒に達した
        sub 256 - 100                           ; C=0 になる
.carry:
        ld (msec_part), a
        ld hl, msec_count
        ld a, (hl)
        adc a, FRAME_MSEC
        ld (hl), a
        jr nc, .counted
        inc hl
        inc (hl)
.counted:
        ld a, (snd_notes)
        or a
        call nz, snd_tick
irq_end:                                        ; フレームごとの処理は、この前に加える
        ld a, IRQ_LEVELS
        out (PORT_IRQ_LEVEL), a
        pop hl
        pop af
        ei
        reti

irq_ignore:
        push af
        push hl
        jr irq_end

msec_count:     DW 0                            ; 経過時間（ミリ秒）。1命令で読むこと
msec_part:      DB 0                            ; 1/100 ミリ秒単位の端数。0～99

; 押しているキーを、上1、下2、左4、右8、決定16の和で HL に返す。AF を壊す。
; ポートでは押したキーが0になるので、上位のビットから L に集め、最後に反転する。
keys_read:
        ld l, 0
        in a, (9)                               ; bit 6 はスペース
        rla
        rla
        rl l
        in a, (0)                               ; bit 6、4、2 はテンキーの6、4、2
        rla
        rla
        rl l
        rla
        rla
        rl l
        rla
        rla
        rl l
        in a, (1)                               ; bit 0 はテンキーの8
        rra
        rl l
        ld a, l
        xor $1F
        ld l, a
        ld h, 0
        ret
