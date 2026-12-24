extends RefCounted
## Turns raised hands into choices: the same hands held up for a moment count once, and
## they must come down before the next.

const GAP_S := 0.25  # a shorter flicker does not count as a change

var hands := "none"  # "left", "right", "both" or "none"
var progress := 0.0  # of the hold under way, 0 to 1

var _armed := false
var _held_s := 0.0
var _gap_s := 0.0


func reset() -> void:
	hands = "none"
	progress = 0.0
	_armed = false
	_held_s = 0.0
	_gap_s = 0.0


## Call every frame with what is raised now. Returns the hands of a completed hold, once.
func feed(raised: String, delta: float, needed_s: float) -> String:
	if raised != hands:
		_gap_s += delta
		if hands != "none" and _gap_s < GAP_S:
			return ""
		hands = raised
		_held_s = 0.0
		progress = 0.0
	_gap_s = 0.0
	if hands == "none":
		_armed = true
	if hands == "none" or not _armed:
		return ""
	_held_s += delta
	progress = minf(_held_s / needed_s, 1.0)
	if progress < 1.0:
		return ""
	_armed = false
	progress = 0.0
	return hands
