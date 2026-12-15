###############################################################################
### Generic Makefile for cc65 projects - full version with abstract options ###
### V1.3.0(w) 2010 - 2013 Oliver Schmidt & Patryk "Silver Dream !" ?ogiewa  ###
###############################################################################

###############################################################################
### In order to override defaults - values can be assigned to the variables ###
###############################################################################

# Space or comma separated list of cc65 supported target platforms to build for.
# Default: c64 (lowercase!)
TARGETS := cx16

# Name of the final, single-file executable.
# Default: name of the current dir with target name appended
PROGRAM := agi

# Path(s) to additional libraries required for linking the program
# Use only if you don't want to place copies of the libraries in SRCDIR
# Default: none
LIBS    :=

# Custom linker configuration file
# Use only if you don't want to place it in SRCDIR
# Default: none
CONFIG  :=

# Additional C compiler flags and options.
# Default: none
# Preserve the renderer's legacy workaround while allowing normal cc65
# stack and store optimizations in the persistence module.
LEGACY_OPT_FLAGS = -Wc --disable-opt,OptPush1 -Wc --disable-opt,OptPush2 -Wc --disable-opt,OptPushPop1 -Wc --disable-opt,OptStore1 -Wc --disable-opt,OptStore2 -Wc --disable-opt,OptStore3 -Wc --disable-opt,OptStore4 -Wc --disable-opt,OptStore5 $(STACK_OPS_CFLAGS) -Wc --disable-opt,OptStackPtrOps -Wc --disable-opt,OptGotoSPAdj -Wc --disable-opt,OptUnusedStores -Wc --disable-opt,OptStoreLoad
CFLAGS  = -O $(LEGACY_OPT_FLAGS)

# Additional assembler flags and options.
# Default: none
ASFLAGS =

# Additional linker flags and options.
# Default: none
LDFLAGS =

# Path to the directory containing C and ASM sources.
# Default: src
SRCDIR :=

# Path to the directory where object files are to be stored (inside respective target subdirectories).
# Default: obj
OBJDIR :=

# Command used to run the emulator.
# Default: depending on target platform. For default (c64) target: x64 -kernal kernal -VICIIdsize -autoload
EMUCMD :=

# Optional commands used before starting the emulation process, and after finishing it.
# Default: none
# Examples
#PREEMUCMD := osascript -e "tell application \"System Events\" to set isRunning to (name of processes) contains \"X11.bin\"" -e "if isRunning is true then tell application \"X11\" to activate"
#PREEMUCMD := osascript -e "tell application \"X11\" to activate"
#POSTEMUCMD := osascript -e "tell application \"System Events\" to tell process \"X11\" to set visible to false"
#POSTEMUCMD := osascript -e "tell application \"Terminal\" to activate"
PREEMUCMD :=
POSTEMUCMD :=

# On Windows machines VICE emulators may not be available in the PATH by default.
# In such case, please set the variable below to point to directory containing
# VICE emulators. 
#VICE_HOME := "C:\Program Files\WinVICE-2.2-x86\"
VICE_HOME :=

# Options state file name. You should not need to change this, but for those
# rare cases when you feel you really need to name it differently - here you are
STATEFILE := Makefile.options

###################################################################################
####  DO NOT EDIT BELOW THIS LINE, UNLESS YOU REALLY KNOW WHAT YOU ARE DOING!  ####
###################################################################################

###################################################################################
### Mapping abstract options to the actual compiler, assembler and linker flags ###
### Predefined compiler, assembler and linker flags, used with abstract options ###
### valid for 2.14.x. Consult the documentation of your cc65 version before use ###
###################################################################################

# Compiler flags used to tell the compiler to optimise for SPEED
define _optspeed_
  CFLAGS += -Oris
endef

# Compiler flags used to tell the compiler to optimise for SIZE
define _optsize_
  CFLAGS += -Or
endef

