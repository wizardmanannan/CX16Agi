# Christmas card custom-message crash

The original Christmas card has a built-in personalization screen. Its
script stores the entered letters as glyph-view numbers, then enters room 9
to scroll the message using sprites. It does not use `get.string` or an AGI
text box to render those letters.

The crash was reproduced in the official r49 emulator and ROM with 512 KiB
RAM, an SD image, the original game resources and the previous
`picture-sound-irq` build (`fbd5f08`). Entering just `A`, then accepting an
empty second line, was enough. All 52 glyph views loaded before the crash.
The allocator still had 40 banked slots and 1,936 sprite VRAM blocks free.

## Cause

The custom-message script uses AGI right indirect assignment, `rassignv`
(opcode 10), to look up the next letter:

```text
v51 = v[v30]
```

When `v30` is 100 and `v100` is 50, this must put glyph view 50 in `v51`.
The instruction has two operands: the literal destination variable number
51 and the index-variable number 30.

`b2Rindirect` in `src/logicCommands.s` had two errors:

- It read the current value of the destination variable instead of retaining
  the destination's literal number.
- It advanced over four operand bytes instead of two, consuming the first
  two bytes of the following `if` instruction.

In the original LOGIC100 stream, the resulting misalignment interprets the
remaining bytes as `last.cel(o0, v255)`, `addn(v0, 3)`, and
`last.cel(o77, v12)`. The native capture showed the matching corruption:
the room variable changed from 9 to 12, followed by the ROM BRK monitor.
The ordinary stock-message branch does not execute this indirect lookup.

## Correction

The opcode now saves the literal destination, reads the index variable,
reads the variable selected by that index, and writes the result. It
advances the code window exactly twice. Both reads finish before the write,
so aliases between the destination and either source remain valid.

No additional interrupt masking is needed. The saved operands remain in the
existing opcode-local storage while the production code window refreshes.
The change is confined to this opcode; the game resources are unchanged.

## Regression coverage

`tests/test_indirect_assignment.py` assembles and executes the production
opcode bodies, variable-access macros and `codeWindow.s` on a 65C02 model.
Its five tests cover 15 cases, including:

- A destination that already contains a different, nonzero value.
- Variable numbers 0 and 255, and destination/source aliases.
- Retaining the following `if` bytes and executing a following assignment
  with its original operands.
- Real code-window refills after either operand, with separate resource and
  opcode banks, both incoming interrupt states and balanced hardware stack.

Reassembling the old opcode against these tests produces 15 assertion
failures; the corrected opcode passes every case. The original game-byte
witness also changes from four bytes consumed and `v51 = 0` to two bytes
consumed and the expected `v51 = 50`.

Run the tests with Python, `py65` and the cc65 assembler/linker on `PATH`,
or set `CC65_BIN` to their directory:

```sh
python -m unittest discover -s tests -p 'test_indirect_assignment.py' -v
```

## Native validation of the correction

The complete build and all 70 regression tests pass. The fixed native main
program has SHA-256
`2e67d9161c377cd994eae0afc55366614277242c5fcf4e5bcdd78ab2d0209977`.
All 22 deployed binaries matched the build, and all 14 game-resource files
were verified unchanged. Of the 103 recorded runtime source files, only
`logicCommands.s` changed from the previous tested build.

Two runs exercised ordinary keyboard entry through the original customization
screen, then continued through the scrolling scene and the normal transition
to room 12:

| Input | Result |
| --- | --- |
| `A`, with an empty second line | Correct A and space glyphs; eight observed message wraps; continued animation after the next scene loaded |
| `MERRY CHRISTMAS AND A HAPPY NEW YEAR!!` (38 characters), then `FROM SANTA12` (12 characters) | All 52 stored bytes matched, including the separator and terminator; all 51 displayed character indices were observed before the normal scene transition |

Neither run entered the ROM BRK monitor or reported a memory error. Across
both runs, all 126 sampled live sprite-reference states had correct allocation
counters and valid hardware/queue references; queue offsets stayed at or below
79. All 211 sampled active A-glyph buffers matched the independently decoded
original glyph, including its mask and padding, and 175 screenshot crops
provided exact visible-pixel witnesses.

Sound continued to progress: the short run's sampled active window had
1,250 video frames and 1,250 VSYNC ticks; the longer run had 2,441 of each,
with changing note pointers and PSG state. The normal scene transitions
were followed by further interpreter and sprite activity.

An earlier long-input automation attempt was excluded because its monitor
wakeup interval combined multiple scheduled keystrokes. The final run
delivered each key separately and verified the complete stored message.
