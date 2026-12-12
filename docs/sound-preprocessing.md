# Sound preprocessing across buffer boundaries

This independent change starts from `priorityfix` at `ed08db2` and carries
the runtime correction from `7c1faa9`. The only production file changed is
`src/sound.c`.

## Problem and correction

The sound preprocessor converts AGI note records in 500-byte windows.
`bBReadAhead` and `bBCopyAhead` sometimes need the first byte of the next
window when a record crosses a boundary. Previously they always addressed
`bankedData + 500`, even after processing later windows. This could read an
unrelated earlier byte or overwrite a previously converted duration.

Both helpers now calculate the next address using
`bankedData + bufferCounter * LOCAL_WORK_AREA_SIZE`. The real buffer
refresh has already advanced `bufferCounter` at this point.

The change corrects converted resource data. It leaves the sound playback
IRQ and graphics scheduling unchanged, so this branch can be reviewed and
merged independently of the picture/sprite IRQ work.

## Verification

`tests/test_sound_precompute.py` builds and executes the full linked
production preprocessor on a 65C02. Only the physical banked memory is
modeled; the buffer refresh, banked copy, trampoline and compiler arithmetic
all execute their production code. The test no longer imports sprite or
IRQ test fixtures.

The three cases cover a short resource, a later frequency boundary that
previously overwrote an earlier seven-tick duration, and a channel end
marker split across the second window boundary. They compare every output
byte and check both stack pointers, restored RAM/ROM banks and unchanged
bytes around the resource allocation. Synthetic resources are used; no
game files are needed.

With Python 3, `py65` and cc65 installed, run:

```sh
python -m unittest discover -s tests -v
```

Set `CC65_BIN` to the compiler's executable directory if the tools are not
on `PATH`. `CX16AGI_BUILD` may select an existing matching full debug build.
The test rejects a stale build of the relevant production source files.

The standalone branch builds successfully into all 22 engine/bank files,
and all three focused tests pass. The production `sound.c` bytes match the
original sound-boundary fix exactly; no other production file differs
from the `priorityfix` base.
