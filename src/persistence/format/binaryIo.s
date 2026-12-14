; Compose the MEKS header, directory fingerprint, and shared CRC.
.setcpu "65C02"
.include "../../x16.inc"

.export crcPages, crcSpan, _b6SaveCrc16Bytes
.export _b6FinishSaveHeader, _b6MatchSaveHeader, _b6SaveGameDirectoryChecksum
.import popax, return0
.import _gameId
.import _logdir, _picdir, _viewdir, _snddir
.import _numLogics, _numPictures, _numViews, _numSounds
.importzp ptr1, sreg, tmp1, tmp2, tmp3

.include "crcBytes.s"
.include "header.s"
.include "directoryChecksum.s"
.include "crcCore.s"
