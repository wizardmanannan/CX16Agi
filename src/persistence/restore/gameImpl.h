extern byte* var;
extern boolean* flag;
extern int newRoomNum;
extern boolean hasEnteredNewRoom;
extern boolean exitAllLogics;
extern int picFNum;
extern boolean b6PictureReplay;

static byte b6GetRestoreView(ViewTable* view, byte index)
{
	getViewTab(view, index);
	return view->numberOfLoops || (view->flags & (DRAWN | ANIMATED));
}
#pragma wrapped-call (push, trampoline, GRAPHICS_BANK)
extern void b6Clear(void);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, PICTURE_HISTORY_CODE_BANK)
static void b6ReplayRestorePicture(byte pictureNumber, boolean clear);
#pragma wrapped-call (pop)

#pragma code-name (push, "BANKRAM01")
static void b6ReplayRestorePicture(byte pictureNumber, boolean clear)
{
	PictureFile picture;
	boolean wasLoaded = b6LoadPictureFile(pictureNumber);
	if (b6RestoreLoadFailed) return;
	b0CGetLoadedPicture(&picture, pictureNumber);
	if (!b11DrawPic(picture.data, picture.size, clear, pictureNumber))
	{
		b6RestoreLoadFailed = TRUE;
		if (!wasLoaded) b6DiscardPictureFile(pictureNumber);
		return;
	}
	if (!wasLoaded) b6DiscardPictureFile(pictureNumber);
}
#pragma code-name (pop)

#pragma code-name (push, "CODE")
static boolean b6ApplySaveTransaction(void)
{
	byte previousRoom = var[0], previousRoomLoaded;
	byte targetRoom;
	SaveStream stream;
	PictureDrawOperation rows[PICTURE_REPLAY_BATCH], *operation;
	byte left = 0;
	ViewTable savedView, rebuiltView;
	unsigned int i;

	b6SaveSnapshotRead(&targetRoom, 0, 1);
	if (previousRoom != targetRoom)
	{
		b6DiscardLogicFile(previousRoom);
		previousRoomLoaded = b4GetLastRoomLoaded();
		if (previousRoomLoaded > 0) b4LoadUnloadDependencies(previousRoomLoaded, FALSE, FALSE);
	}
	bAResetViews(TRUE);
	b6InitSnapshotReader(saveSnapshotSize, &stream);
	stream.apply = TRUE;
	if (!b6TransferSavePayload(&stream, (unsigned int)bDGetNumObjects()) || stream.position != stream.bufferSize)
		goto failed;
	newRoomNum = var[0];
	hasEnteredNewRoom = FALSE;
	exitAllLogics = FALSE;
	b4SetLastRoomLoaded(var[0]);
	if (previousRoom != var[0])
	{
		b4LoadUnloadDependencies(var[0], TRUE, FALSE);
		if (b6RestoreLoadFailed) goto failed;
	}

	b6PictureReplay = TRUE;
	if (b6PictureBaseValid)
	{
		b6ReplayRestorePicture((byte)picFNum, TRUE);
		if (b6RestoreLoadFailed) goto failed;
		b6UpdateLoadingScreenProgress(88);
	}
	else b6Clear();
	bAResetSpriteMemory(TRUE);
	for (i = 0; i < b6PictureOperationCount; ++i)
	{
		if (!left)
		{
			left = b6ReadPictureBatch((byte)i, rows);
			if (!left)
			{
				b6RestoreLoadFailed = TRUE;
				goto failed;
			}
			operation = rows;
		}
		if (operation->type == B6_PICTURE_OPERATION_OVERLAY)
		{
			b6ReplayRestorePicture(operation->arguments[0], FALSE);
			if (b6RestoreLoadFailed) goto failed;
			b6UpdateLoadingScreenProgress(88);
			bAResetSpriteMemory(TRUE);
		}
		else
		{
			b9LoadViewFile(operation->arguments[0]);
			if (b6RestoreLoadFailed) goto failed;
			b9AddToPic(operation->arguments[0], operation->arguments[1], operation->arguments[2],
				operation->arguments[3], operation->arguments[4], operation->arguments[5], operation->arguments[6]);
			if (b6RestoreLoadFailed) goto failed;
		}
		++operation;
		--left;
	}
	b6PictureReplay = FALSE;
	if (stream.pictureShown) b6ShowPicture();

	for (i = 0; i < VIEW_TABLE_SIZE; ++i)
	{
		byte savedLoop, savedCel;
		if (b6GetRestoreView(&savedView, (byte)i))
		{
			savedLoop = savedView.currentLoop;
			savedCel = savedView.currentCel;
			b9LoadViewFile(savedView.currentView);
			if (b6RestoreLoadFailed) goto failed;
			b9SetView(savedView.currentView, (byte)i);
			if (b6RestoreLoadFailed) goto failed;
			getViewTab(&rebuiltView, (byte)i);
			savedView.loopData = rebuiltView.loopData;
			savedView.celData = rebuiltView.celData;
			savedView.numberOfLoops = rebuiltView.numberOfLoops;
			savedView.numberOfCels = rebuiltView.numberOfCels;
			savedView.xsize = rebuiltView.xsize;
			savedView.ysize = rebuiltView.ysize;
			savedView.currentLoop = savedLoop;
			savedView.currentCel = savedCel;
			b9SetLoop(&savedView, (byte)i, savedLoop);
			b9SetCel(&savedView, (byte)i, savedCel);
			if (b6RestoreLoadFailed) goto failed;
			setViewTab(&savedView, (byte)i);
		}
	}
	flag[12] = TRUE;
	b6GameRestored = TRUE;
	return TRUE;

failed:
	b6PictureReplay = FALSE;
	return FALSE;
}

