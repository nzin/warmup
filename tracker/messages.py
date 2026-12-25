"""Messages sent from the tracker to the game. Points are (x, y, visibility) in image space."""

import math

from detector import measure


def pose_message(seq, points, aspect, captured_at, now, detector, player=None):
    return _for_player(player, {
        "type": "pose",
        "seq": seq,
        "age_ms": round((now - captured_at) * 1000),
        "found": bool(points),
        "visible": measure(points, aspect) is not None,  # shoulders and hips
        "framing": detector.framing,
        "phase": detector.phase,
        "progress": round(detector.progress, 2),
        "motion": round(detector.motion, 3) if math.isfinite(detector.motion) else None,
        "raised": detector.raised,
        "running": detector.running,
        "aspect": round(aspect, 4),
        "points": [[round(x, 4), round(y, 4), round(v, 2)] for x, y, v in points],
    })


def move_message(move, now, player=None):
    message = {"type": "move", "move": move.name, "age_ms": round((now - move.t) * 1000)}
    return _for_player(player, message)


def _for_player(player, message):
    """With two players, say whose this is."""
    return message if player is None else {**message, "player": player}


def status_message(state, detail=""):
    return {"type": "status", "state": state, "detail": detail}