# Compiler and assembler flags for generating listings
define _listing_
  CFLAGS += --listing $$(@:.o=.lst)
  ASFLAGS += --listing $$(@:.o=.lst)
  REMOVES += $(addsuffix .lst,$(basename $(OBJECTS)))
endef

# Linker flags for generating map file
define _mapfile_
  LDFLAGS += --mapfile $$@.map
  REMOVES += $(PROGRAM).map
endef

# Linker flags for generating VICE label file
define _labelfile_
  LDFLAGS += -Ln $$@.lbl
  REMOVES += $(PROGRAM).lbl
endef

# Linker flags for generating a debug file
define _debugfile_
  LDFLAGS += -Wl --dbgfile,$$@.dbg
  REMOVES += $(PROGRAM).dbg
endef

###############################################################################
###  Defaults to be used if nothing defined in the editable sections above  ###
###############################################################################

# Presume the C64 target like the cl65 compile & link utility does.
# Set TARGETS to override.
ifeq ($(TARGETS),)
  TARGETS := c64
endif

# Presume we're in a project directory so name the program like the current
# directory. Set PROGRAM to override.
ifeq ($(PROGRAM),)
  PROGRAM := $(notdir $(CURDIR))
endif

# Presume the C and asm source files to be located in the subdirectory 'src'.
# Set SRCDIR to override.
ifeq ($(SRCDIR),)
  SRCDIR := src
endif

# Presume the object and dependency files to be located in the subdirectory
# 'obj' (which will be created). Set OBJDIR to override.
ifeq ($(OBJDIR),)
  OBJDIR := obj
endif
TARGETOBJDIR := $(OBJDIR)/$(TARGETS)

# On Windows it is mandatory to have CC65_HOME set. So do not unnecessarily
# rely on cl65 being added to the PATH in this scenario.
ifdef CC65_HOME
  CC := $(CC65_HOME)/bin/cl65
else
  CC := cl65
endif

# Keep the legacy optimization disabled when the compiler exposes it.
CC65_COMPILER := $(if $(CC65_HOME),$(CC65_HOME)/bin/)cc65
ifneq ($(filter OptStackOps,$(shell "$(CC65_COMPILER)" --list-opt-steps)),)
  STACK_OPS_CFLAGS := -Wc --disable-opt,OptStackOps
endif

# Default emulator commands and options for particular targets.
# Set EMUCMD to override.
c64_EMUCMD := $(VICE_HOME)x64 -kernal kernal -VICIIdsize -autoload
c128_EMUCMD := $(VICE_HOME)x128 -kernal kernal -VICIIdsize -autoload
vic20_EMUCMD := $(VICE_HOME)xvic -kernal kernal -VICdsize -autoload
pet_EMUCMD := $(VICE_HOME)xpet -Crtcdsize -autoload
plus4_EMUCMD := $(VICE_HOME)xplus4 -TEDdsize -autoload
# So far there is no x16 emulator in VICE (why??) so we have to use xplus4 with -memsize option
c16_EMUCMD := echo Yes #$(VICE_HOME)xplus4 -ramsize 16 -TEDdsize -autoload
cbm510_EMUCMD := $(VICE_HOME)xcbm2 -model 510 -VICIIdsize -autoload
cbm610_EMUCMD := $(VICE_HOME)xcbm2 -model 610 -Crtcdsize -autoload
atari_EMUCMD := atari800 -windowed -xl -pal -nopatchall -run

ifeq ($(EMUCMD),)
  EMUCMD = $($(CC65TARGET)_EMUCMD)
endif

###############################################################################
### The magic begins                                                        ###
###############################################################################

