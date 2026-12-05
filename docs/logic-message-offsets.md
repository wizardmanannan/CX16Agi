# Christmas card room-transition memory failure

After fixing the custom-message lookup, the original Christmas card could
scroll an entered message but later stop while entering the fireplace scene.
The failure was reproduced with the built-in personalization screen, the
message `A`, an empty second line, the official r49 emulator and ROM, 512 KiB
RAM and an SD image containing the original game resources.

The portrait scene in room 12 completes its normal countdown from `v33 = 140`.
Loading the following fireplace scene, room 1, then requests the 1,673-byte
VIEW5 resource. The old build reports `Out of dynamic memory. Amount 1673`
and exits to BASIC. The room transition has already stopped the previous
sound, which explains why the apparent freeze also stops the music.

## Two causes

### LOGIC message numbers were reassigned during loading

An AGI LOGIC message section contains a message count, a two-byte end offset,
an offset table and encrypted string bytes. A zero table entry denotes an
absent message. Nonzero entries can share a string, refer to a suffix of a
string, or occur in a different order from the strings in the payload.

`b6LoadAGIFile` decrypted the text and then inferred message pointers from
the order of NUL-terminated strings. That loses the original numbering when
the offset table contains gaps. In Christmas card LOGIC0, the first string
is `XMAS`, belonging to message 12; the first table entry is absent. The old
loader assigned `XMAS` to message 1 and assigned the following string,
`File`, to message 12.

The game's `set.game.id(12)` consequently selected `File`. Dependency
metadata is packaged under the `XMAS` identifier, so the resolver's tables
remained empty. The native failure capture confirms both `gameId == "File"`
and an empty view-dependency index.

### Static dependency lists omit variable-selected glyph views

Correcting the game ID restores the metadata files, but does not complete
the cleanup. The custom message is rendered using glyph sprites. LOGIC101
loads views 48 through 99 with variable-selected view commands, and those
52 resources are absent from its static view-dependency list.

The metadata-only correction was tested separately. It correctly selected
`XMAS`, but all 52 glyph views remained loaded after room 9. Loading room
12's dependencies then exhausted the banked allocator and failed on a
13-byte allocation. This demonstrated why the loader correction alone was
insufficient.

The interpreter has 232 fixed-size banked allocation slots. Each glyph view
owns a raw resource, a loop array and at least one cel array. Small requests
spill into larger slots after the small classes fill. Retaining these view
resources across rooms consumed slots needed by subsequent scenes.

## Corrections

### Preserve the original LOGIC offset table

`src/agifiles.c` now decrypts the string payload and then resolves each
original nonzero offset independently. The on-disk offsets are relative to
the byte following the message count. The engine's allocation begins two
bytes later, at the offset table, so the conversion is:

```text
messagePointer = messageAllocation + originalOffset - 2
```

Zero entries remain zero. Shared offsets, suffix pointers and out-of-order
entries retain their original meanings. String contents and encryption
behavior are unchanged.

### Release every loaded view during room cleanup

`b6DiscardResources` in `src/meka.c` now calls `b9DiscardView` for all 256
view IDs in its existing resource-cleanup loop. This includes views selected
through variables, regardless of whether a metadata file lists them.

`b6NewRoom` already resets the actors and sprite metadata before this call.
`b9DiscardView` releases split data, cel arrays, loop arrays and the raw
resource, then clears the view's loaded flag. The existing dependency
cleanup can run afterward; its repeated discard calls safely skip views
that are already unloaded.

## Regression coverage

`tests/test_logic_messages.py` compiles and executes the production loader,
XOR routine, banked-copy helper, bank trampoline and cc65 runtime on a
65C02 model. File I/O and resource allocation are fixture boundaries. Its
six tests cover:

- The sparse message table that displaced `XMAS` in the Christmas card.
- Gaps, shared offsets, reversed order, suffix pointers and empty strings.
- Zero messages and the maximum message count with every entry absent.
- The distinction between an absent message and a present empty string.
- Offset resolution and XOR state across 500-byte buffer refills.

`tests/test_room_resource_cleanup.py` executes the fully linked production
room cleanup and the real banked allocator/deallocator. With an empty
dependency index, it verifies that a dynamic glyph and view 255 are freed,
including multiple loops, cel arrays and split buffers. An unrelated
allocation and stale fields in an unloaded record remain untouched. A
second cleanup preserves the same allocation map. The caller's RAM bank,
interrupt state and both stack pointers are preserved, and cleanup leaves VRAM
unchanged.

The full 77-test regression suite passes against the combined candidate.

## Native validation

The original card was replayed through its normal input and room-transition
code without modifying its resources.

| Build | Observation |
| --- | --- |
| Before these changes | The game ID becomes `File`. All 52 glyph views remain loaded. The banked allocator reaches 232 occupied slots and VIEW5 fails during entry to room 1. |
| LOGIC offsets corrected only | The game ID becomes `XMAS`, but the unlisted glyph views remain loaded. Eager loading of room 12 dependencies exhausts the allocator. |
| Both corrections | The game ID remains `XMAS`; all six dependency arrays match the deployed metadata files. The 52 glyph views are unloaded after room 9. Room 1 runs with 55 occupied allocation slots and only its views 1–9 loaded, then advances to room 2 with music playing. |

The validated combined program has SHA-256
`c348fd6ee1afd7948c360050fccdb36f84e0718f616e57879710795b409534f5`.
The `A` replay continued for 230 seconds through rooms
`13 -> 9 -> 12 -> 1 -> 2 -> 4 -> 9`, including the rooftop sequence and a
second glyph load. It completed without an allocation failure or crash,
with three sound channels active at the end. The largest sampled banked
allocation count was 195 of 232 slots. The fireplace interval recorded
1,875 video frames and 1,875 VSYNC ticks; the rooftop interval recorded
1,964 frames and 1,964 ticks.

A separate replay with a 38-character first line and 12-character second
line preserved all entered glyph bytes and continued through the fireplace
into room 2. It ended after 161.6 seconds with three sound channels active
and 21 distinct observed shadow positions in room 2. The glyph views were
released at the room boundary, the fireplace again used 55 allocation
slots, and no allocation failure or BRK monitor was observed.
