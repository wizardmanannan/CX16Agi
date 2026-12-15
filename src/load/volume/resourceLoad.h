/**************************************************************************
** loadAGIFile
**
** Purpose: To read an AGI data file out of a VOL file and store the data
** and data size into the AGIFile structure whose pointer is passed in.
** This function handles AGIv2 and AGIv3. It makes sure that the resources
** are converted to a common format to deal with the differences between
** the two versions. The conversions needed are as follows:
**
**  - Encrypted AGIv2 and raw AGIv3 LOGIC message sections are decrypted.
**    Compressed AGIv3 LOGIC messages are already plaintext.
**  - AGIv3 PICTUREs are decompressed.
**
** In both cases the format that is easier to deal with is returned.
**************************************************************************/

#pragma code-name (push, "CODE")

#ifdef __CX16__
byte __fastcall__ b6DecryptLogicMessageSpan(byte avisPos, unsigned int size);
unsigned int __fastcall__ b6StagedLogicTerminatorEnd(unsigned int size);
boolean __fastcall__ b6ResolveStagedLogicOffsets(byte* table,
	unsigned int firstOffset, unsigned int lastOffset, byte count);
#endif

/* Match the target writer: 8 prefix bytes, "vol.", 2 digits, and NUL. */
typedef char volume_name_buffer_size[(FILE_NAME_SIZE >= 15) ? 1 : -1];
typedef char resource_type_starts_at_zero[(LOGIC == 0) ? 1 : -1];
#ifdef __CX16__
typedef char b6VolumeLocationLayout[(sizeof(AGIFilePosType) == 5 &&
	offsetof(AGIFilePosType, fileNum) == 0 && offsetof(AGIFilePosType, filePos) == 1 &&
	sizeof(((AGIFilePosType*)0)->filePos) == 4) ? 1 : -1];
typedef char b6VolumeLocationSentinel[(EMPTY == 0x0FFFFFUL) ? 1 : -1];
typedef char b6VolumeLocationStatus[(sizeof(B6ResourceLoadStatus) == 1 &&
	B6_RESOURCE_LOAD_MISSING_RESOURCE == 4) ? 1 : -1];
boolean __fastcall__ b6CheckVolumeLocation(const AGIFilePosType* location);
boolean __fastcall__ b6BuildVolumeName(byte volume, char* fileName);
#else
static boolean b6BuildVolumeName(byte volume, char* fileName)
{
	byte length = 0;
	if (version3)
	{
		while (version3GameName[length])
		{
			if (length == 8) return FALSE;
			fileName[length] = version3GameName[length];
			++length;
		}
	}
	memcpy(fileName + length, "vol.", 4);
	length += 4;
	if (volume >= 10)
	{
		fileName[length++] = '1';
		volume -= 10;
	}
	fileName[length++] = (char)('0' + volume);
	fileName[length] = 0;
	return TRUE;
}
#endif

static boolean b6FailAGIFile(AGIFile* AGIData)
{
	if (AGIData)
	{
		if (AGIData->messagePointers)
		{
			b10BankedDealloc((byte*)AGIData->messagePointers, AGIData->messageBank);
		}
		if (AGIData->code)
		{
			b10BankedDealloc(AGIData->code, AGIData->codeBank);
		}
		memset(AGIData, 0, sizeof *AGIData);
	}
	if (b6ResourceLoadStatus == B6_RESOURCE_LOAD_OK)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
	}
	return FALSE;
}

boolean b6TryLoadAGIFile(int resType, AGIFilePosType* location, AGIFile* AGIData)
{
#define SEPARATOR 0
	byte avisPos = 0;
	unsigned int i, j, bufferSize = 0;
#ifdef __CX16__
	unsigned int lastTerminatorEnd = 0;
#else
	unsigned int offset, lastMessageTerminator;
	boolean hasMessageTerminator = FALSE;
#endif
	unsigned int messageSize, messageSectionSize, messageOffsetTableSize, messageOffsetBase, messageDataSize;
	byte noMessages;
	byte* wholeMessageSectionData = NULL;
	boolean decryptMessages;
	char fileName[FILE_NAME_SIZE];

	compressedResourceSize = 0;
	expandedLogicBank = 0;
	expandedLogicBody = NULL;
	v3LzwCompressed = FALSE;
	v3PictureCompressed = FALSE;

	b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
	if (AGIData)
	{
		memset(AGIData, 0, sizeof *AGIData);
	}
#ifdef __CX16__
	if (!AGIData || !location || (unsigned int)resType > SOUND ||
		!b6CheckVolumeLocation(location))
		goto failedBeforeOpen;
#else
	if (!AGIData || !location || (unsigned int)resType > SOUND)
		goto failedBeforeOpen;
	if (location->filePos == EMPTY)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_MISSING_RESOURCE;
		goto failedBeforeOpen;
	}
	if (location->fileNum > 15 || location->filePos > 0xFFFFFUL)
		goto failedBeforeOpen;
