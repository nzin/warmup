"""The spoken recording session: what to call out, and when.

Each call carries a label that is saved with the recording, so that it can be scored later.
"""

import random

JUMPS = SQUATS = 10
PUNCHES = 12  # with each arm
RUNS = 5
RUN_S = 8.0
SENTENCES = {"jump": "Jump!", "squat": "Squat!", "punch_left": "Left!", "punch_right": "Right!"}
HINT_EVERY_S = 8.0
HINTS = {
    "no_one": "Stand in front of the camera.",
    "out_of_view": "I cannot see your hips. Step back.",
    "no_room": "Step back. I need room below your hips.",
    "ok": "Hold still.",
}


def script(seed=1):
    """(label, sentence, seconds before the next call)."""
    moves = ["jump"] * JUMPS + ["squat"] * SQUATS
    moves += ["punch_left", "punch_right"] * PUNCHES
    random.Random(seed).shuffle(moves)
    calls = [(None, "Ready. One move for each call. Left and right mean punch.", 6.0)]
    calls += [(move, SENTENCES[move], 3.0) for move in moves]
    calls += [("run", "Run on the spot!", RUN_S), ("run_end", "Stop.", 4.0)] * RUNS
    calls += [("still_start", "Now stand still.", 30.0), ("still_end", "Good.", 4.0)]
    for label, sentence in (
        ("toes", "Rise on your toes."),
        ("bend", "Bend over."),
        ("arms", "Raise both arms."),
        ("step", "Step forward, then back."),
        ("face", "Touch your face."),
    ):
        calls += [(f"decoy:{label}", sentence, 5.0)] * 3
    calls.append(("end", "All done. Thank you.", 3.0))
    return calls


def jumps_script():
    """Jumps only, the way a song asks for them: alone, quickly, and after other moves."""
    calls = [(None, "Ready. Jump on each call, as you would in the game.", 6.0)]
    calls += [("jump", "Jump!", 3.0)] * 15
    calls.append((None, "Now quicker.", 4.0))
    calls += ([("jump", "Jump!", 1.6)] * 4 + [(None, "Rest.", 4.0)]) * 3
    calls.append((None, "Now with other moves.", 4.0))
    others = (("squat", 2.5), ("punch_left", 1.8), ("punch_right", 1.8))
    for number in range(9):
        move, seconds = others[number % len(others)]
        calls += [(move, SENTENCES[move], seconds), ("jump", "Jump!", 2.5)]
    calls.append(("end", "All done. Thank you.", 3.0))
    return calls


class Session:
    def __init__(self, calls=None):
        self.calls = calls if calls is not None else script()
        self._index = 0
        self._next = 0.0
        self._hinting = False

    def step(self, t, phase, framing):
        """Return (label, sentence) when something is to be said at time t, else None."""
        if self._hinting and phase == "ready":  # calibrated: no need to sit out the hint
            self._hinting = False
            self._next = min(self._next, t + 1.0)
        if t < self._next:
            return None
        if phase != "ready":  # the script waits while the player is not calibrated
            if self._index >= len(self.calls):
                return None
            self._next = t + HINT_EVERY_S
            self._hinting = True
            return None, HINTS[framing]
        if self._index >= len(self.calls):
            return None
        label, sentence, seconds = self.calls[self._index]
        self._index += 1
        self._next = t + seconds
        return label, sentence

    def done(self, t):
        return self._index >= len(self.calls) and t >= self._next
