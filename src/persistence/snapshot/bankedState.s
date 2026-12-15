; MEKS v5 snapshot storage and copies between resident RAM and banked spans.
.setcpu "65C02"
.include "_file.inc"
.include "cbm_kernal.inc"
.assert _FILE::f_fd = 0, error, "cc65 file descriptor offset changed"
.export _b6SaveSnapshotRead, _b6SaveSnapshotWrite
.export _saveSnapshot, _saveSnapshot2, _saveSnapshot3
.export _b6ReadSavePayload, _b6WriteSavePayload
.import incsp2, incsp4, incsp6
.import addysp, decsp2, decsp4, ldaxysp, pushax, pusha0, pushwysp
.import _fread, _fwrite, _ferror, crcPages, crcSpan
.importzp c_sp, ptr1, ptr2, ptr3, ptr4, sreg, tmp1, tmp2, tmp3, tmp4

RAM_BANK = $00
FIRST_SIZE = 4480
SECOND_SIZE = 5748 - FIRST_SIZE
SNAPSHOT_CAPACITY = 6360
THIRD_SIZE = SNAPSHOT_CAPACITY - FIRST_SIZE - SECOND_SIZE
FIRST_BANK = $0f
SECOND_BANK = $0e
; The upstream renderer already uses all but 543 bytes of bank 11.
THIRD_BANK = $01

.assert ptr2 = ptr1 + 2, lderror, "snapshot copy pointer slots must be adjacent"

.segment "STAGE0F"
_saveSnapshot: .res FIRST_SIZE
.segment "STAGE0E"
_saveSnapshot2: .res SECOND_SIZE
.segment "STAGE01"
_saveSnapshot3: .res THIRD_SIZE

.include "readWrite.s"
.include "copyBankChunk.s"
.include "diskWrite.s"
.include "diskRead.s"
