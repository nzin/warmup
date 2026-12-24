"""Scripted movements of the fake figure. Heights are in torso lengths, up positive."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import synthetic
from detector import Detector, framing, raised_hands

ASPECT = synthetic.ASPECT
TORSO = 0.22  # of the fake figure, in image heights
FPS = 30


def posed(shoulders=0.0, hips=0.0, scale=1.0, drop=0.0):
    """The standing figure with its shoulders (and arms, head) and hips moved."""
    points = []
    for index, (x, y, v) in enumerate(synthetic.figure(0.0)):
        height = shoulders if index < 23 else hips if index < 25 else 0.0
        points.append((0.5 + (x - 0.5) * scale, 0.52 + (y - 0.52) * scale - height * TORSO + drop, v))
    return points


def body(height):
    return posed(height, height)


class Player:
    """Plays movements into a detector at 30 frames per second."""

    def __init__(self):
        self.detector = Detector()
        self.t = 0.0
        self.moves = []

    def show(self, points):
        self.moves += self.detector.update(self.t, points, ASPECT)
        self.t += 1 / FPS

    def hold(self, seconds, points=None):
        for _ in range(round(seconds * FPS)):
            self.show(points if points is not None else body(0.0))

    def glide(self, seconds, start, end, pose=body):
        frames = round(seconds * FPS)
        for i in range(1, frames + 1):
            self.show(pose(start + (end - start) * i / frames))

    def squat(self, depth=-0.6, down=0.3, stay=0.3):
        self.glide(down, 0.0, depth)
        self.hold(stay, body(depth))
        self.glide(down, depth, 0.0)

    def jump(self, height=0.4, wind_up=-0.3, landing=-0.3):
        if wind_up:
            self.glide(0.2, 0.0, wind_up)
        self.glide(0.15, wind_up, height)
        self.glide(0.15, height, 0.0)
        if landing:
            self.glide(0.15, 0.0, landing)
            self.glide(0.2, landing, 0.0)

    def names(self):
        return [move.name for move in self.moves]


class CalibrationTest(unittest.TestCase):
    def test_ready_after_three_quiet_seconds(self):
        player = Player()
        player.hold(2.5)
        self.assertEqual(player.detector.phase, "calibrating")
        player.hold(1.0)
        self.assertEqual(player.detector.phase, "ready")

    def test_moving_starts_again(self):
        player = Player()
        player.hold(2.0)
        player.hold(2.0, body(-0.3))
        self.assertEqual(player.detector.phase, "calibrating")

    def test_framing_reasons(self):
        self.assertEqual(framing([], ASPECT), "no_one")
        self.assertEqual(framing(posed(drop=0.5), ASPECT), "out_of_view")  # hips below frame
        self.assertEqual(framing(posed(drop=0.4), ASPECT), "no_room")
        self.assertEqual(framing(posed(), ASPECT), "ok")

    def test_no_room_blocks_calibration(self):
        player = Player()
        player.hold(5.0, posed(drop=0.4))
        self.assertEqual(player.detector.phase, "framing")

    def test_feet_do_not_matter(self):
        points = posed()
        for index in range(25, 33):
            points[index] = (0.5, 1.4, 0.0)
        self.assertEqual(framing(points, ASPECT), "ok")

    def test_long_absence_calibrates_again(self):
        player = Player()
        player.hold(4.0)
        player.hold(4.0, [])
        self.assertIsNone(player.detector.baseline)


def arms_up(*wrists, hidden=()):
    """The standing figure with the arms of these wrist points raised."""
    points = posed()
    for wrist in wrists:
        x = points[wrist][0]
        points[wrist - 2] = (x, 0.22, 1.0)  # elbow
        points[wrist] = (x, -0.05 if wrist in hidden else 0.12, 0.2 if wrist in hidden else 1.0)
    return points


class HandsTest(unittest.TestCase):
    def test_which_hands(self):
        self.assertEqual(raised_hands(posed()), "none")
        self.assertEqual(raised_hands(arms_up(15)), "left")
        self.assertEqual(raised_hands(arms_up(16)), "right")
        self.assertEqual(raised_hands(arms_up(15, 16)), "both")
        self.assertEqual(raised_hands([]), "none")

    def test_hands_out_of_the_picture(self):
        self.assertEqual(raised_hands(arms_up(15, 16, hidden=(15, 16))), "both")

    def test_no_calibration_with_arms_up(self):
        player = Player()
        player.hold(5.0, arms_up(15, 16))
        self.assertEqual(player.detector.raised, "both")
        self.assertIsNone(player.detector.baseline)
        player.hold(4.0)
        self.assertEqual(player.detector.phase, "ready")


class MoveTest(unittest.TestCase):
    def setUp(self):
        self.player = Player()
        self.player.hold(5.0)

    def test_squat_is_dated_when_it_went_down(self):
        start = self.player.t
        self.player.squat()
        self.player.hold(1.0)
        self.assertEqual(self.player.names(), ["squat"])
        self.assertLess(self.player.moves[0].t - start, 0.3)

    def lean(self, shoulders, hips):
        """Down and up with the shoulders and hips moving by different amounts."""
        def pose(share):
            return posed(shoulders * share, hips * share)

        self.player.glide(0.5, 0.0, 1.0, pose=pose)
        self.player.hold(0.3, pose(1.0))
        self.player.glide(0.5, 1.0, 0.0, pose=pose)
        self.player.hold(1.0)

    def test_squat_leaning_forward(self):
        self.lean(shoulders=-0.65, hips=-0.27)
        self.assertEqual(self.player.names(), ["squat"])

    def test_bending_over_is_not_a_squat(self):
        self.lean(shoulders=-0.5, hips=-0.15)
        self.assertEqual(self.player.names(), [])

    def test_held_squat_counts_once(self):
        self.player.squat(stay=3.0)
        self.player.hold(1.0)
        self.assertEqual(self.player.names(), ["squat"])

    def test_jump_with_wind_up_and_landing_is_one_jump(self):
        start = self.player.t
        self.player.jump(wind_up=-0.5, landing=-0.5)
        self.player.hold(1.0)
        self.assertEqual(self.player.names(), ["jump"])
        self.assertLess(self.player.moves[0].t - start, 0.45)

    def test_repeated_moves(self):
        for _ in range(3):
            self.player.jump()
            self.player.hold(0.8)
            self.player.squat()
            self.player.hold(0.8)
        self.assertEqual(self.player.names(), ["jump", "squat"] * 3)

    def test_standing_up_fast_is_not_a_jump(self):
        self.player.squat(down=0.15, stay=1.0)
        self.player.hold(1.0)
        self.assertEqual(self.player.names(), ["squat"])

    def test_slow_rise_on_toes_is_not_a_jump(self):
        self.player.glide(1.0, 0.0, 0.2)
        self.player.glide(1.0, 0.2, 0.0)
        self.assertEqual(self.player.names(), [])

    def test_shoulders_alone_are_not_a_jump(self):
        self.player.glide(0.15, 0.0, 0.3, pose=lambda h: posed(shoulders=h))
        self.player.glide(0.15, 0.3, 0.0, pose=lambda h: posed(shoulders=h))
        self.assertEqual(self.player.names(), [])

    def test_stepping_nearer_is_not_a_jump(self):
        def nearer(amount):
            return posed(amount, amount, scale=1 + amount)

        self.player.glide(0.15, 0.0, 0.3, pose=nearer)
        self.player.hold(0.2, nearer(0.3))
        self.player.glide(0.15, 0.3, 0.0, pose=nearer)
        self.assertEqual(self.player.names(), [])

    def test_still(self):
        self.assertTrue(self.player.detector.still)
        self.player.jump()
        self.assertFalse(self.player.detector.still)
        self.player.hold(2.0)
        self.assertTrue(self.player.detector.still)

    def test_waving_an_arm_is_not_still(self):
        for i in range(FPS):
            points = posed()
            points[15] = (0.58, 0.3 + 0.2 * (i % 10) / 10, 1.0)
            points[13] = (0.57, 0.3 + 0.2 * (i % 10) / 10, 1.0)
            self.player.show(points)
        self.assertFalse(self.player.detector.still)

    def test_calm_at_once_and_not_while_moving(self):
        self.assertTrue(self.player.detector.calm)
        self.player.glide(0.5, 0.0, -0.6)
        self.assertFalse(self.player.detector.calm)

    def test_recalibrate_starts_over(self):
        self.player.detector.recalibrate()
        self.player.show(posed())
        self.assertEqual(self.player.detector.phase, "calibrating")
        self.assertFalse(self.player.detector.calm)

    def test_follows_a_player_who_drifts(self):
        self.player.hold(8.0, body(0.12))
        self.assertAlmostEqual(self.player.detector.baseline.hip_y, 0.52 - 0.12 * TORSO, places=2)
        self.assertEqual(self.player.names(), [])


if __name__ == "__main__":
    unittest.main()
