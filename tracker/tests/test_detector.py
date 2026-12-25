"""Scripted movements of the fake figure. Heights are in torso lengths, up positive."""

import math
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

    def show(self, points, world=()):
        self.moves += self.detector.update(self.t, points, ASPECT, world)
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


def arms_3d(left=0.0, right=0.0, forward=True, drop=0.0, high=False):
    """3D points with each arm from guard (0) to stretched (1).

    Metres, y down, z negative towards the camera. The guard is low, fists in front of the
    stomach, or with `high` by the shoulders. `drop` lowers the stretched hand.
    """
    world = [(0.0, 0.0, 0.0)] * 33
    for amount, shoulder, elbow, wrist, x in ((left, 11, 13, 15, 0.2), (right, 12, 14, 16, -0.2)):
        top = (x, -0.45, 0.0)
        guard_elbow, guard_wrist = (x, -0.2, -0.05), (x, -0.13, -0.26)
        if high:
            guard_wrist = (x, -0.42, -0.15)
        ahead = (0.0, drop, -1.0) if forward else (1.0 if x > 0 else -1.0, drop, 0.0)
        length = sum(value * value for value in ahead) ** 0.5
        out = [tuple(top[i] + ahead[i] / length * reach for i in range(3)) for reach in (0.28, 0.55)]
        world[shoulder] = top
        world[elbow] = tuple(a + (b - a) * amount for a, b in zip(guard_elbow, out[0]))
        world[wrist] = tuple(a + (b - a) * amount for a, b in zip(guard_wrist, out[1]))
    return world


class PunchTest(unittest.TestCase):
    def setUp(self):
        self.player = Player()
        self.player.hold(5.0)
        self.guard(0.5)

    def guard(self, seconds):
        for _ in range(round(seconds * FPS)):
            self.player.show(posed(), arms_3d())

    def punch(self, seconds=0.15, **arms):
        """Out to the stretched arms given as 1, and back."""
        frames = max(round(seconds * FPS), 1)
        steps = list(range(1, frames + 1))
        for i in steps + steps[::-1]:
            amounts = {side: i / frames for side in ("left", "right") if arms.get(side)}
            rest = {key: value for key, value in arms.items() if key not in ("left", "right")}
            self.player.show(posed(), arms_3d(**amounts, **rest))
        self.guard(0.5)

    def test_each_arm(self):
        start = self.player.t
        self.punch(left=True)
        self.punch(right=True)
        self.assertEqual(self.player.names(), ["punch_left", "punch_right"])
        self.assertLess(self.player.moves[0].t - start, 0.2)

    def test_from_a_high_guard(self):
        for _ in range(FPS):
            self.player.show(posed(), arms_3d(high=True))
        self.punch(right=True, high=True)
        self.assertEqual(self.player.names(), ["punch_right"])

    def test_seen_short_of_stretched(self):
        """A punch at the camera as recorded: the wrist 0.7 arm ahead, the elbow still bent."""
        def pose(amount):
            world = arms_3d()
            guard = world[15]
            out = (0.2 - 0.02, -0.45 + 0.02, -0.33)
            world[15] = tuple(a + (b - a) * amount for a, b in zip(guard, out))
            world[13] = (0.2, -0.45 + 0.2 - 0.1 * amount, -0.08 - 0.12 * amount)
            return world

        for amount in (0.0, 0.3, 0.6, 1.0, 1.0, 1.0, 0.6, 0.3, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0):
            self.player.show(posed(), pose(amount))
        self.assertEqual(self.player.names(), ["punch_left"])

    def test_a_hand_to_the_face_is_not_a_punch(self):
        world = arms_3d()
        world[0] = (0.0, -0.6, -0.15)  # the nose
        world[13], world[15] = (0.2, -0.3, -0.25), (0.04, -0.52, -0.3)
        for _ in range(10):
            self.player.show(posed(), world)
        self.assertEqual(self.player.names(), [])

    def test_a_held_punch_counts_once(self):
        for _ in range(FPS):
            self.player.show(posed(), arms_3d(left=1.0))
        self.assertEqual(self.player.names(), ["punch_left"])

    def test_both_arms_are_not_a_punch(self):
        self.punch(left=True, right=True)
        self.assertEqual(self.player.names(), [])

    def test_a_slow_reach_is_not_a_punch(self):
        self.punch(seconds=1.5, left=True)
        self.assertEqual(self.player.names(), [])

    def test_letting_the_arm_down_is_not_a_punch(self):
        self.punch(left=True, drop=3.0)
        self.assertEqual(self.player.names(), [])

    def test_no_3d_no_punch(self):
        self.player.hold(1.0)
        self.assertEqual(self.player.names(), [])


