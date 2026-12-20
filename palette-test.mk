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

$(PALETTE_TEST_BIN): $(PALETTE_SOURCES)/TestGamePalette.c palette-test.mk src/paletteManager.h src/general.h src/keyboard.h $(PALETTE_SOURCES)/vera.s $(PALETTE_SOURCES)/ports.inc src/gameColours.s $(wildcard src/scene*.s) src/spriteEdge.s src/spriteContour.s src/x16.inc | $(PALETTE_TEST_DIR)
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

# Optional live X16 comparison. Provisioning is always explicit.
X16_ROOT := $(PALETTE_TEST_DIR)/x16
TAS_INCLUDE := $(X16_PROJECT)/projects/tool-assistance/src/core
X16EMU ?= $(X16_ROOT)/build/x16emu
X16_ROM ?= $(X16_ROOT)/rom.bin
.PHONY: palette-live palette-live-1 palette-live-3 palette-live-tools
palette-live: palette-live-1 palette-live-3
palette-live-1 palette-live-3: palette-live-%: $(PALETTE_TEST_DIR)/Live $(PROGRAM)
	$< "$(X16EMU)" "$(X16_ROM)" "$(GAMES)" $* $(if $(filter 1,$(COMPARE)),$(PALETTE_TEST_DIR)/kq$*.png)

# Compile only in the private test profile. Verify both archives and the
# capture patch before extraction. Never change the shared tool cache.
EMU_REV := 7f8db196430a8a5e8618cfeb529f5ee5bc631a7f
EMU_PATCH := $(X16_PROJECT)/third-party/x16-emulator/cx16agi-tas.patch
ROM_ARCHIVE := $(X16_TOOLS)/rom/Release.R49.ROM.Image.zip
palette-live-tools: $(X16_ROOT)/src/.prepared
	env GIT_CEILING_DIRECTORIES=$(abspath obj) cmake -S $(X16_ROOT)/src -B $(X16_ROOT)/build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCX16AGI_TAS_INCLUDE="$(abspath $(TAS_INCLUDE))" -DCX16AGI_BLAKE3_DIR="$(abspath $(X16_TOOLS))/blake3" -DENABLE_PROFILE=ON
	env GIT_CEILING_DIRECTORIES=$(abspath obj) cmake --build $(X16_ROOT)/build --target x16emu -j4

$(X16_ROOT)/src/.prepared: $(X16_ROOT)/source.tar.gz $(EMU_PATCH) $(ROM_ARCHIVE)
	printf '%s\n' 'c75f337953fd9e76804f027a554842d6e82a41543295bcdc35cd39fc835ba755  $<' '45c4fde24ccf6f9badbab8f6d30a246d750f4966243da070365b5a795825607c  $(EMU_PATCH)' '117cc1a796e56a535ab5273dc2f6f7d1036f41e4d651c40ab70a5b5fa21c28fe  $(ROM_ARCHIVE)' > $(X16_ROOT)/pins.b3
	b3sum --check $(X16_ROOT)/pins.b3
	unzip -o "$(ROM_ARCHIVE)" rom.bin -d $(X16_ROOT)
	mkdir -p $(X16_ROOT)/src
	tar -xzf $< --strip-components=1 -C $(X16_ROOT)/src
	rm -f $(addprefix $(X16_ROOT)/src/src/,snapshot.c snapshot.h tas_capture.c tas_replay.c tas_replay.h)
	patch --batch -p1 --fuzz=0 -d $(X16_ROOT)/src -i "$(abspath $(EMU_PATCH))"
	# This emulator removed the PCM loop field. Keep its snapshot byte reserved.
	sed -i 's/state.loop = loop;/state.loop = 0;/;s/loop = state.loop; //' $(X16_ROOT)/src/src/vera_pcm.c
	touch $@

$(X16_ROOT)/source.tar.gz: | $(PALETTE_TEST_DIR)
	mkdir -p $(X16_ROOT)
	curl -fL --retry 3 --remove-on-error -o $@ https://codeload.github.com/X16Community/x16-emulator/tar.gz/$(EMU_REV)

$(PALETTE_TEST_DIR)/Live: $(PALETTE_SOURCES)/Live.c $(TAS_INCLUDE)/tas-capture.h | $(PALETTE_TEST_DIR)
	$(HOSTCC) -std=c11 -Wall -Wextra -O2 -I"$(TAS_INCLUDE)" -o $@ $< -lpng
