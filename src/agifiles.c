/***************************************************************************
** AGIFILES.C
**
** Routines to handle AGI file system. These functions should enable you
** to load individual LOGIC, VIEW, PIC, and SOUND files into memory. The
** data is stored in a structure of type AGIFile. There is no code that
** is specific to the above types of data file though.
**
** (c) 1997 Lance Ewing
***************************************************************************/
//#define VERBOSE_DISPLAY_FILEOFFSETS
//#define VERBOSE_DISPLAY_MESSAGES
//#define VERBOSE_DISPLAY_OFFSETS
//#define VERBOSE
//#define VERBOSE_VIEW_LOAD_DEBUG
//#define VERBOSE_PICTURE_LOAD_DEBUG
//define VERBOSE_LOGIC_LOAD_DEBUG
#include <cbm.h>


#include "general.h"
#include "persistence/restore/game.h"
#include "agifiles.h"
#include "decomp.h"
#include "memoryManager.h"
#ifdef __CX16__
#include "loadingScreen/render/vera.h"
#endif

const char B6_OPEN_FLAGS[] = ",S,R";
#pragma rodata-name (push, "BANKRAM06")
const char B6_FILE_FLAGS[] = "rb";
#ifndef __CX16__
const char B6_NO_FILE[] = "no file : % s.\n";
static const char B6_INVALID_DIR[] = "Invalid directory file: %s.\n";
static const char B6_INVALID_VOL[] = "Invalid VOL header: %s.\n";
static const char B6_INVALID_PAYLOAD[] = "Invalid VOL payload: %s.\n";
#endif
const char B6_LOG_DIR[] = "logdir";
const char B6_PIC_DIR[] = "picdir";
const char B6_VIEW_DIR[] = "viewdir";
const char B6_SND_DIR[] = "snddir";
const char B6_VOL[] = "vol.%d";
#pragma rodata-name (pop)

byte avisDurgan[11] = { 0x41, 0x76, 0x69, 0x73, 0x20, 0x44, 0x75, 0x72, 0x67, 0x61, 0x6E };//https://www.liquisearch.com/what_is_avis_durgan


#pragma bss-name (push, "BANKRAM10")
AGIFilePosType logdir[NO_DIRECTORY_ENTRYS];
AGIFilePosType picdir[NO_DIRECTORY_ENTRYS];
AGIFilePosType viewdir[NO_DIRECTORY_ENTRYS];
AGIFilePosType snddir[NO_DIRECTORY_ENTRYS];
#pragma bss-name (pop)

int numLogics, numPictures, numViews, numSounds;
/* Cleared before directory loads, including ones that fail after a partial write. */
byte b6DirectoryChecksumValid;
boolean version3 = FALSE;


/***************************************************************************
** initFiles
**
** Purpose: To load the AGI resource directories and to determine whether
** the AGI files are for an AGIv3 game or for an AGIv2 game. It will also
** initialize the game signature in the case of a version 3 game.
***************************************************************************/

#define getMessageSectionSize AGIData->totalSize - AGIData->codeSize - 5 - AGIData->noMessages * 2

#ifdef VERBOSE_DISPLAY_MESSAGES
void printMessages(AGIFile* AGIData)
{
	int i;
	byte previousRamBank = RAM_BANK;
	RAM_BANK = AGIData->messageBank;

	printf("Attempting to display messages at %p on bank %p\n", &AGIData->messageData[i], RAM_BANK);

	for (i = 0; i < getMessageSectionSize; i++)
	{
		printf("%c", AGIData->messageData[i]);

		if (!AGIData->messageData[i])
		{
			printf("\n");
		}
	}

	RAM_BANK = previousRamBank;
}
#endif 

