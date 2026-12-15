/***************************************************************************
** words.c
**
** These functions are used to load the WORDS.TOK file. The words are
** stored in a sorted list along with their synonyms numbers. This allows
** us to use a binary search when we need to determine a words synonym
** number.
**
** (c) 1997 Lance Ewing - Initial code (27 Aug 97)
***************************************************************************/

#include <stdio.h>

#include "general.h"
#include "words.h"
#include "loadingScreen/render/vera.h"

#define WORDS_TEXT_START_SIZE 4500
#define WORD_RECORD_READ_ERROR 0xFE
#define WORD_RECORD_INVALID 0xFF

//#define VERBOSE_CALC_WORDS
//#define VERBOSE_LETTERS
//#define VERBOSE_WORDS
//#define VERBOSE_COMPARE_WITH_WORD_NUMBER

//Requires lowercase asscii
extern int b12FindSynonymNumSearch(char* userWord);

//#define TEST_SYN

#pragma rodata-name (push, "BANKRAM12")
const char B12_WORDS_FILE[] = "words.tok";
const char B12_CANNOT_FIND_FILE[] = "Cannot find file : WORDS.TOK\n";
#pragma rodata-name (pop)

#pragma bss-name (push, "BANKRAM12")
char wordsTextStart[WORDS_TEXT_START_SIZE];
int numWords, numSynonyms;  /* Big difference between the two */
byte wordBank;
char* wordsData;
byte wordsDataBank;
char** wordPointers; //This will be used to store pointers to all of the words, in the same order as the words metadata
byte wordsPointersBank;
word* synonymsList;
byte synonymsListBank;

#pragma bss-name (pop)

#pragma code-name (push, "BANKRAM12")

static void b12FailWords(B6ResourceLoadStatus status)
{
	b12DiscardWords();
	b6ResourceLoadStatus = status;
	b6VeraShowResourceFailure((byte)status);
	while (!b6VeraPollResourceFailureQuit()) {}
	exit(1);
}

/* wordStream.s copies the four adjacent addresses to ptr1 through ptr4. */
extern void *wordText, *wordKeys, *wordAddresses, *wordSynonyms;
extern byte wordTextBank, wordKeysBank, wordAddressesBank, wordSynonymsBank;
extern unsigned int wordSlotsLeft, wordBytesLeft, wordHighSynonym;
typedef char word_record_limit_must_match_asm[MAX_WORD_SIZE == 41 ? 1 : -1];
#if LARGE_SIZE + 4 * (WORDS_TEXT_START_SIZE / 3) > 0x4000 || SPRITES_DATA_START > 0x10000UL || SPRITES_DATA_END < 0x13fffUL
#error WORDS.TOK staging must fit in unused sprite VRAM
#endif
#pragma wrapped-call (push, trampoline, SOUND_BANK)
extern byte __fastcall__ b12ScanWords(byte copy);
#pragma wrapped-call (pop)

static boolean b12WordReadFailure(byte result)
{
	b6ResourceLoadStatus = result == WORD_RECORD_READ_ERROR ?
		B6_RESOURCE_LOAD_READ_ERROR : B6_RESOURCE_LOAD_INVALID_RESOURCE;
	return FALSE;
}

