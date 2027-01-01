; SPDX-License-Identifier: MIT
; 発音の語。語の意味は docs/graphics-sound-api.ja.md に記す。
;
; platform の sound.asm で定義するもの。チャネルは C に入れて呼ぶ。AF、BC、DE、HL を壊してよい
;   SND_CHANNELS、SND_VOLUMES  チャネルの数と、音量の段階の数
;   snd_period  音程 HL を、その機種で音程を決める値にして DE に返す
;   snd_frames  HL ミリ秒を、音を止めるまでの割り込みの回数にして HL に返す
;   snd_tone    DE の値の音を鳴らす。HL が0でなければ、その回数の割り込みの後に止める
;   snd_noise   雑音を鳴らす
;   snd_quiet   音を止める
;   snd_set_volume  音量を E にする

; TONE ( 音程 ch -- ) NOTE の残り時間は捨てる
xt_tone:        DW code_tone
code_tone:
        pop de
        pop hl
        call snd_exists
        jp nc, next
        push bc
        push de
        call snd_period
        pop bc
        ld hl, 0
        call snd_tone
        pop bc
        jp next

; NOTE ( 音程 ms ch -- ) ms が0なら、鳴っている音も止める
xt_note:        DW code_note
code_note:
        pop de
        pop hl
        ld (note_length), hl
        pop hl
        call snd_exists
        jp nc, next
        push bc
        push de
        call snd_period
        ld hl, (note_length)
        ld a, h
        or l
        jr z, .none
        push de
        call snd_frames
        pop de
        pop bc
        call snd_tone
        pop bc
        jp next
.none:
        pop bc
        call snd_quiet
        pop bc
        jp next

; QUIET ( ch -- )
xt_quiet:       DW code_quiet
code_quiet:
        pop de
        call snd_exists
        jp nc, next
        push bc
        ld c, e
        call snd_quiet
        pop bc
        jp next

; NOISE ( ch -- )
xt_noise:       DW code_noise
code_noise:
        pop de
        call snd_exists
        jp nc, next
        push bc
        ld c, e
        call snd_noise
        pop bc
        jp next

; VOL ( v ch -- ) v は符号なしで比べ、上限を超えれば上限にする
xt_vol:         DW code_vol
code_vol:
        pop de
        pop hl
        call snd_exists
        jp nc, next
        push bc
        ld c, e
        ld a, h
        or a
        jr nz, .limit
        ld a, l
        cp SND_VOLUMES
        jr c, .set
.limit:
        ld a, SND_VOLUMES - 1
.set:
        ld e, a
        call snd_set_volume
        pop bc
        jp next

; DE がチャネルの番号なら C=1。AF のほかは保つ。
snd_exists:
        ld a, d
        or a
        ret nz
        ld a, e
        cp SND_CHANNELS
        ret

note_length:    DW 0
