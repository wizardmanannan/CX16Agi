# Sound during picture and sprite operations

Picture drawing and animated sprite rendering previously held the CPU's
interrupt-disable flag for the whole operation. Sound notes advance in the
VSYNC IRQ, so a long draw also paused the music. The initial picture guard
covered background operations; the animated-object batch still used `SEI`,
which left the large reindeer and sleigh animation interrupting playback.

`pictureIrqDepth` now selects a restricted IRQ path during picture updates.
It is an unbanked, 16-bit nesting count: any nonzero value suspends IRQ
graphics work while allowing sound and the AGI timer to advance on VSYNC.
The foreground painter keeps ownership of the drawing registers.

## Guarded operations

The following entry points use `beginPictureUpdate` and `endPictureUpdate`:

- `b11DrawPic`: both `draw.pic` and `overlay.pic`, including clearing the
  picture, decoding lines and fills, and refreshing the picture-data buffer.
- `bEDrawCelToPicture`: the complete `add.to.pic` visual/priority update.
- `b6ShowPicture`: the tile-map clear performed by a repeated `show.pic`.
- `b9UpdateObjects`: list preparation, sorting, all animated-object blits,
  and the final sprite-queue terminator. The guard also balances when the
  list is empty.
- `agiBlit`: direct callers can request a guard covering metadata setup,
  allocation, cel conversion, buffer clearing and queue writes. Both
  allocation-failure exits restore the RAM bank and end the guard. The
  normal batch caller passes zero because it owns the outer guard.
- `b9CelToVera`: argument setup and complete cel conversion, including the
  saved renderer opcode. The fastcall sprite-count argument is preserved.
- `bECreateSpritePalette`: a nested guard around the palette copy, replacing
  its unconditional interrupt re-enable.

The helpers are unbanked and do not use shared zero-page scratch space.
`beginPictureUpdate()` returns the caller's incoming interrupt-disable bit
(0 or 4), increments the depth atomically, and leaves that interrupt state
unchanged. `endPictureUpdate(token)` decrements the depth atomically and
restores the saved state. Nested calls therefore remain guarded until the
outermost call finishes, and a caller that already disabled interrupts does
not accidentally enable them.

```c
byte interruptState = beginPictureUpdate();
/* Direct picture or sprite operations. */
endPictureUpdate(interruptState);
```

## Restricted IRQ behavior

On VSYNC, the restricted path saves VERA's CTRL, both complete address-port
register sets and FX_CTRL. It disables FX while accessing PSG registers,
runs the existing sound handler, increments `vSyncCounter`, and runs the
existing AGI timer. It then restores the drawing state and RAM bank before
returning. The sound handler can use both VERA address ports, including the
noise channel's frequency-copy path.

The handler leaves the FX cache bytes, cache position and multiplier state
untouched. Reading the cache registers to save them would itself have
accumulator side effects, so the handler only suspends FX for its PSG I/O.

Input-line, menu, status-bar, sprite and queued display-command handlers are
deferred while the guard is active. The IRQ does not consume the sprite
queue, update its last-main-loop marker, or clear a pending display command.
Normal processing resumes on the next IRQ after the outermost guard ends.
This suspends updates; existing hardware sprites retain their attributes.

After each interpretation cycle, the main loop increments `mainLoopCounter`
and waits for the normal IRQ's `lastMainLoopCounter` acknowledgment before
starting another cycle. Interrupts stay enabled throughout this wait. This
handoff is necessary because a slow render can now advance enough VSYNCs to
make the next cycle immediately due. Without it, repeated batches append to
an undrained sprite queue, eventually overwriting the queue pointer and code.
The sound-only IRQ never acknowledges a display update. The existing cycle
start time is retained, so the handoff waits only for the required display
commit rather than adding another full AGI cycle delay.

The KERNAL's mouse/cursor/keyboard handler is also deferred because it can
use graphics registers and shared scratch state. The restricted path uses
the standard CBM IRQ epilogue, which returns through r49's `__irq_ret` and
preserves the interrupted ROM bank. The engine enables only VERA VSYNC;
the restricted path does not acknowledge unrelated interrupt sources.

