# Queued keyboard input and AGI character codes

## Independent change group

This group applies the keyboard fix from commit
`61e9b2a11f008752b23e087656bd7ea4bc22256c` directly to the shared
`priorityfix` base, `ed08db2aaf76bc0d6b1aedad9043cc03494a0ac3`.
Its only production change is `b7PollKeyboard()` in `src/parser.c`.
The parser change is identical to the original fix and does not require the
sprite, sound, IRQ, room-cleanup or LOGIC changes from the other groups.

## Why queued letters disappeared

AGI scripts read variable 19 once during each interpreter cycle. Previously,
`b7PollKeyboard()` drained the KERNAL keyboard queue in one call, overwriting
that variable for every key. When several keys were waiting, the script
could see only the last one. The ordinary command-input buffer could still
contain all the characters because it was updated inside the polling loop.

The routine now reads one key per call and leaves later keys queued for
subsequent interpreter cycles. Per-cycle input and controller resets still
run even when no key is available.

The script-facing character is also converted from PETSCII to AGI ASCII:

| KERNAL PETSCII key | AGI character in variable 19 |
| --- | --- |
| Unshifted letters `$41`–`$5A` | Lowercase ASCII `$61`–`$7A` |
| Shifted letters `$C1`–`$DA` | Uppercase ASCII `$41`–`$5A` |
| Backspace `$14` | ASCII Backspace `$08` |
| Other keys | Existing value |

The original key remains in `ch` and `lastKey`, so controller lookup,
direction handling and command-line editing still receive PETSCII. The
ordinary command parser keeps its existing lowercase text conversion.
The KERNAL queue provides the buffering; this change adds no new queue.

## Standalone verification

A full build of this independent group succeeded with official cc65
Git `0264732`. All six tests in `tests/test_keyboard_input.py` passed using
py65 1.2.0. They execute the linked production parser, controller and
direction routines, supplying only the external KERNAL `GETIN` boundary
with a persistent keyboard queue.

The tests check:

- Nine queued letters in `CHRISTMAS` reach nine successive logic cycles,
  leaving the remaining keys queued between calls.
- All 52 letter-case conversions preserve the original raw key.
- Ordinary command-line accumulation and Backspace editing still work.
- Idle cycles reset input flags, variable 19 and controller bits.
- A shifted-letter controller receives its raw PETSCII event without
  inserting text, and the next queued key remains available.
- Player direction keys, repeated-key stopping and program-control arrow
  controllers keep their existing behavior.

The polling tests also check both incoming interrupt states, bank
preservation and both stack pointers. The neutral fixture in
`tests/engine_test_support.py` loads the complete engine without installing
an IRQ handler or initializing graphics, sprite reuse or sound features.
It models banked RAM and the VERA operations used by shared arithmetic
helpers; it does not replace engine routines.

Run the tests with Python 3, py65 and cc65 available:

```sh
CC65_BIN=/path/to/cc65/bin python tests/test_keyboard_input.py -v
```

The default builds this checkout in a temporary directory. An optional
`CX16AGI_BUILD` may select an existing matching build produced by
`tests/build_engine.py`; recorded source hashes are checked before use.
The build helper omits the historical `OptStackOps` optimizer switch,
which official cc65 does not expose, and keeps the other project switches.

This verification covers this independent branch's linked CPU behavior.
No new native Christmas-card replay was performed for this standalone
group; earlier native results belonged to the original combined branch.