#endif

#ifdef VERBOSE
	printf("Attempting to load resource %d from location %lu file %d\n", resType, location->filePos, location->fileNum);
#endif // VERBOSE

	if (!b6BuildVolumeName(location->fileNum, fileName))
		goto failedBeforeOpen;
	if (!b6Cbm_openForSeeking(fileName))
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_MISSING_VOLUME;
		goto failedBeforeOpen;
	}
	if (!b6SeekAndCheckSignature(fileName, location) ||
		!b6ReadExactly(GOLDEN_RAM_WORK_AREA, version3 ? 5 : 3))
	{
		goto failed;
	}
	/* Bit 7 selects packed pictures in v3. The low nibble names the VOL. */
	if ((GOLDEN_RAM_WORK_AREA[0] & 0x0F) != location->fileNum) goto failed;
	AGIData->totalSize = (unsigned int)GOLDEN_RAM_WORK_AREA[1] |
		((unsigned int)GOLDEN_RAM_WORK_AREA[2] << 8);
	compressedResourceSize = version3 ? (unsigned int)GOLDEN_RAM_WORK_AREA[3] |
		((unsigned int)GOLDEN_RAM_WORK_AREA[4] << 8) : AGIData->totalSize;
	if (!AGIData->totalSize || (version3 && !compressedResourceSize))
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
		goto failed;
	}
	if (version3)
	{
		v3PictureCompressed = resType == PICTURE && (GOLDEN_RAM_WORK_AREA[0] & 0x80) != 0;
		if ((GOLDEN_RAM_WORK_AREA[0] & 0x80) && resType != PICTURE)
		{
			b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
			goto failed;
		}
		v3LzwCompressed = !v3PictureCompressed && compressedResourceSize != AGIData->totalSize;
		if (AGIData->totalSize > LARGE_SIZE)
		{
			b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
			goto failed;
		}
	}
	decryptMessages = !(version3 && v3LzwCompressed);
	if (resType == LOGIC)
	{
		if (version3 && v3LzwCompressed)
		{
			AGIData->codeSize = 0;
		}
		else if (!b6ReadWord(&AGIData->codeSize))
		{
			goto failed;
		}
		else if (!AGIData->codeSize || (unsigned long)AGIData->codeSize + 5UL > AGIData->totalSize)
		{
			b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
			goto failed;
		}
	}
	else
	{
		AGIData->codeSize = AGIData->totalSize;
	}

	if (resType == LOGIC)
	{
		/* Raw LOGIC acquires code before reading the header. Compressed LOGIC
		 * validates the expanded header before acquiring its final code. */
		if (!v3LzwCompressed)
		{
			if (AGIData->codeSize > LARGE_SIZE)
			{
				b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
				goto failed;
			}
			AGIData->code = b6ReadFileContentsIntoBankedRam((int)AGIData->codeSize, &AGIData->codeBank);
			if (!AGIData->code || !b6ReadByte(&noMessages) || !b6ReadWord(&messageSize))
				goto failed;
		}
		else
		{
			expandedLogicBody = b6ReadAndConvertV3Body(compressedResourceSize, AGIData->totalSize,
				FALSE, &expandedLogicBank);
			if (!expandedLogicBody) goto failed;
			memCpyBanked(GOLDEN_RAM_WORK_AREA, expandedLogicBody, expandedLogicBank, 2);
			AGIData->codeSize = (unsigned int)GOLDEN_RAM_WORK_AREA[0] |
				((unsigned int)GOLDEN_RAM_WORK_AREA[1] << 8);
			if (!AGIData->codeSize || (unsigned long)AGIData->codeSize + 5UL > AGIData->totalSize)
			{
				b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
				goto failed;
			}
			memCpyBanked(GOLDEN_RAM_WORK_AREA,
				expandedLogicBody + AGIData->codeSize + 2, expandedLogicBank, 3);
			noMessages = GOLDEN_RAM_WORK_AREA[0];
			messageSize = (unsigned int)GOLDEN_RAM_WORK_AREA[1] |
				((unsigned int)GOLDEN_RAM_WORK_AREA[2] << 8);
		}
		AGIData->noMessages = noMessages;
		messageSectionSize = AGIData->totalSize - AGIData->codeSize - 5;
		messageOffsetTableSize = b6GetPositionOfFirstMessage(AGIData);
		if ((!AGIData->noMessages && messageSectionSize != 0) ||
			(AGIData->noMessages && (messageSectionSize < messageOffsetTableSize ||
				messageSize != messageSectionSize + 2U)))
		{
			b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
			goto failed;
		}
		/* Offsets are based at the size word, before the allocated section. */
		messageOffsetBase = 2U + messageOffsetTableSize;
		messageDataSize = messageSectionSize - messageOffsetTableSize;
		if (expandedLogicBody)
		{
			AGIData->code = b10TryBankedAlloc((int)AGIData->codeSize, &AGIData->codeBank);
			if (!AGIData->code)
			{
				b6ResourceLoadStatus = B6_RESOURCE_LOAD_NO_MEMORY;
				goto failed;
			}
			b6CopyBankedRange(AGIData->code, AGIData->codeBank, expandedLogicBody + 2,
				expandedLogicBank, AGIData->codeSize);
			if (messageSectionSize)
			{
				wholeMessageSectionData = b10TryBankedAlloc((int)messageSectionSize, &AGIData->messageBank);
				if (!wholeMessageSectionData)
				{
					b6ResourceLoadStatus = B6_RESOURCE_LOAD_NO_MEMORY;
					goto failed;
				}
				AGIData->messagePointers = (byte**)wholeMessageSectionData;
				AGIData->messageData = wholeMessageSectionData + messageOffsetTableSize;
				b6CopyBankedRange(wholeMessageSectionData, AGIData->messageBank,
					expandedLogicBody + AGIData->codeSize + 5, expandedLogicBank, messageSectionSize);
			}
			b10BankedDealloc(expandedLogicBody, expandedLogicBank);
			expandedLogicBody = NULL;
		}
		else
		{
			if (messageSectionSize > LARGE_SIZE)
			{
				b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
				goto failed;
			}
			if (messageSectionSize)
			{
				wholeMessageSectionData = b6ReadFileContentsIntoBankedRam((int)messageSectionSize, &AGIData->messageBank);
				if (!wholeMessageSectionData) goto failed;
				AGIData->messagePointers = (byte**)wholeMessageSectionData;
				AGIData->messageData = wholeMessageSectionData + messageOffsetTableSize;
			}
		}
	}
	else
	{
		if (version3 && (v3LzwCompressed || v3PictureCompressed))
		{
			AGIData->code = b6ReadAndConvertV3Body(compressedResourceSize, AGIData->totalSize,
				v3PictureCompressed, &AGIData->codeBank);
		}
		else
		{
			if (AGIData->totalSize > LARGE_SIZE)
			{
				b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
				goto failed;
			}
			AGIData->code = b6ReadFileContentsIntoBankedRam((int)AGIData->totalSize, &AGIData->codeBank);
		}
		if (!AGIData->code) goto failed;
	}

