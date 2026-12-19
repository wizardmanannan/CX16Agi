PALETTE_TEST_DIR := obj/palette-test
PALETTE_TEST_BIN := $(PALETTE_TEST_DIR)/TestGamePalette
PALETTE_SOURCES := src/Tests/TestGamePalette
SIM65 := $(if $(CC65_HOME),$(CC65_HOME)/bin/)sim65

.PHONY: palette-test
palette-test: $(PALETTE_TEST_BIN)
	$(SIM65) -c -x 60000000 $<

$(PALETTE_TEST_BIN): $(PALETTE_SOURCES)/TestGamePalette.c palette-test.mk src/paletteManager.h src/general.h src/keyboard.h $(PALETTE_SOURCES)/vera.s src/gameColours.s $(wildcard src/scene*.s) src/spriteEdge.s src/x16.inc | $(PALETTE_TEST_DIR)
	$(CC) -t sim65c02 -O -c -o $@.o $<
	$(CC) -t sim65c02 -c -o $@-vera.o $(PALETTE_SOURCES)/vera.s
	$(CC) -t cx16 -c --asm-define PALETTE_TEST -o $@-palette.o src/gameColours.s
	$(CC) -t sim65c02 -o $@ $@.o $@-vera.o $@-palette.o

$(PALETTE_TEST_DIR):
	mkdir -p $@
