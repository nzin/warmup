"""Milestone 1 targets, checked on your own recordings (kept out of git)."""

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

import evaluate
import recording


class RecordingsTest(unittest.TestCase):
    def test_targets(self):
        complete = []
        for path in sorted((ROOT / "recordings").glob("*.jsonl")):
            result = evaluate.score(*evaluate.replay(recording.read(path)))
            if result["complete"]:
                complete.append((path.name, result))
        if not complete:
            self.skipTest("no complete recording session yet")
        for name, result in complete:
            with self.subTest(name):
                self.assertTrue(evaluate.passes(result), "\n" + evaluate.report(result))


if __name__ == "__main__":
    unittest.main()
