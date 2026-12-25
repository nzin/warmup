"""Turns bar starts and loudness into moves. Pure logic: no audio and no model.

Every move starts on a bar start, or on a half bar where the difficulty allows it. An event plays at `t + offset_s` seconds into the song.
"""

import json
import random
from bisect import bisect_right
from dataclasses import dataclass
from statistics import median

LEAD_IN_S = 1.8  # nothing earlier: the first move is on the first bar from here
INTRO_S = 30.0  # warming up until then: no jumping or running
# What may come in each part, and how often each is picked. "punch" is either arm.
CALM = {"squat": 1, "punch": 1}  # the intro and quiet parts
LOUD = {"jump": 3, "squat": 2, "punch": 3, "run": 1}
GROUP = (1, 2)  # the same kind of move this many times, then another kind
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
    intro_steps: int  # steps from one move to the next
    calm_steps: tuple  # the same in quiet parts, picked at random
    loud_steps: tuple  # and after a jump or a squat in loud parts: a punch takes one step
    run_bars: int


DIFFICULTIES = {
    "easy": Difficulty(1, 1.0, 4, (4,), (2,), 2),
    "medium": Difficulty(1, 1.0, 2, (2,), (1, 2), 4),
    "hard": Difficulty(2, 0.9, 2, (1, 2), (1,), 4),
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


def _pick(rng, weights, last):
    """A kind of move other than the last one, the heavier ones more often."""
    kinds = [kind for kind in weights if kind != last]
    return rng.choices(kinds, [weights[kind] for kind in kinds])[0]


def make_events(beats, downbeats, loud, difficulty="medium", seed=1):
    """Moves for one song. `loud` says for each bar start whether its bar is loud.

    Moves come in short groups of one kind, in an order picked at random, so that the same
    kind is never there more than twice in a row.
    """
    if len(loud) != len(downbeats):
        raise ValueError("need one loudness flag for each bar")
    level = DIFFICULTIES[difficulty]
    rng = random.Random(f"{seed}:{difficulty}")
    beats = [round(t, 3) for t in beats]
    downbeats = [round(t, 3) for t in downbeats]

    slots = steps(beats, downbeats, level.steps_per_bar)
    events = []
    end = None  # when the last move is over
    last_move = last_kind = None
    kind, left = None, 0  # of the group under way, and how many it still has
    arm = rng.choice(("left", "right"))  # of the next punch
    i = 0
    while i < len(slots):
        t, bar = slots[i]
        intro = t < INTRO_S
        weights = LOUD if loud[bar] and not intro else CALM
        if bar + level.run_bars >= len(downbeats):  # no room left for a run
            weights = {k: w for k, w in weights.items() if k != "run"}
        if left == 0 or kind not in weights:
            kind = _pick(rng, weights, last_kind)
            left = 1 if kind == "run" else rng.choice(GROUP)
        move = f"punch_{arm}" if kind == "punch" else kind

        switch = {last_move, move} == {"jump", "squat"}
        gap = SWITCH_GAP_S if switch else level.min_gap_s
        if t < LEAD_IN_S or not _rested(beats, end, t, gap):
            i += 1
            continue

        last_move, last_kind = move, kind
        left -= 1
        if kind == "punch":
            # The other arm next, mostly: now and then the same one again.
            arm = {"left": "right", "right": "left"}[arm] if rng.random() < 0.8 else arm
        if move in HELD:
            end = downbeats[bar + level.run_bars]
            events.append({"t": t, "move": move, "dur": round(end - t, 3)})
            while i < len(slots) and slots[i][0] <= end:
                i += 1
            continue
        end = t
        events.append({"t": t, "move": move})
        if intro:
            i += level.intro_steps
        elif not loud[bar]:
            i += rng.choice(level.calm_steps)
        else:
            i += 1 if kind == "punch" else rng.choice(level.loud_steps)
    return events


def dumps(song, events, offset_s=0.0, bars=()):
    """The chart as JSON with one event on each line, to edit by hand.

    `bars`, when each bar starts, is for drawing only and goes on the last line.
    """
    lines = ",\n".join("  " + json.dumps(event) for event in events)
    head = f'"song": {json.dumps(song, ensure_ascii=False)}, "offset_s": {offset_s}'
    tail = f', "bars": {json.dumps([round(t, 3) for t in bars])}' if bars else ""
    return f'{{{head}, "events": [\n{lines}\n]{tail}}}\n'