#ifdef VERBOSE_DISPLAY_OFFSETS
void printMessagesFromOffsets(AGIFile* AGIData)
{
	int i;
	byte previousRamBank = RAM_BANK;

	RAM_BANK = AGIData->messageBank;
	for (i = 0; i < AGIData->noMessages; i++)
	{
		if (AGIData->messagePointers[i] > 0)
		{
			printf("%d Data Length: %d Address %p Bank %d, Message %s\n", i + 1, strlen((char*)AGIData->messagePointers[i]), AGIData->messagePointers[i], AGIData->messageBank, AGIData->messagePointers[i]);
		}
		else
		{
			printf("%d is skipped\n", i + 1);
		}
	}
	printf("\nYou have %d message", AGIData->noMessages);

	RAM_BANK = previousRamBank;
}
#endif

/* Read the filename while the caller still maps its data bank. */
byte b6Cbm_openForSeeking(const char* fileName)
{
	/* agi.cx16.spritedebug is the longest built-in name. */
	enum { maxNameLength = 20 };
	char fileNameAndFlags[maxNameLength + sizeof B6_OPEN_FLAGS];
	byte length;
	byte openError;

	for (length = 0; length <= maxNameLength; ++length) {
		if ((fileNameAndFlags[length] = fileName[length]) == '\0')
			break;
	}
	if (length > maxNameLength)
		return 0;
	memcpy(fileNameAndFlags + length, B6_OPEN_FLAGS, sizeof B6_OPEN_FLAGS);

#ifdef VERBOSE
	printf("Attempting to load file %s", fileNameAndFlags);
#endif // VERBOSE


	openError = cbm_open(SEQUENTIAL_LFN, FILE_DEVICE, FILE_OPEN_ADDRESS, fileNameAndFlags);
	if (openError == 5)
		cbm_close(SEQUENTIAL_LFN); /* The KERNAL reserved the LFN before trying the device. */

	return openError ? 0 : SEQUENTIAL_LFN;
}

#pragma code-name (push, "BANKRAM06")
int8_t b6Cx16_fseek(uint8_t channel, uint32_t offset) {
	unsigned char openError;
	char status[41];
	int length;
#define SETNAM 0xFFBD
	static struct cmd {
		char p;
		uint8_t lfn;
		uint32_t offset;
	} cmd;

#ifdef VERBOSE

	printf("Attempting to seek at channel %d offset %lu\n", channel, offset);

#endif

	// open command channel to DOS and send P command.
	// P u8 u32 (no spaces): secondary address and little-endian offset.
	cmd.p = 'p';
	cmd.lfn = channel;
	cmd.offset = offset;
	// can't call cbm_open because the P command is binary and may
	// contain zeros, which C would interpret as null terminator.
	//
	// Roll-your-own inline asm call to SETNAM:
	__asm__("lda #6");
	__asm__("ldx #<%v", cmd);
	__asm__("ldy #>%v", cmd);
	__asm__("jsr %w", SETNAM);
	cbm_k_setlfs(15, FILE_DEVICE, 15);
	openError = cbm_k_open();
	if (openError) {
		// Device-not-present leaves a logical file entry in the KERNAL.
		if (openError == 5)
			cbm_k_close(15);
		return -1;
	}
	// OPEN reports transport errors. DOS returns the command result on 15.
	length = cbm_read(15, status, sizeof status);
	cbm_k_close(15);
	return length < 4 || status[0] != '0' || status[1] != '0' ||
		status[2] != ',' || status[length - 1] != 0x0d ? -1 : 0;
}

#ifdef __CX16__
static void b6ReportResourceFailure(B6ResourceLoadStatus status)
{
	b6ResourceLoadStatus = status;
	/* Directory and initial LOGIC loads can fail before graphics sets 40 columns. */
	__asm__("php");
	__asm__("sei");
	VERA.control = 0;
	VERA.display.hscale = 64;
	VERA.display.vscale = 64;
	__asm__("plp");
	b6VeraShowResourceFailure((byte)status);
	while (!b6VeraPollResourceFailureQuit()) {}
	exit(EXIT_FAILURE);
}
#endif

