; Scene styles are selected once per full picture. The IRQ preserves
; the interrupted VERA address and ptr1 while updating light and sprites.
.export _bFMode, _bFScene, _bFNextMode, _bFBeforeOverlay, _bFFrame
game: .addr ega
mode: .byte 1
currentPic: .byte 0
fade: .byte 0
effect: .byte 0
phase: .byte 0
hasDetail: .byte 0

masked: .byte 0
_bFNextMode:
    lda mode
    inc
    cmp #3
    bcc _bFMode
    lda #0
.macro enterScene
    php
    sei
    tax
    pla
    pha
    and #4
    sta masked
    txa
.endmacro
_bFMode:
    enterScene
    sta mode
    stz blend
    jsr restoreBitmap
    jsr refreshScene
    plp
    rts
_bFScene:
    enterScene
    sta currentPic
    stz blend
    lda effect
    beq :+
    lda fade
    bne :+
    ; A settled Enhanced+ scene can supply the next transition's start.
    ldy #31
@save:
    lda targetGrade,y
    sta priorGrade,y
    dey
    bpl @save
    inc blend
:   stz hasDetail
    jsr refreshScene
    plp
    rts
refreshScene:
    stz phase
    stz fade
    stz automatic
    jsr selectGrade
    jsr applyGrade
    stz edgeEnabled
    lda effect
    beq :+
    inc edgeEnabled
:   lda currentPic
    bne :+
    stz effect
:
    jsr savePort
    lda effect
    cmp #9
    bne :+
    lda active
    cmp game
    bne :+
    lda active+1
    cmp game+1
    bne :+
    inc automatic
:   jsr analyse
    jsr panel
    ldy mode
    lda #2
    jsr runDetail
    jsr hideSprites
    lda effect
    beq @reveal
    jsr findAnchors
    ; The reserved VERA pattern range survives picture and mode changes.
    lda patternsReady
    bne :+
    lda #3
    jsr runDetail
    inc patternsReady
:   inc hasDetail
    jsr detail
@reveal:
    lda currentPic
    beq @end
    lda active
    cmp #<ega
    bne :+
    lda active+1
    cmp #>ega
    beq @end
:   lda effect
    cmp #8                   ; special blue and dawn reveals start in black
    beq @black
    cmp #5
    bne @start
@black:
    stz blend
@start:
    lda #12
    sta fade
    jsr light
@end:
    jmp restorePort

.include "Rooms/Daventry.s"
.include "Rooms/Overrides.s"
.include "VERA/Ports.s"
.include "VERA/Typography.s"
.ifdef PALETTE_TEST
.importzp ptr2
.import _bitmap
.endif
left: .byte 0
.include "Lighting/Analysis.s"
.include "Lighting/Treatments.s"
.include "Effects/Highlights.s"
.include "Lighting/Interpolation.s"
.include "Lighting/Frame.s"
.include "Raster/Scanlines.s"
.include "VERA/Patterns.s"
.include "Effects/Anchors.s"
.include "Actors/Selection.s"
.include "Actors/Shadows.s"
.include "Effects/Particles.s"
.include "Actors/EdgeMask.s"
