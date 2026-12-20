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
    jsr restoreBitmap
    jsr refreshScene
    plp
    rts
_bFScene:
    enterScene
    sta currentPic
    stz hasDetail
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
    jsr typography
    jsr hideSprites
    lda effect
    beq @reveal
    jsr setMaterial
    jsr findAnchors
    jsr installSprites
    inc hasDetail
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
:   lda #12
    sta fade
    jsr light
@end:
    jmp restorePort

.include "sceneDaventry.s"
.include "sceneStyles.s"
.include "scenePorts.s"
.include "sceneText.s"
.ifdef PALETTE_TEST
.importzp ptr2
.import _bitmap
.endif
left: .byte 0
.include "sceneAnalyse.s"
.include "sceneGrade.s"
.include "sceneMotion.s"
.include "sceneRamp.s"
.include "sceneLight.s"
.include "sceneDetail.s"
.include "sceneSprites.s"
.include "sceneAnchors.s"
.include "sceneDepth.s"
.include "sceneShadow.s"
.include "sceneParticles.s"
.include "spriteEdge.s"
