; Compose the MEKS format routines in link order.
.setcpu "65C02"
.include "../../x16.inc"

.export crcPages, crcSpan, _b6SaveCrc16Bytes, _b6SaveDirectoryHasResource
.export _b6TransferSaveByte, _b6TransferSaveWord
.export _b6FinishSaveHeader, _b6MatchSaveHeader, _b6SaveGameDirectoryChecksum
.export _b6PackSaveRuntime, _b6ReadSaveRuntime, _b6PackSaveLogicEntries, _b6WriteSaveObjectRooms
.export _b6TransferSavePictureControls

.import ldaxi
; Private fastcall header read: A/X in and out, Y and ptr1 scratch.
.export _validate_get_u16 := ldaxi

.import _b6CrcVerifiedStream
.import popax, return0
.import popa, mulax5, tosaddax, incsp3
.import _fgetc, _fputc, _b6SaveSnapshotWrite, _trampoline
.import pushax, ldax0sp, incsp2
.import addysp, subysp, leaa0sp, pushw, pusha0, pushc0
.import _bDObjects, _b6TransferSaveData
.import _gameId
.import _logdir, _picdir, _viewdir, _snddir
.import _numLogics, _numPictures, _numViews, _numSounds
.importzp ptr1, sreg, tmp1, tmp2, tmp3
.importzp c_sp, ptr2, ptr3, ptr4, tmp4

.include "directoryLookup.s"
.include "streamTransfer.s"
.include "crcBytes.s"
.include "header.s"
.include "directoryChecksum.s"
.include "crcCore.s"
.include "runtimeFields.s"
.include "logicEntries.s"
.include "objectRooms.s"
