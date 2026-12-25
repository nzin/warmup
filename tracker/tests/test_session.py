import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import evaluate
import recording
from detector import Move
from session import Session, jumps_script, script


class PlayLogTest(unittest.TestCase):
    def test_a_file_for_each_player_with_what_happened(self):
        points = [(0.5, 0.5, 1.0)] * 33
        with tempfile.TemporaryDirectory() as folder:
            log = recording.PlayLog(Path(folder) / "plays" / "play.jsonl")
            log.frame(0, 0.1, points, 1.5)
            log.event(0.2, {"recalibrate": True})
            log.frame(1, 0.3, points, 1.5)
            log.event(0.4, {"game": {"due": "jump"}})
            log.close()
            first = recording.read(Path(folder) / "plays" / "play.jsonl")
            second = recording.read(Path(folder) / "plays" / "play-p2.jsonl")
        self.assertEqual([sorted(line)[0] for line in first], ["aspect", "recalibrate", "game"])
        self.assertEqual([sorted(line)[0] for line in second], ["aspect", "game"])


class SessionTest(unittest.TestCase):
    def test_script_has_every_move(self):
        labels = [label for label, _, _ in script()]
        counts = [labels.count(move) for move in ("jump", "squat", "punch_left", "punch_right", "run")]
        self.assertEqual(counts, [10, 10, 12, 12, 5])
        self.assertEqual(labels[-1], "end")

    def test_jumps_script(self):
        labels = [label for label, _, _ in jumps_script()]
        self.assertEqual(labels.count("jump"), 36)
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


    def test_quick_calls_answered_late(self):
        calls = [(0, "jump"), (1.6, "jump"), (3.2, "squat"), (5.6, "end")]
        moves = [Move("jump", 2.0), Move("jump", 3.6), Move("squat", 5.3)]
        result = evaluate.score(calls, moves)
        self.assertEqual((result["jumps"], result["squats"], result["extra_moves"]), (2, 1, 0))

    def test_a_call_is_not_answered_for_ever(self):
        result = evaluate.score([(0, "jump"), (10, "end")], [Move("jump", 4.5)])
        self.assertEqual((result["jumps"], result["extra_moves"]), (0, 1))

    def test_punches_and_runs(self):
        calls = [(0, "punch_left"), (3, "punch_right"), (6, "run"), (14, "run_end"), (18, "end")]
        running = [(t / 10, 6.8 <= t / 10 < 14.5) for t in range(180)]
        moves = [Move("punch_left", 1), Move("punch_left", 4)]  # the second: wrong arm
        result = evaluate.score(calls, moves, running)
        self.assertEqual((result["punches"], result["punch_calls"]), (1, 2))
        self.assertEqual((result["runs"], result["run_calls"], result["false_runs"]), (1, 1, 0))
        self.assertFalse(evaluate.passes(result))


class RecordingTest(unittest.TestCase):
    def test_round_trip(self):
        with tempfile.TemporaryDirectory() as folder:
            writer = recording.Writer(Path(folder) / "a.jsonl")
            writer.frame(0.5, [(0.1, 0.2, 0.9)], 16 / 9)
            writer.call(1.0, "jump")
            writer.frame(1.5, [(0.1, 0.2, 0.9)], 16 / 9, [(0.1, -0.2, 0.3)])
            writer.close()
            lines = recording.read(writer.path)
        self.assertEqual(lines[0]["points"], [[0.1, 0.2, 0.9]])
        self.assertEqual(lines[1], {"t": 1.0, "call": "jump"})
        self.assertNotIn("world", lines[0])
        self.assertEqual(lines[2]["world"], [[0.1, -0.2, 0.3]])


if __name__ == "__main__":
    unittest.main()
