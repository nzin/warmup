extends RefCounted
## Compares moves made with moves asked for. Times are seconds into the song.
## Fed by the keyboard, or by what the camera tracker sees.

const PERFECT_S := 0.15
const GOOD_S := 0.35
const SETTLE_S := 0.5  # watched holds: time to come to rest, not counted
const RUN_SETTLE_S := 1.2  # running is only seen after a few steps
const PERFECT_CALM := 0.8  # watched holds: share of the rest spent still
const GOOD_CALM := 0.6
const PERFECT_RUN := 0.7  # the same for runs: share of the rest spent running
const GOOD_RUN := 0.4

const Chart := preload("res://scripts/chart.gd")

var events: Array[Dictionary] = []  # the chart's, each with its "verdict" ("" until judged)
var counts := {"Perfect": 0, "Good": 0, "Miss": 0}
var watched := false  # holds are scored from watch(), not from the absence of presses
var late_s := 0.0  # a move may be reported this long after its window has closed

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
		if event.verdict != "":
			continue
		if event.move == "still":
			if not watched and t >= event.t and t <= event.t + event.dur:
				return _give(event, "Miss")  # moved while asked to stand still
		elif event.move == move and absf(t - event.t) <= GOOD_S:
			return _give(event, "Perfect" if absf(t - event.t) <= PERFECT_S else "Good")
	return ""


## What was seen at time t: was the player standing and not moving, or running?
func watch(t: float, calm: bool, running := false) -> void:
	for index in range(_next, events.size()):
		var event := events[index]
		if event.t + SETTLE_S > t:
			break
		var settle := RUN_SETTLE_S if event.move == "run" else SETTLE_S
		if event.move in Chart.HELD and event.verdict == "" and t >= event.t + settle and t <= event.t + event.dur:
			event.seen += 1
			event.done += int(running if event.move == "run" else calm)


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
			elif t <= event.t + GOOD_S + late_s:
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
	var run: bool = event.move == "run"
	if not run and not watched:
		return "Perfect"  # no key was pressed
	var share: float = float(event.done) / maxi(event.seen, 1)
	if share >= (PERFECT_RUN if run else PERFECT_CALM):
		return "Perfect"
	return "Good" if share >= (GOOD_RUN if run else GOOD_CALM) else "Miss"


func _give(event: Dictionary, verdict: String) -> String:
	event.verdict = verdict
	counts[verdict] += 1
	return verdict
