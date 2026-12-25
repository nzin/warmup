"""Who is who with two players. The pose model finds bodies but does not number them.

Player 0 is on the left of the mirrored screen, which is the right of the camera picture.
"""

import math

from detector import HIPS, SHOULDERS

FORGET_S = 3.0  # unseen this long: the place in the picture no longer says who it was
SAME_PLACE = 0.2  # a lone body this near a player's last place is that player


def _middle(person):
    """Where a body is across the picture, from 0 to 1."""
    points = person[0]
    return sum(points[i][0] for i in SHOULDERS + HIPS) / len(SHOULDERS + HIPS)


class Seats:
    def __init__(self):
        self._last = [None, None]  # (x, when) of each player

    def assign(self, t, people):
        """The people of one frame, as [player 0, player 1], None for the one not seen.

        `people` holds (points, world) pairs, in no particular order.
        """
        self._last = [
            seen if seen and t - seen[1] <= FORGET_S else None for seen in self._last
        ]
        people = sorted(people[:2], key=_middle, reverse=True)
        if len(people) == 2:
            seated = min((people, people[::-1]), key=self._distance)  # ties: by side
        elif people:
            seated = [None, None]
            seated[self._seat_of(_middle(people[0]))] = people[0]
        else:
            seated = [None, None]
        for player, person in enumerate(seated):
            if person:
                self._last[player] = (_middle(person), t)
        return list(seated)

    def _distance(self, seated):
        """How far two bodies would have moved, seated this way."""
        return sum(
            math.dist((_middle(person),), (seen[0],))
            for person, seen in zip(seated, self._last)
            if seen
        )

    def _seat_of(self, x):
        by_side = 0 if x > 0.5 else 1
        known = [player for player in (0, 1) if self._last[player]]
        if not known:
            return by_side
        nearest = min(known, key=lambda player: abs(self._last[player][0] - x))
        if len(known) == 2 or abs(self._last[nearest][0] - x) <= SAME_PLACE:
            return nearest
        return 1 - nearest
