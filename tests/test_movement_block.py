"""Run AGI block/unblock bytecode and the linked 65C02 movement routines."""

import unittest

from engine_test_support import LinkedEngineFixture, STACK, word


IGNORE_BLOCKS, OBSERVE_BLOCKS, BLOCK, UNBLOCK = 88, 89, 90, 91
TRAPDOOR = (BLOCK, 88, 126, 112, 144)
DESK = (BLOCK, 0, 0, 64, 133)
VARS = 0x400
ACTIVE = 0xD1  # ANIMATED | DRAWN | UPDATE | MOTION


class MovementBlockTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.engine = LinkedEngineFixture()
        cls.labels = cls.engine.labels

    @classmethod
    def tearDownClass(cls):
        cls.engine.close()

    def setUp(self):
        self.m = self.engine.load()
        self.engine.run_code(self.m, "_b8SetupLineTables", bank=8)
        self.m.vram[0x9600:0x9600 + 168 * 80] = b"\x44" * (168 * 80)
        self.m[0] = 9

    def logic(self, *commands):
        # A loaded LOGICEntry and LOGICFile in RAM point to code in bank $42.
        # Execute the real dispatcher, including the bank and code window tables.
        m = self.m
        entry, resource = 0x6200, 0x6210
        code = bytes((*commands, 0))
        m[entry] = 1
        word(m, entry + 5, resource)
        word(m, resource, len(code))
        word(m, resource + 2, 0xA000)
        m[resource + 7] = 0x42
        m.bank(0x42)[:len(code)] = code
        word(m, STACK - 2, entry)
        word(m, self.labels["sp"], STACK - 2)
        self.engine.run_code(m, "_executeLogic", bank=9, a=5)
        self.assertEqual((m[0], word(m, self.labels["sp"])), (9, STACK))

    def place(self, x, y, direction, step=1, entry=0, clock=1):
        tab = self.labels["_viewtab"] + entry * self.m[self.labels["_sizeOfViewTab"]]
        for name, value in (("Flags", ACTIVE), ("XPos", x), ("YPos", y),
                            ("XSize", 7), ("YSize", 12)):
            self.engine.field(self.m, tab, "_offsetOf" + name, value, 2)
        for name, value in (("PrevX", x), ("PrevY", y), ("EntryNum", entry),
                            ("Direction", direction), ("StepSize", step),
                            ("StepTime", 1), ("StepTimeCount", clock)):
            self.engine.field(self.m, tab, "_offsetOf" + name, value)
        if entry == 0:
            self.m[VARS + 6] = direction
        return tab

    def move(self, x, y, direction, step=1):
        tab = self.place(x, y, direction, step)
        self.engine.run_code(self.m, "_b9UpdateObjectDirections", bank=9)
        # b6Interpret reloads ego's direction from v6 before animation.
        self.assertEqual(self.m[tab + self.m[self.labels["_offsetOfDirection"]]],
                         self.m[VARS + 6])
        word(self.m, self.labels["VIEW_POS_LOCAL_VIEW_TAB"], tab)
        self.m[self.labels["VIEW_POS_ENTRY_NUM"]] = 0
        self.engine.run_code(self.m, "b9UpdatePositionAsm", bank=9)
        return tuple(word(self.m, tab + self.m[self.labels["_offsetOf" + axis]])
                     for axis in ("XPos", "YPos"))

    def test_study_edges_and_stair_entrance(self):
        self.logic(*TRAPDOOR)
        for x, y, direction in ((88, 130, 3), (112, 130, 7), (100, 144, 1),
                                (91, 126, 5), (88, 126, 4), (112, 144, 8)):
            with self.subTest(x=x, y=y):
                self.assertEqual(self.move(x, y, direction), (x, y))
                self.assertEqual(self.m[VARS + 6], 0)
        # A seven-pixel-wide ego uses his left X, so he can stand at x=88.
        self.assertEqual(self.move(87, 130, 3), (88, 130))
        self.assertEqual(self.move(97, 125, 5), (97, 126))
        # if (posn(ego, 94, 125, 102, 126)) { v40 = 9; }
        self.logic(255, 11, 0, 94, 125, 102, 126, 255, 3, 0, 3, 40, 9)
        self.assertEqual(self.m[VARS + 40], 9)

    def test_block_replacement_and_removal_across_code_window(self):
        # 46 bytes of increment commands put the third operand in a new window.
        self.logic(*([1, 39] * 23), *TRAPDOOR, 3, 40, 27)
        self.assertEqual(self.m[VARS + 40], 27)
        self.assertEqual(self.move(88, 130, 3), (88, 130))
        self.logic(*DESK)
        self.assertEqual(self.move(88, 130, 3), (89, 130))
        self.assertEqual(self.move(64, 100, 7), (64, 100))
        self.logic(UNBLOCK, 3, 40, 42)
        self.assertEqual(self.m[VARS + 40], 42)
        self.assertEqual(self.move(64, 100, 7), (63, 100))

    def test_only_a_change_of_side_stops_a_step(self):
        self.logic(*TRAPDOOR)
        self.assertEqual(self.move(90, 130, 7, 2), (90, 130))
        self.assertEqual(self.move(90, 130, 3), (91, 130))
        self.assertEqual(self.move(87, 130, 3, 26), (113, 130))
        self.assertEqual(self.move(88, 130, 5), (88, 131))

    def test_ignore_blocks_is_per_object_and_step_clock_is_respected(self):
        self.logic(*TRAPDOOR)
        self.place(88, 130, 3, clock=2)
        npc = self.place(112, 130, 7, entry=2)
        self.logic(IGNORE_BLOCKS, 2)
        self.engine.run_code(self.m, "_b9UpdateObjectDirections", bank=9)
        direction = npc + self.m[self.labels["_offsetOfDirection"]]
        self.assertEqual(self.m[direction], 7)
        self.logic(OBSERVE_BLOCKS, 2)
        self.engine.run_code(self.m, "_b9UpdateObjectDirections", bank=9)
        self.assertEqual(self.m[direction], 0)
        self.assertEqual(self.m[VARS + 6], 3)

    def test_move_obj_selects_its_direction_before_the_block_check(self):
        self.logic(*TRAPDOOR)
        for target, expected in ((94, 0), (70, 7), (88, 0)):
            with self.subTest(target=target):
                ego = self.place(88, 130, 1)
                npc = self.place(112, 130, 7, entry=2)
                for name, value in (("Motion", 3), ("Param1", target), ("Param2", 130),
                                    ("Param3", 1), ("Param4", 30)):
                    self.engine.field(self.m, ego, "_offsetOf" + name, value)
                self.engine.run_code(self.m, "_b9UpdateObjectDirections", bank=9)
                self.assertEqual(self.m[VARS + 6], expected)
                # Finishing move.obj at x=88 must leave the next object reachable.
                self.assertEqual(self.m[npc + self.m[self.labels["_offsetOfDirection"]]], 0)

    def test_room_change_and_restart_clear_the_block(self):
        for full_reset in (0, 1):
            with self.subTest(full_reset=full_reset):
                self.logic(*TRAPDOOR)
                self.engine.run_code(self.m, "_bAResetViewtabs", bank=10, a=full_reset)
                self.assertEqual(self.m[0], 10)
                self.m[0] = 9
                self.assertEqual(self.move(88, 130, 3), (89, 130))
