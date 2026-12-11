; The loading screen. Each concern is a file in loadingScreen/; this file
; declares the interface. The artwork the loader reads is in bank 3F.
.setcpu "65C02"
.include "x16.s"
.export _b6VeraResetTextMap
.export _b6VeraUploadLoadingArtwork
.export _b6VeraDrawLoadingBar, _b6VeraShowLoadingMarker
.export _b6VeraMoveLoadingBar, _b6LoadingFrame
.export _b6VeraStopLoadingFrame, _b6VeraFinishLoadingIntro, _bInitStartLoadingIntro
.export _b6VeraBeginLoadingIntro, introEffect
.export _b6LoadingIntroLeft, loadingIrq, kernalIrq
.export _b6VeraHideLoadingMarker, _b6VeraClearSprites
.export _b6VeraDrawLoadingScreen, _b6VeraHideLoadingScreen, _b6VeraPrepareTextLayer
.export _b6VeraBootstrapStart, _b6VeraBootstrapProgress
.export _b6VeraUpdateLoadingScreenProgress, _b6VeraPollLoadingQuit
.export _b6WriteLoadingPalette
.export _b6VeraWriteFailureLine, _b6VeraRevealResourceFailure
.export _b6LoadingPicture := loadingPicture
.import _b6LoadingScreenMarker, _b6LoadingScreenPictures, _b6LoadingScreenPictureCount
.import _b6LoadingPictureFirst
.import _b6LoadingQuitTiles
.import _b6LoadingScreenEase, _b6LoadingScreenFadePalettes, _b6LoadingScreenFadeCurve
.import _b6LoadingScreenWipe, _b6LoadingScreenExpand, _b6LoadingScreenPalettes
.importzp ptr1, tmp1

.include "loadingScreen/backgrounds/picture.s"
.include "loadingScreen/progress/bar.s"
.include "loadingScreen/render/motion.s"
.include "loadingScreen/transitions/intro.s"
.include "loadingScreen/render/display.s"
.include "loadingScreen/render/palette.s"
.include "loadingScreen/transitions/dismiss.s"
.include "loadingScreen/render/failure/text.s"
.include "loadingScreen/render/failure/reveal.s"
