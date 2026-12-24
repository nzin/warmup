"""Turns tracked body points into moves. Pure logic: no camera and no clock of its own.

Only shoulders and hips decide moves, because feet do not fit in the frame. Raised hands,
which work the menus, are read from the arms.
Heights are measured from the calibrated standing position, in torso lengths, up positive.
"""

import math
from collections import deque
from dataclasses import dataclass
from statistics import median

POINT_COUNT = 33
NOSE = 0
ARM_CHAINS = (("left", 11, 13, 15), ("right", 12, 14, 16))  # shoulder, elbow, wrist
SHOULDERS = (11, 12)
ARMS = (13, 14, 15, 16)
HIPS = (23, 24)
MIN_VISIBILITY = 0.5


@dataclass(frozen=True)
class Settings:
    calibration_s: float = 3.0
    room_below_hips: float = 0.7  # frame needed under the hips to squat into
    smoothing_s: float = 0.05

    jump_rise: float = 0.2  # toe rises reach 0.13, real jumps 0.3 and more
    jump_floor: float = 0.05  # below this the body is down again
    jump_onset_s: float = 0.2  # floor to rise: slower is not a jump
    jump_air_s: float = 0.8
    torso_tolerance: float = 0.15  # beyond this the player moved nearer or further

    # Leaning forward, the hips drop far less than the shoulders: real squats start
    # at 0.27, bending over reaches 0.15.
    squat_hips: float = 0.2
    squat_shoulders: float = 0.25
    squat_release: float = 0.1
    squat_confirm_s: float = 0.6  # a jump within this time means the dip was its wind-up
    landing_s: float = 0.5  # knees bend on landing: not a squat

    still_window_s: float = 0.3
    still_speed: float = 0.25  # torso lengths per second
    still_band: float = 0.15
    still_hold_s: float = 1.0

    adapt_range: float = 0.3
    adapt_s: float = 2.0
    lost_s: float = 3.0  # out of view this long: calibrate again


@dataclass(frozen=True)
class Move:
    name: str
    t: float  # when the movement passed its threshold, not when it was confirmed


@dataclass(frozen=True)
class Body:
    x: float
    shoulder_y: float
    hip_y: float
    torso: float


def _visible(point):
    x, y, visibility = point
    return visibility >= MIN_VISIBILITY and 0.0 <= x <= 1.0 and 0.0 <= y <= 1.0


def raised_hands(points):
    """The player's raised hands: "left", "right", "both" or "none".

    A hand is up when its wrist is above the nose, or its elbow above the shoulder, which
    still shows when the hand is out of the top of the picture.
    """
    if len(points) != POINT_COUNT:
        return "none"

    def above(point, other):
        return min(point[2], other[2]) >= MIN_VISIBILITY and point[1] < other[1]

    up = [
        side
        for side, shoulder, elbow, wrist in ARM_CHAINS
        if above(points[wrist], points[NOSE]) or above(points[elbow], points[shoulder])
    ]
    return "both" if len(up) == 2 else up[0] if up else "none"


def measure(points, aspect):
    """Middle of the shoulders and hips, in image heights. None if any is out of view."""
    if len(points) != POINT_COUNT or not all(_visible(points[i]) for i in SHOULDERS + HIPS):
        return None
    shoulder_x, shoulder_y = (sum(points[i][axis] for i in SHOULDERS) / 2 for axis in (0, 1))
    hip_x, hip_y = (sum(points[i][axis] for i in HIPS) / 2 for axis in (0, 1))
    torso = math.hypot((shoulder_x - hip_x) * aspect, shoulder_y - hip_y)
    if torso < 0.02:
        return None
    return Body(hip_x * aspect, shoulder_y, hip_y, torso)


def framing(points, aspect, room_below_hips=Settings.room_below_hips):
    """Whether the player stands well enough to calibrate, and if not, why."""
    if not points:
        return "no_one"
    body = measure(points, aspect)
    if body is None:
        return "out_of_view"
    if 1.0 - body.hip_y < room_below_hips * body.torso:
        return "no_room"
    return "ok"


def _blend(old, new, weight):
    return Body(*(a + (b - a) * weight for a, b in zip(vars(old).values(), vars(new).values())))


