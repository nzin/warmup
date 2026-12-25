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
    SWITCH_GAP_S,
    dumps,
    loud_bars,
    make_events,
    steps,
    whole_bars,
)


def song(bpm=120, bars=140, section=16):
    """An even beat grid with quiet and loud sections taking turns, quiet first."""
    step = 60 / bpm
    beats = [0.5 + i * step for i in range(bars * 4)]
    loud = [(bar // section) % 2 == 1 for bar in range(bars)]
    return beats, beats[::4], loud


def places(beats, downbeats, difficulty):
    """{time: bar number} of where a chart of this difficulty may put a move."""
    rounded = ([round(t, 3) for t in times] for times in (beats, downbeats))
    return dict(steps(*rounded, DIFFICULTIES[difficulty].steps_per_bar))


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
    def test_moves_are_at_least_two_beats_and_the_least_gap_apart(self):
        for beats, _, _, difficulty, events in every_chart():
            least = DIFFICULTIES[difficulty].min_gap_s
            for before, after in zip(events, events[1:]):
                end = before["t"] + before.get("dur", 0)
                self.assertGreaterEqual(after["t"] - end, least - 0.002)
                if {before["move"], after["move"]} == {"jump", "squat"}:
                    self.assertGreaterEqual(after["t"] - end, SWITCH_GAP_S - 0.002)
                between = [t for t in beats if end + 0.002 < t <= after["t"] + 0.002]
                self.assertGreaterEqual(len(between), 2)

    def test_moves_start_on_steps(self):
        for beats, downbeats, _, difficulty, events in every_chart():
            self.assertLessEqual({e["t"] for e in events}, set(places(beats, downbeats, difficulty)))

    def test_only_hard_uses_half_bars(self):
        beats, downbeats, loud = song()
        starts = {round(t, 3) for t in downbeats}
        for difficulty in DIFFICULTIES:
            events = make_events(beats, downbeats, loud, difficulty)
            between = [e for e in events if e["t"] not in starts]
            self.assertEqual(bool(between), difficulty == "hard")

    def test_loud_part_at_hard_has_a_move_every_half_bar(self):
        beats, downbeats, _ = song()
        events = make_events(beats, downbeats, [True] * len(downbeats), "hard")
        gaps = {
            round(b["t"] - a["t"], 3)
            for a, b in zip(events, events[1:])
            if a["t"] >= INTRO_S and a["move"] != "run"
        }
        self.assertEqual(gaps, {1.0, 2.0})  # at 120 beats a minute; 2.0 from jump to squat

    def test_no_half_bar_in_a_short_bar(self):
        beats = [i * 0.5 for i in range(14)]
        found = [t for t, _ in steps(beats, [0.0, 2.0, 3.0, 5.0], 2)]
        self.assertEqual(found, [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0])

    def test_the_same_kind_of_move_comes_twice_in_a_row_at_most(self):
        for *_, events in every_chart():
            series = [len(list(g)) for _, g in groupby(e["move"].split("_")[0] for e in events)]
            self.assertLessEqual(max(series), 2)

    def test_first_30_seconds_have_only_squats_and_punches(self):
        for *_, events in every_chart():
            intro = {e["move"].split("_")[0] for e in events if e["t"] < INTRO_S}
            self.assertLessEqual(intro, {"squat", "punch"})
            self.assertGreaterEqual(events[0]["t"], LEAD_IN_S)

    def test_the_first_move_is_on_the_first_step_after_the_lead_in(self):
        for beats, downbeats, _, difficulty, events in every_chart():
            first = min(t for t in places(beats, downbeats, difficulty) if t >= LEAD_IN_S)
            self.assertEqual(events[0]["t"], first)

    def test_no_jumping_or_running_in_quiet_parts(self):
        for beats, downbeats, loud, difficulty, events in every_chart():
            bar = places(beats, downbeats, difficulty)
            for event in events:
                if not loud[bar[event["t"]]]:
                    self.assertNotIn(event["move"], ("jump", "run"))

    def test_only_runs_are_held(self):
        for *_, events in every_chart():
            for event in events:
                self.assertEqual("dur" in event, event["move"] == "run")
                if "dur" in event:
                    self.assertGreater(event["dur"], 0)

    def test_loud_parts_mix_every_move(self):
        beats, downbeats, _ = song()
        for difficulty in DIFFICULTIES:
            events = make_events(beats, downbeats, [True] * len(downbeats), difficulty)
            later = [e["move"] for e in events if e["t"] >= INTRO_S]
            self.assertEqual(set(later), {"jump", "squat", "punch_left", "punch_right", "run"})
            # No move takes over, and the two arms get about the same.
            self.assertLess(max(later.count(move) for move in set(later)), 0.4 * len(later))
            left, right = later.count("punch_left"), later.count("punch_right")
            self.assertLess(abs(left - right), 0.25 * (left + right))

    def test_the_order_is_not_a_fixed_round(self):
        beats, downbeats, _ = song()
        events = make_events(beats, downbeats, [True] * len(downbeats), "medium")
        kinds = [move for move, _ in groupby(e["move"].split("_")[0] for e in events)]
        followers = {(a, b) for a, b in zip(kinds, kinds[1:]) if a == "jump"}
        self.assertEqual(followers, {("jump", "squat"), ("jump", "punch"), ("jump", "run")})

    def test_quiet_part_at_medium_has_a_move_every_two_bars(self):
        beats, downbeats, _ = song()
        events = make_events(beats, downbeats, [False] * len(downbeats), "medium")
        later = [e["t"] for e in events if e["t"] >= 40]
        self.assertEqual({round(b - a, 3) for a, b in zip(later, later[1:])}, {4.0})

    def test_loud_part_at_medium_has_a_move_every_one_or_two_bars(self):
        beats, downbeats, _ = song()
        events = make_events(beats, downbeats, [True] * len(downbeats), "medium")
        gaps = {
            round(b["t"] - a["t"], 3)
            for a, b in zip(events, events[1:])
            if a["t"] >= INTRO_S and a["move"] != "run"
        }
        self.assertEqual(gaps, {2.0, 4.0})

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
        events = [{"t": 32.1, "move": "squat"}, {"t": 36.1, "move": "run", "dur": 4.0}]
        text = dumps("~/Music/Café.mp3", events)
        self.assertEqual(
            json.loads(text), {"song": "~/Music/Café.mp3", "offset_s": 0.0, "events": events}
        )
        self.assertEqual(len(text.splitlines()), len(events) + 2)

    def test_bar_starts_are_written_after_the_events(self):
        events = [{"t": 2.0, "move": "squat"}]
        text = dumps("a.mp3", events, bars=[0.0, 2.00049, 4.0])
        self.assertEqual(json.loads(text)["bars"], [0.0, 2.0, 4.0])
        self.assertEqual(len(text.splitlines()), len(events) + 2)


if __name__ == "__main__":
    unittest.main()