/***************************************************************************
** loadAGIDir
**
** Purpose: To read in an individual AGI directory file. This function
** should only be called by loadAGIDirs() below.
***************************************************************************/
void b6LoadAGIDir(int dirNum, const char* fName, int* count)
{
	FILE* fp;
	int byte1, byte2, byte3;
	AGIFilePosType tempPos;

	if ((fp = fopen(fName, B6_FILE_FLAGS)) == NULL) {
#ifdef __CX16__
		b6ReportResourceFailure(B6_RESOURCE_LOAD_MISSING_DIRECTORY);
		return;
#else
		printf(B6_NO_FILE, fName);
		exit(0);
#endif
	}

	while ((byte1 = fgetc(fp)) != EOF) {
		if (*count >= NO_DIRECTORY_ENTRYS ||
			(byte2 = fgetc(fp)) == EOF || (byte3 = fgetc(fp)) == EOF) {
			goto invalidDirectory;
		}

		tempPos.fileNum = ((byte1 & 0xF0) >> 4);
		/* An all-FF record still occupies its ID and decodes to EMPTY. */
		tempPos.filePos = ((unsigned long)(byte1 & 0x0F) << 16) |
			((unsigned int)byte2 << 8) | byte3;

		switch (dirNum) {
		case 0:
		{
			b10SetResourceDirectory(&tempPos, &logdir[*count]);
#ifdef VERBOSE_DISPLAY_FILEOFFSETS
			printf("\n%d Logic File Name %s, Offset %lu\n", *count, tempPos.fileName, logdir[*count].filePos);
#endif // VERBOSE_DISPLAY_FILEOFFSETS


			break;
		}
		case 1:
		{
			b10SetResourceDirectory(&tempPos, &picdir[*count]);
#ifdef VERBOSE_DISPLAY_FILEOFFSETS
			printf("\n%d Pic File Name %s, Offset %lu\n", *count, picdir[*count].fileName, picdir[*count].filePos);
#endif // VERBOSE_DISPLAY_FILEOFFSETS
		}
		break;
		case 2:
		{
			b10SetResourceDirectory(&tempPos, &viewdir[*count]);
#ifdef VERBOSE_DISPLAY_FILEOFFSETS
			printf("\n%d View File Name %s, Offset %lu\n", *count, viewdir[*count].fileName, viewdir[*count].filePos);
#endif // VERBOSE_DISPLAY_FILEOFFSETS
			break;
		}
		case 3:
			b10SetResourceDirectory(&tempPos, &snddir[*count]);

#ifdef VERBOSE_DISPLAY_FILEOFFSETS
			printf("\n%d sound File Name %s, Offset %lu\n", *count, snddir[*count].fileName, snddir[*count].filePos);
#endif // VERBOSE_DISPLAY_FILEOFFSETS
			break;
		}

		(*count)++;
	}

	if (ferror(fp)) {
		goto invalidDirectory;
	}
	fclose(fp);
	return;

invalidDirectory:
	fclose(fp);
#ifdef __CX16__
	b6ReportResourceFailure(B6_RESOURCE_LOAD_INVALID_DIRECTORY);
#else
	printf(B6_INVALID_DIR, fName);
	exit(EXIT_FAILURE);
#endif
}

