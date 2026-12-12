# LOGIC message IDs and room resource cleanup

This independent group is based on `priorityfix` at
`ed08db2aaf76bc0d6b1aedad9043cc03494a0ac3`. It contains the runtime changes
from `76fcb33148fc30300c0093c0a0c10e0b27cd8e4b`: preserving original LOGIC
message IDs and releasing all loaded views at room changes.

## Preserve the original message table

An AGI LOGIC resource stores an offset for each message ID. An offset of
zero means that ID has no message. Different IDs can share a string, point
to a suffix, or appear in a different order from their string data.

The old loader decrypted the message data and inferred message pointers
from successive null-terminated strings. That loses the original mapping
for sparse or reordered tables. In the Christmas card it could assign the
wrong text to the message used to set the game ID, selecting the wrong
dependency metadata.

`b6LoadAGIFile()` now decrypts the text without changing the table, then
resolves each original nonzero offset into its banked pointer. Zero entries
stay zero; shared, suffix and out-of-order offsets retain their message IDs.
Offsets are relative to the byte following the message count, whereas the
engine's allocation begins two bytes later, at the table itself.

## Release dynamically selected views

Room changes reset the object and sprite metadata before discarding room
resources. The old cleanup discarded pictures but relied on dependency
lists for views. A view chosen through a variable, such as one of the
Christmas card's custom-message glyphs, can be absent from those lists and
remain allocated after the room is left.

`b6DiscardResources()` now calls the existing `b9DiscardView()` for every
view number from 0 through 255, alongside picture cleanup. Loaded views
release their resource, loop, cel and split-data allocations. Unloaded
views are ignored. Repeating cleanup does not free an allocation twice.

## Independent scope

Only `src/agifiles.c` and `src/meka.c` change at runtime. The existing
banked allocator, view structures and discard functions are used directly.
This group introduces no sprite-memory warning, cel-reuse, graphics-IRQ,
render-cache or keyboard changes.

The custom-message `rassignv` crash is a separate interpreter defect. This
group can be built and tested independently, but exercising that original
game route end to end also requires the indirect-assignment group to get
past the earlier crash.

## Tests

The loader tests compile and execute the production loader, XOR routine,
banked copy and trampoline on a 65C02, supplying synthetic LOGIC data at
the file-I/O boundary. They cover sparse IDs, missing messages, shared and
suffix pointers, reordered text, empty strings, the maximum message count,
and offsets spanning 500-byte buffer refills.

The cleanup test uses a full linked engine and the real banked allocator.
It installs a dynamically selected glyph and a multi-loop split view at
view 255, with no dependency-table entries. It checks that their allocations
are released once, unloaded records and unrelated allocations are retained,
and RAM banks, stack pointers, interrupt state and VRAM are preserved.

Set `CC65_BIN` to the cc65 binary directory and make `py65` available to
Python. The complete engine is built automatically unless
`CX16AGI_BUILD` points to a matching existing build:

```sh
python -m unittest discover -s tests -v
```

The complete standalone engine builds successfully, and all seven tests
pass: six loader cases and the linked room-cleanup allocation test. No game
assets are required. The neutral test fixture models banked memory and the
VERA multiplier without installing a graphics IRQ or sprite-reuse feature.

The tested main program has SHA-256
`36d3fc2ae3aecc2bafc02a6fa3575e1d8086e66fc7947b8fa52104a25cfc8067`.
The build contains 22 program/bank files. The production changes match the
two source-file patches in the original changeset; this validation is for
the isolated branch, not a new native replay of the complete Christmas card.
