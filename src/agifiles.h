/**************************************************************************
** AGIFILES.H
**************************************************************************/

#ifndef _AGIFILES_H_
#define _AGIFILES_H_

#include "memoryManager.h"
#include "helpers.h"
#include "general.h"
#include <stdint.h>

#ifdef  __CX16__
#include <cx16.h>
#include "helpers.h"
#endif

#define  LOGIC    0
#define  PICTURE  1
#define  VIEW     2
#define  SOUND    3

#define NO_BYTES_PER_MESSAGE 2
#define FILE_NAME_SIZE 15

#define  EMPTY  0xFFFFF   /* Empty DIR entry */

typedef struct {          /* AGI data file structure */
   unsigned int totalSize; /*TODO: Should be an unsigned long, as this can be three bytes*/
   unsigned int codeSize;
   byte* code;
   byte codeBank;
   byte messageBank;
   unsigned int noMessages;
   byte** messagePointers;
   byte* messageData;
} AGIFile;

typedef enum {
	B6_RESOURCE_LOAD_OK,
	B6_RESOURCE_LOAD_MISSING_DIRECTORY,
	B6_RESOURCE_LOAD_INVALID_DIRECTORY,
	B6_RESOURCE_LOAD_UNSUPPORTED_FORMAT,
	B6_RESOURCE_LOAD_MISSING_RESOURCE,
	B6_RESOURCE_LOAD_MISSING_VOLUME,
	B6_RESOURCE_LOAD_INVALID_RESOURCE,
	B6_RESOURCE_LOAD_READ_ERROR,
	B6_RESOURCE_LOAD_NO_MEMORY,
	B6_RESOURCE_LOAD_CAPACITY_LIMIT
} B6ResourceLoadStatus;

extern AGIFilePosType logdir[NO_DIRECTORY_ENTRYS];
extern AGIFilePosType picdir[NO_DIRECTORY_ENTRYS];
extern AGIFilePosType viewdir[NO_DIRECTORY_ENTRYS];
extern AGIFilePosType snddir[NO_DIRECTORY_ENTRYS];

extern int numLogics, numPictures, numViews, numSounds;
extern B6ResourceLoadStatus b6ResourceLoadStatus;

#pragma wrapped-call (push, trampoline, FILE_LOADER_HELPERS)
extern void b6InitFiles(void);
extern boolean b6TryInitFiles(void);
extern boolean b6LoadAGIDirs(void);
#pragma wrapped-call (pop)
extern byte b6Cbm_openForSeeking(const char* fileName);
extern int8_t b6Cx16_fseek(uint8_t channel, uint32_t offset);

#pragma wrapped-call (push, trampoline, 0x0B)
extern boolean b6LoadAGIFile(int resType, AGIFilePosType* location, AGIFile *AGIData);
#pragma wrapped-call (pop)
extern boolean b6TryLoadAGIFile(int resType, AGIFilePosType* location, AGIFile *AGIData);

extern byte avisDurgan[11];

typedef boolean (*B6DecompReadByte)(void* context, byte* value);
typedef boolean (*B6DecompWriteByte)(void* context, byte value);

extern boolean version3;
extern char version3GameName[FILE_NAME_SIZE];
#pragma wrapped-call (push, trampoline, FILE_LOADER_HELPERS)
boolean b6ExpandAGIv3LZW(B6DecompReadByte readByte, void* readContext,
	unsigned int inputSize, B6DecompWriteByte writeByte, void* writeContext,
	unsigned int outputSize, boolean* noMemory);
boolean b6ExpandAGIv3Picture(B6DecompReadByte readByte, void* readContext,
	unsigned int inputSize, B6DecompWriteByte writeByte, void* writeContext,
	unsigned int outputSize);
#pragma wrapped-call (pop)


#endif  /* _AGIFILES_H_ */
