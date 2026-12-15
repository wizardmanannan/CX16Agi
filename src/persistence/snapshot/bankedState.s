; Compose the snapshot routines in link order.
.setcpu "65C02"
.include "_file.inc"
.include "cbm_kernal.inc"
.assert _FILE::f_fd = 0, error, "cc65 file descriptor offset changed"
.export _b6SaveSnapshotRead, _b6SaveSnapshotWrite
.export _b6ReadSavePayload, _b6WriteSavePayload
.export _b6TransferSaveData, _b6TransferStagedSaveData
.export _b6WriteSavePictureOperations
.export _b6ValidateSnapshotEvents
.export _b6ValidateSnapshotFlagsAndStrings
.export _b6InitSnapshotReader, _b6InitSnapshotWriter
.export _b6CaptureSaveSnapshot
.export _bFValidateSaveRuntimeFields
.import _saveSnapshot, _saveSnapshot2, _saveSnapshot3
.import incsp2, incsp4, incsp6
.import _timerEnabled, _b6Hund, timerPhaseToHundredths
.import addysp, subysp, decsp2, decsp4, ldaxysp, leaa0sp, pushax, pusha0, pushwysp
.import aslax3
.import _fread, _fwrite, _ferror, crcPages, crcSpan
.import _b6PictureOperationCount, _b6TransferSavePayload, _b6FinishSaveHeader, _b6WriteSaveSnapshot
.import _b6PictureOperationStorage, _b6PictureOperationStorageBank
.importzp c_sp, ptr1, ptr2, ptr3, ptr4, sreg, tmp1, tmp2, tmp3, tmp4

.export _b6TransferBankedSaveData
.import _b6CrcVerifiedStream
SNAPSHOT_COPY_DIGEST = $80
SNAPSHOT_TABLE_READ = $40 | 2
RAM_BANK = $00
; Match the snapshot storage declarations in format/stream.h.
FIRST_SIZE = 4480
SECOND_SIZE = 5748 - FIRST_SIZE
SNAPSHOT_CAPACITY = 6360
THIRD_SIZE = SNAPSHOT_CAPACITY - FIRST_SIZE - SECOND_SIZE
FIRST_BANK = $0f
SECOND_BANK = $0e
THIRD_BANK = $01
.assert ptr2 = ptr1 + 2, lderror, "snapshot copy pointer slots must be adjacent"

.include "runtimeValidation.s"
.include "readWrite.s"
.include "applySpan.s"
.include "stagedRead.s"
.include "stagedTransfer.s"
.include "eventValidation.s"
.include "flagStringValidation.s"
.include "streamInit.s"
.include "capture.s"
.include "copyBankChunk.s"
.include "diskWrite.s"
.include "diskRead.s"
.include "persistence/restore/viewFields.s"

; Test and mark one of 256 picture IDs in this walk's stack-local bitmap.
.segment "BANKRAM02"
.export _b6PictureSeen
.import popa
.proc _b6PictureSeen
    sta ptr1
    stx ptr1+1
    jsr popa
    tax
    lsr
    lsr
    lsr
    tay
    txa
    and #7
    tax
    lda masks,x
    and (ptr1),y
    bne done
    lda masks,x
    ora (ptr1),y
    sta (ptr1),y
    lda #0
done:
    ldx #0
    rts
masks:
    .byte 1,2,4,8,16,32,64,128
.endproc
