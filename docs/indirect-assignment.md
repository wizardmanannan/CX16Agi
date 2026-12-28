# AGI right-indirect assignment

This independent change starts from `priorityfix` at `ed08db2` and carries
the runtime correction from `072ba77`. The only production file changed is
`src/logicCommands.s`.

## Problem and correction

AGI `rassignv` has two operands: a literal destination-variable number and
the number of a variable containing the source-variable index. For example,
when variable 30 contains 100, `rassignv(51, 30)` means:

```text
v51 = v100
```

`b2Rindirect` previously dereferenced the destination operand and advanced
over four operand bytes instead of two. It could therefore overwrite the
wrong variable and consume the beginning of the following instruction.
The Christmas card's custom-message script exercises this opcode when
looking up the next glyph view.

The corrected handler saves the literal destination, reads the index and
the variable it selects, and writes that value to the destination. Both
reads finish before the write, preserving valid operand aliases. The code
window advances exactly twice, including when an operand triggers a real
window refill.

This opcode correction is independent of sprite allocation, IRQ and
room-resource cleanup changes. Those fixes address different failures in
the complete Christmas-card sequence.

## Verification

`tests/test_indirect_assignment.py` assembles and executes the production
opcode bodies, variable-access macros and `codeWindow.s` on a 65C02 model.
The five tests cover literal destinations with existing values, high
variable numbers and aliases, preserving following instructions, executing
a following assignment, and real window refills with both incoming
interrupt states. Code and resource data occupy separate memory banks.

The checks include exact variable contents, two-byte operand consumption,
unmodified instruction data, the opcode bank and a balanced hardware stack.
No game files or replacement opcode implementations are used.

With Python 3, `py65` and cc65 installed, run:

```sh
python -m unittest discover -s tests -v
```

Set `CC65_BIN` to the compiler's executable directory if the tools are not
on `PATH`. `tests/build_engine.py` also provides the same full-project build
helper used to verify the standalone branch.

The standalone branch builds successfully into all 22 engine/bank files,
and all five focused tests pass. The production `logicCommands.s` bytes
match the original opcode fix exactly; no other production file differs
from the `priorityfix` base.