The return-frame contract was checked against the official r49
[IRQ dispatcher and ROM-bank restoration](https://github.com/X16Community/x16-rom/blob/r49/kernal/drivers/x16/memory.s)
and [KERNAL IRQ epilogue](https://github.com/X16Community/x16-rom/blob/r49/kernal/cbm/irq.s).

## Validation

The complete 32-source C/assembly build passes, as do all 65 regression
tests. Run the tests with Python, `py65`, and a built cc65 toolchain
(`cl65`, `cc65`, `ca65`, `ld65`, and `lib/cx16.lib`):

```sh
python -m unittest discover -s tests -p 'test_*.py' -v
```

Set `CC65_BIN` if the compiler tools are not on `PATH`.
`tests/test_picture_irq.py` executes the production IRQ, sound, timer and
sprite-update handlers using the r49 return-frame layout. It checks nested
guards, caller interrupt state, tone/noise playback, sound completion,
timer rollover, deferred work resuming, and an interrupt between a tile's
character and attribute writes during the `show.pic` map clear.

`tests/test_picture_graphics_irq.py` injects that IRQ into the compiled
picture painter and actual fill/flood assembly. It compares complete VRAM
against independent expected pixels, including a priority-zero span
interrupted just before its final masked nibble write, dual-plane and
priority-only flood fills, disconnected regions, mirrored banked cels,
control pixels and borders. Every interrupt checks CPU, bank, zero-page,
VERA and FX state preservation; intentional PSG writes and audio/timer
state updates are allowed.

`tests/test_full_sprite_irq.py` builds the complete current checkout in a
temporary directory, with no game assets or saved build required. It executes
the actual linked `agiBlit`, allocation helpers and split/mirrored renderer
with sound interrupts during fresh/cached frames, back-buffer allocation,
fresh-front fallback and both allocation-failure exits. Forty paired
interrupted/uninterrupted cases compare VRAM, queue contents, memory counts,
stacks and independent expected priority masks. Direct `b9CelToVera` cases
also check the fastcall sprite-count argument and saved renderer opcode.

The renderer also avoids repeated pixel conversion for completed fresh
cels and unchanged parked objects. See [sprite render timing](sprite-render-timing.md)
for the cache validity rules, memory footprint and native timing results.
The temporary build uses the repository's optimization flags except for the
historical `OptStackOps` name, which this official cc65 build does not expose.

`tests/test_sprite_batch_irq.py` checks interrupts during partial queue records
and the production terminator, including empty batches, nested guards and
callers with interrupts already disabled. `tests/test_sprite_handoff_irq.py`
compiles the actual main-loop publication/wait block and runs seven successive
58-byte batches. Sound-only IRQs cannot acknowledge them; a normal IRQ must
consume each batch before the next cycle can start. The tests also cover a
normal IRQ before publication and the counter wrapping from 255 to zero.
Removing the wait from a temporary fixture makes both handoff tests fail.

### Native r49 animation audio test

The follow-up was replayed with the unchanged original Christmas card,
official r49 emulator and ROM, 512 KiB RAM, an SD image and real PSG audio
recorded to WAV at normal speed. Neither the engine, emulator nor game
resources were instrumented or patched. Approximately 2 ms coherent samples
identify an active `b9UpdateObjects` call from its live hardware stack.

| Large reindeer/sleigh animation window | Previous picture-only guard | Sprite guard and frame handoff |
| --- | ---: | ---: |
| Actual video frames elapsed | 1,281 | 1,106 |
| Sound-clock VSYNC ticks advanced | 746 | 1,106 |

The baseline held the same sound-note timers, note pointers and PSG values
through a single render spanning seven video frames. The corrected build
recorded 103 note-pointer changes and 102 PSG changes between samples inside
the same guarded render call while sound was playing. All 195 sampled render
calls spanning video frames advanced VSYNC; no multi-frame clock stall was
observed. These samples establish audio progress during rendering, separately
from progress between calls.

The first sprite-guard attempt exposed a necessary scheduler correction:
without the display acknowledgment wait, repeated batches overflowed the
256-byte queue into its own pointer and then executable code. The corrected
run kept the queue between 0 and 65 bytes in all 6,521 samples, with at most
one unacknowledged iteration. It finished with guard depth zero and reached
room 4 without entering the monitor.

The same run captured 330 consecutive completed rooftop frames with no gaps
or sleigh-body pixel errors across either view transition. All 330 complete
picture/priority maps matched the independent resource reference. All 94
Santa-descent buffers matched the chimney mask, with no falsely visible
chimney pixels. All 325 live-scene allocator/reference snapshots were valid;
the five normal scene-teardown frames were excluded from that allocator check.

### Native r49 background-operation audio test

The initial background guard was tested on the official emulator and ROM
r49 at normal speed with 512 KiB RAM and an SD image. An identical temporary
AGI test script was used with the baseline and guarded engine builds. It
starts the unchanged Christmas card's
SOUND2 before exercising its unchanged PICTURE2 and VIEW32 resources.
The engine binaries were not instrumented or patched for the test.

| Test stage | Baseline VSYNC ticks / video frames | Guarded VSYNC ticks / video frames |
| --- | ---: | ---: |
| Three `draw.pic` calls | 2 / 146 | 148 / 148 |
| Three `overlay.pic` calls | 1 / 19 | 19 / 19 |
| Thirty-two `add.to.pic` calls | 32 / 310 | 311 / 311 |

Stage totals include the short gaps between calls. The guarded build also
recorded 29, 4 and 60 PSG changes respectively between samples inside the
same individual operation, with the guard active at both samples. Sound
notes and the timer therefore advanced during drawing itself. Both runs
recorded real PSG audio to WAV; the final entire 128 KiB of VRAM matched
byte for byte, and the guarded build finished with depth zero.

Sixteen repeated `show.pic` clears were also exercised. They were too short
for the native 2 ms sampler to establish a same-call tick pair; the directed
production-code interrupt test covers that precise boundary.

### Initial background-guard image regression

The unchanged original game was replayed separately with the initial guard on
the same normal-speed r49/512 KiB/SD setup. All 397 consecutive completed
rooftop frames were captured with no gaps or sleigh-body errors across
either view transition. All picture and priority maps matched the resource
reference, and all 115 Santa-descent buffers had the correct chimney mask.
The allocator counter and hardware/pending sprite references remained
valid in all 392 live-scene snapshots. The script reached room 4.

## Remaining held note: sound-buffer lookahead

After the sprite IRQ fix, a remaining audible pause during moving reindeer
was traced to sound preprocessing. The IRQ continued to advance, but one
melody note had an incorrect duration in the loaded resource.

`bBReadAhead` and `bBCopyAhead` previously used `bankedData + 500` whenever
the current byte was at the end of a 500-byte work buffer. That address is
correct for the first window only. Later windows read or write the start of
the second window again.

For the Christmas card's SOUND2, converting the frequency that straddles
resource offsets 1507/1508 instead read offset 508. Writing the converted
high byte back then changed the earlier note's duration at offset 508 from
7 to 83 ticks. The original native replay held that melody note for 76 extra
ticks while the reindeer kept moving and sound IRQs kept running.

Both helpers now address the next window with:

```c
bufferStatus->bankedData
    + bufferStatus->bufferCounter * LOCAL_WORK_AREA_SIZE
```

`b5RefreshBuffer` increments `bufferCounter` after selecting the current
window, so this expression identifies the following window. The current
window's flush stops before that byte, and the next refresh reads it back.
The correction preserves the original note durations and changes no playback
timing or sprite allocation policy.

`tests/test_sound_precompute.py` executes the complete linked production
preprocessor, refresh helpers, banked copying and arithmetic on synthetic
resources. It checks every converted byte, preserved duration and untouched
surrounding memory for a short sound, the later-window frequency collision,
and a channel terminator split across a later buffer boundary. The previous
published build reproduces the 7-to-83 corruption on the same synthetic
input; the corrected build passes all three tests.

The expanded native baseline trace covered the entire active SOUND2 window:
all 1,907 video frames advanced VSYNC. The largest observed pending-VSYNC age
was 1.44 ms, measured using emulated CPU cycles and the VERA beam rather than
host wall time. This is a sampled observation, not an exhaustive latency bound.
The melody's 83-tick hold occurred while IRQs and reindeer motion continued.

In the corrected native r49 replay, all 2,946 loaded SOUND2 bytes match an
independent conversion of the original resource, and all 586 note durations
are preserved. At the same frame and VSYNC as the baseline witness, the
previously corrupted note loads 7 ticks while all four actors move left.
It advances to the following note at VSYNC 4551 instead of 4627, removing
exactly the 76 unintended ticks. The full active SOUND2 window again records
1,907 video frames and 1,907 VSYNC ticks.

The corrected replay reaches room 4 with the sprite queue bounded at 65
bytes and no more than one unacknowledged iteration. All 327 captured rooftop
frames pass the sleigh and picture/priority checks; all 92 captured Santa
descent masks and 322 live allocation/reference snapshots pass. The finer
audio sampling missed three frame captures after the sleigh transitions,
so these are sampled checks, not a claim of consecutive capture. Both sleigh
transitions and their surrounding frames were captured completely.
