; The loading screen. Each concern is a file in loadingScreen/; this file
; declares the interface. The renderer executes in a borrowed resource bank.
.setcpu "65C02"
.include "x16.s"
.export _b6VeraResetTextMap
.export _b6VeraUploadLoadingArtwork
.export _b6VeraDrawLoadingBar, _b6VeraShowLoadingMarker
.export _b6VeraMoveLoadingBar, _b6LoadingFrame
.export _b6VeraStopLoadingFrame, _b6VeraFinishLoadingIntro
.export _b6VeraBeginLoadingIntro, introEffect
.export _b6LoadingIntroLeft
.export _b6VeraHideLoadingMarker, _b6VeraClearSprites
.export _b6VeraDrawLoadingScreen, _b6VeraHideLoadingScreen, _b6VeraPrepareTextLayer
.export _b6VeraUpdateLoadingScreenProgress, _b6VeraPollLoadingQuit
.export _b6WriteLoadingPalette
.export _b6VeraWriteFailureLine, _b6VeraRevealResourceFailure
.export _b6LoadingPicture := loadingPicture
.import _b6LoadingScreenMarker, _b6LoadingScreenPictures, _b6LoadingScreenPictureCount
.import _b6LoadingPictureFirst
.import _b6LoadingQuitTiles
.import _b6LoadingScreenEase, _b6LoadingScreenFadeCurve
.import _b6LoadingScreenWipe, _b6LoadingScreenExpand, _b6LoadingScreenPalettes
.importzp ptr1, tmp1

; The resident bridge checks this header before the first banked call.
; Bump the ABI byte for incompatible scene layouts or calling conventions.
.macro rendererABI
    .byte $4c, $53, 2, ptr1, tmp1
    .addr loadingPicture, _b6LoadingIntroLeft, _chooseLoadingScene
    .addr _b6VeraDrawLoadingScreen, _b6LoadingFrame, _b6VeraHideLoadingScreen
    .addr _validLoadingRows
.endmacro

.segment "BANKRAM3F"
rendererHeader: rendererABI
.rodata
expectedHeader: rendererABI
headerSize = * - expectedHeader
.code
.export _loadingRendererMatches
.proc _loadingRendererMatches
    ldx #headerSize-1
compare:
    lda rendererHeader,x
    cmp expectedHeader,x
    bne mismatch
    dex
    bpl compare
    lda #1
    rts
mismatch:
    lda #0
    rts
.endproc

.include "loadingScreen/backgrounds/picture.s"
.include "loadingScreen/progress/bar.s"
.include "loadingScreen/render/motion.s"
.include "loadingScreen/transitions/intro.s"
.include "loadingScreen/render/display.s"
.include "loadingScreen/render/palette.s"
.include "loadingScreen/transitions/dismiss.s"
.include "loadingScreen/render/failure/text.s"
.include "loadingScreen/render/failure/reveal.s"

; The renderer runs inside a frame and trusts its stream. Check once on
; import. A row consumes at most 40 three-byte tokens, so Y cannot wrap.
.segment "BANKRAM3F"
.importzp ptr2, tmp2, tmp3
.export _validLoadingRows
.proc _validLoadingRows
    sta ptr2
    txa
    clc
    adc #$b0
    sta ptr2+1
    stz ptr1
    lda #$b0
    sta ptr1+1
    lda #30
    sta tmp1
row:
    ldy #0
    lda #40
    sta tmp2
token:
    lda (ptr1),y
    iny
    lsr
    bcs run
    lsr
    bcc literal
    ldx tmp1
    cpx #30
    beq invalid
    bra cells
literal:
    tax
    asl
    bra advance
run:
    lsr
    tax
    lda #2
advance:
    sty tmp3
    clc
    adc tmp3
    tay
    txa
cells:
    cmp #1
    bcc invalid
    eor #$ff
    sec
    adc tmp2
    bcc invalid
    sta tmp2
    bne token
    tya
    clc
    adc ptr1
    sta ptr1
    bcc :+
    inc ptr1+1
:
    lda ptr1
    cmp ptr2
    lda ptr1+1
    sbc ptr2+1
    dec tmp1
    beq last
    bcc row
invalid:
    lda #0
    tax
    rts
last:
    cmp #0
    bne invalid
    lda ptr1
    cmp ptr2
    bne invalid
    lda #1
    ldx #0
    rts
.endproc
