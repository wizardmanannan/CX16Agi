#pragma wrapped-call (push, trampoline, 0x0A)
static boolean b6PreflightRestorePicture(unsigned int pictureNumber, boolean load);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, SAVE_RESTORE_RESOURCE_BANK)
static boolean b6ValidateRestorePictureOperation(PictureDrawOperation* operation, boolean load);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, SAVE_RESTORE_RESOURCE_BANK)
static boolean b6TryLoadRestoreResource(int resourceType, AGIFilePosType* location, AGIFile* resource);
static void b6ReleaseRestoreResource(AGIFile* resource);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, 0x09)
static boolean b6ValidateRestoreViewResource(AGIFile* resource, byte loopNumber, byte celNumber,
	byte expectedLoops, byte expectedCels, boolean addToPic, byte x, byte y);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, 0x0B)
boolean __fastcall__ b6ValidateViewSelection(byte viewNumber, byte loopNumber, byte celNumber,
	byte expectedLoops, byte expectedCels, boolean addToPic, byte x, byte y);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, 0x0A)
static boolean b6ValidateUncachedViewSelection(byte viewNumber, byte loopNumber, byte celNumber,
	byte expectedLoops, byte expectedCels, boolean addToPic, byte x, byte y);
#pragma wrapped-call (pop)

#pragma code-name (push, "BANKRAM0A")

static boolean b6TryLoadRestoreResource(int resourceType, AGIFilePosType* location, AGIFile* resource)
{
	return b6TryLoadAGIFile(resourceType, location, resource);
}

static void b6ReleaseRestoreResource(AGIFile* resource)
{
	if (resource->messagePointers) b10BankedDealloc((byte*)resource->messagePointers, resource->messageBank);
	if (resource->code) b10BankedDealloc(resource->code, resource->codeBank);
}
#pragma code-name (push, "BANKRAM09")
static boolean b6ValidateRestoreViewResource(AGIFile* resource, byte loopNumber, byte celNumber,
	byte expectedLoops, byte expectedCels, boolean addToPic, byte x, byte y)
{
	unsigned int loopOffset, relativeCellOffset, cellOffset;
	byte loopCount, celCount, width, height;
	if (!b9ValidateViewResource(resource)) return FALSE;
	loopCount = b9ViewResourceByte(resource, 2U);
	if (!loopCount || loopNumber >= loopCount || (expectedLoops && expectedLoops != loopCount)) return FALSE;
	loopOffset = b9ViewResourceWord(resource, 5U + (unsigned int)loopNumber * 2U);
	celCount = b9ViewResourceByte(resource, loopOffset);
	if ((expectedCels && expectedCels != celCount) || celNumber >= celCount) return FALSE;
	if (!addToPic) return TRUE;
	relativeCellOffset = b9ViewResourceWord(resource,
		loopOffset + 1U + (unsigned int)celNumber * 2U);
	cellOffset = loopOffset + relativeCellOffset;
	width = b9ViewResourceByte(resource, cellOffset);
	height = b9ViewResourceByte(resource, cellOffset + 1U);
	return b9AddToPicPositionValid(width, height, x, y);
}
#pragma code-name (pop)

#pragma code-name (push, "BANKRAM0A")
/* Only the two read-only restore inspections share a successful probe.
 * Do not pin a heap slot across files or reuse the result during recovery. */
enum { PROBE_OFF, PROBE_EMPTY, PROBE_READY };
static byte pictureProbe, probedPicture;

static boolean b6PreflightRestorePicture(unsigned int pictureNumber, boolean load)
{
	AGIFile resource;
	AGIFilePosType location;
	PictureFile cached;
	byte resourceNumber;
	if (pictureNumber > 255U) return FALSE;
	resourceNumber = (byte)pictureNumber;
	if (!b6SaveDirectoryHasResource(picdir, resourceNumber, numPictures)) return FALSE;
	if (!load) return TRUE;
	if (pictureProbe == PROBE_READY && probedPicture == resourceNumber) return TRUE;
	b0CGetLoadedPicture(&cached, resourceNumber);
	if (cached.loaded) return TRUE;
	b10GetLogicDirectory(&location, &picdir[resourceNumber]);
	if (!b6TryLoadRestoreResource(PICTURE, &location, &resource)) return FALSE;
	b6ReleaseRestoreResource(&resource);
	if (pictureProbe == PROBE_EMPTY)
	{
		probedPicture = resourceNumber;
		pictureProbe = PROBE_READY;
	}
	return TRUE;
}
#pragma code-name (pop)

static boolean b6ValidateRestorePictureOperation(PictureDrawOperation* operation, boolean load)
{
	if (operation->type == B6_PICTURE_OPERATION_OVERLAY)
		return b6PreflightRestorePicture(operation->arguments[0], load);
	if (operation->type == B6_PICTURE_OPERATION_ADD_TO_PIC)
	{
		if (!load)
			return b6SaveDirectoryHasResource(viewdir, operation->arguments[0], numViews);
		return b6ValidateViewSelection(operation->arguments[0], operation->arguments[1],
			operation->arguments[2], 0, 0, TRUE, operation->arguments[3], operation->arguments[4]);
	}
	return FALSE;
}
#pragma code-name (pop)

#pragma code-name (push, "BANKRAM0A")
static boolean b6ValidateUncachedViewSelection(byte viewNumber, byte loopNumber, byte celNumber,
	byte expectedLoops, byte expectedCels, boolean addToPic, byte x, byte y)
{
	AGIFilePosType location;
	AGIFile resource;
	byte previousBank = RAM_BANK;
	boolean valid = FALSE;
	b10GetLogicDirectory(&location, &viewdir[viewNumber]);
	if (!b6TryLoadRestoreResource(VIEW, &location, &resource)) goto done;
	valid = b6ValidateRestoreViewResource(&resource, loopNumber, celNumber,
		expectedLoops, expectedCels, addToPic, x, y);
	b6ReleaseRestoreResource(&resource);

done:
	RAM_BANK = previousBank;
	return valid;
}
#pragma code-name (pop)

#pragma code-name (push, "BANKRAM0B")
boolean __fastcall__ b6ValidateViewSelection(byte viewNumber, byte loopNumber, byte celNumber,
	byte expectedLoops, byte expectedCels, boolean addToPic, byte x, byte y)
{
	if (!b6SaveDirectoryHasResource(viewdir, viewNumber, numViews)) return FALSE;
	return b6ValidateUncachedViewSelection(viewNumber, loopNumber, celNumber,
		expectedLoops, expectedCels, addToPic, x, y);
}
#pragma code-name (pop)

#pragma code-name (push, "BANKRAM01")
boolean __fastcall__ b6ValidateUncachedLogic(byte logicNumber, unsigned int entryPoint)
{
	AGIFile resource;
	AGIFilePosType location;
	byte previousBank = RAM_BANK;
	boolean valid = FALSE;
	if (!b6SaveDirectoryHasResource(logdir, logicNumber, numLogics)) goto done;
	b10GetLogicDirectory(&location, &logdir[logicNumber]);
	if (!b6TryLoadRestoreResource(LOGIC, &location, &resource)) goto done;
	valid = entryPoint <= resource.codeSize;
	b6ReleaseRestoreResource(&resource);

done:
	RAM_BANK = previousBank;
	return valid;
}
#pragma code-name (pop)
