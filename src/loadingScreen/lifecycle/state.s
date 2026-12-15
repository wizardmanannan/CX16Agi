.setcpu "65C02"

.import incsp1, incsp2, popax
.importzp c_sp, ptr1

.export _loadingScreenLifecycle, _loadingScreenDisplayed
.export _loadingScreenInputBlocked, _loadingScreenSpritesNeedUpdate
.export _b6ShouldShowLoadingScreen, _b6IsResourceHeavy
.export _b6LoadingScreenAllowsPlayInput, _b6LoadingScreenShouldShowForHeavyResource
.export _b6LoadingScreenRoomTransitionStarted, _b6LoadingScreenRestartStarted
.export _b6LoadingScreenShouldShowForResource, _b6LoadingScreenRoomTransitionCompleted
.export _b6LoadingScreenReset, _b6LoadingScreenBegin
.export _b6LoadingScreenHide, _b6LoadingScreenFail, _b6LoadingScreenRequestSpriteUpdate
.export _b6LoadingScreenSurfaceReleased, _b6LoadingScreenCanPresentGameFrame
.export _b6LoadingScreenFirstGameFramePresented, frameBlocked

.segment "BSS"

; LoadingScreenLifecycle in state.h is six consecutive bytes.
_loadingScreenLifecycle:
active:                  .res 1
inputBlocked:            .res 1
surfaceOwned:            .res 1
failed:                  .res 1
progress:                .res 1
firstGameFramePresented: .res 1

; The IRQ sees these separate stores and consumes the sprite-update latch.
_loadingScreenDisplayed:         .res 1
_loadingScreenInputBlocked:      .res 1
_loadingScreenSpritesNeedUpdate: .res 1
roomTransitionPending:          .res 1

.segment "CODE"

; cc65 fastcall: rightmost argument in A (A/X for words), earlier arguments on c_sp.
.proc _b6ShouldShowLoadingScreen
    cmp #0                      ; target logic cached
    beq @show
    lda (c_sp)                  ; restart
    ldy #1
    ora (c_sp),y                ; startup
    beq @done
@show:
    lda #1
@done:
    ldx #0
    jmp incsp2
.endproc

_b6LoadingScreenShouldShowForHeavyResource:
    ldy roomTransitionPending
    beq noStackedResource
_b6IsResourceHeavy:
    cpx #$20                    ; Strictly greater than $2000.
    bcc noStackedResource
    bne relevantResource
    cmp #0
    beq noStackedResource
relevantResource:
    lda (c_sp)
    beq returnStackedResource
    lda #1
returnStackedResource:
    ldx #0
    jmp incsp1
noStackedResource:
    lda #0
    bra returnStackedResource

_b6LoadingScreenShouldShowForResource:
    cmp #0                      ; cache miss
    beq noStackedResource
    lda roomTransitionPending
    bne relevantResource
    bra noStackedResource

_b6LoadingScreenRoomTransitionStarted:
    lda #1
    sta roomTransitionPending
    rts

_b6LoadingScreenRestartStarted:
    phx                         ; exitAllLogics pointer
    pha
    jsr _b6LoadingScreenRoomTransitionStarted
    jsr popax                   ; hasEnteredNewRoom pointer
    sta ptr1
    stx ptr1+1
    lda #1
    sta (ptr1)
    plx
    stx ptr1
    plx
    stx ptr1+1
    sta (ptr1)
    rts

_b6LoadingScreenRoomTransitionCompleted:
    stz roomTransitionPending
    rts

_b6LoadingScreenReset:
    stz roomTransitionPending
    stz active
    stz inputBlocked
    stz surfaceOwned
    stz failed
    stz progress
    stz firstGameFramePresented
    stz _loadingScreenDisplayed
    stz _loadingScreenInputBlocked
    stz _loadingScreenSpritesNeedUpdate
    rts

_b6LoadingScreenAllowsPlayInput:
    lda _loadingScreenInputBlocked
    beq returnTrue
returnFalse:
    ldx #0
    lda #0
    rts
returnTrue:
    ldx #0
    lda #1
    rts

_b6LoadingScreenBegin:
    cmp #0
    beq returnFalse
    lda surfaceOwned
    ora failed
    bne returnFalse
    tax                         ; A is zero after the ownership check.
    lda #1
    sta active
    sta inputBlocked
    sta surfaceOwned
    stz progress
    stz firstGameFramePresented
    sta _loadingScreenDisplayed
    sta _loadingScreenInputBlocked
    stz _loadingScreenSpritesNeedUpdate
    rts

_b6LoadingScreenHide:
    stz active
    stz _loadingScreenDisplayed
    lda inputBlocked
    sta _loadingScreenInputBlocked
    rts

_b6LoadingScreenFail:
    stz active
    lda #1
    sta failed
    sta inputBlocked
    stz _loadingScreenDisplayed
    sta _loadingScreenInputBlocked
    stz _loadingScreenSpritesNeedUpdate
    rts

_b6LoadingScreenRequestSpriteUpdate:
    lda #1
    sta _loadingScreenSpritesNeedUpdate
    rts

_b6LoadingScreenSurfaceReleased:
    stz surfaceOwned
    rts

_b6LoadingScreenCanPresentGameFrame:
    jsr frameBlocked
    beq returnTrue
    bra returnFalse

_b6LoadingScreenFirstGameFramePresented:
    jsr frameBlocked
    bne @done
    lda #1
    sta firstGameFramePresented
    stz inputBlocked
    stz _loadingScreenInputBlocked
@done:
    rts

; Z is set when the first game frame can be presented.
frameBlocked:
    lda active
    ora surfaceOwned
    ora failed
    rts

; Map the borrowed artwork only when the target advances.
.import _loadingBank, _b6VeraPollLoadingQuit, _b6VeraMoveLoadingBar
.export _b6UpdateLoadingScreenProgress
.proc _b6UpdateLoadingScreenProgress
    cmp #101
    bcc :+
    lda #100
:
    cmp progress
    beq done
    bcc done
    ldx active
    beq done
    ldx _loadingBank
    beq done
    sta progress
    lda $00
    pha
    stx $00
    jsr _b6VeraPollLoadingQuit
    lda progress
    asl                         ; Two pixels per percent.
    jsr _b6VeraMoveLoadingBar
    pla
    sta $00
done:
    rts
.endproc
