#pragma code-name (push, "CODE")

enum {
	B6_DIRECTORY_CHUNK = LOCAL_WORK_AREA_SIZE / 3,
	B6_DIRECTORY_BYTES = B6_DIRECTORY_CHUNK * 3,
	B6_DIRECTORY_READ_END = 0x4000,
	B6_DIRECTORY_READ_ERROR = 0x2000,
	B6_DIRECTORY_READ_LENGTH = 0x01FF
};

#ifdef __CC65__
typedef char b6DirectoryRecordLayout[(sizeof(AGIFilePosType) == 5 &&
	offsetof(AGIFilePosType, filePos) == 1 && DIRECTORY_BANK == 0x10 &&
	NO_DIRECTORY_ENTRYS == 256) ? 1 : -1];
/* Directory initialization runs before the game IRQ and sound are installed. */
extern void __fastcall__ b6PublishDirectoryChunk(AGIFilePosType *destination, byte entries);
extern unsigned int __fastcall__ b6ReadDirectoryChunk(FILE *file, unsigned int bytes);
extern boolean __fastcall__ b6ParseDirectoryHeader(unsigned int *counts);
#else
static byte b6DirectoryBuffer[B6_DIRECTORY_BYTES];

static void b6PublishDirectoryChunk(AGIFilePosType *destination, byte entries)
{
	const byte *input = b6DirectoryBuffer;
	while (entries--)
	{
		destination->fileNum = input[0] >> 4;
		destination->filePos = ((unsigned long)(input[0] & 0x0F) << 16) |
			((unsigned long)input[1] << 8) | input[2];
		++destination;
		input += 3;
	}
}
#endif

#pragma code-name (pop)
#pragma code-name (push, "CODE")

/* A negative limit denotes a section that ends at EOF. */
static int b6ReadDirectorySection(FILE *file, AGIFilePosType *table, int limit, boolean legacy)
{
	int count = 0;
	int capacity = limit < 0 ? NO_DIRECTORY_ENTRYS : limit;

	while (count < capacity || limit < 0)
	{
		unsigned int available = (unsigned int)(capacity - count);
		byte complete = available > B6_DIRECTORY_CHUNK ? B6_DIRECTORY_CHUNK : (byte)available;
		unsigned int bytes = complete ? (unsigned int)complete * 3 : 3;
		unsigned int length, result;
		byte remainder = 0;

#ifdef __CC65__
		result = b6ReadDirectoryChunk(file, bytes);
		/* cc65 fread discarded the current read's prefix on a v3 I/O error. */
		if (!legacy && (result & B6_DIRECTORY_READ_ERROR)) result = B6_DIRECTORY_READ_ERROR;
#else
		result = 0;
		while (result < bytes)
		{
			size_t n = fread(b6DirectoryBuffer + result, 1, bytes - result, file);
			result += n;
			if (ferror(file)) { result |= B6_DIRECTORY_READ_ERROR; break; }
			if (!n || feof(file)) { result |= B6_DIRECTORY_READ_END; break; }
		}
#endif
		length = result & B6_DIRECTORY_READ_LENGTH;
		if (length == bytes)
		{
			/* With no slots left, a full probe means the directory overflowed. */
			if (!complete) break;
		}
		else
		{
			complete = 0;
			remainder = (byte)length;
			if (length >= 3)
			{
				complete = (byte)(length / 3);
				/* The remainder fits in a byte, so only the low bytes matter. */
				remainder -= (byte)(complete * 3);
			}
		}
		if (complete)
		{
			b6PublishDirectoryChunk(table + count, complete);
			count += complete;
		}
		if (result & B6_DIRECTORY_READ_ERROR)
		{
			b6ResourceLoadStatus = legacy && remainder ?
				B6_RESOURCE_LOAD_INVALID_DIRECTORY : B6_RESOURCE_LOAD_READ_ERROR;
			return -1;
		}
		if (result & B6_DIRECTORY_READ_END)
		{
			if ((limit < 0 || limit == count) && !remainder) goto completeSection;
			break;
		}
	}
	if (limit != count)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_DIRECTORY;
		return -1;
	}