/***************************************************************************
** loadAGIv3Dir
***************************************************************************/
void b6LoadAGIv3Dir()
{
	//FILE *dirFile;
	//unsigned char dirName[15], *marker, *dirData, *endPos, *dataPos;
	//int resType=0, resNum=0, dirLength;
	//AGIFilePosType tempPos;

	//sprintf(dirName, "%sDIR", gameSig);
	//if ((dirFile = fopen(dirName, "rb")) == NULL) {
	//   printf("File not found : %s\n", dirName);
	//   exit(1);
	//}

	////fseek(dirFile, 0, SEEK_END);
	//dirLength = //ftell(dirFile);
	////fseek(dirFile, 0, SEEK_SET);
	//dirData = (char *)malloc(sizeof(char)*dirLength);
	//fread(dirData, sizeof(char), dirLength, dirFile);
	//fclose(dirFile);
	//marker = dirData;

	//for (resType=0, marker=dirData; resType<4; resType++, marker+=2) {
	//   dataPos = dirData + (*marker + *(marker+1)*256);
	//   endPos = ((resType<3)? (dirData + (*(marker+2) + *(marker+3)*256))
	//      :(dirData+dirLength));
	//   resNum = 0;
	//   for (; dataPos<endPos; dataPos+=3, resNum++) {
	//      tempPos.fileName = (char *)malloc(10);
	//      sprintf(tempPos.fileName, "%sVOL.%d", gameSig,
	//         ((dataPos[0] & 0xF0) >> 4));
	//      tempPos.filePos = ((long)((dataPos[0] & 0x0F) << 16) +
	//                         (long)((dataPos[1] & 0xFF) << 8) +
	//                         (long)(dataPos[2] & 0xFF));

	//      switch (resType) {
	//         case 0: logdir[resNum] = tempPos; break;
	//         case 1: picdir[resNum] = tempPos; break;
	//         case 2: viewdir[resNum] = tempPos; break;
	//         case 3: snddir[resNum] = tempPos; break;
	//      }
	//   }
	//   if (resNum > 256) {
	//      printf("Error loading directory file.\n");
	//      printf("Too many resources.\n");
	//      exit(1);
	//   }

	//   switch (resType) {
	//      case 0: numLogics = resNum; break;
	//      case 1: numPictures = resNum; break;
	//      case 2: numViews = resNum; break;
	//      case 3: numSounds = resNum; break;
	//   }
	//}

	//free(dirData);
}

/***************************************************************************
** loadAGIDirs
**
** Purpose: To read the AGI directory files LOGDIR, PICDIR, VIEWDIR, and
** SNDDIR and store the information in a usable format. This function must
** be called once at the start of the interpreter.
***************************************************************************/
void b6LoadAGIDirs()
{
	b6DirectoryChecksumValid = FALSE;
	numLogics = numPictures = numViews = numSounds = 0;
	if (version3) {
		b6LoadAGIv3Dir();
	}
	else {
#ifdef VERBOSE
		printf("Loading Indexes");
#endif // VERBOSE
		b6LoadAGIDir(0, B6_LOG_DIR, &numLogics);
		b6LoadAGIDir(1, B6_PIC_DIR, &numPictures);
		b6LoadAGIDir(2, B6_VIEW_DIR, &numViews);
		b6LoadAGIDir(3, B6_SND_DIR, &numSounds);
#ifdef VERBOSE
		printf("Indexs Loaded\n");
#endif
	}
}

void b6InitFiles()
{
	//loadGameSig(gameSig);
	//if (strlen(gameSig) > 0) version3 = TRUE;
	b6LoadAGIDirs();
}

B6ResourceLoadStatus b6ResourceLoadStatus;

#ifdef __CC65__
#include "load/volume/read.h"

#pragma code-name (push, "CODE")
boolean b6VolumeReadError(void)
{
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_READ_ERROR;
	return FALSE;
}
#pragma code-name (pop)
#else
static boolean b6ReadExactly(byte* buffer, unsigned int size)
{
	int count;
	while (size) {
		count = cbm_read(SEQUENTIAL_LFN, buffer, size);
		if (count <= 0 || (unsigned int)count > size) {
			b6ResourceLoadStatus = B6_RESOURCE_LOAD_READ_ERROR;
			return FALSE;
		}
		buffer += count;
		size -= count;
	}
	return TRUE;
}

static boolean b6ReadStagedVolume(byte* destination, byte bank, unsigned int size)
{
	while (size) {
		unsigned int chunk = size > LOCAL_WORK_AREA_SIZE ? LOCAL_WORK_AREA_SIZE : size;
		if (!b6ReadExactly(GOLDEN_RAM_WORK_AREA, chunk))
			return FALSE;
		memCpyBanked(destination, GOLDEN_RAM_WORK_AREA, bank, chunk);
		destination += chunk;
		size -= chunk;
	}
	return TRUE;
}
#endif

