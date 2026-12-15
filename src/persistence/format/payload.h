extern byte* var;
extern boolean* flag;

typedef char save_view_layout_must_be_39[(sizeof(ViewTable) == 39 && VIEW_TABLE_SIZE == 20 &&
	VIEWTAB_BANK == 9 && offsetof(ViewTable, loopData) == 10 && offsetof(ViewTable, celData) == 14) ? 1 : -1];
typedef char save_event_layout_must_be_5[(sizeof(EventType) == 5) ? 1 : -1];
typedef char save_picture_operation_layout[(sizeof(PictureDrawOperation) == 8 &&
	offsetof(PictureDrawOperation, type) == 0 && offsetof(PictureDrawOperation, arguments) == 1 &&
	sizeof(((PictureDrawOperation*)0)->arguments) == 7 && B6_PICTURE_OPERATION_CAPACITY == 255) ? 1 : -1];
typedef char save_logic_entry_layout[(sizeof(LOGICEntry) == 9 &&
	offsetof(LOGICEntry, loaded) == 0 && offsetof(LOGICEntry, data) == 5 &&
	offsetof(LOGICFile, codeSize) == 0 && sizeof(((LOGICFile*)0)->codeSize) == 2 &&
	offsetof(LOGICEntry, entryPoint) == 1 && LOGIC_BANK == 5 && NO_DIRECTORY_ENTRYS == 256) ? 1 : -1];
typedef char save_object_room_layout[(sizeof(objectType) == 5 &&
	offsetof(objectType, roomNum) == 0 && OBJECT_BANK == 0x0D && MAX_OBJECTS == 100 &&
	SAVE_RESTORE_TRANSFER_BANK == 0x0C) ? 1 : -1];

extern LOGICEntry logics[NO_DIRECTORY_ENTRYS];
void b6PackSaveLogicEntries(const LOGICEntry* firstEntry, byte* packed);
void b6ApplySaveLogicEntries(LOGICEntry* firstEntry, const byte* packed);
boolean __fastcall__ b6ValidateSaveLogicBlock(byte firstLogic, const unsigned int* packed);
void b6PackSaveRuntime(unsigned int timer, byte* packed);
boolean b6ReadSaveRuntime(SaveStream* stream);
#pragma wrapped-call (push, trampoline, OBJECT_BANK)
boolean b6WriteSaveObjectRooms(SaveStream* stream, byte count);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, SAVE_RESTORE_TRANSFER_BANK)
boolean __fastcall__ b6WriteSavePictureOperations(SaveStream* stream);
boolean b6TransferBankedSaveData(SaveStream*, byte*, unsigned int, byte, boolean, boolean);
boolean __fastcall__ b6WriteSaveViews(SaveStream* stream);
#pragma wrapped-call (pop)

#define SAVE_LOGIC_ENTRIES_PER_BLOCK 16
#define SAVE_LOGIC_ENTRIES_PER_WRITE 128
#define SAVE_RUNTIME_BYTES 11

typedef char save_logic_block_layout[(SAVE_LOGIC_ENTRIES_PER_BLOCK == 16 &&
	SAVE_LOGIC_ENTRIES_PER_WRITE == 128 && LOCAL_WORK_AREA_SIZE >= 256 &&
	sizeof(unsigned int) == 2) ? 1 : -1];

#pragma code-name (push, "BANKRAM0A")

/* F5 owns the foreground work area until the synchronous transfer returns.
   Pack one page at a time without growing the stack. Restore checks 16 entries. */
static boolean b6WriteSaveLogicEntries(SaveStream* stream)
{
	LOGICEntry* entry = logics;
	byte blocks = NO_DIRECTORY_ENTRYS / SAVE_LOGIC_ENTRIES_PER_WRITE;
	do
	{
		b6PackSaveLogicEntries(entry, GOLDEN_RAM_WORK_AREA);
		if (!b6TransferSaveData(stream, GOLDEN_RAM_WORK_AREA,
			SAVE_LOGIC_ENTRIES_PER_WRITE * 2, 0, FALSE, FALSE)) return FALSE;
		entry += SAVE_LOGIC_ENTRIES_PER_WRITE;
	} while (--blocks);
	return TRUE;
}

