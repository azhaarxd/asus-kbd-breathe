"""Logic tests for the root helper against a simulated embedded controller.

Run with:  python3 -m unittest discover -s tests
No root and no hardware needed; nothing touches the real laptop.
"""
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
SOURCE = Path(__file__).resolve().parent.parent / "asus-kbd-breathe"
loader = SourceFileLoader("asus_kbd_breathe", str(SOURCE))
helper = module_from_spec(spec_from_loader(loader.name, loader))
loader.exec_module(helper)

MODEL = next(iter(helper.MODELS.values()))
FLAGS, PHASE, LEVEL, DUTY = MODEL["flags"], MODEL["phase"], MODEL["level"], MODEL["duty"]
PIN_MODE, PIN_OUT, PIN_BIT = MODEL["pin_mode"], MODEL["pin_out"], MODEL["pin_bit"]
BIT = MODEL["pulse_bit"]
LEVEL_DUTY = MODEL["level_duty"]

# The breathing curve measured on the V3607VU (step: brightness).
MEASURED = {0: 0, 5: 28, 9: 56, 14: 79, 19: 107, 24: 136, 29: 164, 34: 192, 39: 221,
            43: 249, 45: 255, 48: 243, 53: 222, 58: 200, 63: 179, 68: 158, 73: 137,
            78: 115, 87: 77, 97: 93, 107: 136, 116: 174, 126: 216, 135: 250, 146: 193,
            155: 142, 165: 85, 175: 29, 180: 0}
CURVE = [round(helper.interpolate(sorted(MEASURED.items()), step)) for step in range(180)]


class Clock:
    """Stands in for the time module: sleeping only moves this clock forward."""

    def __init__(self):
        self.now = 0.0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


class FakeEC:
    """Behaves like the V3607VU firmware: the phase runs while bit 3 is set and
    goes back to 0 once it is cleared; the light follows the breathing curve
    while bit 1 or 3 is set, and the normal level otherwise. Like the real pin,
    brightness 0 and 255 switch to a plain on/off output and leave a stale
    value in the PWM duty register."""

    def __init__(self, flags=0, phase=0, level=1, accept_writes=True, runs=True):
        self.mem = {FLAGS: flags, PHASE: phase, LEVEL: level}
        self.accept_writes = accept_writes
        self.runs = runs
        self.writes = []
        self.cleared_at = []   # brightness shown at the moment bit 3 was cleared
        self.pwm = 168         # whatever the PWM duty register last held

    def shown(self):
        if self.mem[FLAGS] & 0x0A:
            return CURVE[self.mem[PHASE]]
        return LEVEL_DUTY[self.mem[LEVEL]]

    def read(self, address):
        if address == PHASE:
            if self.mem[FLAGS] & BIT and self.runs:
                self.mem[PHASE] = (self.mem[PHASE] + 1) % 180
            elif not self.mem[FLAGS] & BIT and not self.mem[FLAGS]:
                self.mem[PHASE] = 0
        shown = self.shown()
        plain_output = shown in (0, 255) and not self.mem[FLAGS] & 0x0A
        if not plain_output:
            self.pwm = shown
        if address == PIN_MODE:
            return 0x40 if plain_output else 0x00
        if address == PIN_OUT:
            return 0x80 | (PIN_BIT if plain_output and shown == 255 else 0)
        if address == DUTY:
            return self.pwm
        return self.mem[address]

    def write(self, address, value):
        self.writes.append((address, value))
        if address == FLAGS and self.mem[FLAGS] & BIT and not value & BIT:
            self.cleared_at.append(self.shown())
        if self.accept_writes:
            self.mem[address] = value