static byte* b6ReadFileContentsIntoBankedRam(unsigned int size, byte* bank)
{
	byte *result;

	if (!size)
		return NULL;
	if (size > LARGE_SIZE) {
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
		return NULL;
	}
	result = b10TryBankedAlloc((int)size, bank);
	if (!result) {
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_NO_MEMORY;
		return NULL;
	}
	if (!b6ReadStagedVolume(result, *bank, size)) {
		b10BankedDealloc(result, *bank);
		return NULL;
	}
	return result;
}

#define  NORMAL     0
#define  ALTERNATE  1

///**************************************************************************
//** convertPic
//**
//** Purpose: To convert an AGIv3 resource to the AGIv2 format.
//**************************************************************************/
//void convertPic(unsigned char* input, unsigned char* output, int dataLen)
//{
//	unsigned char data, oldData, outData;
//	int mode = NORMAL, i = 0;
//
//	while (i++ < dataLen) {
//		data = *input++;
//
//		if (mode == ALTERNATE)
//			outData = ((data & 0xF0) >> 4) + ((oldData & 0x0F) << 4);
//		else
//			outData = data;
//
//		if ((outData == 0xF0) || (outData == 0xF2)) {
//			*output++ = outData;
//			if (mode == NORMAL) {
//				data = *input++;
//				*output++ = ((data & 0xF0) >> 4);
//				mode = ALTERNATE;
//			}
//			else {
//				*output++ = (data & 0x0F);
//				mode = NORMAL;
//			}
//		}
//		else
//			*output++ = outData;
//
//		oldData = data;
//	}
//}

#pragma code-name (push, "CODE")
static boolean decodeLogicMessages(byte* section, unsigned int size, unsigned int tableSize, byte bank)
{
	unsigned int i, offset, lastOffset = 0;
	byte key = 0;
	boolean valid = TRUE;
#ifdef __CX16__
	byte previousBank = RAM_BANK;
	RAM_BANK = bank;
#else
	(void)bank;
#endif

	/* AGI offsets are relative to the two-byte size preceding the table. */
	for (i = tableSize; i < size; ++i) {
		section[i] ^= avisDurgan[key];
		if (!section[i])
			lastOffset = i + 2;
		if (++key == sizeof avisDurgan)
			key = 0;
	}
	for (i = 0; i < tableSize; i += NO_BYTES_PER_MESSAGE) {
		word address;
		offset = section[i] | ((unsigned int)section[i + 1] << 8);
		if (!offset)
			continue;
		if (offset < tableSize + 2 || offset > lastOffset) {
			valid = FALSE;
			break;
		}
		address = (word)(uintptr_t)(section + (offset - 2));
		section[i] = (byte)address;
		section[i + 1] = (byte)(address >> 8);
	}
#ifdef __CX16__
	RAM_BANK = previousBank;
#endif
	return valid;
}
#pragma code-name (pop)

/**************************************************************************
** loadAGIFile
**
** Purpose: To read an AGI data file out of a VOL file and store the data
** and data size into the AGIFile structure whose pointer is passed in.
** This function handles AGIv2 and AGIv3. It makes sure that the resources
** are converted to a common format to deal with the differences between
** the two versions. The conversions needed are as follows:
**
**  - All encrypted LOGIC message sections are decrypted. This includes
**    uncompressed AGIv3 LOGICs as well as AGIv2 LOGICs.
**  - AGIv3 PICTUREs are decompressed.
**
** In both cases the format that is easier to deal with is returned.
**************************************************************************/

