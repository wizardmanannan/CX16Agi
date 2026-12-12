# Independent change groups

These five branches all start directly from `priorityfix` at
`ed08db2aaf76bc0d6b1aedad9043cc03494a0ac3`. Each contains one group commit
and can be reviewed or merged without taking another group's commits.

The names all begin with `_1`. The following number orders groups by their
first original changeset. Later fixes that depend on the same graphics
implementation stay in the first group.

| Order | Branch | Scope | Original changesets |
| --- | --- | --- | --- |
| 01 | `_1_01_graphics_memory_irq` | Sprite priority/mirroring, memory accounting and cel reuse, Santa/sleigh/chimney fixes, sound-preserving graphics IRQs, redraw caching, and vertical splitting | `29277cb`, `ad39cac`, `fb7867b`, `282212a`, `950fb0c`, `dfdf5ab`, `fbd5f08`, `6ba8903` |
| 02 | `_1_02_sound_buffer_boundary` | Correct later sound-preprocessing buffer addresses | `7c1faa9` |
| 03 | `_1_03_indirect_assignment` | Correct AGI right-indirect assignment operands and byte consumption | `072ba77` |
| 04 | `_1_04_room_resource_cleanup` | Preserve LOGIC message offsets and unload all room views, including dynamic glyphs | `76fcb33` |
| 05 | `_1_05_keyboard_input` | Preserve queued keystrokes and convert script character codes | `61e9b2a` |

## Why the graphics changes stay together

The higher memory reserve adjusts the allocator introduced earlier.
The sleigh recovery uses that allocator. Background and sprite sound
guards share one IRQ contract and the picture painter. Rendering-cache
and vertical-grid changes build on that same renderer and allocation
structure. Keeping these changes together preserves the previously
validated implementation without creating partially applied features.

The other four groups change separate runtime behavior. The original
runtime patches are retained; their tests have been separated from shared
graphics fixtures where necessary. The sound, opcode and keyboard groups
each change only their respective production source file. The room group
changes `agifiles.c` and the room-cleanup section of `meka.c`.

## Validation of the independent branches

Each group is compiled and linked as a complete Commander X16 engine from
the common base, with only that group's runtime changes. Focused tests
execute production C/65C02 code using synthetic resources and explicit
external boundaries. Original game assets are not included.

| Group | Focused tests |
| --- | ---: |
| Graphics, memory and IRQ | 76 |
| Sound buffer | 3 |
| Indirect assignment | 5 |
| Room resources | 7 |
| Keyboard input | 6 |

Run a branch's tests with Python, `py65`, and the cc65 toolchain available:

```sh
python -m unittest discover -s tests -p 'test_*.py' -v
```

Set `CC65_BIN` to the compiler's bin directory if necessary. An optional
`CX16AGI_BUILD` points to a matching full build produced by
`tests/build_engine.py`. The common build helper and neutral linked-engine
fixture contain test support only.

A standalone group fixes its own defects. For example, the keyboard group
preserves entered letters, while the independent opcode and room-resource
groups fix subsequent custom-message processing. A complete Christmas-card
run still requires the relevant groups together.

The existing `vertical-split-sprites` branch remains the original combined
implementation. Historical native-game results in the implementation notes
refer to that accumulated implementation, not to a new native replay of
each isolated group.
