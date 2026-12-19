HOSTCC ?= cc
PALETTE_TEST_DIR := obj/palette-test
PALETTE_TEST_BIN := $(PALETTE_TEST_DIR)/TestGamePalette

.PHONY: palette-test
palette-test: $(PALETTE_TEST_BIN)
	$(PALETTE_TEST_BIN)

$(PALETTE_TEST_BIN): src/Tests/TestGamePalette/TestGamePalette.c src/gamePalette.c src/gamePalette.h | $(PALETTE_TEST_DIR)
	$(HOSTCC) -std=c99 -Wall -Wextra -Werror -pedantic -Isrc -o $@ src/Tests/TestGamePalette/TestGamePalette.c src/gamePalette.c

$(PALETTE_TEST_DIR):
	mkdir -p $@