completeSection:
	/* MEKS includes all slots. Each decoded record overwrites five bytes,
	   so only the unused tail needs initialization, even after a retry. */
#ifdef __CC65__
	memsetBanked(table + count, 0, (NO_DIRECTORY_ENTRYS - count) * sizeof *table, DIRECTORY_BANK);
#else
	memset(table + count, 0, (NO_DIRECTORY_ENTRYS - count) * sizeof *table);
#endif
	return count;
}

#pragma code-name (pop)
static boolean b6LoadAGIDir(AGIFilePosType *table, const char *name, int *count);

#pragma code-name (push, "CODE")
static boolean b6CloseDirectory(FILE *file)
{
	if (!fclose(file)) return TRUE;
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_READ_ERROR;
	return FALSE;
}

static boolean b6LoadAGIDir(AGIFilePosType *table, const char *name, int *count)
{
	FILE *file = fopen(name, B6_FILE_FLAGS);
	int loaded;
	if (!file)
	{
		printf(B6_NO_FILE, name);
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_MISSING_DIRECTORY;
		return FALSE;
	}
	loaded = b6ReadDirectorySection(file, table, -1, TRUE);
	if (loaded < 0)
	{
		fclose(file);
		return FALSE;
	}
	if (!b6CloseDirectory(file)) return FALSE;
	*count = loaded;
	return TRUE;
}
#pragma code-name (pop)
#pragma code-name (push, "BANKRAM06")

#pragma code-name (push, "CODE")
enum {
	B6_DIRECTORY_NAME_IGNORED,
	B6_DIRECTORY_NAME_VALID,
	B6_DIRECTORY_NAME_TOO_LONG
};

#ifdef __CC65__
extern byte __fastcall__ b6ClassifyDirectoryName(const char *name);
#else
static char b6LowerAscii(char value)
{
	if (value >= 'A' && value <= 'Z') return (char)(value + ('a' - 'A'));
	return value;
}

static boolean b6NameIs(const char* name, const char* expected)
{
	while (*name && *expected && b6LowerAscii(*name) == *expected)
	{
		name++;
		expected++;
	}
	return !*name && !*expected;
}

static boolean b6IsLegacyDirectoryName(const char* name)
{
	return b6NameIs(name, "logdir") || b6NameIs(name, "picdir") ||
		b6NameIs(name, "viewdir") || b6NameIs(name, "snddir");
}

static boolean b6HasV3DirectorySuffix(const char* name)
{
	size_t length = strlen(name);
	return length > 3 && b6LowerAscii(name[length - 3]) == 'd' &&
		b6LowerAscii(name[length - 2]) == 'i' && b6LowerAscii(name[length - 1]) == 'r';
}

static byte b6ClassifyDirectoryName(const char *name)
{
	size_t length, i;
	if (b6IsLegacyDirectoryName(name) || !b6HasV3DirectorySuffix(name))
		return B6_DIRECTORY_NAME_IGNORED;
	length = strlen(name) - 3;
	if (length > 8) return B6_DIRECTORY_NAME_TOO_LONG;
	for (i = 0; i < length; ++i) version3GameName[i] = b6LowerAscii(name[i]);
	version3GameName[length] = 0;
	return B6_DIRECTORY_NAME_VALID;
}
#endif

#pragma code-name (pop)
#pragma wrapped-call (push, trampoline, DIRECTORY_BANK)
boolean b10CheckStartupLogic(unsigned count);
#pragma wrapped-call (pop)
static boolean b6LoadAGIv3DirFile(const char* fileName);

#pragma code-name (push, "CODE")
#pragma rodata-name (push, "RODATA")
static AGIFilePosType *const b6V3Directories[] = { logdir, picdir, viewdir, snddir };
#pragma rodata-name (pop)

static boolean b6LoadAGIv3DirFile(const char* fileName)
{
	FILE* fp;
#ifndef __CC65__
	byte header[8];
	unsigned int offsets[4];
#endif
	unsigned int counts[4];
	byte section;
	int i;

	if ((fp = fopen(fileName, B6_FILE_FLAGS)) == NULL)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_MISSING_DIRECTORY;
		return FALSE;
	}
