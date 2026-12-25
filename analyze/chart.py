"""Turns bar starts and loudness into moves. Pure logic: no audio and no model.

Every move starts on a bar start, or on a half bar where the difficulty allows it. An event plays at `t + offset_s` seconds into the song.
"""

import json
import random
from bisect import bisect_right
from dataclasses import dataclass
from statistics import median

LEAD_IN_S = 1.8  # nothing earlier: the first move is on the first bar from here
INTRO_S = 30.0  # only squats until then
ROUND = ("jump", "punch", "run")  # what loud parts take turns at
HELD = ("run",)  # these last a while
MIN_GAP_BEATS = 2
# The detector takes a squat followed by a jump within 0.6 s for the jump's knee bend,
# and ignores squats for 0.5 s after a landing. Going from one to the other takes longer.
SWITCH_GAP_S = 1.5
MIN_SECTION_BARS = 4
BAR_BEATS = 4


@dataclass(frozen=True)
class Difficulty:
    """Moves are placed on steps: whole bars, or half bars."""

    steps_per_bar: int
    min_gap_s: float  # from the end of a move to the next
    intro_squat_steps: int
    squat_steps: tuple  # steps from one squat to the next in quiet parts, picked at random
    jump_steps: tuple  # the same for jumps in loud parts
    jumps_in_a_row: int
    punches_in_a_row: int  # left and right taking turns, one a step
    run_bars: int


DIFFICULTIES = {
    "easy": Difficulty(1, 1.0, 4, (4,), (2,), 3, 4, 2),
    "medium": Difficulty(1, 1.0, 2, (2,), (1, 2), 4, 6, 4),
    "hard": Difficulty(2, 0.9, 2, (1, 2), (1,), 4, 8, 4),
}


def whole_bars(beats, downbeats):
    """Bar starts with half bars joined in pairs.

    beat_this can mark every half bar in intros and breaks. A single half bar stays where the
    full bars after it need it to keep their count.
    """
    starts = [min(range(len(beats)), key=lambda i: abs(beats[i] - t)) for t in downbeats]
    kept = []
    for start, following in zip(starts, starts[1:] + [len(beats)]):
        if not kept or start - kept[-1] >= BAR_BEATS or following - start >= BAR_BEATS:
            kept.append(start)
    return [beats[i] for i in kept]


def _runs(flags):
    """[start, length] of each stretch of equal values."""
    runs = []
    for i, flag in enumerate(flags):
        if runs and flags[i - 1] == flag:
            runs[-1][1] += 1
        else:
            runs.append([i, 1])
    return runs


def loud_bars(levels):
    """Which bars are loud, from their loudness in dB, in sections of 4 bars or more."""
    if not levels:
        return []
    smooth = [
        sum(window) / len(window)
        for window in (levels[max(i - 1, 0) : i + 2] for i in range(len(levels)))
    ]
    middle = median(smooth)
    loud = [level > middle for level in smooth]
    while len(runs := _runs(loud)) > 1:
        start, length = min(runs, key=lambda run: run[1])
        if length >= MIN_SECTION_BARS:
            break
        loud[start : start + length] = [not loud[start]] * length
    return loud


def _rested(beats, end, t, gap_s):
    """Whether a move may start at t after one that ended at `end`."""
    if end is None:
        return True
    between = bisect_right(beats, t + 1e-3) - bisect_right(beats, end + 1e-3)
    return t - end >= gap_s - 1e-6 and between >= MIN_GAP_BEATS


def steps(beats, downbeats, per_bar):
    """(time, bar number) of each place a move may start: bar starts, and half bars if asked."""
    found = []
    for bar, start in enumerate(downbeats):
        found.append((start, bar))
        if per_bar < 2:
            continue
        first = bisect_right(beats, start - 1e-3)
        stop = downbeats[bar + 1] if bar + 1 < len(downbeats) else float("inf")
        inside = bisect_right(beats, stop - 1e-3) - first
        if inside >= BAR_BEATS:  # a short bar has no room in the middle
            found.append((beats[first + BAR_BEATS // 2], bar))
    return found


def make_events(beats, downbeats, loud, difficulty="medium", seed=1):
    """Moves for one song. `loud` says for each bar start whether its bar is loud."""
    if len(loud) != len(downbeats):
        raise ValueError("need one loudness flag for each bar")
    level = DIFFICULTIES[difficulty]
    rng = random.Random(f"{seed}:{difficulty}")
    beats = [round(t, 3) for t in beats]
    downbeats = [round(t, 3) for t in downbeats]

    slots = steps(beats, downbeats, level.steps_per_bar)
    events = []
    end = None  # when the last move is over
    last_move = None
    part = 0  # of ROUND, for the loud bars
    done = 0  # moves made in that part
    i = 0
    while i < len(slots):
        t, bar = slots[i]
        intro = t < INTRO_S
        if intro or not loud[bar]:
            move = "squat"
        elif ROUND[part] == "punch":
            move = "punch_right" if done % 2 else "punch_left"
        else:
            move = ROUND[part]

        switch = {last_move, move} == {"jump", "squat"}
        gap = SWITCH_GAP_S if switch else level.min_gap_s
        if t < LEAD_IN_S or not _rested(beats, end, t, gap):
            i += 1
            continue

        if not intro and loud[bar]:
            done += 1
            wanted = {"jump": level.jumps_in_a_row, "punch": level.punches_in_a_row}
            if done >= wanted.get(ROUND[part], 1):
                part, done = (part + 1) % len(ROUND), 0

        last_move = move
        if move in HELD:
            last = bar + level.run_bars
            if last >= len(downbeats):
                break
            end = downbeats[last]
            events.append({"t": t, "move": move, "dur": round(end - t, 3)})
            while i < len(slots) and slots[i][0] <= end:
                i += 1
        else:
            end = t
            events.append({"t": t, "move": move})
            if move == "jump":
                i += rng.choice(level.jump_steps)
            elif move == "squat":
                i += level.intro_squat_steps if intro else rng.choice(level.squat_steps)
            else:
                i += 1  # a punch every step
    return events


def dumps(song, events, offset_s=0.0, bars=()):
    """The chart as JSON with one event on each line, to edit by hand.

    `bars`, when each bar starts, is for drawing only and goes on the last line.
    """
    lines = ",\n".join("  " + json.dumps(event) for event in events)
    head = f'"song": {json.dumps(song, ensure_ascii=False)}, "offset_s": {offset_s}'
    tail = f', "bars": {json.dumps([round(t, 3) for t in bars])}' if bars else ""
    return f'{{{head}, "events": [\n{lines}\n]{tail}}}\n'