static boolean b6TransferSaveLogicEntries(SaveStream* stream)
{
	LOGICEntry* entry = logics;
	byte logicNumber = 0;
	if (stream->writing) return b6WriteSaveLogicEntries(stream);
	do
	{
		unsigned int packed[SAVE_LOGIC_ENTRIES_PER_BLOCK];
		if (!b6TransferSaveData(stream, (byte*)packed, sizeof packed, 0, FALSE, TRUE)) return FALSE;
		if (!b6ValidateSaveLogicBlock(logicNumber, packed)) return FALSE;
		if (stream->apply) b6ApplySaveLogicEntries(entry, (const byte*)packed);
		entry += SAVE_LOGIC_ENTRIES_PER_BLOCK;
		/* The byte index wraps after all 256 entries. */
	} while (logicNumber += SAVE_LOGIC_ENTRIES_PER_BLOCK);
	return TRUE;
}

boolean b6TransferSaveRuntime(SaveStream* stream)
{
	if (stream->writing)
	{
		byte packed[SAVE_RUNTIME_BYTES];
		b6PackSaveRuntime(stream->timer, packed);
		return b6TransferStagedSaveData(stream, packed, sizeof packed, 0, FALSE, FALSE);
	}

	return b6ReadSaveRuntime(stream);
}

#pragma code-name (pop)
#pragma code-name (push, "BANKRAM02")

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_RESOURCE_BANK)
static boolean b6TransferSaveLogicEntries(SaveStream* stream);
boolean b6TransferSavePictureControls(SaveStream* stream);
#pragma wrapped-call (pop)

boolean __fastcall__ b6PictureSeen(byte picture, byte* seen);

boolean b6TransferSaveExtended(register SaveStream* stream)
{
	byte byteValue;
	byte seen[32];
	if (!b6PictureHistoryIsCurrent() || !b6TransferSaveLogicEntries(stream)) return FALSE;

	if (!b6TransferSavePictureControls(stream)) return FALSE;
	if (!stream->writing)
	{
		if (pictureProbes) memcpy(seen, pictureProbes, sizeof seen);
		else memset(seen, 0, sizeof seen);
		if (stream->pictureBaseValid && (stream->picture > 255U ||
			(!b6PictureSeen((byte)stream->picture, seen) &&
			!b6PreflightRestorePicture(stream->picture, !stream->apply)))) return FALSE;
	}
	byteValue = b6PictureOperationCount;
	if (!b6TransferSaveByte(stream, &byteValue)) return FALSE;
	stream->pictureOperationCount = byteValue;
	if (!stream->writing && stream->apply) b6PictureOperationCount = byteValue;
	if (!stream->writing && byteValue)
	{
		byte operationIndex = 0;
		PictureDrawOperation rows[4];
		do
		{
			byte batch = byteValue > 4 ? 4 : byteValue;
			PictureDrawOperation* row = rows;
			if (!b6TransferSaveData(stream, (byte*)rows, batch * sizeof(*row), 0, FALSE, TRUE)) return FALSE;
			byteValue -= batch;
			do
			{
				/* Only overlay lookup depends solely on the picture ID. A failed
				 * probe ends the traversal before its bit can be reused. */
				if ((row->type != B6_PICTURE_OPERATION_OVERLAY || !b6PictureSeen(row->arguments[0], seen)) &&
					!b6ValidateRestorePictureOperation(row, !stream->apply)) return FALSE;
				if (stream->apply && !b6SetPictureOperation(operationIndex, row)) return FALSE;
				++operationIndex;
				++row;
			} while (--batch);
		} while (byteValue);
	}
	else if (stream->writing && !b6WriteSavePictureOperations(stream)) return FALSE;
	/* Publish only after every marked picture passed its probe. */
	if (pictureProbes && !stream->writing && !stream->apply)
		memcpy(pictureProbes, seen, sizeof seen);
	if (!b6TransferBankedSaveData(stream, b6RandomNumbers, NO_RANDOM_NUMBERS, RANDOM_BANK,
		TRUE, stream->apply)) return FALSE;
	byteValue = b6RandomCounter;
	if (!b6TransferSaveByte(stream, &byteValue)) return FALSE;
	if (!stream->writing && stream->apply) b6RandomCounter = byteValue;
	return TRUE;
}