#ifdef __CC65__
	if ((b6ReadDirectoryChunk(fp, 8) & ~B6_DIRECTORY_READ_END) != 8 ||
		!b6ParseDirectoryHeader(counts))
#else
	if (fread(header, 1, sizeof header, fp) != sizeof header)
#endif
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_DIRECTORY;
		fclose(fp);
		return FALSE;
	}
#ifndef __CC65__
	for (i = 0; i < 4; ++i)
	{
		offsets[i] = (unsigned int)header[i * 2] | ((unsigned int)header[i * 2 + 1] << 8);
	}
	if (offsets[0] != 8 || offsets[1] < offsets[0] || offsets[2] < offsets[1] ||
		offsets[3] < offsets[2])
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_DIRECTORY;
		fclose(fp);
		return FALSE;
	}
	counts[0] = (offsets[1] - offsets[0]) / 3;
	counts[1] = (offsets[2] - offsets[1]) / 3;
	counts[2] = (offsets[3] - offsets[2]) / 3;
	if ((offsets[1] - offsets[0]) % 3 || (offsets[2] - offsets[1]) % 3 ||
		(offsets[3] - offsets[2]) % 3 ||
		counts[0] > NO_DIRECTORY_ENTRYS || counts[1] > NO_DIRECTORY_ENTRYS ||
		counts[2] > NO_DIRECTORY_ENTRYS)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_DIRECTORY;
		fclose(fp);
		return FALSE;
	}
#endif
	for (section = 0; section < 4; ++section)
	{
		i = b6ReadDirectorySection(fp, b6V3Directories[section], section == 3 ? -1 : (int)counts[section], FALSE);
		if (i < 0)
		{
			fclose(fp);
			return FALSE;
		}
		counts[section] = (unsigned int)i;
	}
	if (!b6CloseDirectory(fp)) return FALSE;
	/* A listing can contain unrelated DIR files. Test this candidate's
	   actual prefix and LOGIC 0 before publishing any directory counts. */
	b6ClassifyDirectoryName(fileName);
	version3 = TRUE;
	if (!b10CheckStartupLogic(counts[0]))
	{
		version3 = FALSE;
		return FALSE;
	}
	numLogics = (int)counts[0];
	numPictures = (int)counts[1];
	numViews = (int)counts[2];
	numSounds = (int)counts[3];
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
	return TRUE;
}
#pragma code-name (pop)

/***************************************************************************
** loadAGIDirs
**
** Purpose: To read the AGI directory files LOGDIR, PICDIR, VIEWDIR, and
** SNDDIR and store the information in a usable format. This function must
** be called once at the start of the interpreter.
***************************************************************************/
boolean b6LoadAGIDirs(void)
{
	b6DirectoryChecksumValid = FALSE;
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
	numLogics = numPictures = numViews = numSounds = 0;
	if (version3) {
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_UNSUPPORTED_FORMAT;
		if (loadingScreenDisplayed || loadingScreenLifecycle.active)
		{
			b6LoadingScreenFail();
		}
		return FALSE;
	}
	else {
#ifdef VERBOSE
		printf("Loading Indexes");
#endif // VERBOSE
		if (!b6LoadAGIDir(logdir, B6_LOG_DIR, &numLogics) ||
			!b6LoadAGIDir(picdir, B6_PIC_DIR, &numPictures) ||
			!b6LoadAGIDir(viewdir, B6_VIEW_DIR, &numViews) ||
			!b6LoadAGIDir(snddir, B6_SND_DIR, &numSounds))
		{
			numLogics = numPictures = numViews = numSounds = 0;
			if (loadingScreenDisplayed || loadingScreenLifecycle.active)
			{
				b6LoadingScreenFail();
			}
			return FALSE;
		}
#ifdef VERBOSE
		printf("Indexs Loaded\n");
#endif
	}
	return TRUE;
}

#ifdef __CC65__
/* Store the original PETSCII spelling, adding the terminator only on use.
 * A rejected compressed LOGIC may overwrite this temporary listing. */
