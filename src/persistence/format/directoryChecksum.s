.import _b6DirectoryChecksumValid

.segment "BSS"

directoryChecksum: .res 2

.segment "BANKRAM03"

; MEKS v5 hashes each 16-bit count followed by all 256 five-byte slots.
; Keep independent addresses so the linker can place each array and count.
.proc _b6SaveGameDirectoryChecksum
    lda _b6DirectoryChecksumValid
    bne cached
    lda #$ff
    sta tmp1
    sta tmp2
    ldx #0
directory:
    lda counts,x
    sta ptr1
    lda counts+1,x
    sta ptr1+1
    phx
    ldx #2
    ldy #0
    jsr crcSpan
    plx
    lda entries,x
    sta ptr1
    lda entries+1,x
    sta ptr1+1
    phx
    jsr hashDirectoryPages
    plx
    inx
    inx
    cpx #8
    bne directory
    lda tmp1
    sta directoryChecksum
    lda tmp2
    sta directoryChecksum+1
    lda #1
    sta _b6DirectoryChecksumValid
cached:
    lda directoryChecksum
    ldx directoryChecksum+1
    rts
counts:  .addr _numLogics, _numPictures, _numViews, _numSounds
entries: .addr _logdir, _picdir, _viewdir, _snddir
.endproc

.segment "LOWCODE"

; Resident while the directory data occupies the bank window. The IRQ handler
; saves and restores RAM_BANK. No copy buffer or interrupt masking is needed.
.proc hashDirectoryPages
    lda RAM_BANK
    pha
    lda #$10
    sta RAM_BANK
    ldx #5
    ldy #0
    jsr crcPages
    pla
    sta RAM_BANK
    rts
.endproc
