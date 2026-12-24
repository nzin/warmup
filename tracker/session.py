"""The spoken recording session: what to call out, and when.

Each call carries a label that is saved with the recording, so that it can be scored later.
"""

import random

JUMPS = SQUATS = 20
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
    random.Random(seed).shuffle(moves)
    calls = [(None, "Ready. One move for each call.", 4.0)]
    calls += [(move, f"{move.capitalize()}!", 3.5) for move in moves]
    calls += [("still_start", "Now stand still.", 30.0), ("still_end", "Good.", 4.0)]
    for label, sentence in (
        ("toes", "Rise on your toes."),
        ("bend", "Bend over."),
        ("arms", "Raise both arms."),
        ("step", "Step forward, then back."),
    ):
        calls += [(f"decoy:{label}", sentence, 5.0)] * 3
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