static boolean b6LoadVolume(int resType, AGIFilePosType* location, AGIFile* AGIData, boolean fatal)
{
	unsigned int codeSize, messageSize, tableSize;
	byte header[5];
	byte* wholeMessageSectionData;
#ifndef __CX16__
	boolean payloadFailure = FALSE;
#endif
	char fileName[FILE_NAME_SIZE];

	b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
	fileName[0] = '\0';
	if (!AGIData)
		goto failedBeforeOpen;
	memset(AGIData, 0, sizeof *AGIData);
	if (!location || (unsigned int)resType > SOUND)
		goto failedBeforeOpen;
#ifdef VERBOSE
		printf("Attempting to load resource %d from location %d file %d\n", resType, location->filePos, location->fileNum);
#endif // VERBOSE

	if (location->filePos == EMPTY) {
#ifdef VERBOSE
			printf("Could not find requested AGI file, as the filePos is empty.\n");
#endif // VERBOSE
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_MISSING_RESOURCE;
		goto failedBeforeOpen;
	}
	if (location->fileNum > 15 || location->filePos > EMPTY)
		goto failedBeforeOpen;

	sprintf(&fileName[0], B6_VOL, location->fileNum);

#ifdef VERBOSE
#ifdef VERBOSE_VIEW_LOAD_DEBUG
	if (resType == VIEW)
#endif // VERBOSE_VIEW_LOAD_DEBUG
#ifdef VERBOSE_PICTURE_LOAD_DEBUG
		if (resType == PICTURE)
#endif
#ifdef VERBOSE_LOGIC_LOAD_DEBUG
		if (resType == LOGIC)
#endif // VERBOSE_LOGIC_LOAD_DEBUG

		{
			printf("---The file name is %s\n", &fileName[0]);
		}
#endif // VERBOSE

	if (!b6Cbm_openForSeeking(&fileName[0])) {
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_MISSING_VOLUME;
		goto failedBeforeOpen;
	}
	if (b6Cx16_fseek(FILE_OPEN_ADDRESS, location->filePos)) {
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_READ_ERROR;
		goto failed;
	}
	if (!b6ReadExactly(header, sizeof header) || header[0] != 0x12 || header[1] != 0x34 ||
		(header[2] & 0x0f) != location->fileNum)
		goto failed;

#ifndef __CX16__
	payloadFailure = TRUE;
#endif
	AGIData->totalSize = header[3] | ((unsigned int)header[4] << 8);
	codeSize = AGIData->totalSize;
	if (resType == LOGIC) {
		if (codeSize < 5 || !b6ReadExactly(header, 2))
			goto failed;
		AGIData->codeSize = header[0] | ((unsigned int)header[1] << 8);
		if (AGIData->codeSize > codeSize - 5)
			goto failed;
		messageSize = codeSize - AGIData->codeSize - 5;
		if (messageSize > LARGE_SIZE) {
			b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
			goto failed;
		}
		codeSize = AGIData->codeSize;
	}
	else
		AGIData->codeSize = codeSize;
	AGIData->code = b6ReadFileContentsIntoBankedRam(codeSize, &AGIData->codeBank);
	if (!AGIData->code)
		goto failed;

#ifdef VERBOSE
		printf("Loaded resource type %d into bank %d address %p size %d\n", resType, AGIData->codeBank, AGIData->code, AGIData->totalSize);
#endif // VERBOSE


	if (resType == LOGIC) {
		if (!b6ReadExactly(header, 3))
			goto failed;
		AGIData->noMessages = header[0];
		tableSize = AGIData->noMessages * NO_BYTES_PER_MESSAGE;
		if (AGIData->noMessages ?
			(tableSize > messageSize || (header[1] | ((unsigned int)header[2] << 8)) != messageSize + 2) :
			messageSize != 0)
			goto failed;
		if (!messageSize)
			goto done;
		wholeMessageSectionData = b6ReadFileContentsIntoBankedRam(messageSize, &AGIData->messageBank);
		if (!wholeMessageSectionData)
			goto failed;
		AGIData->messagePointers = (byte**)&wholeMessageSectionData[0];

		AGIData->messageData = wholeMessageSectionData + tableSize;
		if (!decodeLogicMessages(wholeMessageSectionData, messageSize, tableSize, AGIData->messageBank))
			goto failed;

#ifdef VERBOSE_DISPLAY_MESSAGES
		printMessages(AGIData);
#endif

#ifdef VERBOSE_DISPLAY_OFFSETS
		printMessagesFromOffsets(AGIData);
#endif
	}

	//if (version3) {
	//   byte1 = fgetc(fp);
	//   byte2 = fgetc(fp);
	//   compSize = (unsigned int)(byte1) + (unsigned int)(byte2 << 8);
	//   compBuf = (unsigned char *)malloc((compSize+10)*sizeof(char));
	//   fread(compBuf, sizeof(char), compSize, fp);

	//   //initLZW();

	//   if (volNum & 0x80) {
	//      convertPic(compBuf, AGIData->data, compSize);
	//   }
	//   else if (AGIData->size == compSize) {  /* Not compressed */
	//      memcpy(AGIData->data, compBuf, compSize);

	//      if (resType == LOGIC) {
	//         /* Uncompressed AGIv3 logic files have their message sections
	//            encrypted, so we decrypt it here */
	//         fileData = AGIData->data;
	//         startPos = *fileData + (*(fileData+1))*256 + 2;
	//         numMess = fileData[startPos];
	//         endPos = fileData[startPos+1] + fileData[startPos+2]*256;
	//         fileData += (startPos + 3);
	//         startPos = (numMess * 2) + 0;

	//         for (i=startPos; i<endPos; i++)
	   //          fileData[i] ^= AVIS_DURGAN[avisPos++ % 11];
	//      }

	//      free(compBuf);
	//   }
	//   else {
	//      expand(compBuf, AGIData->data, AGIData->size);
	//   }

	//   free(compBuf);
	//   //closeLZW();
	//}
	//else {
	//   fread(AGIData->data, AGIData->size, 1, fp);
	//   if (resType == LOGIC) {
	//      /* Decrypt message section */
	//      fileData = AGIData->data;
	//      startPos = *fileData + (*(fileData+1))*256 + 2;
	//      numMess = fileData[startPos];
	//      endPos = fileData[startPos+1] + fileData[startPos+2]*256;
	//      fileData += (startPos + 3);
	//      startPos = (numMess * 2) + 0;

	//      for (i=startPos; i<endPos; i++)
	   //       fileData[i] ^= AVIS_DURGAN[avisPos++ % 11];
	//   }
	//}
#ifdef VERBOSE
		printf("Now closing the file\n");
#endif // VERBOSE

done:
	cbm_close(SEQUENTIAL_LFN);
#ifdef VERBOSE
	//printf("File closed");
#endif // VERBOSE
	b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
	return TRUE;

failed:
	cbm_close(SEQUENTIAL_LFN);
	if (AGIData->messagePointers)
		b10BankedDealloc((byte*)AGIData->messagePointers, AGIData->messageBank);
	if (AGIData->code)
		b10BankedDealloc(AGIData->code, AGIData->codeBank);
	memset(AGIData, 0, sizeof *AGIData);

failedBeforeOpen:
	if (fatal) {
#ifdef __CX16__
		b6ReportResourceFailure(b6ResourceLoadStatus);
#else
		if (b6ResourceLoadStatus == B6_RESOURCE_LOAD_MISSING_RESOURCE)
			exit(0);
		printf(payloadFailure ? B6_INVALID_PAYLOAD : B6_INVALID_VOL, fileName);
		exit(EXIT_FAILURE);
#endif
	}
	return FALSE;
}

boolean b6TryLoadAGIFile(int resType, AGIFilePosType* location, AGIFile* AGIData)
{
	return b6LoadVolume(resType, location, AGIData, FALSE);
}

boolean b6LoadAGIFile(int resType, AGIFilePosType* location, AGIFile* AGIData)
{
	if (b6LoadVolume(resType, location, AGIData, !b6RestoreLoadActive)) return TRUE;
	if (b6RestoreLoadActive) b6RestoreLoadFailed = TRUE;
	return FALSE;
}
#pragma code-name (pop)



