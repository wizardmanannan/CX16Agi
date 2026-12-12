# Vertical sprite splitting

> This document records the original implementation and its validation in
> the combined branch. For this independently based group and its current
> checks, see [independent-branches.md](independent-branches.md).

The Christmas card's large present is VIEW105, a 51 by 68 AGI-pixel cel.
AGI pixels are doubled horizontally, so VERA needs four pieces arranged in
two columns and two rows. Each hardware piece is at most 64 by 64 pixels.

Before this change, the loader recorded four pieces but did not generate
split data when a cel was taller than 64 rows. The renderer then read the
missing split table, placed every piece in a horizontal strip, and used
the full cel height while writing each 64-row allocation. An acknowledged
native frame had 3,314 incorrect pixels within the 3,468-pixel present
area and 1,920 incorrect native pixels outside it. The background and
priority resources themselves matched the original game.

## Split-data layout

`splitView.s` retains the existing `Cel` layout: a table of 16-bit pointers
and its RLE streams share one banked allocation. Pieces are stored in
source order, left to right within each row of pieces. Each stream covers
at most 32 AGI pixels by 64 rows. The final column and row contain only the
remaining source pixels; transparent tails remain implicit in the RLE.

The splitter makes two passes over the original source:

1. Count the encoded bytes required by each piece.
2. Allocate the exact table and stream size, then write the streams into
   that allocation.

This removes the old equal-sized partitions of a 4,000-byte scratch area.
A dense piece can use more space than a neighbouring piece without
overwriting it. Source-bank reads and destination-bank writes execute
through unbanked helpers under the graphics guard, allowing sound and
timer IRQs to continue while preserving the foreground bank and scratch
state.

For VIEW105, the piece dimensions are 32 by 64, 19 by 64, 32 by 4 and
19 by 4 AGI pixels. Its three original cels require exact split allocations
of 1,046, 752 and 897 bytes respectively, including their pointer tables.

## Rendering and sprite attributes

`celToVera.s` derives each piece's column and row from the one-based piece
index. The X offset is `column * 32` in AGI coordinates; the Y offset is
`row * 64`. The pixel renderer checks priority at that piece's actual
position and stops after `min(64, celHeight - row * 64)` rows.

`agiBlit` applies the same offsets to the hardware sprite attributes.
Horizontal mirroring reverses piece placement within a row and mirrors
each hardware piece. It preserves the original vertical order. Front
buffers, back buffers and unchanged-image caching retain the same complete
cel ownership rules.

The large present at AGI position (11,165) now uses hardware positions
(22,134), (86,134), (22,198), and (86,198). The lower pieces start a new row
instead of extending to the right of the upper pieces.

Width calculations remain in AGI pixels, avoiding the old byte overflow
when a width of 128 or more was doubled. `viewAsm.s` uses 16-bit loop, cel
and address-table offsets. Metadata cleanup also uses a 16-bit traversal,
so larger cel groups and later cels can cross a page safely. The deletion
queue macro now compares its index with the actual capacity rather than
branching on an unrelated carry flag.

## Other callers and capacity

The split table supports up to 16 pieces. This includes a full
160 by 168 AGI image, which uses five columns and three rows. The current
banked allocator's per-allocation size limit still applies to the encoded
resource and split data.

The normal sprite-update queue remains 256 bytes. Its seven-byte records
leave room for at most 36 pieces and a two-byte terminator. `agiBlit`
checks capacity before allocating or publishing a cel. A cel that will
not fit is omitted as a whole from that batch; the queue is not partially
overwritten.

`show.obj` also handles row-major and mirrored pieces. It reserves hardware
slots 112 through 127, uses the selected cel's actual piece count, and
initializes every allocation entry before attempting a partial allocation.
Rendering finishes and the graphics guard is released before waiting for
the display IRQ. Closing the object disables the reserved slots and frees
the allocations.

## Automated verification

`tests/test_sprite_split.py` executes the production assembly splitter on
a 65C02 with banked memory and the real sound/timer IRQ routines. Its seven
tests cover horizontal and vertical boundaries, widths through 160,
64/65/128/129-row boundaries, exactly 16 pieces, mirrored source order,
short and transparent rows, uneven encoded sizes, output exceeding
4,000 bytes, invalid dimensions and IRQs during banked reads and writes.
The checks include source bytes, output canaries, VERA state, both stack
pointers, guard depth and the caller's interrupt state.

`tests/test_vertical_sprite_render.py` supplies synthetic VIEW resources
at the disk-I/O boundary and executes the fully linked production loader,
splitter, allocator, renderer and IRQ publication. Its seven tests cover:

- Single-column 64- and 65-row cels, forward and mirrored.
- The present's 51 by 68 grid with priority masking and front/back redraws.
- A 15-piece cel at index 5, crossing a metadata page boundary.
- Cel 26 in a view with 270 metadata addresses, including sparse cleanup.
- Whole-cel reuse when only the last piece of a potential donor is still
  displayed.
- Exact queue-capacity admission and rejection without partial allocation.
- `SHOW_OBJ` and `CLEAR_OBJ` placement for 2 by 2 and 5 by 3 grids in both
  directions, confined to their reserved hardware slots.

The existing sprite-reuse fixture has been updated for the 16-bit multiply
contract and caller-supplied loop-table base. Its 20 behavioural tests
remain intact.

All three unchanged original VIEW105 cels also round-trip through the
production splitter without a pixel difference. This includes cel 2's
42 opaque pixels on its final source row. Original game assets are not
included in the repository tests.

## Native verification

The original card is exercised through its normal personalization screen
with the message `A`, official emulator and ROM r49, 512 KiB RAM, audio
enabled and a FAT32 SD image. All program and bank files are deployed
together; original game and metadata files are unchanged.

In an acknowledged room-12 frame, the corrected present has zero
differences across all 3,468 AGI pixels. All 8,192 bytes of its four VERA
buffers match the independently decoded reference, including transparent
padding. The full composed scene, background and priority map also match.

The tested main program has SHA-256
`11804b5ff928649bf8cdeb0bfde25fc58ed2f76c23254b33495e3cb6e464c922`.
All 91 regression tests pass. The 230-second native replay completes the
original room sequence 13, 9, 12, 1, 2, 4 and 9 without a crash or memory
failure. Sound notes and PSG state continue advancing through the present,
fireplace and rooftop scenes; three sound channels remain active at the
end of the replay.

All 210 sampled live sprite states pass ownership and allocator-counter
checks. Banked resource usage peaks at 196 of 232 slots and returns to 55
in the fireplace. The rooftop regression matches 67 picture/priority
snapshots and two Santa/chimney masks exactly, with no pixels incorrectly
visible through the chimney.

All 22 deployed binaries match the final build, and all 14 original game
resource and metadata files are unchanged. The native replay has exited
cleanly.