#ifdef TEST_SYN //Designed for King's Quest 1
void b12TestSyn()
{
    char* testBuffer;
    byte testBufferBank;
    char test1[5] = { 0x67, 0x69, 0x72, 0x6C, 0x0 }; //girl 
    char test2[5] = { 0x73, 0x70, 0x0 }; //sp
    char test3[6] = { 0x67, 0x69, 0x72, 0x6C, 0x70, 0x0 }; //girlp Note: should fail
    char test4[2] = { 0x61, 0x0 }; //a
    char test5[4] = { 0x6C, 0x6D, 0x6E, 0x0 }; //lmn Note: should fail
    char test6[3] = { 0x61, 0x6E, 0x0 }; //an
    char test7[5] = { 0x79, 0x6f, 0x75, 0x72, 0x0 }; //your
    char test8[6] = { 0x79, 0x6f, 0x75, 0x72, 0x72, 0x0 }; //yourr Note: should fail
    char test9[2] = { 0x80, 0x0 }; //z Note: should fail
    char test10[3] = { 0x79, 0x79, 0x0 }; //yy Note: should fail
    char test11[4] = { 0x79, 0x75, 0x61, 0x0 }; //yoa Note: should fail
    char test12[2] = { 0x60, 0x0 }; // ` Note: should fail
    char test13[5] = { 0x6C, 0x6F, 0x6F, 0x6B, 0x0 };
    char test14[9] = { 0x6C, 0x6F, 0x6F, 0x6B, 0x20, 0x66, 0x6F, 0x72, 0x0 }; //Look for 
    char test15[12] = { 0x6C, 0x6F, 0x6F, 0x6B, 0x20, 0x61, 0x72, 0x6F, 0x75, 0x6E, 0x64, 0x0 }; //Look around

    if (b12FindSynonymNumSearch(test1) != 178)
    {
        printf("fail test 1\n");
    }
    if (b12FindSynonymNumSearch(test2) != 226)
    {
        printf("fail test 2\n");
    }
    if (b12FindSynonymNumSearch(test3) != -1)
    {
        printf("fail test 3\n");
    }
    if (b12FindSynonymNumSearch(test4) != 0)
    {
        printf("fail test 4\n");
    }
    if (b12FindSynonymNumSearch(test5) != -1)
    {
        printf("fail test 5\n");
    }
    if (b12FindSynonymNumSearch(test6) != 0)
    {
        printf("fail test 6\n");
    }
    if (b12FindSynonymNumSearch(test7) != 0)
    {
        printf("fail test 7\n");
    }
    if (b12FindSynonymNumSearch(test8) != -1)
    {
        printf("fail test 8\n");
    }
    if (b12FindSynonymNumSearch(test9) != -1)
    {
        printf("fail test 9\n");
    }
    if (b12FindSynonymNumSearch(test10) != -1)
    {
        printf("fail test 10\n");
    }
    if (b12FindSynonymNumSearch(test11) != -1)
    {
        printf("fail test 11\n");
    }
    if (b12FindSynonymNumSearch(test12) != -1)
    {
        printf("fail test 12\n");
    }
    if (b12FindSynonymNumSearch(test13) != 2)
    {
        printf("fail test 13\n");
    }
    if (b12FindSynonymNumSearch(test14) != 2)
    {
        printf("fail test 14\n");
    }
    if (b12FindSynonymNumSearch(test15) != 2)
    {
        printf("fail test 15\n");
    }

    testBuffer = (char*) b10TryBankedAlloc(strlen(test1) + 1, &testBufferBank);
    if (!testBuffer)
    {
        printf("fail test wrapper allocation\n");
        return;
    }
    strcpyBanked(testBuffer, test1, testBufferBank);

    if (b12FindSynonymNum(testBuffer, testBufferBank) != 178)
    {
        printf("fail test wrapper test\n");
    }

    b10BankedDealloc((byte*)testBuffer, testBufferBank);

    asm("stp");
}
#endif
#pragma code-name (pop)

#pragma code-name (push, "BANKRAM12")

void b12LoadWords()
{
    int measuredWordCount = 0, measuredMaximumSynonym = 0;
    byte status;
    unsigned int measuredTextLength = 0;
    char* newWordsData;
    char** newWordPointers;
    word* newSynonymsList;
    byte newWordsDataBank, newWordPointersBank, newSynonymsListBank;
    boolean valid;

    b12DiscardWords();
    b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;
    if (!b6Cbm_openForSeeking(B12_WORDS_FILE))
    {
        printf(B12_CANNOT_FIND_FILE);
        b12FailWords(B6_RESOURCE_LOAD_MISSING_RESOURCE);
        return;
    }
    wordSlotsLeft = WORDS_TEXT_START_SIZE / 3;
    wordBytesLeft = LARGE_SIZE;
    status = b12ScanWords(FALSE);
    valid = status ? b12WordReadFailure(status) : TRUE;
    measuredWordCount = WORDS_TEXT_START_SIZE / 3 - wordSlotsLeft;
    measuredTextLength = LARGE_SIZE - wordBytesLeft;
    measuredMaximumSynonym = wordHighSynonym;
    cbm_close(SEQUENTIAL_LFN);
    if (!valid)
    {
        b12FailWords(b6ResourceLoadStatus);
        return;
    }
    if (!measuredWordCount) return;

    newWordsData = (char*)b10TryBankedAlloc(measuredTextLength, &newWordsDataBank);
    if (!newWordsData) goto noMemory;
    newWordPointers = (char**)b10TryBankedAlloc(measuredWordCount * sizeof(char*), &newWordPointersBank);
    if (!newWordPointers) goto freeText;
    newSynonymsList = (word*)b10TryBankedAlloc(measuredWordCount * sizeof(word), &newSynonymsListBank);
    if (!newSynonymsList) goto freePointers;
    wordText = newWordsData;
    wordTextBank = newWordsDataBank;
    wordKeys = wordsTextStart;
    wordKeysBank = WORD_BANK;
    wordAddresses = newWordPointers;
    wordAddressesBank = newWordPointersBank;
    wordSynonyms = newSynonymsList;
    wordSynonymsBank = newSynonymsListBank;
    wordSlotsLeft = measuredWordCount;
    wordBytesLeft = measuredTextLength;
    valid = !b12ScanWords(TRUE) && !wordBytesLeft;
    if (!valid)
    {
        if (b6ResourceLoadStatus == B6_RESOURCE_LOAD_OK)
            b6ResourceLoadStatus = B6_RESOURCE_LOAD_INVALID_RESOURCE;
        b10BankedDealloc((byte*)newSynonymsList, newSynonymsListBank);
        goto freePointers;
    }
    wordsData = newWordsData;
    wordsDataBank = newWordsDataBank;
    wordPointers = newWordPointers;
    wordsPointersBank = newWordPointersBank;
    synonymsList = newSynonymsList;
    synonymsListBank = newSynonymsListBank;
    numWords = measuredWordCount;
    numSynonyms = measuredMaximumSynonym;
    b6ResourceLoadStatus = B6_RESOURCE_LOAD_OK;

#ifdef TEST_SYN
    b12TestSyn();
#endif
    return;

freePointers:
    b10BankedDealloc((byte*)newWordPointers, newWordPointersBank);
freeText:
    b10BankedDealloc((byte*)newWordsData, newWordsDataBank);
noMemory:
    b12FailWords(b6ResourceLoadStatus == B6_RESOURCE_LOAD_OK ?
        B6_RESOURCE_LOAD_NO_MEMORY : b6ResourceLoadStatus);
}

