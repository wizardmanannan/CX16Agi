# Permanent picture cels and priority

> This document records the original implementation and its validation in
> the combined branch. For this independently based group and its current
> checks, see [independent-branches.md](independent-branches.md).

`b9AddToPic` now uses `drawCelToPicture` in `src/pictureCel.c`. This paints
the cel's original RLE data into both the visual picture and the packed
priority map. The routine stays in unbanked code while reading the cel's
bitmap bank, and the caller passes a local, unbanked `Cel` structure.

The Christmas rooftop adds its chimney with:

```text
add.to.pic(32, 0, 0, 113, 141, 15, 15)
```

The previous implementation used the hardware-sprite renderer, which left
all 530 opaque chimney pixels at background priority 4. Santa's priority
was consequently high enough to draw over the chimney. It also applied the
sprite transparency-color remapping to 94 black picture pixels.

The picture painter preserves original colors, skips transparent pixels,
and writes priority 15 for the chimney's opaque pixels. Santa's normal
priority masking can then hide him behind the chimney during his descent.
There is no room-specific or Santa-specific condition in the code.

The painter also handles mirrored cels, screen clipping, priority 0 via the
existing baseline-priority table, existing control pixels and optional
control borders. It preserves the caller's RAM bank, interrupt state, VERA
address ports, control register and FX control.

Picture painting uses the nested [picture IRQ guard](picture-sound-irq.md),
allowing sound and the AGI timer to advance while graphics IRQ work waits
until the update is complete.

## Validation

`tests/test_add_to_pic.py` compiles the production C routine and executes it
with the cc65 runtime on py65's 65C02. Nine tests compare complete VRAM
against a separate pixel reference, covering colors and transparency,
neighboring priority nibbles, priority rejection, control pixels, mirroring,
baseline priorities, borders, clipping and machine-state restoration.

Install `py65`, put `cc65`, `ca65` and `ld65` on `PATH` (or set `CC65_BIN`),
and ensure the toolchain's `lib/cx16.lib` is built. Run both graphics and
allocator regressions with:

```sh
python -m unittest discover -s tests -p 'test_*.py' -v
```

The combined rooftop fix was also run at normal speed in the official X16
emulator and ROM r49, with 512 KiB RAM and SD-backed original game files.
The complete visual and priority maps matched the independent PICTURE2 plus
VIEW32 reference in all 397 consecutive captured rooftop frames. All 115
Santa-descent sprite buffers matched the original cel with the expected
priority mask; no Santa pixels were visible through opaque chimney pixels.
The game continued into room 4.

The priority rules were checked against ScummVM's AGI implementation:
[`addToPic`, `drawCel` and the priority box](https://github.com/scummvm/scummvm/blob/758d1e2be08be3cf6ee09f010322baa416a923a1/engines/agi/sprite.cpp),
and [control-pixel resolution and priority tables](https://github.com/scummvm/scummvm/blob/758d1e2be08be3cf6ee09f010322baa416a923a1/engines/agi/graphics.cpp).
