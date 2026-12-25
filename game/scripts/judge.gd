extends RefCounted
## Compares moves made with moves asked for. Times are seconds into the song.
## Fed by the keyboard, or by what the camera tracker sees.

const PERFECT_S := 0.15
const GOOD_S := 0.35
# The camera dates a jump at take-off, a third of a second after the knees start to bend,
# where a squat is dated as soon as the body is down. So a jump may be this much later.
const JUMP_WINDUP_S := 0.25
const RUN_SETTLE_S := 1.2  # running is only seen after a few steps: not counted
const PERFECT_RUN := 0.7  # runs: share of the rest spent running
const GOOD_RUN := 0.4

const Chart := preload("res://scripts/chart.gd")

var events: Array[Dictionary] = []  # the chart's, each with its "verdict" ("" until judged)
var counts := {"Perfect": 0, "Good": 0, "Miss": 0}
var late_s := 0.0  # a move may be reported this long after its window has closed
var windup_s := 0.0  # JUMP_WINDUP_S for the camera; a key has none

var _next := 0  # the first event that may still be waiting


func _init(chart_events: Array[Dictionary]) -> void:
	for event in chart_events:
		var copy := event.duplicate()
		copy.merge({"verdict": "", "seen": 0, "done": 0})  # looks at a hold, and good ones
		events.append(copy)


## A jump, squat or punch made at time t. Returns the verdict it earned, or "" if nothing was due.
func press(move: String, t: float) -> String:
	for index in range(_next, events.size()):
		var event := events[index]
		if event.t > t + GOOD_S:
			break
		if event.verdict != "" or event.move != move:
			continue
		var off: float = t - event.t
		if move == "jump" and off > 0.0:
			off = maxf(off - windup_s, 0.0)
		if absf(off) <= GOOD_S:
			return _give(event, "Perfect" if absf(off) <= PERFECT_S else "Good")
	return ""


## Seconds from the nearest time this move was asked for to time t, late being positive.
## INF if it was never asked for.
func lateness(move: String, t: float) -> float:
	var nearest := INF
	for event in events:
		if event.move == move and absf(t - event.t) < absf(nearest):
			nearest = t - event.t
	return nearest


## What was seen at time t: was the player running?
func watch(t: float, running: bool) -> void:
	for index in range(_next, events.size()):
		var event := events[index]
		if event.t + RUN_SETTLE_S > t:
			break
		if event.move in Chart.HELD and event.verdict == "" and t <= event.t + event.dur:
			event.seen += 1
			event.done += int(running)


## Call as the song plays. Returns the verdicts of the events that time t has just settled.
func update(t: float) -> Array[String]:
	var settled: Array[String] = []
	while _next < events.size():
		var event := events[_next]
		if event.verdict == "":
			if event.move in Chart.HELD:
				if t <= event.t + event.dur + late_s:
					break
				settled.append(_give(event, _held(event)))
			elif t <= event.t + GOOD_S + late_s + (windup_s if event.move == "jump" else 0.0):
				break
			else:
				settled.append(_give(event, "Miss"))
		_next += 1
	return settled


## For each kind of move, how many of those judged so far were hit.
func by_move() -> Dictionary:
	var found := {}
	for move in Chart.MOVES:
		found[move] = {"hit": 0, "of": 0}
	for event in events:
		if event.verdict != "":
			found[event.move].of += 1
			found[event.move].hit += int(event.verdict != "Miss")
	return found


## The verdict for a hold that has run to its end.
func _held(event: Dictionary) -> String:
	var share: float = float(event.done) / maxi(event.seen, 1)
	if share >= PERFECT_RUN:
		return "Perfect"
	return "Good" if share >= GOOD_RUN else "Miss"


func _give(event: Dictionary, verdict: String) -> String:
	event.verdict = verdict
	counts[verdict] += 1
	return verdict
