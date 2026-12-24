extends SceneTree
## Godot --headless --path game -s tests/run_tests.gd

const Chart := preload("res://scripts/chart.gd")
const Judge := preload("res://scripts/judge.gd")
const TimingTest := preload("res://scripts/timing_test.gd")
const HandHold := preload("res://scripts/hand_hold.gd")
const ResultsView := preload("res://scripts/results_view.gd")

var _failures := 0
var _checks := 0


func _init() -> void:
	for test: Callable in [_hits_and_misses, _still, _waits_for_the_camera, _watched_holds,
			_timing_test, _hand_holds, _results, _reads_a_chart, _rejects_bad_charts]:
		test.call()
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAILED: " + what)


func _judge_of(moves: Array) -> Judge:
	var events: Array[Dictionary] = []
	for move: Array in moves:
		events.append({"t": move[0], "move": move[1], "dur": move[2] if move.size() > 2 else 0.0})
	return Judge.new(events)


func _hits_and_misses() -> void:
	var judge := _judge_of([[10.0, "jump"], [12.0, "squat"], [14.0, "jump"], [16.0, "squat"]])
	_check(judge.press("jump", 5.0) == "", "a press with nothing due is ignored")
	_check(judge.press("squat", 10.0) == "", "the wrong move is ignored")
	_check(judge.press("jump", 10.1) == "Perfect", "within 150 ms is perfect")
	_check(judge.press("jump", 10.1) == "", "a move counts once")
	_check(judge.press("squat", 11.7) == "Good", "within 350 ms, early, is good")
	_check(judge.update(14.3).is_empty(), "not a miss while still in time")
	_check(judge.update(14.4) == ["Miss"], "too late is a miss")
	_check(judge.press("squat", 16.4) == "", "a late press earns nothing")
	_check(judge.update(20.0) == ["Miss"], "the last one is missed too")
	_check(judge.counts == {"Perfect": 1, "Good": 1, "Miss": 2}, "counts")


func _still() -> void:
	var judge := _judge_of([[10.0, "still", 4.0], [16.0, "still", 4.0]])
	_check(judge.update(13.9).is_empty(), "not settled before the end")
	_check(judge.update(14.1) == ["Perfect"], "standing still to the end is perfect")
	_check(judge.press("jump", 17.0) == "Miss", "moving during a hold spoils it")
	_check(judge.update(21.0).is_empty(), "and it is judged once")


func _waits_for_the_camera() -> void:
	var judge := _judge_of([[10.0, "jump"], [12.0, "squat"]])
	judge.watched = true
	judge.late_s = 1.0
	_check(judge.update(11.3).is_empty(), "no miss while a report may still come")
	_check(judge.press("jump", 10.05) == "Perfect", "a late report, dated when the move was made")
	_check(judge.update(13.4) == ["Miss"], "a miss once it cannot come")


func _watched_holds() -> void:
	var judge := _judge_of([[10.0, "still", 4.0], [20.0, "still", 4.0], [30.0, "still", 4.0], [40.0, "still", 4.0]])
	judge.watched = true
	# From half a second in, calm for all, 70 %, 30 % and none of ten looks.
	for hold: Array in [[10.0, 10], [20.0, 7], [30.0, 3]]:
		judge.watch(hold[0] + 0.2, false)  # still settling: not counted
		for look in 10:
			judge.watch(hold[0] + 0.6 + look * 0.3, look < hold[1])
	_check(judge.press("jump", 11.0) == "", "a jump does not decide a watched hold")
	_check(judge.update(50.0) == ["Perfect", "Good", "Miss", "Miss"], "scored by the share held")


func _timing_test() -> void:
	var jumps: Array[float] = []
	for index in 6:
		jumps.append(TimingTest.click_time(index) + 0.2 + 0.01 * (index % 3))
	jumps.append(3.0)  # nearer no click than the answer to the first
	var result := TimingTest.measure(jumps)
	_check(result.count == 6 and is_equal_approx(result.offset_s, 0.21), "median lag, got %s" % result)
	jumps.resize(4)
	_check(not TimingTest.measure(jumps).has("offset_s"), "four jumps are not enough")
	var stream := TimingTest.click_track()
	_check(is_equal_approx(stream.get_length(), TimingTest.click_time(TimingTest.CLICKS - 1) + 2.0), "click track")


## Feeds the same hands for some seconds, in tenths; returns what was chosen.
func _held(hold: HandHold, raised: String, seconds: float) -> Array[String]:
	var chosen: Array[String] = []
	for step in roundi(seconds * 10):
		var result := hold.feed(raised, 0.1, 1.0)
		if result != "":
			chosen.append(result)
	return chosen


func _hand_holds() -> void:
	var hold := HandHold.new()
	_check(_held(hold, "both", 3.0).is_empty(), "hands already up count only after coming down")
	_held(hold, "none", 0.5)
	_check(_held(hold, "both", 0.8).is_empty(), "not before the time is up")
	_check(_held(hold, "both", 3.0) == ["both"], "then once")
	_held(hold, "none", 0.5)
	_held(hold, "right", 0.6)
	_held(hold, "none", 0.1)
	_check(_held(hold, "right", 0.5) == ["right"], "a flicker does not start again")
	_held(hold, "none", 0.5)
	_held(hold, "left", 0.6)
	_check(_held(hold, "both", 1.0).is_empty(), "the second hand starts the count again")
	_check(_held(hold, "both", 0.5) == ["both"], "for both hands")


func _results() -> void:
	var judge := _judge_of([[10.0, "jump"], [12.0, "squat"], [14.0, "still", 2.0], [20.0, "jump"]])
	judge.press("jump", 10.0)
	judge.update(17.0)
	var moves := judge.by_move()
	_check(moves.jump == {"hit": 1, "of": 1}, "moves not yet judged are left out")
	_check(moves.squat == {"hit": 0, "of": 1} and moves.still == {"hit": 1, "of": 1}, "by move")
	var results: Array[Dictionary] = [{"moves": moves}, {"moves": moves}]
	_check(ResultsView.summary(results) == "Hit 67%     Jumps 2/2     Squats 0/2     Still 2/2", "summary")


func _write(text: String) -> String:
	var path := OS.get_temp_dir().path_join("warmup-test-chart.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _reads_a_chart() -> void:
	var chart := Chart.read(_write('{"song": "~/a.mp3", "offset_s": 0.5, "events": ['
		+ '{"t": 8, "move": "still", "dur": 4}, {"t": 4, "move": "jump"}]}'))
	_check(chart.song == OS.get_environment("HOME").path_join("a.mp3"), "~ is the home folder")
	_check(chart.events[0] == {"t": 4.5, "move": "jump", "dur": 0.0}, "sorted, offset added")
	_check(chart.events[1].dur == 4.0, "a hold keeps its length")
	_check(Chart.song_path("assets/x.mp3") == Chart.repo_dir().path_join("assets/x.mp3"), "relative path")


func _rejects_bad_charts() -> void:
	for text: String in ['[]', '{"song": "a.mp3"}', '{"song": "a.mp3", "events": [{"t": 1, "move": "fly"}]}']:
		_check(Chart.read(_write(text)).is_empty(), "rejects " + text)
