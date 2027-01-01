; SPDX-License-Identifier: MIT
; YM2203 の SSG による3チャネルの発音。cpu/z80/sound.asm から呼ばれる。
;
; SSG のレジスタは、番号とデータの2回に分けて書く。NOTE は割り込み処理から音を止めるので、
; 割り込み処理が書き得る間は、2回の書込みと状態の変更を、割り込みを禁止して続けて行う。
; 止めるときは音量だけを0にする。混合のレジスタの上位2ビットはポートの方向なので、変えない。

SND_CHANNELS    EQU 3
SND_VOLUMES     EQU 16
SND_CLOCK       EQU 1250000                     ; 音程（0.1 Hz 単位）と周期値の積
SND_LONGEST     EQU 4095                        ; 周期値の上限
SND_LOWEST      EQU 306                         ; 音程の下限。4095 の音程の切上げ
SND_HIGHEST     EQU 62500                       ; 周期値20。19では1セルで表せない
SND_NOISE       EQU 16                          ; 雑音の周期値
        ASSERT SND_LOWEST == SND_CLOCK / SND_LONGEST + 1 && SND_LOWEST > SND_CLOCK >> 12
        ASSERT SND_HIGHEST * 20 == SND_CLOCK && SND_CLOCK / 19 > 65535

SSG_NOISE       EQU 6
SSG_MIXER       EQU 7                           ; 下位から音、雑音の順に各3ビット。1なら止める
SSG_VOLUME      EQU 8

; エラーで対話に戻るときと、起動のときに呼ばれる。
io_reset:
        call snd_reset
        jp gfx_close

; 全チャネルを止め、初めの音量に戻す。
snd_reset:
        xor a
        ld (snd_notes), a                       ; この後は、割り込み処理が SSG に書かない
        ld (snd_on), a
        ld a, SSG_MIXER
        out (PORT_SSG_REG), a
        nop
        in a, (PORT_SSG_DATA)
        or $3F
        ld (snd_mixer), a
        ld e, a
        ld a, SSG_MIXER
        call ssg_write
        ld a, SSG_NOISE
        ld e, SND_NOISE
        call ssg_write
        ld b, SND_CHANNELS
        ld hl, snd_volume
        ld e, 0
.channel:
        ld (hl), SND_VOLUMES - 1
        inc hl
        ld a, SSG_VOLUME - 1
        add a, b
        call ssg_write
        djnz .channel
        ret

; レジスタ A に E を書く。A を壊す。
ssg_write:
        out (PORT_SSG_REG), a
        ld a, e
        nop
        out (PORT_SSG_DATA), a
        ret

; 音程 HL に最も近い周期値を DE に返す。AF、BC、HL を壊す。
snd_period:
        ld de, SND_LOWEST
        or a
        sbc hl, de
        ld de, SND_LONGEST
        ret c
        ld de, SND_HIGHEST - SND_LOWEST
        sbc hl, de
        jr c, .inside
        ld hl, 0
.inside:
        ld de, SND_HIGHEST
        add hl, de
        ld b, h
        ld c, l
        ld hl, SND_CLOCK >> 12
        ld de, (SND_CLOCK << 4) & $FFFF
        call snd_divide
        add hl, hl                              ; 余りが半分以上なら切り上げる
        jr c, .up
        sbc hl, bc
        ret c
.up:
        inc de
        ret

; HL ミリ秒（1以上）を、それより短くならない垂直帰線の回数 HL にする。AF、BC、DE を壊す。
snd_frames:
        ex de, hl
        ld bc, 100 << 4
        ld hl, 0
        ld a, 16
.multiply:                                      ; HL:DE＝DE×BC
        or a
        bit 0, e
        jr z, .shift
        add hl, bc
.shift:
        rr h
        rr l
        rr d
        rr e
        dec a
        jr nz, .multiply
        ld bc, FRAME_MSEC * 100 + FRAME_PART
        call snd_divide
        ld a, h
        or l
        ex de, hl
        ret z
        inc hl
        ret

; HL:DE の上位28ビットを BC で割り、商を DE、余りを HL に返す。HL＜BC で、DE の下位4ビットは
; 0であること。商は12ビットになる。
snd_divide:
        ld a, 12
.bit:
        sla e
        rl d
        adc hl, hl
        jr c, .over
        sbc hl, bc
        jr nc, .one
        add hl, bc
        jr .next