class RunTest(unittest.TestCase):
    def setUp(self):
        self.player = Player()
        self.player.hold(5.0)

    def run_on_the_spot(self, seconds, bounce=0.08, per_second=2.8):
        """Returns the share of the frames during which it counted as running."""
        ran = []
        for i in range(round(seconds * FPS)):
            self.player.show(body(bounce * abs(math.sin(math.pi * per_second * i / FPS))))
            ran.append(self.player.detector.running)
        return sum(ran) / len(ran)

    def test_running_is_seen_soon_and_to_the_end(self):
        self.assertGreater(self.run_on_the_spot(4.0), 0.65)
        self.assertTrue(self.player.detector.running)
        self.assertEqual(self.player.names(), [])

    def test_stopping_ends_it(self):
        self.run_on_the_spot(3.0)
        self.player.hold(1.2)
        self.assertFalse(self.player.detector.running)

    def test_jumps_and_squats_are_not_running(self):
        ran = []
        show = self.player.show
        self.player.show = lambda *a: (show(*a), ran.append(self.player.detector.running))
        for _ in range(3):
            self.player.jump()
            self.player.squat(down=0.2, stay=0.0)
        self.assertFalse(any(ran))

    def test_standing_and_swaying_slowly_are_not_running(self):
        self.assertEqual(self.run_on_the_spot(3.0, bounce=0.01), 0.0)
        self.assertEqual(self.run_on_the_spot(6.0, bounce=0.1, per_second=0.7), 0.0)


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

    def test_a_jump_out_of_the_top_of_the_picture(self):
        def close(height):  # the shoulders just under the top edge
            return [(x, y - 0.29, v) for x, y, v in body(height)]

        self.player.detector.recalibrate()
        self.player.hold(4.0, close(0.0))
        self.assertLess(0.0, close(0.0)[11][1])
        self.assertLess(close(0.4)[11][1], 0.0)
        self.player.glide(0.15, 0.0, 0.4, pose=close)
        self.player.glide(0.15, 0.4, 0.0, pose=close)
        self.player.hold(0.5, close(0.0))
        self.assertEqual(self.player.names(), ["jump"])

    def test_a_torso_that_stretches_in_the_air(self):
        def stretched(height):
            return posed(height + max(height - 0.2, 0.0) * 1.5, height)  # once off the ground

        self.player.glide(0.15, 0.0, 0.4, pose=stretched)
        self.player.glide(0.15, 0.4, 0.0, pose=stretched)
        self.player.hold(0.5)
        self.assertEqual(self.player.names(), ["jump"])

    def test_recalibrate_starts_over(self):
        self.player.detector.recalibrate()
        self.player.show(posed())
        self.assertEqual(self.player.detector.phase, "calibrating")

    def test_follows_a_player_who_drifts(self):
        self.player.hold(8.0, body(0.12))
        self.assertAlmostEqual(self.player.detector.baseline.hip_y, 0.52 - 0.12 * TORSO, places=2)
        self.assertEqual(self.player.names(), [])


if __name__ == "__main__":
    unittest.main()
