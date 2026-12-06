# Queued keyboard input and AGI character codes

The Christmas card's custom greeting reads one character from AGI variable
19 during each interpreter cycle. It stores a glyph number for that
character, then later uses small sprites to display the saved message.
The ordinary command-input line has its own separate string buffer.

## Why letters disappeared

`b7PollKeyboard()` previously drained the entire KERNAL keyboard queue in
one call. Each key overwrote `var[19]`, and the game script ran only after
polling returned. If several keys were waiting together, the script saw
only the last one, even though the command-input line could show them all.

The original card on the official r49 emulator reproduced this without
keyboard-buffer overflow: `CHRISTMAS` entered one key at a time stored all
nine letters, while the same nine keys queued together stored only `S`.
All nine keys fitted in the initially empty ten-byte KERNAL buffer. The
complete second word was visible on the input line even after the custom
greeting had saved only its final character.

There was also a character-code mismatch. The script accepts ASCII
letters, but `var[19]` received raw PETSCII. A shifted capital such as
PETSCII `$C3` therefore failed the script's letter-range checks. Its
conversion for the ordinary command-input buffer happened later and did
not correct the character supplied to the script.

## Change

Only the production `b7PollKeyboard()` implementation in `src/parser.c`
changes. It now reads one KERNAL key per call and leaves later keys queued
for subsequent interpreter cycles. Controller and command-state resets
still happen on every call, including calls with no key available.

The character exposed through `var[19]` is converted independently:

| KERNAL PETSCII key | AGI character in `var[19]` |
| --- | --- |
| Unshifted letters `$41`–`$5A` | Lowercase ASCII `$61`–`$7A` |
| Shifted letters `$C1`–`$DA` | Uppercase ASCII `$41`–`$5A` |
| Backspace `$14` | ASCII Backspace `$08` |
| Other keys | Existing value |

The original key remains in `ch` and `lastKey`. Direction handling,
controller lookup and command-line editing continue to receive PETSCII.
The command parser retains its existing lowercase text conversion. This
avoids changing controller associations while correcting the character
that a game script reads.

The existing KERNAL queue supplies the buffering; no new queue or sprite
allocation is introduced. The card's original line-length limits and
glyph resources are unchanged.

## Verification

All 97 regression tests pass. The six new tests in
`tests/test_keyboard_input.py` execute the fully linked production polling,
controller and direction-handling routines. Only the external KERNAL
`GETIN` boundary is supplied by a persistent test queue. They check:

- Nine queued letters reaching nine successive script cycles, with the
  remaining queue shrinking from eight keys to zero.
- All 52 letter-case conversions and the original raw controller key.
- Ordinary command-line accumulation and Backspace editing.
- Idle-cycle resets, player direction keys, repeated-key stopping and
  arrow-key controllers under program control.
- Both incoming interrupt states, bank preservation, both stack pointers
  and graphics-guard balance.

The native replay uses the original Christmas game on the official r49
emulator and ROM, with 512 KiB RAM and a FAT32 SD image. The first line is a
nine-key `CHRISTMAS` burst. The second is another nine-key burst beginning
with shifted PETSCII `C` (`$C3`). Both go through the normal ROM keyboard
buffer and original game script, with no game-state or resource changes.

The saved greeting is exactly `CHRISTMAS CHRISTMAS`, including its final
terminator. Native snapshots show each queue shrinking from nine bytes to
four and then zero while the corresponding stored letter count grows from
zero to five and then nine. All 500 glyph-buffer comparisons pass, and 402
visible glyph crops match the original decoded assets exactly.

Music advances through 1,875 VSYNC ticks over 1,875 video frames. The card
completes the normal transition from the input screen to the greeting and
then the presents scene (rooms 13, 9 and 12), without a BRK or dynamic-memory
failure. The maximum sprite-update queue remains 79 bytes.

The tested main program has SHA-256
`555ebfce79f38668bbc2a182e0f6441730733f664c7ae887baf5a61e0b9424d2`.
All 22 deployed binaries, all 103 recorded source hashes and all 14
unchanged original game/resource metadata files were verified. The native
replay has exited.
