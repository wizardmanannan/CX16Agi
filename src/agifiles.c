/***************************************************************************
** AGIFILES.C
**
** Routines to handle AGI file system. These functions should enable you
** to load individual LOGIC, VIEW, PIC, and SOUND files into memory. The
** data is stored in a structure of type AGIFile.
**
** (c) 1997 Lance Ewing
***************************************************************************/
//#define VERBOSE_DISPLAY_FILEOFFSETS
//#define VERBOSE_DISPLAY_MESSAGES
//#define VERBOSE_DISPLAY_OFFSETS
// Define VERBOSE in CFLAGS so the C and assembly seek entrypoints agree.
//#define VERBOSE_VIEW_LOAD_DEBUG
//#define VERBOSE_PICTURE_LOAD_DEBUG
//define VERBOSE_LOGIC_LOAD_DEBUG
#include <cbm.h>
#include <dirent.h>


#include "general.h"
#include "agifiles.h"
#include "memoryManager.h"
#include "loadingScreen.h"
#include "loadingScreen/render/vera.h"

#include "persistence/restore/game.h"

byte b6DirectoryChecksumValid;
#pragma rodata-name (push, "RODATA")
const char B6_OPEN_FLAGS[] = ",S,R";
const char B6_FILE_FLAGS[] = "rb";
const char B6_NO_FILE[] = "no file : %s.\n";
const char B6_LOG_DIR[] = "logdir";
const char B6_PIC_DIR[] = "picdir";
const char B6_VIEW_DIR[] = "viewdir";
const char B6_SND_DIR[] = "snddir";
#pragma rodata-name (pop)

byte avisDurgan[11] = { 0x41, 0x76, 0x69, 0x73, 0x20, 0x44, 0x75, 0x72, 0x67, 0x61, 0x6E };//https://www.liquisearch.com/what_is_avis_durgan


#pragma bss-name (push, "DIRECTORIES")
AGIFilePosType logdir[NO_DIRECTORY_ENTRYS];
AGIFilePosType picdir[NO_DIRECTORY_ENTRYS];
AGIFilePosType viewdir[NO_DIRECTORY_ENTRYS];
AGIFilePosType snddir[NO_DIRECTORY_ENTRYS];
#pragma bss-name (pop)

int numLogics, numPictures, numViews, numSounds;
boolean version3 = FALSE;
B6ResourceLoadStatus b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
char version3GameName[FILE_NAME_SIZE];
static unsigned int compressedResourceSize;
static byte expandedLogicBank;
static byte* expandedLogicBody;
static boolean v3LzwCompressed;
static boolean v3PictureCompressed;

/* Compile these private modules in order to retain cc65 bank placement and
 * the wrapped-call declarations of static helpers in one translation unit. */
#include "load/volume/messageDebug.h"
#include "load/volume/seek.h"
#include "load/directory/discovery.h"
#include "load/volume/read.h"
#include "load/codec/bankedDecode.h"
#include "load/volume/resourceLoad.h"
