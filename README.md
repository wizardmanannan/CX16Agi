# Commander X16 AGI (Under Construction)

## An AGI Interpreter For The CommanderX 16 Based On Meka By Lance Ewing

**Note: This Project Is Under Construction And Is Not Ready For General Use**

![image](https://github.com/wizardmanannan/CX16Agi/blob/main/docs/images/KingsQuestThreeImprovedIntro.gif)

See it running here on YouTube: \
[Christmas Card](https://www.youtube.com/watch?v=RskmFeMN-mM)

[King's Quest III](https://youtu.be/NmkiB3tb6WM)

[King's Quest I](https://youtu.be/N0JRAPeKvf0)

[Space Quest II](https://youtu.be/Pxg_op2dU8Q)

[Black Cauldron](https://youtu.be/h7zuFAZj-MI)

![image](https://raw.githubusercontent.com/wizardmanannan/CX16Agi/main/docs/santa.png)
![image](https://github.com/user-attachments/assets/444ff862-348a-492a-8962-a567565608af)
![image](https://github.com/user-attachments/assets/aeb64726-8bc4-4682-b7ba-f76894aec0fd)
![image](https://github.com/wizardmanannan/CX16Agi/assets/58645812/95672f9e-32c5-4775-9ee3-5145495f0f11)
![image](https://github.com/wizardmanannan/CX16Agi/assets/58645812/3fdfeadf-2016-48f1-a2fb-0f577838c710)  
![image](https://github.com/wizardmanannan/CX16Agi/assets/58645812/3df45e82-c7d4-4b29-ae96-cdc5e560ff09)  
![image](https://github.com/wizardmanannan/CX16Agi/assets/58645812/13d73012-a379-47b4-b18f-87e80225c55e)  

![image](https://github.com/user-attachments/assets/c1cdc287-a795-44fb-946b-8e7155d80fa1)
![image](https://github.com/user-attachments/assets/96817fbb-d173-4ca7-98f6-d2cb1458ef55)


High Level Things Completed:
- Views, backgrounds and priority
- Text parser
- Sound
- Interpreter
- Inventory
- Text boxes
- Horizontal split sprites
- Vertical split sprites
- String Interpolation
  

High Level Things To Be Done:
- Load and save
- Screen shaking
- Support for games with resources larger than 8k
- Support for AGI 3 games which compress resources
- LFSR sound (I currently have a very basic stand in)


# CX 16 Iteration 17 Goals (Current)
- Screen shaking
Continuing to work towards playability of King's Quest I:
- Load And Save
- Continuing to squash bugs that would stop a player completing the game

# CX 16 Iteration 16 Goals (Completed)
- Implement string interpolation (string token replacement) 
- Continuing to work towards playability of King's Quest I:
- Horizontal Split Sprites
- Continuing to squash bugs that would stop a player completing the game

# CX 16 Iteration 15 Goals (Completed)
- Implement Inventory
- Continuing to work towards playability of King's Quest I:
- Fix stalls that sometimes happen, such as those that occur when a new loop is loaded
- Continuing to squash bugs that would stop a player completing the game

# CX 16 Iteration 14 Goals (Complete)
- Continuing to work towards playability of King's Quest I:
- Fix stalls that sometimes happen, such as those that occur when a new loop is loaded
- Continuing to squash bugs that would stop a player completing the game
- Implement Menus

# CX 16 Iteration 13 Goals (Complete)
Working Towards Full Playability For King's Quest I:
- Fix broken and slow z-order algorithm
- Building a more reliable action handler algorithm (eg. Algorithm that acts on the parsed tokens of the user's input)
- Bug fixes

# CX 16 Iteration 12 Goals (Complete)
Fix object placement bugs, but trying to make code function exactly the same and a known good interpreter

# CX 16 Iteration 11 Goals (Complete)
- Build a reliable, fast and efficient sprite memory allocator
- Implement Audio

# CX 16 Iteration 10 Goals (Complete)
- Implement sprite garbage collection so that the backbuffer (see below) will fit.
- Implement backbuffer for '3D Affect' sprites, which will eliminate IRQ overruns for very large sprites

# CX 16 Iteration 9 Goals (Completed)
- Sprite to background priority
- Using priority screen in interpreter

# CX 16 Iteration 8 Goals (Completed)
- Incorporate CosmicR's fast drawing algorithm for both main and priority screen

# CX 16 Iteration 7 Goals (Completed)
- Allow the user to walk around the map
- Implement a parser and keyboard controls
- Objects

# CX 16 Iteration 6 Goals (Completed)
- Support more games than just King's Quest 3. 

# CX 16 Iteration 5 Goals (Completed)
- Sprite support
- Implement System Tick Replacing Inaccurate Inherited C One

**Only AGI 1 & 2 games are currently supported**

Sierra released many well-known adventure games, like King's Quest and Police Quest. For obvious reasons, these games were not coded from scratch but rather depended upon engines to run the games.

One such engine was the AGI engine, which was used to power games such as King's Quest 1 - 3 and Space Quest 1 and 2.

The goal of this project is to build an AGI Interpreter for the CommanderX16.

https://www.commanderx16.com/forum/index.php?/home/

This is based upon the Meka AGI Interpreter by Lance Ewing and utilizes the code freely available from his website.

Permission to use his code has been obtained in written form: https://github.com/lanceewing/agile/issues/65

The original MEKA source code is included in the root of this repo in an archive called Meka.zip

MEKA is written in C, hence this project depends on CC65. KickC may be considered in a future enhancement.

However extensive assembly is used where speed is required.

## Game palettes

The interpreter selects a 16-color palette when a script calls `set.game.id`.
These are custom X16 colors designed to keep the original AGI color roles,
including dark and light pairs. For example, King's Quest I uses a yellow-green
meadow highlight over cooler foliage. King's Quest III pairs a violet-blue
shadow with a lighter sky and warm timber. Each pair of colors stays at least
as far apart in the X16 RGB grid as EGA's closest pair (red and brown).
This spacing check cannot predict how a scene will look on a particular display.

Unknown IDs and demos keep EGA. The ID
table in [Palette.s](src/Scene/Palette.s) does not change which AGI
versions the interpreter can run.

### Choosing a graphics mode

Press **F11** while the interpreter polls for input. It starts in Enhanced
and cycles through Enhanced+, Classic and Enhanced. A restart of the program
returns to Enhanced. Cached sprite edges change when the cel is uploaded again.

| Mode | Picture | Presentation |
| --- | --- | --- |
| Classic | Original EGA | ROM punctuation and original dialogue colors |
| Enhanced | Per-game palette | Twelve-VSYNC reveal, revised punctuation, cursor and double-rule dialogue boxes |
| Enhanced+ | Enhanced with 320 × 168 detail | Selective sprite edge smoothing, stippled contact shadow and picture-specific effects |

In Enhanced+, [Rooms/Daventry.s](src/Scene/Rooms/Daventry.s) selects seven KQ1
palettes across 37 pictures. Try the moat (1), birches (3), lake (4), well (12),
dragon cave (51), lamplit hall (54) and clouds (60). A single byte per
picture holds both the palette offset and the animation number.

[Rooms/Overrides.s](src/Scene/Rooms/Overrides.s) pairs 33 KQ3 picture numbers with RGB444
palettes and effects. The opening uses pictures 45–47. Try the hall (7),
kitchen (6), steps (9), beach (20), mountain (55) and storm (70).
The mirror in KQ3 picture 74 glints when the script starts its clearing
animation (variable 220, step 16). KQ1 picture 52 uses a blue-first reveal
for the dive below the well. Automatically recognized night scenes start
with amber and violet highlights that fade into moonlight.
A picture change can occur without a room change. Coastal KQ2 pictures
1, 8, 15, 22, 29, 36 and 43 and the Gold Rush! mine (193) also have
authored treatments. Settled Enhanced+ pictures blend their RGB444 palettes
in quarters over 12 VSYNCs. Magic and star reveals start from black.

For other pictures in all 14 supported games, [Lighting/Analysis.s](src/Scene/Lighting/Analysis.s)
samples 160 background pixels. A dark/light pair must cover a majority of
samples, including at least 24 of its primary color. Near-solid images keep
the original game grade. [Lighting/Treatments.s](src/Scene/Lighting/Treatments.s) adjusts three background colors
by one RGB444 step each for foliage, water, sand, stone, twilight,
violet shadows or dark metal. These are color heuristics. A large cyan wall
can resemble water, so ocean grading also requires 20 cyan samples
in the bottom two rows. The material scan checks AGI control color 3 on
two distinct rows before applying ocean colors. One verified strip can
still ripple locally. Automatic leaves and embers require priority 4 or
higher. In otherwise unclassified rooms, red and yellow samples trigger
a search for six red pixels followed by a yellow core.

Space Quest I brightens blue instruments in dark metal rooms. Space Quest II
adds chartreuse to forest highlights. At night, Leisure Suit Larry lifts pink
neon and King’s Quest IV cools violet shadows. These adjustments affect
background colors only. Police Quest cools urban stone, both Manhunters
lift instrument blues, Black Cauldron brightens woodland greens, Mother
Goose warms ochre and Donald Duck’s Playground brightens water.
Hand-tuned pictures take precedence. Unsupported
IDs keep EGA. No additional files are needed on the SD card.

Managed sprites keep their game colors during lighting changes, including
sprites with transparent index zero. If all twelve slots are occupied,
a new transparent-zero sprite shares slot zero. The renderer then holds
that palette at the game colors until the next palette manager reset.
This trades room lighting for stable character colors under slot pressure.
Animated highlights use entries 4 and 5 of the dialogue palette, separate from ink, paper and borders.
Each free particle slot can show another shadow. After the player, the
renderer selects up to two nearest eligible actors from all 19 other views.
A single priority byte at each foot position excludes control lines and
foreground occlusion. Actors above row 100 use an eight-pixel shadow. From row 100, actors at
least eight logical pixels wide use a 12-pixel shadow. From row 124 they
use 16 pixels, while six- and seven-pixel actors move up to 12.
The player's water flag, water-only views and fixed priority 15 suppress
shadows. The game-specific checks also follow the player's current view
during KQ1 bird and witch rides (89 and 91), KQ2 swimming and carpet
views (97, 98 and 104) and KQ3 fly and eagle spells (25 and 26). Other scripted flight can still need its own exception.

The detail pass uses a 256-byte table to protect ink, white, reds and brown.
It recognizes supported steps up to three pixels wide in either direction.
It adjusts the left half of a boundary pixel. Repeated stone, timber,
vegetation and water edges have different four-row shading patterns.
Single-pixel stripes and checkerboards keep their original pixels. The right half retains the original color for
restoration before overlay fills. Once the overlay is drawn, the interpreter
checks the new surface colors and reapplies detail without restarting the fade.
The cel filter checks both ends of each encoded row. Changes of one or
two pixels can trim a half pixel from an opaque run. Split sprites,
single-pixel runs and add.to.pic keep their original outlines.
The priority and control planes retain AGI coordinates.

### Native graphics tests

Run `make palette-test` with cc65 and sim65 installed. Set `CC65_HOME` to
the SDK root if needed. The C suite runs the assembled routines against
in-memory ports and reports setup cycles for a repeatable, mostly blank
picture 7. These numbers include simulated I/O and exclude game decoding.
They do not predict hardware frame rates. Check the same room in each
mode on an X16 or emulator to assess timing, layering and readability.

On Linux with libgif and libpng development headers, `make palette-test REPLAY=1`
composites transparent frames, samples the central 360 × 192 viewport at
frame 0 of KQ1 and frame 570 of KQ3, and rejects near-empty samples.
It maps the results to nearest EGA colors and checks the three modes.
These approximations use KQ1 picture 12 and KQ3 picture 45 as test inputs. Picture IDs
are supplied by the test. The recordings contain no game state.

For the optional 14-game screenshot check, point `AGILE_IMAGES` at the
[AGILE gallery](https://github.com/lanceewing/agile/tree/master/img)
and `LSL_IMAGE` at the second [ScummVM DOS screenshot](https://www.scummvm.org/data/screenshots/agi/lsl1/lsl1_dos_en_1_2_full.png).
Either input works independently. The suite reads these files locally.

```sh
make palette-test REPLAY=1 AGILE_IMAGES=/path/to/agile/img LSL_IMAGE=/path/to/lsl1_dos_en_1_2_full.png
```

For 962 × 632 AGILE and 640 × 480 ScummVM captures the adapter removes
window chrome and the status row. Picture 255 selects automatic grading.
For every adjacent pair at least four brightness levels apart in Classic,
both enhanced modes must preserve the direction and at least 60% of that
difference. The suite weights RGB444 channels 3:6:1. This is a readability
heuristic. The default suite also checks the 18 color pairs that prompted
palette adjustments without needing external assets. Screenshots flatten
actors into the background, so these checks cannot verify live sprite colors,
occlusion or frame timing.

For a side-by-side 960 × 168 PPM, run either command below after building
the replay test. The second accepts an X16 emulator video-only dump
(`-dump V`) captured in Classic mode, with VRAM at offset zero. Use the
game ID and picture number that match the dump. The tool reads the bitmap
at $1680, checks each preserved logical pixel and reports simulated setup
and frame cycles on stderr, including the peak over the first 16 frames.
Pass `--indexed` for three RGB444 palette lines followed by 168 rows of
320 hex indices. The odd columns retain the original logical pixels. The panels show Classic, Enhanced and Enhanced+
backgrounds. A dump replay excludes the hardware sprite and text layers.

```sh
obj/palette-test/Replay sim65 obj/palette-test/TestGamePalette KQ1 12 docs/images/KingsQuest1Montage.gif > obj/palette-test/kq1.ppm
sim65 obj/palette-test/TestGamePalette KQ3 45 dump.bin > obj/palette-test/kq3.ppm
```

### Live X16 comparisons

The optional Linux test uses a local CX16Agi tool-assistance checkout
(`X16_PROJECT`), a tool cache with the R49 ROM archive and BLAKE3
(`X16_TOOLS`), and your own unpacked DOS games in
`Kings-Quest-1` and `Kings-Quest-3` under `GAMES`. Export those variables
and `CC65_HOME` before running these commands. Provisioning needs curl,
b3sum, tar, unzip, patch, CMake, Ninja, SDL2 and the emulator build dependencies.

```sh
make palette-live-tools
make -j2 palette-live COMPARE=1
```

The first command checks the emulator source, TAS patch and ROM archive
against their BLAKE3 pins. It builds a profiling emulator under
`obj/palette-test/x16` with the obsolete PCM loop snapshot byte reserved.
The second command runs the linked interpreter with temporary copies of
the games. It can also use a compatible `X16EMU` and `X16_ROM`.
Use `palette-live-1` or `palette-live-3` to test just one game.
Leave out `COMPARE=1` to skip saving `obj/palette-test/kq1.png` and
`kq3.png`. Each PNG shows Classic, Enhanced and Enhanced+ from left to right.

The tests send F11 through the keyboard, check wall, timber, face, tunic
and outline pixels, and follow highlights, fades and dialogue across
successive frames. KQ1 walks east from the moat to the lake. The suite measures the room
load separately from steady play. KQ3 checks the opening illustration,
entrance hall and a dialogue box with two visible border rules. The Classic
hall capture waits for the original timber palette before the wizard appears. Other game releases can require different timings.
Reported VSYNC intervals count emulated CPU cycles. The profile totals
cover the banked graphics routines over the entire script, including
startup. The native suite separately checks overlay restoration and
reapplication, and the replay checks every logical pixel.

### Runtime cost

* Scene selection issues no network or disk requests. At 8 MHz the
  measured 134,395–134,405 cycles per VSYNC give about 16.8 ms.
  The per-picture bitmap pass dominates setup. During play, actor reads
  and sprite writes recur every VSYNC while palette pulses run every eighth.
  Bank 15 holds the base palettes and light ramps. Bank 1 holds the raster pass,
  material scan, accent table, edge table, glyphs, patterns and raster scratch space. Bank 9 ranks actors with up to 20 priority
  reads per frame. The ID lookup tests at most five candidates.
* A changed grade writes up to 416 palette bytes including managed copies.
  A 192-byte light table drives the reveal from black to full brightness
  over 12 VSYNCs, writing 32 bytes initially and 32 per tick.
  Room crossfades hold each quarter for three ticks. After the initial
  palette, only ticks 3, 6, 9 and 12 write 32 bytes each. The 12-frame
  KQ2 coast benchmark fell from 384 to 128 palette bytes and from
  83,216 to about 42,300 sim65 cycles including mock I/O. Overlays
  refresh the palette immediately, even during a hold.
* Enhanced+ reads 167 × 160 bytes bottom-up through VERA DATA0. The top
  row has no predecessor. DATA1 reads three bytes per eligible edge and
  up to four more for longer slopes. It writes one byte per changed pixel
  instead of 26,880 per pass. Flat runs use eight-pixel batches. There is
  no disk or network I/O during this pass. CPU and VERA traffic depend on
  edge density, so sparse setup savings do not predict whole-frame speed.
  With interrupts masked, the material scan uses ptr3 for the target and
  run length and ptr4 for row and color mask. Rasterization reuses ptr1
  and ptr3 within each row. These values expire before the IRQ window
  every four rows. Picture decoding owns the Golden RAM work area during overlays.
* An active frame saves ptr1 once on the CPU stack (two bytes), then
  reuses it for palette math, actor addresses, shadow positions and
  particle timing in sequence. Idle frames skip the save. The 19-slot
  actor scan reads flags before calling the ground check. On KQ3 picture
  20 with no water or other actors, setup fell from 904,805 to about
  428,000 sim65 cycles and steady frame cost from 2,824 to about 2,170.
* Before an overlay, the renderer restores only rows marked since the last
  restore. Each marked row costs 160 VERA reads and 160 writes in batches
  of eight. A 256-byte table expands the low nibble into both halves.
  Regrading can leave an old half pixel visible, so marks accumulate until
  restoration. A replacement picture may cause harmless extra row restores.
  The composite still gets a full detail pass.
  Four clean rows can be skipped with one seek between IRQ windows.
* With sim65 mock ports, sparse picture 7 setup fell from 855,255 to
  377,412 cycles and restore from 17,648 to 11,990. Dense scenes can
  require all 167 eligible rows during restoration. Enhanced+ KQ1 and KQ3
  recording setups fell from 1,146,190 and 1,289,085 cycles to 792,603
  and 994,826. Peak frame calls over the first 16 frames cost about
  6,800 and 5,900 cycles respectively.
* Packed sprites expand from 159 bytes to 512 bytes at $CE00–$CFFF.
  The first scene needing effects uploads them once per palette manager
  initialization. Moving the detail pass together with its data retains
  one bank round trip per bitmap. Bank 1 reserves 203 bytes in
  SCENE_BSS, cleared before loading. A five-byte edge window, one rule
  and 21 bytes of dirty bits replace 488 bytes of line buffers and flags.
  Saved glyphs still use 176 bytes. The linked payload shrank from 5,818
  to 5,506 bytes plus a two-byte load address.
  Effects occupy sprite slots 121–123, between
  the 120 view slots and show.obj. At most 24 sprite attribute bytes are
  written per VSYNC. A pulse writes four palette bytes every eight frames.
  Water, fire and foliage alternate two poses
  and scan up to 160 pixels every eight rows
  on entry or after overlays. A candidate adds one packed terrain read
  when confirmation is required. The scan stops after two anchors and
  adds no per-frame material reads. Color detection is approximate.
* The linked build leaves 1,710 bytes in bank 1, 3,594 in bank 14 and
  70 in bank 15. Zero-page allocation remains 90 bytes.
  Moving the screen-shake handler into bank 4 leaves 85 resident bytes
  free, with BSS ending at $4FAA. Keep
  further rendering work in banked memory.
* The sprite upload loop checks two immediate operands and branches per
  visible logical pixel, ten cycles on the ordinary path. Enhanced+
  scans each eligible RLE row once before upload, reading one byte per
  run and its terminator. The 11 revised glyphs and border tiles occupy
  176 bytes. They are uploaded only when switching styles.
  The frame handler skips idle scenes. It does no disk reads or C calls.

## Instructions For Building In Windows:
See: https://github.com/wizardmanannan/CX16Agi/blob/main/How%20To%20Setup%20Meka%20For%20Cx16.docx

This project requires extensive use of Banked RAM, for both code and data as the Meka source code is quite large.

Due to the sheer number of objects and amount of code to be stored, an allocation spreadsheet tracks this called docs\allocation.xlsx

Code which is stored in banks has a name starting with bX, where X is the bank in HEX where the code is stored, for example, bAFoo.

It is also not possible to keep every AGI object, such as views, in low memory either.

There are two broad kinds of AGI objects. Those of which the size and number are known at compile time and those which aren't.

For those which are, helper functions such as...
```c
void getLogicEntry(LOGICEntry* logicEntry, byte logicFileNo);
void setLogicEntry(LOGICEntry* logicEntry, byte logicFileNo);
...exist for fetching and setting AGI objects to and from memory. These helper functions fetch the objects from the banked RAM and copy them into low memory or vice versa.
```

## Dynamic Memory Management

A system of dynamic banked memory allocation exists for managing objects which are dynamically loaded at runtime. This uses an implementation of the best-fit algorithm, with six sizes of memory allocation spots stored from banks 0x13 - 0x26. This is explained in detail in memorymanager.h and the related C file.

When dynamic memory is needed, `byte* banked_alloc(int size, byte* bank)` from `memorymanager.h` is called to allocate the memory. It works similarly to the standard `malloc` function, returning the address of the memory block and setting the bank at the address in the second argument.

The `boolean banked_dealloc(byte* ptr, byte bank)` function deallocates the memory. The available allocation sizes are described in `allocation.xlsx` in the 'dynamic' tab.

It's worth noting that the algorithm, implementation, and segmentation of memory might not be optimal. As more games are run, a better understanding of the appropriate segment sizes will be gained. Improvements to the segmentation sizes and overall memory management might be needed in the future.

All of the sizes and other numerous constants related to dynamic memory are located in `memorymanager.h`.