"""Turns bar starts and loudness into moves. Pure logic: no audio and no model.

Every move starts on a bar start. An event plays at `t + offset_s` seconds into the song.
"""

import json
import random
from bisect import bisect_right
from dataclasses import dataclass
from statistics import median

LEAD_IN_S = 4.0  # nothing earlier: the player has to see the first note coming
INTRO_S = 30.0  # only stand still and slow squats until then
MIN_GAP_BEATS = 2
# The detector takes a squat followed by a jump within 0.6 s for the jump's knee bend,
# and ignores squats for 0.5 s after a landing.
MIN_GAP_S = 1.0
MIN_SECTION_BARS = 4
BAR_BEATS = 4


@dataclass(frozen=True)
class Difficulty:
    intro_squat_bars: int
    squat_bars: tuple  # bars from one squat to the next in quiet parts, picked at random
    jump_bars: tuple  # the same for jumps in loud parts
    jumps_in_a_row: int
    still_bars: int


DIFFICULTIES = {
    "easy": Difficulty(4, (4,), (2,), 3, 2),
    "medium": Difficulty(2, (2,), (1, 2), 4, 2),
    "hard": Difficulty(2, (1, 2), (1,), 4, 1),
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


def _rested(beats, end, t):
    """Whether a move may start at t after one that ended at `end`."""
    if end is None:
        return True
    between = bisect_right(beats, t + 1e-3) - bisect_right(beats, end + 1e-3)
    return t - end >= MIN_GAP_S - 1e-6 and between >= MIN_GAP_BEATS


def make_events(beats, downbeats, loud, difficulty="medium", seed=1):
    """Moves for one song. `loud` says for each bar start whether its bar is loud."""
    if len(loud) != len(downbeats):
        raise ValueError("need one loudness flag for each bar")
    level = DIFFICULTIES[difficulty]
    rng = random.Random(f"{seed}:{difficulty}")
    beats = [round(t, 3) for t in beats]
    downbeats = [round(t, 3) for t in downbeats]

    events = []
    end = None  # when the last move is over
    jumps = 0  # in a row
    intro_moves = 0
    i = 0
    while i < len(downbeats):
        t = downbeats[i]
        if t < LEAD_IN_S or not _rested(beats, end, t):
            i += 1
            continue

        intro = t < INTRO_S
        if intro:
            move = "still" if intro_moves % 3 == 0 else "squat"
            intro_moves += 1
        elif loud[i]:
            move = "still" if jumps >= level.jumps_in_a_row else "jump"
        else:
            move = "still" if jumps else "squat"  # recover after jumping

        if move == "still":
            last = i + level.still_bars
            if last >= len(downbeats):
                break
            end = downbeats[last]
            events.append({"t": t, "move": move, "dur": round(end - t, 3)})
            jumps = 0
            i = last + 1
        else:
            end = t
            events.append({"t": t, "move": move})
            if move == "jump":
                jumps += 1
                i += rng.choice(level.jump_bars)
            else:
                jumps = 0
                i += level.intro_squat_bars if intro else rng.choice(level.squat_bars)
    return events


def dumps(song, events, offset_s=0.0):
    """The chart as JSON with one event on each line, to edit by hand."""
    lines = ",\n".join("  " + json.dumps(event) for event in events)
    head = f'"song": {json.dumps(song, ensure_ascii=False)}, "offset_s": {offset_s}'
    return f'{{{head}, "events": [\n{lines}\n]}}\n'
