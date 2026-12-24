import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import synthetic
from detector import Detector, Move
from messages import move_message, pose_message


class MessageTest(unittest.TestCase):
    def test_pose(self):
        detector = Detector()
        points = synthetic.figure(0.0)
        detector.update(10.0, points, 16 / 9)
        message = pose_message(7, points, 16 / 9, 10.0, 10.045, detector)
        self.assertEqual(message["age_ms"], 45)
        self.assertEqual(len(message["points"]), 33)
        self.assertTrue(message["visible"])
        self.assertEqual(message["phase"], "calibrating")
        self.assertLess(len(json.dumps(message)), 4000)  # fits easily in one datagram

    def test_move_age_counts_from_the_threshold(self):
        message = move_message(Move("jump", 10.0), 10.4)
        self.assertEqual(message, {"type": "move", "move": "jump", "age_ms": 400})


class SyntheticTest(unittest.TestCase):
    def test_squat_lowers_hips_and_keeps_ankles(self):
        standing, squatting = synthetic.figure(0.0), synthetic.figure(2.5)
        self.assertGreater(squatting[23][1], standing[23][1])
        self.assertEqual(squatting[27][1], standing[27][1])

    def test_jump_lifts_ankles(self):
        self.assertLess(synthetic.figure(4.3)[27][1], synthetic.figure(0.0)[27][1])


if __name__ == "__main__":
    unittest.main()