static boolean b6WriteRollbackSnapshot(void)
{
	int objectCountValue = bDGetNumObjects();
	if (objectCountValue < 0 || objectCountValue > MAX_OBJECTS || b6PictureOperationOverflow ||
		!b6PictureHistoryIsCurrent()) return FALSE;
	return b6CaptureSaveSnapshot(SAVE_ROLLBACK_FILE_NAME, (byte)objectCountValue);
}

static void b6FatalRestoreRecoveryFailure(void)
{
	b6RestoreLoadActive = FALSE;
	b6RestoreLoadFailed = FALSE;
	b6VeraShowResourceFailure(B6_RESOURCE_LOAD_READ_ERROR);
	while (!b6VeraPollResourceFailureQuit()) {}
	exit(1);
}

static boolean b6ApplyRestoreTransaction(void)
{
	byte rollback, previousTimerEnabled;
	boolean candidateApplied, rollbackApplied, rollbackExists, rollbackCreated = FALSE;
	boolean previousHasEnteredNewRoom, previousExitAllLogics, previousGameRestored;
	boolean previousPictureReplay, previousFlag12;
	int previousNewRoomNum;

	b6RestoreLoadActive = FALSE;
	b6RestoreLoadFailed = FALSE;
	pictureProbe = PROBE_EMPTY;
	rollback = b6InspectSaveFile(SAVE_READ_PATH(SAVE_ROLLBACK_FILE_NAME), TRUE);
	if (rollback == SAVE_UNREADABLE) goto noMutation;
	if (rollback == SAVE_INVALID && remove(SAVE_ROLLBACK_FILE_NAME) != 0) goto noMutation;
	rollbackExists = rollback == SAVE_VALID;
	if (!rollbackExists) pictureProbe = PROBE_EMPTY;
	/* A valid save can replace a room whose replay history is exhausted. */
	if (!rollbackExists && !b6PictureOperationOverflow && b6PictureHistoryIsCurrent())
	{
		if (!b6WriteRollbackSnapshot()) goto noMutation;
		rollbackCreated = TRUE;
		if (!b6ValidateSaveFile(SAVE_READ_PATH(SAVE_ROLLBACK_FILE_NAME))) goto noMutation;
	}
	if (!b6ValidateSave()) goto noMutation;
	pictureProbe = PROBE_OFF;

	previousNewRoomNum = newRoomNum;
	previousHasEnteredNewRoom = hasEnteredNewRoom;
	previousExitAllLogics = exitAllLogics;
	previousGameRestored = b6GameRestored;
	previousPictureReplay = b6PictureReplay;
	previousFlag12 = flag[12];
	previousTimerEnabled = timerEnabled;
	/* Publish the clock variables and phase together, including on rollback. */
	timerEnabled = FALSE;

	b6RestoreLoadActive = TRUE;
	b6RestoreLoadFailed = FALSE;
	candidateApplied = b6ApplySaveTransaction();
	if (candidateApplied && !b6RestoreLoadFailed)
	{
		b6RestoreLoadActive = FALSE;
		b6RestoreLoadFailed = FALSE;
		bBStopSound();
		timerEnabled = previousTimerEnabled;
		if ((rollbackExists || rollbackCreated) && remove(SAVE_ROLLBACK_FILE_NAME) != 0) b6FatalRestoreRecoveryFailure();
		return TRUE;
	}

	b6RestoreLoadFailed = FALSE;
	rollbackApplied = (rollbackExists || rollbackCreated) &&
		b6ValidateSaveFile(SAVE_READ_PATH(SAVE_ROLLBACK_FILE_NAME)) && b6ApplySaveTransaction() &&
		!b6RestoreLoadFailed;
	b6RestoreLoadActive = FALSE;
	b6RestoreLoadFailed = FALSE;
	if (rollbackApplied)
	{
		if (rollbackCreated)
		{
			newRoomNum = previousNewRoomNum;
			hasEnteredNewRoom = previousHasEnteredNewRoom;
			exitAllLogics = previousExitAllLogics;
			b6GameRestored = previousGameRestored;
			b6PictureReplay = previousPictureReplay;
			flag[12] = previousFlag12;
		}
	}
	timerEnabled = previousTimerEnabled;
	if (!rollbackApplied) b6FatalRestoreRecoveryFailure();
	(void)remove(SAVE_ROLLBACK_FILE_NAME);
	return FALSE;

noMutation:
	pictureProbe = PROBE_OFF;
	b6RestoreLoadActive = FALSE;
	b6RestoreLoadFailed = FALSE;
	if (rollbackCreated) (void)remove(SAVE_ROLLBACK_FILE_NAME);
	return FALSE;
}

boolean b6RestoreGame(void)
{
	/* Restore owns the overlay directly. The interpreter dismisses it on
	   the first pass in the saved room. A rejected restore resumes here. */
	b6DisplayLoadingScreen();
	if (b6ApplyRestoreTransaction()) return TRUE;
	b6DismissLoadingScreen();
	return FALSE;
}
#pragma code-name (pop)