#ifdef VERBOSE
	printf("Loaded resource type %d into bank %d address %p size %d\n", resType, AGIData->codeBank, AGIData->code, AGIData->totalSize);
#endif

	if (resType == LOGIC)
	{
#ifdef VERBOSE
		printf("\nTrying to iterate from %d to %d\n", messageDataSize);
#endif
		for (i = 0; i < messageDataSize; i += LOCAL_WORK_AREA_SIZE)
		{
			bufferSize = messageDataSize - i;
			if (bufferSize > LOCAL_WORK_AREA_SIZE)
			{
				bufferSize = LOCAL_WORK_AREA_SIZE;
			}
			memCpyBanked(GOLDEN_RAM_WORK_AREA, &AGIData->messageData[i], AGIData->messageBank, bufferSize);
#ifdef __CX16__
			if (decryptMessages) avisPos = b6DecryptLogicMessageSpan(avisPos, bufferSize);
			j = b6StagedLogicTerminatorEnd(bufferSize);
			if (j) lastTerminatorEnd = i + j;
#else
			for (j = 0; j < bufferSize; j++)
			{
				if (decryptMessages)
				{
					GOLDEN_RAM_WORK_AREA[j] ^= avisDurgan[avisPos];
					avisPos = (avisPos + 1) % 11;
				}
				if (GOLDEN_RAM_WORK_AREA[j] == SEPARATOR)
				{
					hasMessageTerminator = TRUE;
					lastMessageTerminator = i + j;
				}
			}
#endif
			/* The compressed LOGIC path already stored plaintext in the message bank. */
			if (decryptMessages)
				memCpyBanked(&AGIData->messageData[i], GOLDEN_RAM_WORK_AREA, AGIData->messageBank, bufferSize);
		}
#ifdef __CX16__
		{
			enum { chunkLimit = LOCAL_WORK_AREA_SIZE - LOCAL_WORK_AREA_SIZE % NO_BYTES_PER_MESSAGE };
			/* The last terminator bounds every reachable string. With no NUL, only zero offsets work. */
			unsigned int lastOffset = lastTerminatorEnd ? messageOffsetBase + lastTerminatorEnd - 1 : 0;

			for (i = 0; i < messageOffsetTableSize; i += bufferSize)
			{
				byte* tableChunk = wholeMessageSectionData + i;
				bufferSize = messageOffsetTableSize - i;
				if (bufferSize > chunkLimit) bufferSize = chunkLimit;
				memCpyBanked(GOLDEN_RAM_WORK_AREA, tableChunk, AGIData->messageBank, bufferSize);
				if (!b6ResolveStagedLogicOffsets(wholeMessageSectionData, messageOffsetBase,
					lastOffset, (byte)(bufferSize / NO_BYTES_PER_MESSAGE)))
				{
					b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
					goto failed;
				}
				memCpyBanked(tableChunk, GOLDEN_RAM_WORK_AREA, AGIData->messageBank, bufferSize);
			}
		}
#else
		for (i = 0; i < AGIData->noMessages; i++)
		{
			byte* tableEntry = (byte*)AGIData->messagePointers + i * NO_BYTES_PER_MESSAGE;
			byte* messagePointer = NULL;
			offset = 0;
			memCpyBanked((byte*)&offset, tableEntry, AGIData->messageBank, NO_BYTES_PER_MESSAGE);
			if (offset)
			{
				if (offset < messageOffsetBase || !hasMessageTerminator ||
					offset - messageOffsetBase >= messageDataSize ||
					offset - messageOffsetBase > lastMessageTerminator)
				{
					b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
					goto failed;
				}
				messagePointer = &AGIData->messageData[offset - messageOffsetBase];
			}
			memCpyBanked(tableEntry, (byte*)&messagePointer, AGIData->messageBank, NO_BYTES_PER_MESSAGE);
		}
#endif

#ifdef VERBOSE_DISPLAY_MESSAGES
		printMessages(AGIData);
#endif
#ifdef VERBOSE_DISPLAY_OFFSETS
		printMessagesFromOffsets(AGIData);
#endif
	}

	cbm_close(SEQUENTIAL_LFN);
	return TRUE;