class HelperTests(unittest.TestCase):
    def setUp(self):
        self.said = []
        helper.say = self.said.append
        self.real_time = helper.time
        helper.time = Clock()
        self.run_dir = tempfile.TemporaryDirectory()
        self.real_mark = helper.FADE_MARK
        helper.FADE_MARK = Path(self.run_dir.name) / "asus-kbd-fade.active"

    def tearDown(self):
        helper.time = self.real_time
        helper.FADE_MARK = self.real_mark
        self.run_dir.cleanup()

    # --- Breathing ---

    def test_start_then_stop(self):
        ec = FakeEC()
        helper.start(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], BIT)
        helper.stop(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], 0)
        self.assertEqual(self.said, ["Breathing on.", "Breathing off."])

    def test_start_twice_is_harmless(self):
        ec = FakeEC(flags=BIT)
        helper.start(ec, MODEL)
        self.assertEqual(ec.writes, [])

    def test_refuses_while_firmware_effect_runs(self):
        ec = FakeEC(flags=0x02)
        with self.assertRaises(helper.Failure):
            helper.start(ec, MODEL)
        self.assertEqual(ec.writes, [])

    def test_stop_keeps_other_firmware_bits(self):
        ec = FakeEC(flags=BIT | 0x02)
        helper.stop(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], 0x02)

    def test_stop_when_already_off_writes_nothing(self):
        ec = FakeEC()
        helper.stop(ec, MODEL)
        self.assertEqual(ec.writes, [])

    def test_rejected_write_is_reported(self):
        ec = FakeEC(accept_writes=False)
        with self.assertRaises(helper.Failure):
            helper.start(ec, MODEL)

    def test_effect_that_never_moves_is_rolled_back(self):
        ec = FakeEC(runs=False)
        with self.assertRaises(helper.Failure):
            helper.start(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], 0)

    def test_unknown_laptop_changes_nothing(self):
        real = helper.identity
        helper.identity = lambda: ("X515", "X515.1", "1.0")
        try:
            with self.assertRaises(helper.Failure):
                helper.supported_model()
        finally:
            helper.identity = real

    # --- Fades ---

    def fade(self, old, new, **options):
        """Simulate Fn+F4: the kernel sets the new level, then the daemon fades."""
        ec = FakeEC(level=new)
        line = helper.fade_to(ec, MODEL, new, LEVEL_DUTY[old], **options)
        return ec, line

    def assertFadeEnded(self, ec, level):
        self.assertEqual(ec.mem[FLAGS], 0)
        self.assertEqual(ec.mem[PHASE], 0)
        self.assertFalse(helper.FADE_MARK.exists())
        self.assertEqual(len(ec.cleared_at), 1)
        # The curve has to be within one step of the level, so the hand-over has no jump.
        self.assertLessEqual(abs(ec.cleared_at[0] - LEVEL_DUTY[level]), 8)

    def test_every_fn_f4_step_fades_to_its_level(self):
        for old, new in ((0, 1), (1, 2), (2, 3), (3, 0)):
            with self.subTest(old=old, new=new):
                ec, line = self.fade(old, new)
                self.assertFadeEnded(ec, new)
                self.assertIn(f"to level {new}", line)
                # The fade starts where the old level's brightness sits on the curve.
                first_phase = next(value for address, value in ec.writes if address == PHASE)
                self.assertLessEqual(abs(CURVE[first_phase] - LEVEL_DUTY[old]), 8)

    def test_fades_down_on_the_falling_half(self):
        ec, line = self.fade(3, 0)
        self.assertIn("faded down", line)
        self.assertEqual(ec.writes[0], (PHASE, 135))

    def test_never_writes_the_level_or_the_light(self):
        for old, new in ((0, 1), (3, 0), (1, 2)):
            ec, _ = self.fade(old, new)
            self.assertLessEqual({address for address, _ in ec.writes}, {FLAGS, PHASE})

    def test_press_again_mid_fade_carries_on_from_the_current_brightness(self):
        presses = iter([None] * 6 + [2])
        ec, line = self.fade(0, 1, next_level=lambda: next(presses, None))
        self.assertIn("to level 2", line)
        self.assertFadeEnded(ec, 2)
        phases = [value for address, value in ec.writes if address == PHASE]
        self.assertEqual(phases[0], 0)
        # Re-seeded close to where the fade was, not back at the start.
        self.assertIn(phases[1], range(5, 9))

    def test_press_to_off_mid_fade_turns_around(self):
        presses = iter([None] * 6 + [0])
        ec, line = self.fade(2, 3, next_level=lambda: next(presses, None))
        self.assertIn("faded down to level 0", line)
        self.assertFadeEnded(ec, 0)

    def test_stuck_firmware_hits_the_deadline_and_cleans_up(self):
        ec = FakeEC(level=2, runs=False)
        line = helper.fade_to(ec, MODEL, 2, LEVEL_DUTY[1])
        self.assertIn("timed out", line)
        self.assertEqual(ec.mem[FLAGS], 0)
        self.assertFalse(helper.FADE_MARK.exists())

    def test_stop_request_ends_the_fade_cleanly(self):
        ec = FakeEC(level=3)
        helper.fade_to(ec, MODEL, 3, LEVEL_DUTY[2], should_stop=lambda: True)
        self.assertEqual(ec.mem[FLAGS], 0)
        self.assertFalse(helper.FADE_MARK.exists())

    def test_leaves_breathing_and_firmware_effects_alone(self):
        for flags in (BIT, 0x02):
            with self.subTest(flags=flags):
                ec = FakeEC(flags=flags, phase=40, level=2)
                self.assertIsNone(helper.fade_to(ec, MODEL, 2, LEVEL_DUTY[1]))
                self.assertEqual(ec.writes, [])

    def test_same_brightness_needs_no_fade(self):
        ec = FakeEC(level=2)
        line = helper.fade_to(ec, MODEL, 2, LEVEL_DUTY[2])
        self.assertIn("no fade needed", line)
        self.assertEqual(ec.writes, [])

    def test_reports_when_the_light_jumped_first(self):
        for old, new in ((1, 2), (2, 3), (3, 0)):
            with self.subTest(old=old, new=new):
                ec, line = self.fade(old, new)
                self.assertIn(f"already jumped to {LEVEL_DUTY[new]}", line)

    def test_reads_full_and_off_from_the_plain_output(self):
        for level in range(4):
            with self.subTest(level=level):
                self.assertEqual(helper.light_output(FakeEC(level=level), MODEL), LEVEL_DUTY[level])

    def test_fade_from_full_starts_at_full_brightness(self):
        ec = FakeEC(level=3)
        line = helper.fade_to(ec, MODEL, 0)   # brightness taken from the light itself
        self.assertIn("brightness 255 -> 0", line)
        self.assertEqual(ec.writes[0], (PHASE, 135))

    def test_logs_how_fast_the_fade_started(self):
        line = helper.fade_to(FakeEC(level=2), MODEL, 2, LEVEL_DUTY[1], pressed_at=0.0)
        self.assertIn("ms after the key press", line)

    def test_fade_clean_only_acts_after_an_interrupted_fade(self):
        ec = FakeEC(flags=BIT, phase=40)
        helper.fade_clean(ec, MODEL)
        self.assertEqual(ec.writes, [])   # breathing, not ours
        helper.FADE_MARK.touch()
        helper.fade_clean(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], 0)
        self.assertFalse(helper.FADE_MARK.exists())

    def test_calibration_finds_the_level_steps(self):
        rise, fall = helper.calibrate(dict(enumerate(CURVE)), LEVEL_DUTY)
        self.assertEqual(rise, MODEL["fade_rise"])
        self.assertEqual(fall, MODEL["fade_fall"])


if __name__ == "__main__":
    unittest.main()
