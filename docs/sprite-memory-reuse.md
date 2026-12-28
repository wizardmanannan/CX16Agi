# Sprite memory warning and cel reuse

> This document records the original implementation and its validation in
> the combined branch. For this independently based group and its current
> checks, see [independent-branches.md](independent-branches.md).

The sprite allocator counts **free 32-byte blocks**. `spriteFreeBlocks` starts
at 2,160 blocks (69,120 bytes) and `spriteMemoryLow` becomes true at or below
`SPRITE_MEMORY_LOW_BLOCKS`, which defaults to **512 blocks / 16 KiB**.
Both values live in unbanked RAM and are declared in `spriteAllocator.h`.
For a byte count, use a 32-bit expression:

```c
unsigned long freeBytes = (unsigned long)spriteFreeBlocks * BLOCK_SIZE;
```

The warning is an internal flag. It does not draw a message over the game.

## Allocation policy

On a cel cache miss, `bEAllocateSpriteMemory` in `viewAsm.s` calculates the
space needed for **all pieces of the cel**. If a fresh allocation would leave
16 KiB or less free, it first looks for another cached cel belonging to the
**same ViewTable object and the same loop**. Staying within that loop gives
the donor exactly the same allocation width, height and number of pieces.

A donor must have a complete set of addresses, must not be the requested
cel, and none of its pieces may be referenced by either:

- an active hardware sprite, including the mouse and `show.obj` slots; or
- an already written entry in the sprite-update queue.

`bEIsSpriteAllocationReferenced` checks the actual hardware and queued
addresses. This protects the previous displayed image even when a newer cel
has finished rendering but the display interrupt has not committed it yet.
Interrupts stay disabled through donor selection and ownership transfer.
The reference check preserves VERA's address ports, control and FX settings.
A malformed update queue prevents donation conservatively.

Once every piece passes, the old cel's address entries are cleared and its
addresses become the new cel's allocation. The normal cel renderer clears
and redraws those buffers. The allocation bitmap and free counter do not
change because the memory stays allocated. If the old cel is needed again,
its cleared cache entries cause the usual lazy allocation/rendering path.

If there is no safe donor, normal allocation is still allowed. The reserve
is a preference for reuse, not a hard allocation limit. Allocation failure
also tries donation, which covers fragmentation above the warning level.
Back buffers and other objects' caches are never donation candidates.

The 16 KiB warning starts reuse early enough for the Christmas card's rooftop
Santa. With the previous 8 KiB setting, the landed reindeer and sleigh kept
64 KiB allocated. Santa's first 2 KiB cel fitted, leaving only 1.5 KiB for
his separate 2 KiB back buffer. That allocation failed, so moving frames
were omitted from the sprite-update queue. Reusing older reindeer cels
earlier makes room for Santa's cel and back buffer without changing donor
ownership or overwriting displayed images.

This policy does not guarantee that every scene fits: a new object may have
no cached donor, or every compatible image may still be in use. Such a
request returns failure without publishing a zero or partially allocated
cel. Donation across loops with different shapes is intentionally excluded.

## View changes under memory pressure

Changing an object's view discards its old cel cache and back buffers.
Those allocations normally remain occupied until the deferred collector
runs. The Christmas sleigh can need its replacement before that happens:
the observed VIEW30 to VIEW33 transition had only 112 free blocks (3.5 KiB),
while its new two-piece front required 128 blocks (4 KiB).

After `bEClearMetadata`, `agiBlit` now calls the unbanked
`collectUnreferencedSpriteGarbage` when `spriteMemoryLow` is set. This checks
only allocations already queued for deletion. It immediately frees pieces
that are absent from both the active hardware attributes and the pending
update queue. Referenced pieces remain deferred, with their addresses and
dimensions retained for the normal collector. The scan and frees run with
interrupts disabled and preserve the caller's bank, zero page and VERA
state. An invalid deletion count or update queue prevents unsafe frees.

In the observed sleigh transition, four of the six discarded pieces could
be freed immediately. That releases 8 KiB while retaining the two pieces
still on screen, so the replacement front and back can both fit. The
16 KiB warning and the same-object, same-loop cache-donation policy are
unchanged.

There is also a fallback when `bESetLoop` has rendered a complete new front
but a separate back-buffer allocation fails. `agiBlit` publishes that fresh
front for the current position and priority. A later update can allocate
the back buffer after deferred frees. This fallback does not redraw a
displayed image in place or publish an older cached image whose position
and priority mask may be stale.

## Accounting and failure handling

Successful allocations decrement the free-block counter. Actual frees and
rollback increment it; marking an allocation for deferred deletion does not.
Allocator reset restores the full count and clears the warning. Deletion
adds the original allocation's block count once after clearing its entries,
using unrolled stores for 16, 32 and 64 blocks. A single check skips an
already-cleared allocation. Callers must supply the original allocation size
and release ownership when scheduling a deletion.

A failed bulk request releases its successful partial allocations and clears
the result buffer. The cel-allocation wrapper now returns false on failure,
and the back-buffer failure path restores its caller's RAM bank. The
allocator's optimistic fast path also checks the end-of-pool boundary
correctly before another allocation can overrun it.

## Tuning

`SPRITE_MEMORY_LOW_BLOCKS` appears in `spriteAllocator.h` and
`spriteAllocatorAsm.s`; keep the C and assembler values equal if changing
the default or overriding it in the build. One block is 32 bytes. The reuse
decision uses projected free space after the complete requested cel, so a
large split cel is accounted for as a group.

## Validation

`tests/test_sprite_reuse.py` assembles and executes the production allocator,
cel-reuse, address-copy and reference-check instructions with py65's 65C02.
The fixture models banked RAM and the VERA registers needed by the reference
scan. Pixel rendering is stubbed after address ownership has been assigned.

Install `py65`, put `ca65` and `ld65` on `PATH` (or set `CC65_BIN`), then run:

```sh
python -m unittest discover -s tests -p 'test_sprite_reuse.py' -v
```

The tests cover normal allocation, projected/exact warning boundaries
(512 blocks versus 513), warning updates after allocation and freeing,
multi-piece donation, displayed and queued references, incomplete donors,
failure rollback, fragmentation, separate objects, VERA state preservation,
and repeated cycling. Early-collection cases check selective freeing,
retained dimensions, later deferred collection, caller-state preservation,
invalid deletion counts and malformed pending updates. A four-object case
reserves the Christmas flight's
large back buffers and cycles its four-cel loops for 40 updates within the
existing sprite pool. This is an allocation and ownership test, not a full
Christmas game or live display test.

The initial 16 KiB change was checked in the official X16 emulator and ROM
r49 with 512 KiB RAM and an SD-card image containing the original Christmas
card. Santa received both buffers and was present in all 83 sampled rooftop
hardware states through the transition to room 4. Those samples did not
cover every completed video frame. A subsequent normal-speed capture found
the sleigh's brief gaps at view changes, which motivated the early-collection
and fresh-front changes above.

The combined fix was then replayed at normal speed on the same official
r49/512 KiB/SD setup. All 397 consecutive completed rooftop frames were
captured, covering VIEW14 to VIEW30 and VIEW30 to VIEW33 with no missing
frames and no sleigh-body pixel errors. The free-block counter matched the
allocation bitmap, and every active or queued sprite referenced allocated
memory, in all 392 live-scene snapshots; five room-teardown snapshots were
excluded from that ownership check. Santa had no unexpected hardware
disappearance, and 37,895 visible pixel probes before his descent matched
the original cels. The script reached room 4. This validates the reported
rooftop sequence, not every room in the card.
