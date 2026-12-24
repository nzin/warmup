"""Replay recordings through the detector and compare with what was called.

    uv run python evaluate.py recordings/*.jsonl
"""

import sys

import recording
from detector import Detector

SQUAT_TARGET, JUMP_TARGET = 19 / 20, 17 / 20  # shares of the calls
DECOY_JUMPS_ALLOWED = 2
SETTLE_S = 1.5  # after "stand still", time to actually stop


def replay(lines):
    """Return the calls [(t, label)] and the moves the detector finds."""
    detector, calls, moves = Detector(), [], []
    for line in lines:
        if "call" in line:
            if line["call"]:
                calls.append((line["t"], line["call"]))
        else:
            moves += detector.update(line["t"], line["points"], line["aspect"])
    return calls, moves


def score(calls, moves):
    """Each call owns the moves dated between it and the next call."""
    result = {
        "squats": 0, "squat_calls": 0, "jumps": 0, "jump_calls": 0,
        "extra_moves": 0, "still_false": 0, "decoy_jumps": 0, "decoy_squats": 0,
        "complete": any(label == "end" for _, label in calls),
        "misses": [],
    }
    ends = [t for t, _ in calls[1:]] + [float("inf")]
    for number, ((start, label), end) in enumerate(zip(calls, ends), 1):
        found = [move.name for move in moves if start <= move.t < end]
        if label in ("jump", "squat"):
            result[f"{label}_calls"] += 1
            if label in found:
                result[f"{label}s"] += 1
                found.remove(label)
            else:
                result["misses"].append((number, start, label, found[:]))
            result["extra_moves"] += len(found)
        elif label == "still_start":
            result["still_false"] += sum(
                start + SETTLE_S <= move.t < end for move in moves
            )
        elif label.startswith("decoy:"):
            result["decoy_jumps"] += found.count("jump")
            result["decoy_squats"] += found.count("squat")
    return result


def passes(result):
    return (
        result["complete"]
        and result["squats"] >= SQUAT_TARGET * result["squat_calls"]
        and result["jumps"] >= JUMP_TARGET * result["jump_calls"]
        and result["still_false"] == 0
        and result["decoy_jumps"] <= DECOY_JUMPS_ALLOWED
    )


def report(result):
    lines = [
        f"squats detected      {result['squats']}/{result['squat_calls']}",
        f"jumps detected       {result['jumps']}/{result['jump_calls']}",
        f"extra moves          {result['extra_moves']}",
        f"false while still    {result['still_false']}",
        f"false jumps, decoys  {result['decoy_jumps']}",
        f"squats during decoys {result['decoy_squats']}",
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
