import json
import sys
import unittest
from itertools import groupby
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from chart import (  # noqa: E402
    DIFFICULTIES,
    INTRO_S,
    LEAD_IN_S,
    dumps,
    loud_bars,
    make_events,
    whole_bars,
)


def song(bpm=120, bars=140, section=16):
    """An even beat grid with quiet and loud sections taking turns, quiet first."""
    step = 60 / bpm
    beats = [0.5 + i * step for i in range(bars * 4)]
    loud = [(bar // section) % 2 == 1 for bar in range(bars)]
    return beats, beats[::4], loud


def every_chart():
    for bpm in (70, 120, 128, 175, 260):
        for flags in (None, True, False):
            beats, downbeats, loud = song(bpm)
            if flags is not None:
                loud = [flags] * len(downbeats)
            for difficulty in DIFFICULTIES:
                for seed in range(5):
                    events = make_events(beats, downbeats, loud, difficulty, seed)
                    yield beats, downbeats, loud, difficulty, events


class RuleTests(unittest.TestCase):
    def test_moves_are_at_least_two_beats_and_one_second_apart(self):
        for beats, _, _, _, events in every_chart():
            for before, after in zip(events, events[1:]):
                end = before["t"] + before.get("dur", 0)
                self.assertGreaterEqual(after["t"] - end, 1.0 - 0.002)
                between = [t for t in beats if end + 0.002 < t <= after["t"] + 0.002]
                self.assertGreaterEqual(len(between), 2)

    def test_moves_start_on_bar_starts(self):
        for _, downbeats, _, _, events in every_chart():
            starts = {round(t, 3) for t in downbeats}
            self.assertLessEqual({event["t"] for event in events}, starts)

    def test_no_more_jumps_in_a_row_than_allowed(self):
        for *_, difficulty, events in every_chart():
            runs = [len(list(g)) for move, g in groupby(e["move"] for e in events) if move == "jump"]
            allowed = DIFFICULTIES[difficulty].jumps_in_a_row
            self.assertLessEqual(allowed, 4)
            self.assertLessEqual(max(runs, default=0), allowed)

    def test_first_30_seconds_have_only_still_and_squats(self):
        for *_, events in every_chart():
            intro = [e["move"] for e in events if e["t"] < INTRO_S]
            self.assertEqual(intro[0], "still")
            self.assertIn("squat", intro)
            self.assertNotIn("jump", intro)
            self.assertGreaterEqual(events[0]["t"], LEAD_IN_S)

    def test_jumps_in_loud_parts_and_squats_in_quiet_parts(self):
        for _, downbeats, loud, _, events in every_chart():
            bar = {round(t, 3): i for i, t in enumerate(downbeats)}
            for event in events:
                if event["t"] >= INTRO_S and event["move"] != "still":
                    self.assertEqual(event["move"] == "jump", loud[bar[event["t"]]])

    def test_only_still_is_held(self):
        for *_, events in every_chart():
            for event in events:
                self.assertEqual("dur" in event, event["move"] == "still")
                if event["move"] == "still":
                    self.assertGreater(event["dur"], 0)

    def test_quiet_part_at_medium_has_a_squat_every_two_bars(self):
        beats, downbeats, _ = song()
        events = make_events(beats, downbeats, [False] * len(downbeats), "medium")
        squats = [e["t"] for e in events if e["t"] >= 40]
        self.assertEqual({round(b - a, 3) for a, b in zip(squats, squats[1:])}, {4.0})

    def test_loud_part_at_medium_has_jumps_every_one_or_two_bars_and_recovery(self):
        beats, downbeats, _ = song()
        events = make_events(beats, downbeats, [True] * len(downbeats), "medium")
        later = [e for e in events if e["t"] >= 40]
        gaps = {
            round(b["t"] - a["t"], 3)
            for a, b in zip(later, later[1:])
            if a["move"] == b["move"] == "jump"
        }
        self.assertEqual(gaps, {2.0, 4.0})
        self.assertIn("still", {e["move"] for e in later})

    def test_harder_means_more_moves(self):
        beats, downbeats, loud = song()
        counts = [len(make_events(beats, downbeats, loud, d)) for d in ("easy", "medium", "hard")]
        self.assertEqual(counts, sorted(set(counts)))

    def test_same_seed_same_chart(self):
        beats, downbeats, loud = song()
        first = make_events(beats, downbeats, loud, "medium", 7)
        self.assertEqual(make_events(beats, downbeats, loud, "medium", 7), first)
        self.assertNotEqual(make_events(beats, downbeats, loud, "medium", 8), first)


class BarTests(unittest.TestCase):
    beats = [i * 0.5 for i in range(48)]

    def bars(self, *starts):
        """Bar starts, given and returned as beat numbers."""
        found = whole_bars(self.beats, [self.beats[i] for i in starts])
        return [self.beats.index(t) for t in found]

    def test_full_bars_are_left_alone(self):
        self.assertEqual(self.bars(*range(0, 48, 4)), list(range(0, 48, 4)))

    def test_half_bars_are_joined_in_pairs(self):
        self.assertEqual(self.bars(0, 2, 4, 6, 8, 12, 14, 16, 18, 20), [0, 4, 8, 12, 16, 20])

    def test_a_single_half_bar_stays(self):
        self.assertEqual(self.bars(0, 4, 8, 10, 14, 18), [0, 4, 8, 10, 14, 18])

    def test_half_bars_before_a_shifted_count_leave_one_short_bar(self):
        self.assertEqual(self.bars(0, 4, 6, 8, 10, 14, 18), [0, 4, 8, 10, 14, 18])


class SectionTests(unittest.TestCase):
    def test_quiet_and_loud_halves(self):
        self.assertEqual(loud_bars([-20] * 8 + [-10] * 8), [False] * 8 + [True] * 8)

    def test_one_odd_bar_does_not_make_a_section(self):
        levels = [-20] * 8 + [-10] + [-20] * 7 + [-10] * 16
        self.assertEqual(loud_bars(levels), [False] * 16 + [True] * 16)

    def test_sections_are_at_least_four_bars(self):
        levels = [-10 if i % 3 else -30 for i in range(40)]
        loud = loud_bars(levels)
        lengths = [len(list(group)) for _, group in groupby(loud)]
        self.assertTrue(len(lengths) == 1 or min(lengths) >= 4, lengths)


class FileTests(unittest.TestCase):
    def test_json_has_one_event_per_line(self):
        events = [{"t": 32.1, "move": "squat"}, {"t": 36.1, "move": "still", "dur": 4.0}]
        text = dumps("~/Music/Café.mp3", events)
        self.assertEqual(
            json.loads(text), {"song": "~/Music/Café.mp3", "offset_s": 0.0, "events": events}
        )
        self.assertEqual(len(text.splitlines()), len(events) + 2)


if __name__ == "__main__":
    unittest.main()
