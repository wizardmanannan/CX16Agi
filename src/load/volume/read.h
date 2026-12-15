#pragma code-name (push, "BANKRAM06")
#ifdef __CC65__
boolean b6ReadExactly(byte* destination, unsigned int size);
boolean b6ReadStagedVolume(byte* destination, byte bank, unsigned int size);

boolean b6VolumeReadError(void)
{
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_READ_ERROR;
	return FALSE;
}
#else
static boolean b6ReadExactly(byte* destination, unsigned int size)
{
	unsigned int offset = 0;
	while (offset < size)
	{
		int readSize = cbm_read(SEQUENTIAL_LFN, destination + offset, size - offset);
		if (readSize <= 0 || (unsigned int)readSize > size - offset)
		{
			b6ResourceLoadStatus = B6_RESOURCE_LOAD_READ_ERROR;
			return FALSE;
		}
		offset += (unsigned int)readSize;
	}
	return TRUE;
}

static boolean b6ReadStagedVolume(byte* destination, byte bank, unsigned int size)
{
	unsigned int copySize;
	while (size)
	{
		copySize = size > LOCAL_WORK_AREA_SIZE ? LOCAL_WORK_AREA_SIZE : size;
		if (!b6ReadExactly(GOLDEN_RAM_WORK_AREA, copySize)) return FALSE;
		b6VeraPollLoadingQuit();
		memCpyBanked(destination, GOLDEN_RAM_WORK_AREA, bank, copySize);
		destination += copySize;
		size -= copySize;
	}
	return TRUE;
}
#endif

static boolean b6ReadByte(byte* value)
{
	return b6ReadExactly(value, 1);
}

static boolean b6ReadWord(unsigned int* value)
{
	byte bytes[2];
	if (!b6ReadExactly(bytes, 2))
	{
		return FALSE;
	}
	*value = (unsigned int)bytes[0] | ((unsigned int)bytes[1] << 8);
	return TRUE;
}

static byte* b6ReadFileContentsIntoBankedRam(int size, byte* bank)
{
	byte* result;
#ifdef VERBOSE
	byte debug;
#endif
	if (size <= 0)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
		return NULL;
	}
	if (size > LARGE_SIZE)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
		return NULL;
	}
	result = b10TryBankedAlloc(size, bank);
	if (!result)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_NO_MEMORY;
		return NULL;
	}
#ifdef VERBOSE
	printf("Attempting to code data of size %d to %p\n", size, result);
#endif

	if (!b6ReadStagedVolume(result, *bank, (unsigned int)size))
	{
		b10BankedDealloc(result, *bank);
		return NULL;
	}

#ifdef VERBOSE
	memCpyBanked(&debug, &result[0], *bank, 1);
	printf("Data is in bank %d at address %p and the first byte is %02x and the size is %d \n", *bank, &result[0], debug, size);
#endif // VERBOSE

	return result;
}

unsigned int b6GetPositionOfFirstMessage(AGIFile* AGIData)
{
	return AGIData->noMessages * NO_BYTES_PER_MESSAGE;
}

static boolean b6SeekAndCheckSignature(char* fileName, AGIFilePosType* location)
{
	byte signature[2];

#ifndef VERBOSE_DISPLAY_MESSAGES
	(void)fileName;
#endif
#ifdef VERBOSE_DISPLAY_MESSAGES
	printf("----Attempting to open %s for seeking data\n", fileName);
#endif // VERBOSE_DISPLAY_MESSAGES

	if (b6Cx16_fseek(FILE_OPEN_ADDRESS, location->filePos) != 0)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_READ_ERROR;
		return FALSE;
	}
	if (!b6ReadExactly(signature, sizeof signature))
	{
		return FALSE;
	}
	if (signature[0] != 0x12 || signature[1] != 0x34)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
		return FALSE;
	}
	return TRUE;
}
#pragma code-name (pop)
#pragma wrapped-call (push, trampoline, FILE_LOADER_HELPERS)
#ifdef __CC65__
boolean b6ReadExactly(byte* destination, unsigned int size);
#else
static boolean b6ReadExactly(byte* destination, unsigned int size);
#endif
static boolean b6ReadByte(byte* value);
static boolean b6ReadWord(unsigned int* value);
static byte* b6ReadFileContentsIntoBankedRam(int size, byte* bank);
static boolean b6SeekAndCheckSignature(char* fileName, AGIFilePosType* location);
unsigned int b6GetPositionOfFirstMessage(AGIFile* AGIData);
#pragma wrapped-call (pop)