failed:
	if (expandedLogicBody) b10BankedDealloc(expandedLogicBody, expandedLogicBank);
	cbm_close(SEQUENTIAL_LFN);
failedBeforeOpen:
	return b6FailAGIFile(AGIData);
}

#pragma code-name (pop)
#pragma code-name (push, "BANKRAM0B")
boolean b6LoadAGIFile(int resType, AGIFilePosType* location, AGIFile* AGIData)
{
	if (b6TryLoadAGIFile(resType, location, AGIData)) return TRUE;
	if (b6RestoreLoadActive) {
		b6RestoreLoadFailed = TRUE;
		return FALSE;
	}
	b6VeraShowResourceFailure((byte)b6ResourceLoadStatus);
	while (!b6VeraPollResourceFailureQuit()) {}
	exit(1);
	return FALSE;
}
#pragma code-name (pop)

/* Exercise the same bounds, decompression and message checks as gameplay.
 * The directory stays mapped only while copying its entry to the stack. */
#pragma code-name (push, "BANKRAM10")
boolean b10CheckStartupLogic(unsigned count)
{
	AGIFilePosType location;
	AGIFile resource;
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_DIRECTORY;
	if (!count || logdir[0].filePos == EMPTY) return FALSE;
	location = logdir[0];
	if (!b6TryLoadAGIFile(LOGIC, &location, &resource)) return FALSE;
	if (resource.messagePointers)
		b10BankedDealloc((byte*)resource.messagePointers, resource.messageBank);
	b10BankedDealloc(resource.code, resource.codeBank);
	return TRUE;
}
#pragma code-name (pop)