extern byte b6V3DecodeOutputBuffer[LOCAL_WORK_AREA_SIZE];
typedef char DirectoryName[8 + 3];
#define B6_CANDIDATES ((DirectoryName*)b6V3DecodeOutputBuffer)
#define B6_CANDIDATE_COUNT (LOCAL_WORK_AREA_SIZE / sizeof(DirectoryName))
static byte b6FindAGIv3Directories(unsigned long skip)
{
	struct cbm_dirent entry;
	byte kind;
	byte found = 0;
	byte address[2];
	/* Use the bare "$" listing. HostFS does not match cc65 opendir's "$0:*" pattern. */
	byte error = cbm_open(SEQUENTIAL_LFN, FILE_DEVICE, CBM_READ, "$");
	if (error)
	{
		if (error == 5) cbm_close(SEQUENTIAL_LFN);
		return FALSE;
	}
	if (cbm_read(SEQUENTIAL_LFN, address, sizeof address) == sizeof address)
	{
		while (!cbm_readdir(SEQUENTIAL_LFN, &entry))
		{
			if ((entry.type & _CBM_T_REG) && (entry.access & CBM_A_RO))
			{
				kind = b6ClassifyDirectoryName(entry.name);
				if (kind == B6_DIRECTORY_NAME_IGNORED) continue;
				if (skip) --skip;
				else {
					if (kind == B6_DIRECTORY_NAME_TOO_LONG) entry.name[0] = 0;
					memcpy(B6_CANDIDATES[found], entry.name, sizeof(DirectoryName));
					if (++found == B6_CANDIDATE_COUNT) break;
				}
			}
		}
	}
	cbm_close(SEQUENTIAL_LFN);
	return found;
}

#endif

boolean b6TryInitFiles(void)
{
#ifdef __CC65__
	byte found, i;
	char name[sizeof(DirectoryName) + 1];
	unsigned long skip = 0;
#else
	DIR* directory;
	struct dirent* entry;
#endif
	B6ResourceLoadStatus v3Status;
	b6DirectoryChecksumValid = FALSE;
	version3 = FALSE;
	numLogics = numPictures = numViews = numSounds = 0;
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
#ifdef __CC65__
	/* R49 FAT32 closes the active context when closing a listing.
	 * Finish the listing before opening a candidate, even if it is invalid. */
	do
	{
		found = b6FindAGIv3Directories(skip);
		for (i = 0; i < found; ++i)
		{
			memcpy(name, B6_CANDIDATES[i], sizeof(DirectoryName));
			name[sizeof(DirectoryName)] = 0;
			v3LzwCompressed = FALSE;
			if (!*name)
				b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_DIRECTORY;
			else if (b6LoadAGIv3DirFile(name)) return TRUE;
			if (v3LzwCompressed) { ++i; break; }
		}
		skip += i;
	} while (i < found || found == B6_CANDIDATE_COUNT);
#else
	if ((directory = opendir(".")) != NULL)
	{
		while ((entry = readdir(directory)) != NULL)
		{
			byte classification = b6ClassifyDirectoryName(entry->d_name);
			if (classification == B6_DIRECTORY_NAME_IGNORED) continue;
			if (classification == B6_DIRECTORY_NAME_TOO_LONG)
				b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_DIRECTORY;
			else if (b6LoadAGIv3DirFile(entry->d_name))
				break;
		}
		closedir(directory);
		if (version3) return TRUE;
	}
#endif
	version3GameName[0] = 0;
	/* Only a rejected v3 candidate changes the status during an unsuccessful scan. */
	v3Status = b6ResourceLoadStatus;
	if (b6LoadAGIDirs()) return TRUE;
	if (v3Status != B6_RESOURCE_LOAD_OK) b6ResourceLoadStatus = v3Status;
	return FALSE;
}

void b6InitFiles(void)
{
	if (!b6TryInitFiles()) {
		b6VeraShowResourceFailure((byte)b6ResourceLoadStatus);
		while (!b6VeraPollResourceFailureQuit()) {}
		exit(EXIT_FAILURE);
	}
}
#pragma code-name (pop)