# The "Native Win32" GNU Make contains quite some workarounds to get along with
# cmd.exe as shell. However it does not provide means to determine that it does
# actually activate those workarounds. Especially $(SHELL) does NOT contain the
# value 'cmd.exe'. So the usual way to determine if cmd.exe is being used is to
# execute the command 'echo' without any parameters. Only cmd.exe will return a
# non-empty string - saying 'ECHO is on/off'.
#
# Many "Native Win32" programs accept '/' as directory delimiter just fine. How-
# ever the internal commands of cmd.exe generally require '\' to be used.
#
# cmd.exe has an internal command 'mkdir' that doesn't understand nor require a
# '-p' to create parent directories as needed.
#
# cmd.exe has an internal command 'del' that reports a syntax error if executed
# without any file so make sure to call it only if there's an actual argument.
ifeq ($(shell echo),)
  MKDIR = mkdir -p $1
  RMDIR = rmdir $1
  RMFILES = $(RM) $1
else
  MKDIR = mkdir $(subst /,\,$1)
  RMDIR = rmdir $(subst /,\,$1)
  RMFILES = $(if $1,del /f $(subst /,\,$1))
endif
COMMA := ,
SPACE := $(N/A) $(N/A)
define NEWLINE


endef
# Note: Do not remove any of the two empty lines above !

TARGETLIST := $(subst $(COMMA),$(SPACE),$(TARGETS))

ifeq ($(words $(TARGETLIST)),1)

# Set PROGRAM to something like 'myprog.c64'.
override PROGRAM := $(PROGRAM).$(TARGETLIST)

