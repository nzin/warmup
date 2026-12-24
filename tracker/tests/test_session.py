import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import evaluate
import recording
from detector import Move
from session import Session, script


class SessionTest(unittest.TestCase):
    def test_script_has_twenty_of_each(self):
        labels = [label for label, _, _ in script()]
        self.assertEqual((labels.count("jump"), labels.count("squat")), (20, 20))
        self.assertEqual(labels[-1], "end")

    def test_waits_for_calibration_and_hints(self):
        session = Session([("jump", "Jump!", 2.0)])
        self.assertEqual(session.step(0.0, "framing", "out_of_view")[0], None)
        self.assertIsNone(session.step(1.0, "framing", "out_of_view"))
        self.assertIsNone(session.step(3.0, "ready", "ok"))  # a short breath, then go
        self.assertEqual(session.step(4.0, "ready", "ok"), ("jump", "Jump!"))
        self.assertFalse(session.done(5.0))
        self.assertTrue(session.done(6.0))


class ScoreTest(unittest.TestCase):
    CALLS = [
        (0, "squat"), (4, "jump"), (8, "still_start"), (20, "still_end"),
        (24, "decoy:toes"), (29, "end"),
    ]

    def test_all_found(self):
        result = evaluate.score(self.CALLS, [Move("squat", 1), Move("jump", 5)])
        self.assertEqual((result["squats"], result["jumps"], result["extra_moves"]), (1, 1, 0))
        self.assertTrue(evaluate.passes(result))

    def test_wrong_and_false_moves(self):
        moves = [Move("jump", 1), Move("jump", 12), Move("jump", 25), Move("jump", 30)]
        result = evaluate.score(self.CALLS, moves)
        self.assertEqual(result["squats"], 0)
        self.assertEqual(result["still_false"], 1)
        self.assertEqual(result["decoy_jumps"], 1)
        self.assertEqual(len(result["misses"]), 2)
        self.assertFalse(evaluate.passes(result))


class RecordingTest(unittest.TestCase):
    def test_round_trip(self):
        with tempfile.TemporaryDirectory() as folder:
            writer = recording.Writer(Path(folder) / "a.jsonl")
            writer.frame(0.5, [(0.1, 0.2, 0.9)], 16 / 9)
            writer.call(1.0, "jump")
            writer.close()
            lines = recording.read(writer.path)
        self.assertEqual(lines[0]["points"], [[0.1, 0.2, 0.9]])
        self.assertEqual(lines[1], {"t": 1.0, "call": "jump"})


if __name__ == "__main__":
    unittest.main()