class Detector:
    def __init__(self, settings=Settings()):
        self.settings = settings
        self.framing = "no_one"
        self.raised = "none"
        self._reset()

    def _reset(self):
        self.phase = "framing"  # then "calibrating", then "ready"
        self.progress = 0.0
        self.baseline = None
        self.motion = 0.0
        self.calm = False  # standing and not moving, right now
        self.still = False  # calm for a while
        self._samples = []
        self._smooth = None
        self._last_t = None
        self._last_seen = 0.0
        self._history = deque()
        self._still_since = None
        self._clear_moves()

    def _clear_moves(self):
        self._low_t = None  # last time the body was not above standing height
        self._jump_t = None  # take-off of a jump not yet landed
        self._elevated = False  # above standing for another reason: wait to come down
        self._squat_t = None  # squat not yet confirmed
        self._squatting = False
        self._landed_t = -math.inf

    def recalibrate(self):
        """Forget where the player stood: the next quiet seconds set it again."""
        self._reset()

    def update(self, t, points, aspect):
        """Feed one frame captured at time t. Returns the moves confirmed by it."""
        self.framing = framing(points, aspect, self.settings.room_below_hips)
        self.raised = raised_hands(points)
        body = measure(points, aspect)
        if body is None:
            self._lose_sight(t)
            return []

        dt = 0.0 if self._last_t is None else max(t - self._last_t, 0.0)
        self._last_t = self._last_seen = t
        if self._smooth is None:
            self._smooth = body
        else:
            self._smooth = _blend(self._smooth, body, 1 - math.exp(-dt / self.settings.smoothing_s))

        if self.baseline is None:
            self._calibrate(t, body)
            return []

        self._measure_motion(t, points, aspect)
        moves = self._moves(t, self._smooth)
        self._judge_stillness(t, self._smooth)
        self._adapt(dt, self._smooth)
        return moves

    def _lose_sight(self, t):
        self._clear_moves()
        self._history.clear()
        self._smooth = self._last_t = self._still_since = None
        self.calm = self.still = False
        if self.baseline is None:
            self.phase, self.progress = "framing", 0.0
            self._samples.clear()
        elif t - self._last_seen > self.settings.lost_s:
            self._reset()

    def _calibrate(self, t, body):
        if self.framing != "ok" or self.raised != "none":  # arms lift the shoulders
            self.phase, self.progress = "framing", 0.0
            self._samples.clear()
            return
        if self._samples:
            first = self._samples[0][1]
            moved = max(abs(body.hip_y - first.hip_y) / 0.1, abs(body.x - first.x) / 0.2)
            if moved > first.torso:
                self._samples.clear()
        self._samples.append((t, body))
        self.phase = "calibrating"
        self.progress = min((t - self._samples[0][0]) / self.settings.calibration_s, 1.0)
        if self.progress >= 1.0:
            columns = zip(*(vars(sample).values() for _, sample in self._samples))
            self.baseline = Body(*(median(column) for column in columns))
            self._samples.clear()
            self.phase = "ready"

    def _heights(self, body):
        base = self.baseline
        return (
            (base.shoulder_y - body.shoulder_y) / base.torso,
            (base.hip_y - body.hip_y) / base.torso,
        )

    def _moves(self, t, body):
        s = self.settings
        shoulders, hips = self._heights(body)
        rise = min(shoulders, hips)  # both have to go up
        scale = body.torso / self.baseline.torso
        same_distance = abs(scale - 1) <= s.torso_tolerance
        moves = []

        if rise < s.jump_floor:
            if self._jump_t is not None and t - self._jump_t <= s.jump_air_s:
                moves.append(Move("jump", self._jump_t))
                self._landed_t = t
            self._jump_t = None
            self._elevated = False
            self._low_t = t
        elif rise >= s.jump_rise and self._jump_t is None and not self._elevated:
            if same_distance and self._low_t is not None and t - self._low_t <= s.jump_onset_s:
                self._jump_t = t
                self._squat_t = None  # the dip before it was the wind-up
                self._squatting = False
            else:
                self._elevated = True
        if self._jump_t is not None and (not same_distance or t - self._jump_t > s.jump_air_s):
            self._jump_t = None
            self._elevated = True

        if self._squatting:
            self._squatting = hips <= -s.squat_release
        elif (
            hips <= -s.squat_hips
            and shoulders <= -s.squat_shoulders
            and scale <= 1 + s.torso_tolerance  # leaning forward shortens the torso: allowed
            and t - self._landed_t >= s.landing_s
            and self._jump_t is None
        ):
            self._squatting = True
            self._squat_t = t
        if self._squat_t is not None and t - self._squat_t >= s.squat_confirm_s:
            moves.append(Move("squat", self._squat_t))
            self._squat_t = None
        return moves

    def _measure_motion(self, t, points, aspect):
        """Average speed of the upper body over a short window, which hides jitter."""
        now = {
            i: (points[i][0] * aspect, points[i][1])
            for i in SHOULDERS + ARMS + HIPS
            if _visible(points[i])
        }
        self._history.append((t, now))
        while len(self._history) > 2 and t - self._history[1][0] >= self.settings.still_window_s:
            self._history.popleft()
        then_t, then = self._history[0]
        shared = now.keys() & then.keys()
        if t - then_t < self.settings.still_window_s * 0.8 or not shared:
            self.motion = math.inf  # not enough history to call it still
            return
        distance = sum(math.dist(now[i], then[i]) for i in shared) / len(shared)
        self.motion = distance / self.baseline.torso / (t - then_t)

    def _judge_stillness(self, t, body):
        s = self.settings
        standing = all(abs(height) < s.still_band for height in self._heights(body))
        self.calm = standing and self.motion < s.still_speed
        if not self.calm:
            self._still_since = None
        elif self._still_since is None:
            self._still_since = t
        self.still = self._still_since is not None and t - self._still_since >= s.still_hold_s

    def _adapt(self, dt, body):
        """Follow a player who drifts, but only while quiet and near standing height."""
        s = self.settings
        quiet = self.motion < s.still_speed and self._jump_t is None and not self._squatting
        quiet = quiet and self.raised == "none"
        if quiet and all(abs(height) < s.adapt_range for height in self._heights(body)):
            self.baseline = _blend(self.baseline, body, 1 - math.exp(-dt / s.adapt_s))
