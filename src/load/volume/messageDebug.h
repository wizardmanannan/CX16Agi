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
