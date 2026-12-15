typedef char save_event_scan_layout[(offsetof(EventType, type) == 0 &&
	offsetof(EventType, activated) == 4 && MENU_EVENT == 3 &&
	512U + MAX_OBJECTS + 480U + 256U * sizeof(EventType) <= SAVE_SNAPSHOT_SPLIT) ? 1 : -1];
extern boolean __fastcall__ b6ValidateSnapshotEvents(unsigned int offset);

#pragma wrapped-call (push, trampoline, 0x07)
static boolean b6ValidateSavedViews(unsigned int objectCount);
#pragma wrapped-call (pop)

#pragma code-name (push, "BANKRAM07")

typedef char saved_view_field_layout[(sizeof(word) == 2 && (word)-1 == 65535U &&
	sizeof(boolean) == 1 && (boolean)255 == 255 && sizeof(byte) == 1 && (byte)255 == 255 &&
	sizeof(ViewTable) == 39 && VIEW_TABLE_SIZE > 0 && VIEW_TABLE_SIZE <= 255 &&
	offsetof(ViewTable, xPos) == 2 && sizeof(((ViewTable*)0)->xPos) == 2 &&
	offsetof(ViewTable, yPos) == 4 && sizeof(((ViewTable*)0)->yPos) == 2 &&
	offsetof(ViewTable, currentView) == 6 && offsetof(ViewTable, currentLoop) == 8 && sizeof(((ViewTable*)0)->currentLoop) == 1 &&
	offsetof(ViewTable, numberOfLoops) == 9 && sizeof(((ViewTable*)0)->numberOfLoops) == 1 &&
	offsetof(ViewTable, loopData) == 10 && sizeof(((ViewTable*)0)->loopData) == 2 &&
	offsetof(ViewTable, currentCel) == 12 && sizeof(((ViewTable*)0)->currentCel) == 1 &&
	offsetof(ViewTable, numberOfCels) == 13 && sizeof(((ViewTable*)0)->numberOfCels) == 1 &&
	offsetof(ViewTable, celData) == 14 && sizeof(((ViewTable*)0)->celData) == 2 &&
	offsetof(ViewTable, flags) == 27 && sizeof(((ViewTable*)0)->flags) == 2 &&
	offsetof(ViewTable, direction) == 23 && sizeof(((ViewTable*)0)->direction) == 1 &&
	offsetof(ViewTable, motion) == 24 && sizeof(((ViewTable*)0)->motion) == 1 &&
	offsetof(ViewTable, cycleStatus) == 25 && sizeof(((ViewTable*)0)->cycleStatus) == 1 &&
	offsetof(ViewTable, priority) == 26 && sizeof(((ViewTable*)0)->priority) == 1 &&
	offsetof(ViewTable, repositioned) == 33 && sizeof(((ViewTable*)0)->repositioned) == 1 &&
	offsetof(ViewTable, stopped) == 35 && sizeof(((ViewTable*)0)->stopped) == 1 &&
	offsetof(ViewTable, noAdvance) == 38 && sizeof(((ViewTable*)0)->noAdvance) == 1 &&
	(DRAWN | ANIMATED) == 0x41U &&
	(DRAWN | IGNOREBLOCKS | FIXEDPRIORITY | IGNOREHORIZON | UPDATE | CYCLING | ANIMATED |
	 MOTION | ONWATER | IGNOREOBJECTS | ONLAND | FIXLOOP) == 0x2bffU) ? 1 : -1];
extern boolean __fastcall__ b6ValidateSavedViewFields(const ViewTable* view);

extern boolean __fastcall__ b6SameSelection(byte priorRows, const byte* stagedRow);

static boolean b6ValidateSavedViewEntry(ViewTable* view, byte priorRows, const byte* stagedRow)
{
	if (!b6ValidateSavedViewFields(view)) return FALSE;
	if (view->numberOfLoops)
	{
		if (!b6SameSelection(priorRows, stagedRow) &&
            !b6ValidateViewSelection(view->currentView, view->currentLoop,
			view->currentCel, view->numberOfLoops, view->numberOfCels, FALSE, 0, 0)) return FALSE;
		if (view->numberOfCels) return TRUE;
	}
	return (view->flags & (DRAWN | ANIMATED)) == 0;
}
static boolean b6ValidateSavedViews(unsigned int objectCount)
{
	unsigned int offset = 512U + objectCount + 480U + 256U * sizeof(EventType);
	byte remaining = VIEW_TABLE_SIZE;
	ViewTable view;
	/* Earlier rows are already validated and the snapshot is read-only. */
	do
	{
		b6SaveSnapshotRead((byte*)&view, offset, sizeof(view));
		if (!b6ValidateSavedViewEntry(&view, VIEW_TABLE_SIZE - remaining, saveSnapshot + offset)) return FALSE;
		offset += sizeof(view);
	} while (--remaining);
	return TRUE;
}

typedef char save_flag_string_scan_layout[(VARS_AREA_SIZE == 256 && FLAGS_AREA_SIZE == 256 &&
	sizeof(b7String) == 12U * 40U && sizeof(b7String[0]) == 40U &&
	512U + MAX_OBJECTS + sizeof(b7String) <= SAVE_SNAPSHOT_SPLIT) ? 1 : -1];
extern boolean __fastcall__ b6ValidateSnapshotFlagsAndStrings(const byte* strings);
typedef char save_runtime_fields_in_first_bank[(512U + MAX_OBJECTS + 480U +
	256U * sizeof(EventType) + VIEW_TABLE_SIZE * sizeof(ViewTable) + 15U <= SAVE_SNAPSHOT_SPLIT) ? 1 : -1];
#pragma wrapped-call (push, trampoline, 0x0F)
extern boolean bFValidateSaveRuntimeFields(const byte* fields);
#pragma wrapped-call (pop)

boolean b6ValidateSaveDomains(unsigned int objectCount, SaveStream* stream)
{
	unsigned int offset;
	AGIFilePosType* directory;
	unsigned int picture = stream->picture;

	if (stream->position != stream->bufferSize) return FALSE;
	directory = logdir;
	if (!b6SaveDirectoryHasResource(directory, stream->room, numLogics)) return FALSE;
	if (!b6ValidateSnapshotFlagsAndStrings(saveSnapshot + 512U + objectCount)) return FALSE;
	offset = 512U + objectCount + 480U;
	if (!b6ValidateSnapshotEvents(offset)) return FALSE;
	offset += 256U * sizeof(EventType);
	if (!b6ValidateSavedViews(objectCount)) return FALSE;
	offset += VIEW_TABLE_SIZE * sizeof(ViewTable);
	if (!bFValidateSaveRuntimeFields(saveSnapshot + offset)) return FALSE;
	if (picture != 0xffffU && picture > 255U) return FALSE;
	if ((stream->pictureShown || stream->pictureBaseValid) && (picture == 0xffffU ||
		!b6SaveDirectoryHasResource(picdir, (byte)picture, numPictures))) return FALSE;
	return TRUE;
}

#pragma wrapped-call (push, trampoline, 0x07)
extern boolean b6ValidateSaveDomains(unsigned int objectCount, SaveStream* stream);
#pragma wrapped-call (pop)

#pragma code-name (pop)
