# Reusing completed sprite images

> This document records the original implementation and its validation in
> the combined branch. For this independently based group and its current
> checks, see [independent-branches.md](independent-branches.md).

The Christmas card's rooftop exposed a rendering cost that depended on how
many reindeer were still drawn. The parked reindeer and sleigh had unchanged
cels, positions and priorities, with UPDATE and CYCLING cleared. They still
performed pixel conversion and priority masking on every interpreter cycle.

`agiBlit` used `staleCounter` to request extra redraws after a view change or
after motion stopped. It never consumed that counter. Native r49 snapshots
showed the four parked actors retaining values 4, 9, 9 and 1 throughout
Santa's walk. Every extra large actor therefore slowed the next logic cycle,
even though the scene did not require its pixels to change.

A second source of work was the fresh-cel path. `bESetLoop` already clears
and renders every front piece at the current position and priority. The
animated path then converted that same cel again into its selected buffer.

## Image validity

Each object now records the view, loop, cel, full X/Y coordinates and
priority used for its last successfully completed image. An unchanged front
can be queued again without clearing or converting its pixels. Attribute
records are still emitted for every drawn object, preserving the normal
sorted hardware-sprite list.

The redraw decision uses the rendered state, not movement flags. Manual
position/priority changes and cel changes while an object is stationary
still require a new priority mask. Switching loops or returning to an older
cached cel also requires a redraw if it differs from the completed image.
If the last image is on the back buffer, the existing final front redraw
still runs before the object can become idle.

`staleCounter` decreases only after the entire image has been rendered and
queued successfully. A failed allocation neither consumes a pending redraw
nor records the requested state as completed.

The state occupies 9 RAM bytes per object, 180 bytes in bank 14 for all
20 objects. It does not use sprite VRAM or change the existing metadata
structure or allocator ownership rules.

## Invalidation

- Creating or resetting sprite metadata invalidates the completed state.
  `draw.pic` and `overlay.pic` already reset sprite memory.
- `add.to.pic` invalidates all completed images inside its graphics guard,
  because permanent picture or priority changes can alter their masks.
- `force.update` invalidates the object identified by its operand.
- Changing view, loop, cel, position or priority is detected by the state
  comparison in `agiBlit`.

Invalidation does not deallocate an image. It requests the next normal blit
to render it again with current picture priorities.

## Fresh cels

Moving, actively cycling or dirty fresh cels retain back-buffer reservation
and resizing, then publish their newly rendered front directly. The reserved
back remains available for later moving frames. A clean static fresh cel
uses only its front; a later state change allocates a back when needed.
Fresh-front fallback after a failed back allocation uses the same publication
path. Cached-image allocation failures still avoid publishing an incomplete
or incorrectly masked image.

The sprite batch guard, sound IRQ and main-loop acknowledgment are unchanged.
The display must acknowledge a completed batch before the producer can build
another one; skipping that handoff would overflow the sprite queue.

## Native r49 comparison

The original Christmas card was replayed in the official r49 emulator and
ROM with 512 KiB RAM, an SD image, normal speed and real sound IRQs. The final
deployment contained exactly 22 uniquely named binaries, each checked
against the frozen build. The test main program's SHA-256 was
`e74c1d75470c37437db24e5f0b95e1f9986847ace8f3d67db3e7745ba1a583c5`.

| Measurement | Before | After |
| --- | --- | --- |
| Same 20 displayed Santa descent steps, 2 pixels each | 10 steps took 4 frames; 10 took 5 | All 20 took 3 frames |
| Mean cycle period with all four rooftop actors stationary and Santa moving | 76.6 ms | 50.3 ms |
| Mean sampled render span in that phase | 51.5 ms | 8.8 ms |
| Mean cycle period with all four large actors flying | 109.4 ms | 84.6 ms |

All 54 sampled cycles in the stationary-roof phase started three display
frames apart, matching the scene's requested cadence. The moving flight
still exceeds that three-frame budget; this change does not make all large
moving actors sustain the rooftop cadence. Script speed and step settings
are unchanged.

Displayed Santa steps were compared at identical hardware coordinates in
completed frames. Millisecond values use emulator CPU cycles at 8 MHz.
Render spans are bounded by sampled instructions inside `b9UpdateObjects`,
so they show the reduction in work but are not exact function-duration
benchmarks. Host frame-throttling sleeps do not add emulated CPU cycles.

The final replay reached room 4 without a crash. Validation found:

- No incorrect sleigh pixels in 222 captured rooftop frames, including both
  sleigh view transitions. One completed frame, 6277, was not captured; it
  was away from either transition.
- All 222 captured picture and priority maps matched the independent
  original-resource reference.
- All 63 captured Santa descent masks matched, with no false visible pixels
  through the chimney.
- All 217 live allocator snapshots had correct free counters and allocated
  ranges for hardware and pending sprite references. Five teardown snapshots
  were excluded from this live-scene check.
- The sprite queue stayed within offsets 0 through 65, with no more than one
  unacknowledged batch.
- The observed active SOUND2 window had 1,794 display frames and 1,794 sound
  IRQ ticks. Its window is shorter than the old run because the scene now
  completes sooner.

The complete build and all 65 automated regression tests pass.

## Reproducing the regression checks

With Python, `py65` and a built cc65 toolchain available:

```sh
python -m unittest discover -s tests -p 'test_*.py' -v
```

Set `CC65_BIN` if the compiler tools are not on `PATH`. The linked tests build
the current checkout and need no game assets. They exercise actual allocation,
split/mirrored cel rendering, priority masks, graphics guards and sound IRQs.
The image-cache tests also check stopped objects, state changes, invalidation
and failed allocation without trusting the implementation's cached pixels
as their expected result.
