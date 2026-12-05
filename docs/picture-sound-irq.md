# Sound during picture operations

Picture drawing previously held the CPU's interrupt-disable flag for the
whole operation. Sound notes advance in the VSYNC IRQ, so a long draw also
paused the music.

`pictureIrqDepth` now selects a restricted IRQ path during picture updates.
It is an unbanked, 16-bit nesting count: any nonzero value suspends IRQ
graphics work while allowing sound and the AGI timer to advance on VSYNC.
The foreground painter keeps ownership of the drawing registers.

## Guarded operations

The following entry points use `beginPictureUpdate` and `endPictureUpdate`:

- `b11DrawPic`: both `draw.pic` and `overlay.pic`, including clearing the
  picture, decoding lines and fills, and refreshing the picture-data buffer.
- `drawCelToPicture`: the complete `add.to.pic` visual/priority update.
- `b6ShowPicture`: the tile-map clear performed by a repeated `show.pic`.

The helpers are unbanked and do not use shared zero-page scratch space.
`beginPictureUpdate()` returns the caller's incoming interrupt-disable bit
(0 or 4), increments the depth atomically, and leaves that interrupt state
unchanged. `endPictureUpdate(token)` decrements the depth atomically and
restores the saved state. Nested calls therefore remain guarded until the
outermost call finishes, and a caller that already disabled interrupts does
not accidentally enable them.

```c
byte interruptState = beginPictureUpdate();
/* Direct picture operations. */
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

The KERNAL's mouse/cursor/keyboard handler is also deferred because it can
use graphics registers and shared scratch state. The restricted path uses
the standard CBM IRQ epilogue, which returns through r49's `__irq_ret` and
preserves the interrupted ROM bank. The engine enables only VERA VSYNC;
the restricted path does not acknowledge unrelated interrupt sources.

The return-frame contract was checked against the official r49
[IRQ dispatcher and ROM-bank restoration](https://github.com/X16Community/x16-rom/blob/r49/kernal/drivers/x16/memory.s)
and [KERNAL IRQ epilogue](https://github.com/X16Community/x16-rom/blob/r49/kernal/cbm/irq.s).

## Validation

The complete 32-source C/assembly build passes, as do all 40 regression
tests. Run the tests with Python, `py65`, and a built cc65 toolchain
(`cc65`, `ca65`, `ld65`, and `lib/cx16.lib`):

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

### Native r49 audio test

The official emulator and ROM r49 were run at normal speed with 512 KiB RAM
and an SD image. An identical temporary AGI test script was used with the
baseline and new engine builds. It starts the unchanged Christmas card's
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

### Original Christmas card regression

The unchanged original game was replayed separately with the new engine on
the same normal-speed r49/512 KiB/SD setup. All 397 consecutive completed
rooftop frames were captured with no gaps or sleigh-body errors across
either view transition. All picture and priority maps matched the resource
reference, and all 115 Santa-descent buffers had the correct chimney mask.
The allocator counter and hardware/pending sprite references remained
valid in all 392 live-scene snapshots. The script reached room 4.
