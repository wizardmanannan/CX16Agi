PALETTE_TEST_DIR := obj/palette-test
PALETTE_TEST_BIN := $(PALETTE_TEST_DIR)/TestGamePalette
PALETTE_SOURCES := src/Tests/TestGamePalette
SIM65 := $(if $(CC65_HOME),$(CC65_HOME)/bin/)sim65

.PHONY: palette-test
palette-test: $(PALETTE_TEST_BIN)
	$(SIM65) -c -x 110000000 $<
ifeq ($(REPLAY),1)
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ1 12 docs/images/KingsQuest1Montage.gif --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ3 45 docs/images/KingsQuestIIIIntroWith3dEffect.gif --check
endif

$(PALETTE_TEST_BIN): $(PALETTE_SOURCES)/TestGamePalette.c palette-test.mk src/paletteManager.h src/general.h src/keyboard.h $(PALETTE_SOURCES)/vera.s $(PALETTE_SOURCES)/ports.inc src/gameColours.s $(wildcard src/scene*.s) src/spriteEdge.s src/x16.inc | $(PALETTE_TEST_DIR)
	$(CC) -t sim65c02 -O -c -o $@.o $<
	$(CC) -t sim65c02 -c -o $@-vera.o $(PALETTE_SOURCES)/vera.s
	$(CC) -t cx16 -c --asm-define PALETTE_TEST -o $@-palette.o src/gameColours.s
	$(CC) -t sim65c02 -o $@ $@.o $@-vera.o $@-palette.o

# Optional Linux host adapter for the two recorded gameplay samples.
$(PALETTE_TEST_DIR)/Replay: $(PALETTE_SOURCES)/Replay.c | $(PALETTE_TEST_DIR)
	$(HOSTCC) -std=c11 -O2 -Wall -Wextra -o $@ $< -lgif

HOSTCC ?= cc
ifeq ($(REPLAY),1)
palette-test: $(PALETTE_TEST_DIR)/Replay
endif

$(PALETTE_TEST_DIR):
	mkdir -p $@
