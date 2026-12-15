#pragma code-name (push, "BANKRAM01")

static boolean b6InstallSaveTemp(void)
{
	byte primary;
	boolean saveMovedToBackup = FALSE;
	byte backup = b6InspectSaveFile(SAVE_READ_PATH(SAVE_BACKUP_FILE_NAME), FALSE);
	if (backup == SAVE_UNREADABLE) goto failed;

	/* Only a competing backup makes the validity of the old primary matter. */
	primary = b6InspectSaveFile(SAVE_READ_PATH(SAVE_FILE_NAME), backup != SAVE_ABSENT);
	if (primary == SAVE_UNREADABLE) goto failed;
	/* Verify before risking either existing copy. A first save has none to lose. */
	if ((primary != SAVE_ABSENT || backup != SAVE_ABSENT) &&
		b6InspectSaveFile(SAVE_READ_PATH(SAVE_TEMP_FILE_NAME), SAVE_VERIFY_BYTES) != SAVE_VALID) goto failed;
	if (primary == SAVE_INVALID)
	{
		if (remove(SAVE_FILE_NAME) != 0) goto failed;
	}
	else if (primary != SAVE_ABSENT)
	{
		if (backup != SAVE_ABSENT && remove(SAVE_BACKUP_FILE_NAME) != 0) goto failed;
		if (rename(SAVE_FILE_NAME, SAVE_BACKUP_FILE_NAME) != 0) goto failed;
		saveMovedToBackup = TRUE;
	}

	if (rename(SAVE_TEMP_FILE_NAME, SAVE_FILE_NAME) != 0) goto failed;
	/* Check the final directory entry before releasing the last good copy. */
	if (b6InspectSaveFile(SAVE_READ_PATH(SAVE_FILE_NAME), SAVE_VERIFY_BYTES) != SAVE_VALID)
	{
		if (saveMovedToBackup && remove(SAVE_FILE_NAME) == 0)
			(void)rename(SAVE_BACKUP_FILE_NAME, SAVE_FILE_NAME);
		return FALSE;
	}
	if (backup != SAVE_ABSENT || saveMovedToBackup) (void)remove(SAVE_BACKUP_FILE_NAME);
	return TRUE;

failed:
	if (saveMovedToBackup) (void)rename(SAVE_BACKUP_FILE_NAME, SAVE_FILE_NAME);
	(void)remove(SAVE_TEMP_FILE_NAME);
	return FALSE;
}
#pragma code-name (pop)

#pragma code-name (push, "BANKRAM0D")
boolean b6SaveGame(void)
{
	if (bDNumObjects < 0 || bDNumObjects > MAX_OBJECTS || b6PictureOperationOverflow ||
		!b6PictureHistoryIsCurrent()) return FALSE;
	if (!b6CaptureSaveSnapshot(SAVE_TEMP_FILE_NAME, (byte)bDNumObjects)) return FALSE;
	return b6InstallSaveTemp();
}

#pragma code-name (pop)
