# Sprite memory warning and cel reuse

The sprite allocator counts **free 32-byte blocks**. `spriteFreeBlocks` starts
at 2,160 blocks (69,120 bytes) and `spriteMemoryLow` becomes true at or below
`SPRITE_MEMORY_LOW_BLOCKS`, which defaults to **256 blocks / 8 KiB**.
Both values live in unbanked RAM and are declared in `spriteAllocator.h`.
For a byte count, use a 32-bit expression:

```c
unsigned long freeBytes = (unsigned long)spriteFreeBlocks * BLOCK_SIZE;
```

The warning is an internal flag. It does not draw a message over the game.

## Allocation policy

On a cel cache miss, `bEAllocateSpriteMemory` in `viewAsm.s` calculates the
space needed for **all pieces of the cel**. If a fresh allocation would leave
8 KiB or less free, it first looks for another cached cel belonging to the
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

This policy does not guarantee that every scene fits: a new object may have
no cached donor, or every compatible image may still be in use. Such a
request returns failure without publishing a zero or partially allocated
cel. Donation across loops with different shapes is intentionally excluded.

## Accounting and failure handling

Successful allocations decrement the free-block counter. Actual frees and
rollback increment it; marking an allocation for deferred deletion does not.
Allocator reset restores the full count and warning state. Deletion counts
occupied-to-free transitions so freeing an already free block does not
inflate the counter.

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

The tests cover normal allocation, projected/exact warning boundaries,
multi-piece donation, displayed and queued references, incomplete donors,
failure rollback, fragmentation, separate objects, VERA state preservation,
and repeated cycling. A four-object case reserves the Christmas flight's
large back buffers and cycles its four-cel loops for 40 updates within the
existing sprite pool. This is an allocation and ownership test, not a full
Christmas game or live display test.
