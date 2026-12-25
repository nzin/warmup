"""Replay recordings through the detector and compare with what was called.

    uv run python evaluate.py recordings/*.jsonl
"""

import sys

import recording
from detector import Detector

SQUAT_TARGET, JUMP_TARGET = 19 / 20, 17 / 20  # shares of the calls
PUNCH_TARGET, RUN_TARGET = 16 / 20, 4 / 5
DECOY_JUMPS_ALLOWED = DECOY_PUNCHES_ALLOWED = 2
SETTLE_S = 1.5  # after "stand still" or "run", time to actually do it
RUN_SHARE = 0.6  # of the rest of a run call spent running
ANSWER_S = 4.0  # a call may be answered this late: after the next call, if they come quickly
CALLED = {"jump": "jump", "squat": "squat", "punch_left": "punch", "punch_right": "punch"}
PLURAL = {"jump": "jumps", "squat": "squats", "punch": "punches"}


def replay(lines):
    """The calls [(t, label)], the moves the detector finds and [(t, running)]."""
    detector, calls, moves, running = Detector(), [], [], []
    for line in lines:
        if "call" in line:
            if line["call"]:
                calls.append((line["t"], line["call"]))
        else:
            world = line.get("world", ())  # recordings made before punches have none
            moves += detector.update(line["t"], line["points"], line["aspect"], world)
            running.append((line["t"], detector.running))
    return calls, moves, running


def answers(calls, moves):
    """The move answering each call, by the call's number, and the moves answering none."""
    taken, free = {}, sorted(moves, key=lambda move: move.t)
    for number, (start, label) in enumerate(calls, 1):
        for move in free:
            if label in CALLED and move.name == label and start <= move.t < start + ANSWER_S:
                taken[number] = move
                free.remove(move)
                break
    return taken, free


def score(calls, moves, running=()):
    """Each call takes the first move of its kind that follows it. What is left over belongs
    to the call it came after."""
    taken, free = answers(calls, moves)
    result = {
        "squats": 0, "squat_calls": 0, "jumps": 0, "jump_calls": 0,
        "punches": 0, "punch_calls": 0, "runs": 0, "run_calls": 0,
        "extra_moves": 0, "still_false": 0, "false_runs": 0,
        "decoy_jumps": 0, "decoy_squats": 0, "decoy_punches": 0,
        "complete": any(label == "end" for _, label in calls),
        "misses": [],
    }
    ends = [t for t, _ in calls[1:]] + [float("inf")]
    for number, ((start, label), end) in enumerate(zip(calls, ends), 1):
        found = [move.name for move in free if start <= move.t < end]
        ran = [now for t, now in running if start + SETTLE_S <= t < end]
        if label == "run":
            result["run_calls"] += 1
            if ran and sum(ran) >= RUN_SHARE * len(ran):
                result["runs"] += 1
            else:
                result["misses"].append((number, start, label, found[:]))
            result["extra_moves"] += len(found)
            continue
        if label != "run_end":  # the player is still stopping then
            result["false_runs"] += any(now for t, now in running if start <= t < end)
        if label in CALLED:
            group = CALLED[label]
            result[f"{group}_calls"] += 1
            if number in taken:
                result[PLURAL[group]] += 1
            else:
                result["misses"].append((number, start, label, found[:]))
            result["extra_moves"] += len(found)
        elif label == "still_start":
            result["still_false"] += sum(
                start + SETTLE_S <= move.t < end for move in free
            )
        elif label.startswith("decoy:"):
            result["decoy_jumps"] += found.count("jump")
            result["decoy_squats"] += found.count("squat")
            result["decoy_punches"] += sum(name.startswith("punch") for name in found)
    return result


def passes(result):
    return (
        result["complete"]
        and result["squats"] >= SQUAT_TARGET * result["squat_calls"]
        and result["jumps"] >= JUMP_TARGET * result["jump_calls"]
        and result["punches"] >= PUNCH_TARGET * result["punch_calls"]
        and result["runs"] >= RUN_TARGET * result["run_calls"]
        and result["still_false"] == 0
        and result["false_runs"] == 0
        and result["decoy_jumps"] <= DECOY_JUMPS_ALLOWED
        and result["decoy_punches"] <= DECOY_PUNCHES_ALLOWED
    )


def report(result):
    lines = [
        f"squats detected      {result['squats']}/{result['squat_calls']}",
        f"jumps detected       {result['jumps']}/{result['jump_calls']}",
        f"punches detected     {result['punches']}/{result['punch_calls']}",
        f"runs detected        {result['runs']}/{result['run_calls']}",
        f"extra moves          {result['extra_moves']}",
        f"false while still    {result['still_false']}",
        f"running when not     {result['false_runs']}",
        f"false jumps, decoys  {result['decoy_jumps']}",
        f"squats during decoys {result['decoy_squats']}",
        f"punches, decoys      {result['decoy_punches']}",
        "targets met" if passes(result) else "targets NOT met",
    ]
    if not result["complete"]:
        lines.append("(the session was stopped before the end)")
    for number, t, label, found in result["misses"]:
        lines.append(f"  missed {label} (call {number}, at {t:.1f} s), saw {found or 'nothing'}")
    return "\n".join(lines)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    for path in sys.argv[1:]:
        print(path)
        print(report(score(*replay(recording.read(path)))))