.over:
        or a
        sbc hl, bc
.one:
        inc e
.next:
        dec a
        jr nz, .bit
        ret

; チャネル C のビットを B に返す。AF を壊す。
snd_bit:
        ld a, c
        inc a
        cp 3
        jr c, .done
        inc a
.done:
        ld b, a
        ret
        ASSERT SND_CHANNELS == 3

; チャネル C で周期値 DE の音を鳴らす。HL が0でなければ、HL 回目の垂直帰線で止める。
snd_tone:
        call snd_bit
        push hl
        ld l, c
        sla l
        di
        ld a, l                                 ; 周期の2バイトは続けて書く
        out (PORT_SSG_REG), a
        ld a, e
        inc l
        out (PORT_SSG_DATA), a
        ld a, l
        out (PORT_SSG_REG), a
        ld a, d
        nop
        out (PORT_SSG_DATA), a
        ld a, b
        cpl
        ld d, a                                 ; D＝0にするビット、E＝1にするビット
        ld a, b
        rlca
        rlca
        rlca
        ld e, a
        jr snd_start

; チャネル C で雑音を鳴らす。
snd_noise:
        call snd_bit
        ld hl, 0
        push hl
        ld e, a
        rlca
        rlca
        rlca
        cpl
        ld d, a
        di
snd_start:
        ld hl, snd_mixer
        ld a, (hl)
        or e
        and d
        ld (hl), a
        ld e, a
        ld a, SSG_MIXER
        call ssg_write
        ld hl, snd_volume
        ld d, 0
        ld e, c
        add hl, de
        ld e, (hl)
        ld a, SSG_VOLUME
        add a, c
        call ssg_write
        ld hl, snd_on
        ld a, (hl)
        or b
        ld (hl), a
        inc hl                                  ; 前の NOTE の残りを捨てる
        ld a, b
        cpl
        and (hl)
        ld (hl), a
        pop de
        ld a, d
        or e
        jr z, .done
        ld a, (hl)
        or b
        ld (hl), a
        ld b, 0
        ld hl, snd_left
        add hl, bc
        add hl, bc
        ld (hl), e
        inc hl
        ld (hl), d
.done:
        ei
        ret

; チャネル C を止める。
snd_quiet:
        call snd_bit
        di
        call snd_stop
        ei
        ret

; チャネル C の音量を E にする。止まっていれば、次に鳴らすときから使う。
snd_set_volume:
        call snd_bit
        push de
        ld d, 0
        ld e, c
        ld hl, snd_volume
        add hl, de
        pop de
        di
        ld (hl), e
        ld a, (snd_on)
        and b
        jr z, .done
        ld a, SSG_VOLUME
        add a, c
        call ssg_write
.done:
        ei
        ret

; 割り込みを禁止して呼ぶ。チャネルは C、そのビットは B。AF、E、HL を壊す。
snd_stop:
        ld a, b
        cpl
        ld e, a
        ld hl, snd_on
        and (hl)
        ld (hl), a
        inc hl
        ld a, e
        and (hl)
        ld (hl), a
        ld e, 0
        ld a, SSG_VOLUME
        add a, c
        jp ssg_write

; NOTE の残りがあるときに、垂直帰線の割り込み処理から呼ばれる。AF、HL を壊す。
snd_tick:
        push bc
        push de
        ld a, (snd_notes)
        ld d, a
        ld bc, $0100
        ld hl, snd_left
.channel:
        ld a, d
        and b
        jr z, .next
        ld a, (hl)
        sub 1
        ld (hl), a
        inc hl
        jr nc, .low
        dec (hl)
.low:
        or (hl)
        dec hl
        jr nz, .next
        push hl
        call snd_stop
        pop hl
.next:
        inc hl
        inc hl
        inc c
        sla b
        bit SND_CHANNELS, b
        jr z, .channel
        pop de
        pop bc
        ret

snd_on:         DB 0                            ; 鳴らしているチャネル。bit 0 がチャネル0
snd_notes:      DB 0                            ; 止める時刻を待つチャネル
        ASSERT snd_notes == snd_on + 1
snd_mixer:      DB 0
snd_volume:     DS SND_CHANNELS
snd_left:       DS SND_CHANNELS * 2             ; 止めるまでの垂直帰線の回数