# Set SOURCES to something like 'src/foo.c src/bar.s'.
# Use of assembler files with names ending differently than .s is deprecated!
SOURCES := $(wildcard $(SRCDIR)/*.c)
SOURCES += $(wildcard $(SRCDIR)/*.C)
SOURCES += $(SRCDIR)/main.s $(SRCDIR)/bankedCopy.s
SOURCES += $(wildcard $(SRCDIR)/*.a65)
SOURCES += $(addprefix $(SRCDIR)/load/volume/,stagedRead.s name.s seek.s)
SOURCES += $(addprefix $(SRCDIR)/load/codec/,decodeCallback.s logicMessageDecode.s pictureDecode.s)
SOURCES += $(addprefix $(SRCDIR)/load/codec/lzw/,BitReader.s Decode.s Workspace.s)
SOURCES += $(SRCDIR)/load/directory/chunks.s
SOURCES += $(addprefix $(SRCDIR)/load/words/,wordStream.s wordRecord.s)
SOURCES += $(SRCDIR)/persistence/format/binaryIo.s
SOURCES += $(SRCDIR)/persistence/snapshot/bankedState.s
SOURCES += $(SRCDIR)/persistence/module.c
$(TARGETOBJDIR)/module.o: private LEGACY_OPT_FLAGS :=
SOURCES += $(SRCDIR)/viewRle.s $(SRCDIR)/bankAlloc.s

# Add to SOURCES something like 'src/c64/me.c src/c64/too.s'.
# Use of assembler files with names ending differently than .s is deprecated!
SOURCES += $(wildcard $(SRCDIR)/$(TARGETLIST)/*.c)
SOURCES += $(SRCDIR)/main.s
SOURCES += $(wildcard $(SRCDIR)/$(TARGETLIST)/*.a65)

# Set OBJECTS to something like 'obj/c64/foo.o obj/c64/bar.o'.
OBJECTS := $(addsuffix .o,$(basename $(addprefix $(TARGETOBJDIR)/,$(notdir $(SOURCES)))))

# The loader keeps its rendering and banked assets in separate objects.
OBJECTS += $(TARGETOBJDIR)/loadingScreenVera.o $(TARGETOBJDIR)/loadingScreenAssets.o $(TARGETOBJDIR)/loadingScreenFailure.o

# Set DEPENDS to something like 'obj/c64/foo.d obj/c64/bar.d'.
DEPENDS := $(OBJECTS:.o=.d)

# Add to LIBS something like 'src/foo.lib src/c64/bar.lib'.
LIBS += $(wildcard $(SRCDIR)/*.lib)
LIBS += $(wildcard $(SRCDIR)/$(TARGETLIST)/*.lib)

# Add to CONFIG something like 'src/c64/bar.cfg src/foo.cfg'.
CONFIG += $(wildcard $(SRCDIR)/$(TARGETLIST)/*.cfg)
CONFIG += $(wildcard $(SRCDIR)/*.cfg)

# Select CONFIG file to use. Target specific configs have higher priority.
ifneq ($(word 2,$(CONFIG)),)
  CONFIG := $(firstword $(CONFIG))
  $(info Using config file $(CONFIG) for linking)
endif

.SUFFIXES:
.PHONY: all test clean zap love

all: $(PROGRAM)

# Allow cc65 to fold pushes only where it reduced the linked image.
PUSH1_OBJECTS := $(addprefix $(TARGETOBJDIR)/,view.o sound.o commands.o helpers.o parser.o \
  agifiles.o picture.o textLayer.o logic.o object.o dependencyResolver.o words.o menu.o memoryManager.o)
ifneq ($(origin CFLAGS),command line)
$(PUSH1_OBJECTS): private OMIT_PUSH1_GUARD := -Wc --disable-opt,OptPush1
endif
$(PUSH1_OBJECTS): makefile

$(TARGETOBJDIR)/module.o: makefile

-include $(DEPENDS)
-include $(STATEFILE)

# If OPTIONS are given on the command line then save them to STATEFILE
# if (and only if) they have actually changed. But if OPTIONS are not
# given on the command line then load them from STATEFILE. Have object
# files depend on STATEFILE only if it actually exists.
ifeq ($(origin OPTIONS),command line)
  ifneq ($(OPTIONS),$(_OPTIONS_))
    ifeq ($(OPTIONS),)
      $(info Removing OPTIONS)
      $(shell $(RM) $(STATEFILE))
      $(eval $(STATEFILE):)
    else
      $(info Saving OPTIONS=$(OPTIONS))
      $(shell echo _OPTIONS_=$(OPTIONS) > $(STATEFILE))
    endif
    $(eval $(OBJECTS): $(STATEFILE))
  endif
else
  ifeq ($(origin _OPTIONS_),file)
    $(info Using saved OPTIONS=$(_OPTIONS_))
    OPTIONS = $(_OPTIONS_)
    $(eval $(OBJECTS): $(STATEFILE))
  endif
endif

# Transform the abstract OPTIONS to the actual cc65 options.
$(foreach o,$(subst $(COMMA),$(SPACE),$(OPTIONS)),$(eval $(_$o_)))

# Strip potential variant suffix from the actual cc65 target.
CC65TARGET := $(firstword $(subst .,$(SPACE),$(TARGETLIST)))

# The remaining targets.
$(TARGETOBJDIR):
	$(call MKDIR,$@)

# Changing release options must invalidate the objects as well as the link.
ifdef RELEASE_OBJECTS
.PHONY: check-release-options
$(OBJECTS): $(TARGETOBJDIR)/release.options
$(TARGETOBJDIR)/release.options: check-release-options | $(TARGETOBJDIR)
	@set -e; { $(CC) --version 2>&1; printf '%s\n' '$(CC)' '$(CFLAGS)' '$(ASFLAGS)'; } > "$@.tmp"; \
	if cmp -s "$@.tmp" "$@"; then rm -f "$@.tmp"; else mv "$@.tmp" "$@"; fi
endif

vpath %.c $(SRCDIR)/$(TARGETLIST) $(SRCDIR) $(SRCDIR)/persistence

$(TARGETOBJDIR)/%.o: %.c | $(TARGETOBJDIR)
	$(CC) -t $(CC65TARGET) -c --create-dep $(@:.o=.d) $(subst $(OMIT_PUSH1_GUARD),,$(CFLAGS)) -I $(SRCDIR) -o $@ $<

$(TARGETOBJDIR)/loadingScreenVera.o: $(SRCDIR)/loadingScreen/render/vera.s | $(TARGETOBJDIR)
	$(CC) -t $(CC65TARGET) -c --create-dep $(@:.o=.d) --asm-include-dir $(SRCDIR) $(ASFLAGS) -o $@ $<

$(TARGETOBJDIR)/loadingScreenFailure.o: $(SRCDIR)/loadingScreen/render/failure/build.s | $(TARGETOBJDIR)
	$(CC) -t $(CC65TARGET) -c --create-dep $(@:.o=.d) --asm-include-dir $(SRCDIR) $(ASFLAGS) -o $@ $<

$(TARGETOBJDIR)/loadingScreenAssets.o: $(SRCDIR)/loadingScreen/assets.s | $(TARGETOBJDIR)
	$(CC) -t $(CC65TARGET) -c --create-dep $(@:.o=.d) $(ASFLAGS) -o $@ $<

vpath %.s $(SRCDIR)/$(TARGETLIST) $(SRCDIR) $(SRCDIR)/load/volume $(SRCDIR)/load/words $(SRCDIR)/load/codec $(SRCDIR)/load/codec/lzw $(SRCDIR)/load/directory $(SRCDIR)/persistence/format $(SRCDIR)/persistence/snapshot

$(TARGETOBJDIR)/%.o: %.s | $(TARGETOBJDIR)
	$(CC) -t $(CC65TARGET) -c --create-dep $(@:.o=.d) --asm-include-dir $(SRCDIR) $(ASFLAGS) -o $@ $<

vpath %.asm $(SRCDIR)/$(TARGETLIST) $(SRCDIR)

$(TARGETOBJDIR)/%.o: %.asm | $(TARGETOBJDIR)
	$(CC) -t $(CC65TARGET) -c --create-dep $(@:.o=.d) $(ASFLAGS) -o $@ $<

vpath %.a65 $(SRCDIR)/$(TARGETLIST) $(SRCDIR)

$(TARGETOBJDIR)/%.o: %.a65 | $(TARGETOBJDIR)
	$(CC) -O -t $(CC65TARGET) -c --create-dep $(@:.o=.d) $(ASFLAGS) -o $@ $<

$(PROGRAM): $(CONFIG) $(OBJECTS) $(LIBS) cx16-bank.cfg
	$(CC) -t $(CC65TARGET) $(LDFLAGS)  -o $@ $(patsubst %.cfg,-C %.cfg,$^) --mapfile "$@.map"

test: $(PROGRAM)
	$(PREEMUCMD)
	$(EMUCMD) $<
	$(POSTEMUCMD)

clean:
	$(call RMFILES,$(OBJECTS))
	$(call RMFILES,$(DEPENDS))
	$(call RMFILES,$(REMOVES))
	$(call RMFILES,$(PROGRAM) $(PROGRAM).map)

else # $(words $(TARGETLIST)),1

all test clean:
	$(foreach t,$(TARGETLIST),$(MAKE) TARGETS=$t $@$(NEWLINE))

endif # $(words $(TARGETLIST)),1

OBJDIRLIST := $(wildcard $(OBJDIR)/*)

zap:
	$(foreach o,$(OBJDIRLIST),-$(call RMFILES,$o/*.o $o/*.d $o/*.lst)$(NEWLINE))
	$(foreach o,$(OBJDIRLIST),-$(call RMDIR,$o)$(NEWLINE))
	-$(call RMDIR,$(OBJDIR))
	-$(call RMFILES,$(basename $(PROGRAM)).* $(STATEFILE))

love:
	@echo "Not war, eh?"

# Release artifacts and the verified runtime bundle.
RELEASE_BUILD_DIR ?= obj/cx16/release-build
RELEASE_BUNDLE ?= obj/cx16/release
RELEASE_BANKS = 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F 10 11 12
RELEASE_CONFIG ?= cx16-bank.cfg
RELEASE_MAP ?= $(RELEASE_BUILD_DIR)/agi.cx16.map
RELEASE_MANIFEST = awk -v banks='$(RELEASE_BANKS)' -f tools/release-manifest.awk "$(RELEASE_CONFIG)" "$(RELEASE_MAP)"

.PHONY: release-build release-bundle package-release-bundle verify-release-bundle
# Relink all sidecars together while reusing the compiled objects.
release-build:
	$(MAKE) -W cx16-bank.cfg all TARGETS=cx16 RELEASE_OBJECTS=1 PROGRAM="$(RELEASE_BUILD_DIR)/agi" \
		OBJDIR="$(RELEASE_BUILD_DIR)/obj" LDFLAGS="-Ln $(abspath $(RELEASE_BUILD_DIR))/agi.cx16.lbl"

release-bundle: release-build
	$(MAKE) package-release-bundle

package-release-bundle:
	@set -eu; \
	bundle="$(abspath $(RELEASE_BUNDLE))"; \
	mkdir -p "$$(dirname "$$bundle")"; \
	work=$$(mktemp -d "$$bundle.XXXXXX"); \
	cleanup() { \
		if [ -d "$$work/previous" ] && [ ! -e "$$bundle" ]; then \
			mv "$$work/previous" "$$bundle" || { echo "Previous bundle retained at $$work/previous" >&2; return 1; }; \
		fi; \
		rm -rf "$$work"; \
	}; \
	trap cleanup EXIT; trap 'exit 1' HUP INT TERM; \
	mkdir "$$work/package"; \
	$(RELEASE_MANIFEST) > "$$work/package/MANIFEST"; \
	while read -r name size; do \
		[ "$$name" = CX16-AGI-BUNDLE ] && continue; \
		image="$(RELEASE_BUILD_DIR)/$$name"; \
		[ -s "$$image" ] || { echo "Missing or empty release image: $$image" >&2; exit 1; }; \
		cp "$$image" "$$work/package/$$name"; \
	done < "$$work/package/MANIFEST"; \
	$(MAKE) --no-print-directory verify-release-bundle RELEASE_BUNDLE="$$work/package"; \
	if [ -e "$$bundle" ] || [ -L "$$bundle" ]; then \
		[ -d "$$bundle" ] && [ ! -L "$$bundle" ]; \
		mv "$$bundle" "$$work/previous"; \
	fi; \
	mv "$$work/package" "$$bundle"

verify-release-bundle:
	@set -eu; \
	bundle="$(abspath $(RELEASE_BUNDLE))"; \
	expected=$$($(RELEASE_MANIFEST)); \
	printf '%s\n' "$$expected" | cmp -s - "$$bundle/MANIFEST" || { echo "Invalid release MANIFEST" >&2; exit 1; }; \
	images=MANIFEST; \
	while read -r name size; do \
		[ "$$name" = CX16-AGI-BUNDLE ] && continue; \
		images="$$images $$name"; \
		image="$$bundle/$$name"; \
		[ -f "$$image" ] || { echo "Missing release image: $$name" >&2; exit 1; }; \
		[ "$$(wc -c < "$$image")" -eq "$$size" ] || { echo "Incorrect release image size: $$name" >&2; exit 1; }; \
		case "$$name" in agi.cx16.0[1-9]) \
			header=$$(od -An -tx1 -N2 "$$image" | tr -d '[:space:]'); \
			[ "$$header" = 00a0 ] || { echo "Invalid bank load address: $$name" >&2; exit 1; } ;; \
		esac; \
		cmp -s "$$image" "$(RELEASE_BUILD_DIR)/$$name" || { echo "Release image differs from the link: $$name" >&2; exit 1; }; \
	done < "$$bundle/MANIFEST"; \
	for entry in "$$bundle"/* "$$bundle"/.[!.]* "$$bundle"/..?*; do \
		[ -e "$$entry" ] || [ -L "$$entry" ] || continue; \
		name=$${entry##*/}; found=0; \
		for expected_name in $$images; do \
			if [ "$$name" = "$$expected_name" ]; then found=1; break; fi; \
		done; \
		[ "$$found" -eq 1 ] || { echo "Unexpected release bundle entry: $$name" >&2; exit 1; }; \
	done

-include *.mk
