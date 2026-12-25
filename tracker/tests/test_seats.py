"""Who is who with two players."""

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import synthetic
from detector import Detector
from messages import move_message, pose_message
from seats import FORGET_S, Seats


def at(x):
    """A standing figure in the middle of x across the camera picture."""
    return ([(px + x - 0.5, y, v) for px, y, v in synthetic.figure(0.0)], [])


# The camera picture is not mirrored: the player on the screen's left has the larger x.
LEFT, RIGHT = at(0.7), at(0.3)


class SeatsTest(unittest.TestCase):
    def test_left_of_the_screen_is_the_first_player(self):
        self.assertEqual(Seats().assign(0.0, [RIGHT, LEFT]), [LEFT, RIGHT])

    def test_nobody(self):
        self.assertEqual(Seats().assign(0.0, []), [None, None])

    def test_one_alone_sits_on_their_side(self):
        self.assertEqual(Seats().assign(0.0, [RIGHT]), [None, RIGHT])

    def test_players_keep_their_number_as_they_move_about(self):
        seats = Seats()
        seats.assign(0.0, [LEFT, RIGHT])
        nearer, further = at(0.52), at(0.48)
        seats.assign(0.1, [at(0.6), at(0.4)])
        self.assertEqual(seats.assign(0.2, [further, nearer]), [nearer, further])
        self.assertEqual(seats.assign(0.3, [nearer]), [nearer, None])

    def test_the_one_who_stays_keeps_their_number(self):
        seats = Seats()
        seats.assign(0.0, [LEFT, RIGHT])
        self.assertEqual(seats.assign(0.1, [RIGHT]), [None, RIGHT])
        self.assertEqual(seats.assign(0.2, [LEFT]), [LEFT, None])

    def test_a_newcomer_takes_the_free_place(self):
        seats = Seats()
        seats.assign(0.0, [at(0.55)])  # player 1, near the middle
        newcomer = at(0.95)
        self.assertEqual(seats.assign(0.1, [newcomer]), [None, newcomer])

    def test_places_are_forgotten(self):
        seats = Seats()
        seats.assign(0.0, [at(0.7)])
        crossed = at(0.3)
        self.assertEqual(seats.assign(FORGET_S + 0.1, [crossed]), [None, crossed])


class TwoPlayersTest(unittest.TestCase):
    def test_each_is_calibrated_and_read_on_their_own(self):
        seats, detectors = Seats(), [Detector(), Detector()]
        moves = [[], []]
        for frame in range(16 * 30):
            t = frame / 30
            seated = seats.assign(t, synthetic.people(max(t - synthetic.LEAD_S, 0.0), 2))
            for player, (points, world) in enumerate(seated):
                for move in detectors[player].update(t, points, synthetic.ASPECT, world):
                    moves[player].append((move.name, round(move.t)))
        names = [[name for name, _ in made] for made in moves]
        self.assertEqual(names[0], ["squat", "jump", "squat", "jump"])
        self.assertEqual(names[1][:2], ["squat", "jump"])
        self.assertEqual(moves[1][0][1] - moves[0][0][1], 3)  # out of step

    def test_messages_say_whose_they_are(self):
        detector = Detector()
        points = synthetic.figure(0.0)
        detector.update(1.0, points, synthetic.ASPECT)
        pose = pose_message(1, points, synthetic.ASPECT, 1.0, 1.0, detector, 1)
        self.assertEqual(pose["player"], 1)
        self.assertNotIn("player", pose_message(1, points, synthetic.ASPECT, 1.0, 1.0, detector))
        move = type("M", (), {"name": "jump", "t": 1.0})
        self.assertEqual(move_message(move, 1.0, 0)["player"], 0)


if __name__ == "__main__":
    unittest.main()
