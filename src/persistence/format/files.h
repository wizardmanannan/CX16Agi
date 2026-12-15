#define SAVE_FILE_NAME "meka.sav"
#define SAVE_TEMP_FILE_NAME "meka.sav.tmp"
#define SAVE_BACKUP_FILE_NAME "meka.sav.bak"
#define SAVE_ROLLBACK_FILE_NAME "meka.rst"

#ifdef __CC65__
/* cc65 appends ,r. Give R49 a second option so it replaces the previous mode. */
#define SAVE_READ_PATH(path) path ","
#define R49_CBDOS_FLAGS (*(volatile const byte*)0x0268)
#else
#define SAVE_READ_PATH(path) path
#endif

enum {
	SAVE_ABSENT,
	SAVE_VALID,
	SAVE_INVALID,
	SAVE_UNREADABLE,
	SAVE_PRESENT
};

/* A freshly captured replacement needs disk verification only. */
enum {
	SAVE_VERIFY_BYTES = 2
};

#pragma wrapped-call (push, trampoline, RESTORE_GAME_BANK)
static boolean b6ValidateSaveFile(const char* path);
static byte b6InspectSaveFile(const char* path, byte validateContents);
#pragma wrapped-call (pop)
#pragma wrapped-call (push, trampoline, 0x01)
static boolean b6InstallSaveTemp(void);
#pragma wrapped-call (pop)

typedef char save_header_layout[(SAVE_HEADER_SIZE == 24 && GAMEID_MAX_LENGTH == 6) ? 1 : -1];

#pragma code-name (push, "BANKRAM03")

/* cc65 stores each entry as the file number followed by the little-endian position. */
typedef char save_directory_entry_layout[(sizeof(AGIFilePosType) == 5 &&
	offsetof(AGIFilePosType, fileNum) == 0 && offsetof(AGIFilePosType, filePos) == 1) ? 1 : -1];
typedef char save_directory_scan_layout[(NO_DIRECTORY_ENTRYS == 256 && DIRECTORY_BANK == 0x10 && EMPTY == 0xfffffUL) ? 1 : -1];

boolean b6WriteSaveSnapshot(const char* path, const byte* header, unsigned int payloadSize)
{
	FILE* file = fopen(path, "wb");
	if (!file) return FALSE;
	/* The span writer checks ferror before reporting success. */
	if (fwrite(header, 1, SAVE_HEADER_SIZE, file) != SAVE_HEADER_SIZE ||
		!b6WriteSavePayload(file, payloadSize) || fflush(file) != 0)
	{
		fclose(file);
		remove(path);
		return FALSE;
	}
	if (fclose(file) != 0) { remove(path); return FALSE; }
	return TRUE;
}

#pragma code-name (pop)

#pragma code-name (push, "BANKRAM12")

#ifdef __CC65__
unsigned int __fastcall__ validate_get_u16(const byte* bytes);
#else
static unsigned int validate_get_u16(const byte* bytes)
{
	return (unsigned int)bytes[0] | ((unsigned int)bytes[1] << 8);
}
#endif

boolean b6ValidateSave(void)
{
	boolean valid;
	valid = b6ValidateSaveFile(SAVE_READ_PATH(SAVE_FILE_NAME));
	if (valid) return TRUE;
	return b6ValidateSaveFile(SAVE_READ_PATH(SAVE_BACKUP_FILE_NAME));
}

static boolean b6ValidateSaveFile(const char* path)
{
	return b6InspectSaveFile(path, TRUE) == SAVE_VALID;
}

/* The reader's span loop runs in this bank and its stdio call runs in resident code. */
boolean b6ReadSavePayload(unsigned int payloadSize, unsigned int expectedChecksum, FILE* file);

/* Only this stream may reuse the disk CRC. Snapshot writers clear the pointer. */
SaveStream* volatile b6CrcVerifiedStream;

static byte b6InspectSaveFile(const char* path, byte validateContents)
{
	FILE* file;
	byte header[SAVE_HEADER_SIZE];
	unsigned int objectCount, payloadSize, checksum;
	SaveStream stream;
	byte status = SAVE_INVALID;
#ifdef __CC65__
	byte hadDosError;
#endif

	file = fopen(path, "rb");
	if (!file) return errno == ENOENT ? SAVE_ABSENT : SAVE_UNREADABLE;
	if (!validateContents)
	{
		status = SAVE_PRESENT;
		goto close;
	}
#ifdef __CC65__
	hadDosError = R49_CBDOS_FLAGS & 0x20;
#endif
	if (fread(header, 1, SAVE_HEADER_SIZE, file) != SAVE_HEADER_SIZE) goto readDone;
	if (!b6MatchSaveHeader(header)) goto readDone;
	objectCount = validate_get_u16(header + 16);
	payloadSize = validate_get_u16(header + 18);
	if (objectCount != (unsigned int)bDGetNumObjects() || objectCount > MAX_OBJECTS ||
		payloadSize < SAVE_FIXED_PAYLOAD_SIZE + objectCount || payloadSize > SAVE_MAX_PAYLOAD_SIZE ||
		validate_get_u16(header + 14) != b6SaveGameDirectoryChecksum()) goto readDone;
	b6InitSnapshotReader(payloadSize, &stream);
	checksum = validate_get_u16(header + 20);
	if (b6ReadSavePayload(payloadSize, checksum, file) && fgetc(file) == EOF)
	{
		b6CrcVerifiedStream = &stream;
		status = SAVE_VALID;
	}

readDone:
#ifdef __CC65__
	/* R49 can report media faults as EOI. HostFS can leave a stale DOS error set. */
	if (!hadDosError && (R49_CBDOS_FLAGS & 0x60) == 0x60)
		status = SAVE_UNREADABLE;
#endif
close:
	if (ferror(file)) status = SAVE_UNREADABLE;
	if (fclose(file) != 0) status = SAVE_UNREADABLE;
	if (status != SAVE_VALID || validateContents == SAVE_VERIFY_BYTES)
	{
		b6CrcVerifiedStream = NULL;
		return status;
	}

	b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
	if (b6CrcVerifiedStream != &stream || !b6TransferSavePayload(&stream, objectCount) ||
		!b6ValidateSaveDomains(objectCount, &stream) || b6CrcVerifiedStream != &stream)
	{
		b6CrcVerifiedStream = NULL;
		if (b6ResourceLoadStatus == B6_RESOURCE_LOAD_MISSING_VOLUME ||
			b6ResourceLoadStatus == B6_RESOURCE_LOAD_READ_ERROR ||
			b6ResourceLoadStatus == B6_RESOURCE_LOAD_NO_MEMORY ||
			b6ResourceLoadStatus == B6_RESOURCE_LOAD_CAPACITY_LIMIT) return SAVE_UNREADABLE;
		return SAVE_INVALID;
	}
	b6CrcVerifiedStream = NULL;
	saveSnapshotSize = payloadSize;
	return SAVE_VALID;
}

#pragma code-name (pop)