#pragma code-name (pop)

#pragma code-name (push, "BANKRAM08")


#pragma wrapped-call (push, trampoline, OBJECT_BANK)
boolean b6ReadSaveObjectRooms(SaveStream* stream, byte count);
#pragma wrapped-call (pop)

static boolean b6TransferSaveControllers(SaveStream* stream)
{
	/* Rebuilding from the forward table changes which duplicate set.key wins. */
	if (!b6TransferBankedSaveData(stream, b1PetciiToControllers, LARGEST_PETSCII + 1U, CONTROLLER_BANK,
		TRUE, stream->apply)) return FALSE;
	if (!stream->writing && stream->apply)
		b6PictureOperationOverflow = FALSE;
	return TRUE;
}

extern boolean __fastcall__ b6ValidateSavedViewPayload(const ViewTable* view);
extern boolean __fastcall__ b6InspectSavedViews(const byte* rows);
extern SaveStream* volatile b6CrcVerifiedStream;

boolean b6TransferSavePayload(SaveStream* stream, unsigned int objectCount)
{
	unsigned int i;
	byte byteValue;
	ViewTable view;
	boolean reading = !stream->writing;

	byteValue = !reading ? var[0] : 0;
	if (!b6TransferSaveByte(stream, &byteValue)) return FALSE;
	stream->room = byteValue;
	if (reading && stream->apply) var[0] = byteValue;
	if (!b6TransferSaveData(stream, var + 1, VARS_AREA_SIZE - 1, 0, FALSE, stream->apply) ||
		!b6TransferSaveData(stream, (byte*)flag, FLAGS_AREA_SIZE, 0, FALSE, stream->apply)) return FALSE;
	if (!reading)
	{
		if (!b6WriteSaveObjectRooms(stream, (byte)objectCount)) return FALSE;
	}
	else if (!b6ReadSaveObjectRooms(stream, (byte)objectCount)) return FALSE;
	if (!b6TransferBankedSaveData(stream, (byte*)b7String, 12U * 40U, STRING_BANK, TRUE, stream->apply) ||
		!b6TransferBankedSaveData(stream, (byte*)b7Events, 256U * sizeof(EventType), STRING_BANK, TRUE, stream->apply)) return FALSE;
	if (!reading)
	{
		if (!b6WriteSaveViews(stream)) return FALSE;
	}
	else if (stream == b6CrcVerifiedStream && !stream->apply)
	{
		/* The complete VIEW table fits in span one (stateValidation.h). */
		const byte* rows = saveSnapshot + stream->position;
		if (!b6TransferSaveData(stream, NULL, VIEW_TABLE_SIZE * sizeof(view), 0, FALSE, FALSE) ||
			!b6InspectSavedViews(rows)) return FALSE;
	}
	else
	{
		for (i = 0; i < VIEW_TABLE_SIZE; ++i)
		{
			if (!b6TransferSaveData(stream, (byte*)&view, sizeof(view), 0, FALSE, TRUE)) return FALSE;
			if (!b6ValidateSavedViewPayload(&view)) return FALSE;
			if (stream->apply) setViewTab(&view, (byte)i);
		}
	}
	if (!reading || stream->apply)
	{
		if (!b6TransferStagedSaveData(stream, b7Directions, 9, STRING_BANK, TRUE, stream->apply)) return FALSE;
	}
	else
	{
		byte directions[9];
		if (!b6TransferSaveData(stream, directions, sizeof(directions), 0, FALSE, TRUE)) return FALSE;
		for (i = 0; i < sizeof(directions); ++i) if (directions[i] > 1) return FALSE;
	}
	return b6TransferSaveRuntime(stream) && b6TransferSaveExtended(stream) &&
		b6TransferSaveControllers(stream);
}

#pragma code-name (pop)
