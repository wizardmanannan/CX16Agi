; Advance the progress bar by one frame, then fall through to VERA restore.
@ease:
    inx
    stx barStep
    cpx #BAR_STEPS
    beq @last                   ; The last step adds the entire distance.
    lda _b6LoadingScreenEase-1,x
    sta barCurve
    ora barDelta
    and #$F0
    beq @position               ; Two four-bit factors cannot move a whole pixel.
    lda #0                      ; A = barDelta * barCurve / 256.
    sec
    ror barCurve                ; The high bit marks the end after eight shifts.
@multiply:
    .repeat 2
    bcc :+
    clc
    adc barDelta
:
    ror a
    lsr barCurve                ; Carry holds the next bit, Z marks the end.
    .endrepeat
    bne @multiply
    bra @position
@last:
    lda barDelta
@position:
    clc
    adc barFrom
    jsr _b6VeraDrawLoadingBar