/***************************************************************************
** discardWords
**
** Purpose: To deallocate all memory associated with the words array.
***************************************************************************/
void b12DiscardWords()
{
    if (wordsData) b10BankedDealloc((byte*)wordsData, wordsDataBank);
    if (wordPointers) b10BankedDealloc((byte*)wordPointers, wordsPointersBank);
    if (synonymsList) b10BankedDealloc((byte*)synonymsList, synonymsListBank);
    wordsData = NULL;
    wordPointers = NULL;
    synonymsList = NULL;
    wordsDataBank = 0;
    wordsPointersBank = 0;
    synonymsListBank = 0;
    numWords = 0;
    numSynonyms = 0;
}

#define USER_WORD_BUFFER ((char*) GOLDEN_RAM_WORK_AREA)
#define WORD_TO_COMPARE_BUFFER GOLDEN_RAM_WORK_AREA + MAX_WORD_SIZE

signed char b12CompareWithWordNumber(int wordNum, char* toCompare, int* synNum) //Performs a comparison between a word at a word number and a char string. This is called by _b12FindSynonymNumSearch in assembly which after completing its binary search on the first three letters calls this to know if it has found the right match. Returns the synNum through output param
{
    char* wordPointer;
    char* wordToCompareBuffer = (char*) WORD_TO_COMPARE_BUFFER;
    int compareResult;
    word synonymNumber;

#ifdef VERBOSE_COMPARE_WITH_WORD_NUMBER
    printf("copying pointer to %p from %p on bank %p\n", (byte*)&wordPointer,(byte*)wordPointers + wordNum * 2, wordsPointersBank);
#endif // DEBUG
    
    memCpyBanked((byte*)&wordPointer,wordPointers + wordNum, wordsPointersBank, sizeof(char*));

#ifdef VERBOSE_COMPARE_WITH_WORD_NUMBER
    printf("copying word to %p from %p on bank %p\n", wordToCompareBuffer, wordPointer, wordsDataBank);
#endif // DEBUG
    
    strcpyBanked(wordToCompareBuffer, wordPointer, wordsDataBank);
  
#ifdef VERBOSE_COMPARE_WITH_WORD_NUMBER
    printf("copying syn to %p from %p on bank %p\n", synNum, synonymsList, synonymsListBank);
#endif // DEBUG
    memCpyBanked((byte*)&synonymNumber, (byte*)(synonymsList + wordNum), synonymsListBank, sizeof(word));
    *synNum = synonymNumber;
#ifdef VERBOSE_COMPARE_WITH_WORD_NUMBER
    printf("the syn is %d\n", *synNum);
#endif
#ifdef VERBOSE_COMPARE_WITH_WORD_NUMBER
    printf("comparing %s with %s and the result is %d\n", toCompare, wordToCompareBuffer, strcmp(toCompare, wordToCompareBuffer));
    printf("comparing %p with %p and the result is %d\n", toCompare, wordToCompareBuffer, strcmp(toCompare, wordToCompareBuffer));
#endif
    compareResult = strcmp(toCompare, wordToCompareBuffer);

    if (compareResult)
    {
        if (compareResult > 0)
        {
            return 1;
        }
        return - 1;
    }
    return 0;
}

/***************************************************************************
** findSynonymNum
**
** Purpose: Returns the synonym number for the given word if it is
** contained in WORDS.TOK, otherwise it returns -1. This function performs
** a binary search to locate the correct word entry. Some games would have
** a search depth of about 10 or 11 (1000+ words).
***************************************************************************/
int b12FindSynonymNum(char* userWord, byte userWordBank)
{
    memCpyBanked((byte*)USER_WORD_BUFFER, (byte*)userWord, userWordBank, MAX_WORD_SIZE);
    
   return b12FindSynonymNumSearch(USER_WORD_BUFFER);
}

#pragma code-name (pop)
