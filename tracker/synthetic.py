"""A drawn-by-code figure that stands, squats and jumps, to test the game without a camera."""

import math
import time

ASPECT = 16 / 9
LEAD_S = 4.0  # stands this long first, so the tracker can calibrate

# Standing pose as {point index: (x, y)}. The person's left side is on the image's right.
_STANDING = {
    0: (0.500, 0.20),
    11: (0.545, 0.30), 12: (0.455, 0.30),
    13: (0.570, 0.41), 14: (0.430, 0.41),
    15: (0.580, 0.51), 16: (0.420, 0.51),
    23: (0.525, 0.52), 24: (0.475, 0.52),
    25: (0.530, 0.68), 26: (0.470, 0.68),
    27: (0.532, 0.84), 28: (0.468, 0.84),
    29: (0.528, 0.86), 30: (0.472, 0.86),
    31: (0.548, 0.87), 32: (0.452, 0.87),
}


def figure(t):
    """Points at time t. Each 6 s cycle: stand, squat (2-3 s), stand, jump (4-4.6 s)."""
    phase = t % 6.0
    squat = math.sin(math.pi * (phase - 2.0)) if 2.0 <= phase < 3.0 else 0.0
    jump = math.sin(math.pi * (phase - 4.0) / 0.6) if 4.0 <= phase < 4.6 else 0.0

    points = []
    for index in range(33):
        x, y = _STANDING.get(index, _STANDING[0])  # face points sit on the nose
        if index <= 24:
            y += 0.14 * squat
        elif index <= 26:
            y += 0.05 * squat
            x += math.copysign(0.03 * squat, x - 0.5)
        points.append((x, y - 0.08 * jump, 1.0))
    return points


def people(t, players=1):
    """(points, world) of each figure at time t. Two stand side by side, out of step."""
    if players == 1:
        return [(figure(t), [])]  # no 3D
    return [
        ([(x + side, y, v) for x, y, v in figure(max(t - late, 0.0))], [])
        for side, late in ((0.2, 0.0), (-0.2, 3.0))
    ]


def frames(fps=30, players=lambda: 1):
    start = time.monotonic()
    while True:
        captured_at = time.monotonic()
        yield people(max(captured_at - start - LEAD_S, 0.0), players()), ASPECT, captured_at
        time.sleep(1 / fps)
