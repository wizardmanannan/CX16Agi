PALETTE_TEST_DIR := obj/palette-test
PALETTE_TEST_BIN := $(PALETTE_TEST_DIR)/TestGamePalette
PALETTE_SOURCES := src/Tests/TestGamePalette
SIM65 := $(if $(CC65_HOME),$(CC65_HOME)/bin/)sim65

.PHONY: palette-test
palette-test: $(PALETTE_TEST_BIN)
	$(SIM65) -c -x 450000000 $<
ifneq ($(AGILE_IMAGES),)
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ1 255 "$(AGILE_IMAGES)/kings_quest_1.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ2 255 "$(AGILE_IMAGES)/kings_quest_2.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ3 255 "$(AGILE_IMAGES)/kings_quest_3.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ4 255 "$(AGILE_IMAGES)/kings_quest_4.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< SQ1 255 "$(AGILE_IMAGES)/space_quest_1.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< SQ2 255 "$(AGILE_IMAGES)/space_quest_2.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< PQ 255 "$(AGILE_IMAGES)/police_quest.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< BC 255 "$(AGILE_IMAGES)/black_cauldron.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< GR 255 "$(AGILE_IMAGES)/gold_rush.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< MH1 255 "$(AGILE_IMAGES)/manhunter_new_york.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< MH2 255 "$(AGILE_IMAGES)/manhunter_san_francisco.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< DD 255 "$(AGILE_IMAGES)/donald_ducks_playground.png" --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< MG 255 "$(AGILE_IMAGES)/mixed_up_mother_goose.png" --check
endif
ifneq ($(LSL_IMAGE),)
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< LSL1 255 "$(LSL_IMAGE)" --check
endif
ifeq ($(REPLAY),1)
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ1 12 docs/images/KingsQuest1Montage.gif --check
	$(PALETTE_TEST_DIR)/Replay $(SIM65) $< KQ3 45 docs/images/KingsQuestIIIIntroWith3dEffect.gif --check
endif

$(PALETTE_TEST_BIN): $(PALETTE_SOURCES)/TestGamePalette.c palette-test.mk src/paletteManager.h src/general.h src/keyboard.h $(PALETTE_SOURCES)/vera.s $(PALETTE_SOURCES)/ports.inc src/gameColours.s $(wildcard src/scene*.s) src/spriteEdge.s src/x16.inc | $(PALETTE_TEST_DIR)
	$(CC) -t sim65c02 -O -c -o $@.o $<
	$(CC) -t sim65c02 -c -o $@-vera.o $(PALETTE_SOURCES)/vera.s
	$(CC) -t cx16 -c --asm-define PALETTE_TEST -o $@-palette.o src/gameColours.s
	$(CC) -t sim65c02 -o $@ $@.o $@-vera.o $@-palette.o

# Optional Linux host adapter for GIF recordings and PNG captures.
$(PALETTE_TEST_DIR)/Replay: $(PALETTE_SOURCES)/Replay.c | $(PALETTE_TEST_DIR)
	$(HOSTCC) -std=c11 -O2 -Wall -Wextra -o $@ $< -lgif -lpng

HOSTCC ?= cc
ifneq ($(strip $(AGILE_IMAGES) $(LSL_IMAGE) $(filter 1,$(REPLAY))),)
palette-test: $(PALETTE_TEST_DIR)/Replay
endif

$(PALETTE_TEST_DIR):
	mkdir -p $@
