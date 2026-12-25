extends SceneTree
## Godot --headless --path game -s tests/run_tests.gd

const Chart := preload("res://scripts/chart.gd")
const Judge := preload("res://scripts/judge.gd")
const TimingTest := preload("res://scripts/timing_test.gd")
const HandHold := preload("res://scripts/hand_hold.gd")
const ResultsView := preload("res://scripts/results_view.gd")
const HighwayView := preload("res://scripts/highway_view.gd")
const CameraPlayer := preload("res://scripts/camera_player.gd")
const Texts := preload("res://scripts/texts.gd")
const SongClock := preload("res://scripts/song_clock.gd")
const Cheer := preload("res://scripts/cheer.gd")
const Backdrop := preload("res://scripts/backdrop.gd")
const Cheers := preload("res://sounds/crowd_cheer.wav")
const Silhouette := preload("res://scripts/silhouette.gd")

var _failures := 0
var _checks := 0


func _init() -> void:
	for test: Callable in [_hits_and_misses, _punches_and_runs, _waits_for_the_camera,
			_jumps_have_a_wind_up, _combo_milestones, _song_colours, _silhouette_trail, _crowd_cheer,
			_timing_test, _hand_holds, _results, _reads_a_chart, _rejects_bad_charts,
			_highway_places_moves, _highway_shows_verdicts, _highway_bar_lines,
			_every_text_is_translated, _translated,
			_clock_after_a_wait]:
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


func _punches_and_runs() -> void:
	var judge := _judge_of([[10.0, "punch_left"], [12.0, "punch_right"], [14.0, "run", 4.0], [20.0, "run", 4.0], [26.0, "run", 4.0]])
	_check(judge.press("punch_right", 10.0) == "", "the other arm is the wrong move")
	_check(judge.press("punch_left", 10.0) == "Perfect", "a left punch")
	_check(judge.press("punch_right", 12.2) == "Good", "a right punch")
	# From 1.2 s in, running for all, half and none of ten looks.
	for hold: Array in [[14.0, 10], [20.0, 5], [26.0, 0]]:
		judge.watch(hold[0] + 0.8, false)  # not up to speed yet: not counted
		for look in 10:
			judge.watch(hold[0] + 1.3 + look * 0.25, look < hold[1])
	_check(judge.update(17.0).is_empty(), "a run is judged at its end")
	_check(judge.update(40.0) == ["Perfect", "Good", "Miss"], "by the share of it spent running")
	_check(judge.by_move().run == {"hit": 2, "of": 3}, "runs counted")
	var results: Array[Dictionary] = [{"moves": judge.by_move()}]
	_check(ResultsView.summary(results) == "Hit 80%     Punches 2/2     Run 2/3", "punches together, got " + ResultsView.summary(results))


func _waits_for_the_camera() -> void:
	var judge := _judge_of([[10.0, "jump"], [12.0, "squat"]])
	judge.late_s = 1.0
	_check(judge.update(11.3).is_empty(), "no miss while a report may still come")
	_check(judge.press("jump", 10.05) == "Perfect", "a late report, dated when the move was made")
	_check(judge.update(13.4) == ["Miss"], "a miss once it cannot come")


func _jumps_have_a_wind_up() -> void:
	var judge := _judge_of([[10.0, "jump"], [12.0, "squat"], [14.0, "jump"], [16.0, "jump"], [18.0, "jump"]])
	judge.windup_s = Judge.JUMP_WINDUP_S
	judge.late_s = 1.0
	_check(judge.press("jump", 10.38) == "Perfect", "a jump dated after its wind-up is on time")
	_check(judge.press("squat", 12.38) == "", "a squat has none")
	_check(judge.press("jump", 14.58) == "Good", "and later still is good")
	_check(judge.press("jump", 15.6) == "", "early is as strict as ever")
	_check(judge.press("jump", 16.62) == "", "too late all the same")
	_check(is_equal_approx(judge.lateness("jump", 16.62), 0.62), "how late, got %f" % judge.lateness("jump", 16.62))
	_check(judge.update(19.5) == ["Miss", "Miss"], "the squat and the third jump")
	_check(judge.update(19.65) == ["Miss"], "the last waits as long as its wind-up allows")


func _combo_milestones() -> void:
	var reached := range(1, 101).filter(func(combo: int) -> bool: return Cheer.level_for(combo) > 0)
	_check(reached == [5, 10, 20, 40, 60, 80, 100], "milestones, got %s" % [reached])
	_check(reached.map(Cheer.level_for) == [1, 2, 3, 4, 3, 3, 3], "louder up to 40")
	var cheer := Cheer.new()
	Texts.install()
	TranslationServer.set_locale("en")
	_check(cheer.words(40) == "Crossfit legend!", "at 40")
	_check(cheer.words(60) == "Unstoppable! ×60", "and after it")
	TranslationServer.set_locale("fr")
	_check(cheer.words(20) == "Popotin en feu !", "in French")
	TranslationServer.set_locale("en")
	cheer.free()


func _song_colours() -> void:
	var backdrop := Backdrop.new()
	var hues := []
	for number in range(1, 14):
		backdrop.song("warmup-%02d" % number)
		hues.append(snappedf(backdrop._hue_goal, 0.001))
	var seen := {}
	for hue: float in hues:
		seen[hue] = true
	_check(seen.size() == 13, "a colour for each song of the mix, got %s" % [hues])
	backdrop.song("another tune")
	var first: float = backdrop._hue_goal
	backdrop.song("")
	_check(backdrop._hue_goal == 0.0, "the usual colours with no song")
	backdrop.song("another tune")
	_check(backdrop._hue_goal == first, "another song keeps its own")
	backdrop.free()


func _crowd_cheer() -> void:
	_check(Cheers.get_length() > 1.0 and Cheers.get_length() < 3.0,
		"a short cheer, got %.1f s" % Cheers.get_length())


func _silhouette_trail() -> void:
	var figure := Silhouette.new()
	var points := []
	for index in 33:
		points.append([0.5, 0.5, 1.0])
	var seen := {"points": points, "visible": true, "phase": "ready", "player": 1}
	figure.show_pose(seen)
	figure.show_pose(seen)
	_check(figure._trails[1].size() == 2, "the silhouette remembers where it was")
	OS.delay_msec(int(Silhouette.TRAIL_S * 1000) + 50)
	figure.show_pose(seen)
	_check(figure._trails[1].size() == 1, "but not for long")
	figure.show_pose({"points": [], "player": 1})
	_check(figure._trails[1].is_empty(), "and not once it is gone")
	figure.show_pose(seen)
	figure.clear()
	_check(figure._trails.is_empty() and figure._people.is_empty(), "clear forgets everyone")
	figure.free()


func _timing_test() -> void:
	var jumps: Array[float] = []
	for index in 6:
		jumps.append(TimingTest.click_time(index) + Judge.JUMP_WINDUP_S + 0.2 + 0.01 * (index % 3))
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
	var judge := _judge_of([[10.0, "jump"], [12.0, "squat"], [14.0, "run", 2.0], [20.0, "jump"]])
	judge.press("jump", 10.0)
	judge.watch(15.5, true)
	judge.update(17.0)
	var moves := judge.by_move()
	_check(moves.jump == {"hit": 1, "of": 1}, "moves not yet judged are left out")
	_check(moves.squat == {"hit": 0, "of": 1} and moves.run == {"hit": 1, "of": 1}, "by move")
	var results: Array[Dictionary] = [{"moves": moves}, {"moves": moves}]
	_check(ResultsView.summary(results) == "Hit 67%     Jumps 2/2     Squats 0/2     Run 2/2", "summary")


func _write(text: String) -> String:
	var path := OS.get_temp_dir().path_join("warmup-test-chart.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _reads_a_chart() -> void:
	var chart := Chart.read(_write('{"song": "~/a.mp3", "offset_s": 0.5, "events": ['
		+ '{"t": 8, "move": "run", "dur": 4}, {"t": 4, "move": "jump"}]}'))
	_check(chart.song == OS.get_environment("HOME").path_join("a.mp3"), "~ is the home folder")
	_check(chart.events[0] == {"t": 4.5, "move": "jump", "dur": 0.0}, "sorted, offset added")
	_check(chart.events[1].dur == 4.0, "a hold keeps its length")
	_check(chart.bars.is_empty(), "bar starts may be left out")
	var barred := Chart.read(_write('{"song": "a.mp3", "offset_s": 0.5, "events": [], "bars": [1, 3]}'))
	_check(barred.bars == ([1.5, 3.5] as Array[float]), "bar starts, offset added")
	_check(Chart.song_path("assets/x.mp3") == Chart.repo_dir().path_join("assets/x.mp3"), "relative path")


func _rejects_bad_charts() -> void:
	for text: String in ['[]', '{"song": "a.mp3"}', '{"song": "a.mp3", "events": [{"t": 1, "move": "fly"}]}']:
		_check(Chart.read(_write(text)).is_empty(), "rejects " + text)


func _highway_of(judge: Judge) -> HighwayView:
	var highway := HighwayView.new()
	highway.events = judge.events
	return highway


func _highway_places_moves() -> void:
	var highway := _highway_of(_judge_of([[10.0, "jump"], [12.0, "run", 2.0]]))
	var jump: Node3D = highway._notes[0].node
	var hold: Node3D = highway._notes[1].node
	highway.show_time(4.0)
	_check(not jump.visible and not hold.visible, "nothing further off than the look-ahead")
	highway.show_time(8.0)
	_check(jump.visible and is_equal_approx(jump.position.z, -2.0 * HighwayView.SPEED), "two seconds up the highway")
	highway.show_time(10.0)
	_check(is_zero_approx(jump.position.z), "on the line at its time")
	highway.show_time(13.0)
	var strip: MeshInstance3D = highway._notes[1].strip
	_check(hold.visible and is_zero_approx(hold.position.z), "a hold waits on the line")
	_check(is_equal_approx((strip.mesh as BoxMesh).size.z, HighwayView.SPEED), "with what is left of it, one second")
	highway.show_time(14.1)
	_check(not hold.visible, "and goes when it is over")
	highway.free()
	highway = _highway_of(_judge_of([[10.0, "punch_left"], [11.0, "punch_right"], [12.0, "run", 2.0]]))
	var left: Label3D = highway._notes[0].label
	var right: Label3D = highway._notes[1].label
	_check(left.text == "LEFT PUNCH" and left.position.x < 0.0, "a left punch comes down the left")
	_check(right.text == "RIGHT PUNCH" and right.position.x > 0.0, "and a right one the right")
	highway.show_time(13.0)
	var run: Node3D = highway._notes[2].node
	_check(run.visible and is_zero_approx(run.position.z), "a run waits on the line too")
	highway.free()


func _highway_shows_verdicts() -> void:
	var judge := _judge_of([[10.0, "jump"], [20.0, "squat"]])
	var highway := _highway_of(judge)
	var jump: Node3D = highway._notes[0].node
	var squat: Node3D = highway._notes[1].node
	var squat_label: Label3D = highway._notes[1].label
	judge.press("jump", 9.9)
	highway.show_time(9.9)
	_check(not jump.visible and highway._flash > 0.0, "a hit clears the move and flashes the line")
	highway.show_time(20.2)
	_check(squat.visible and squat_label.modulate.a < 1.0, "a move past the line fades")
	judge.update(30.0)
	highway.show_time(20.2)
	_check(squat.visible and squat_label.modulate.a < 0.3, "more so when missed")
	highway.show_time(20.6)
	_check(not squat.visible, "and then it is gone")
	highway.free()


func _highway_bar_lines() -> void:
	var highway := HighwayView.new()
	highway.bars = [1.0, 3.0, 4.0, 6.0] as Array[float]  # a half bar in the middle
	var lines := highway._lines.map(func(line: Vector2) -> String: return "%.1f%s" % [line.x, "!" if line.y == 1.0 else ""])
	_check(lines == ["1.0!", "1.5", "2.0", "2.5", "3.0!", "3.5", "4.0!", "4.5", "5.0", "5.5", "6.0!"],
		"bar starts and the beats between, got %s" % [lines])
	var floor_node: MeshInstance3D = highway._lane.get_child(0)
	highway.events = [{"t": 1.0, "move": "squat", "dur": 0.0, "verdict": ""}] as Array[Dictionary]
	var name_label: Label3D = highway._notes[0].label
	_check(floor_node.material_override.render_priority < mini(name_label.outline_render_priority,
		name_label.render_priority), "the floor is not drawn over the names")
	highway.show_time(3.0)
	var on_line := highway._line_nodes.filter(func(node: MeshInstance3D) -> bool:
		return node.visible and is_zero_approx(node.position.z))
	_check(on_line.size() == 1 and on_line[0].scale.z == 3.0, "a bar line, wider than the rest, crosses on time")
	highway.free()


## The %d, %s and %% of a sentence, which its translations must keep in the same order.
func _blanks(text: String) -> String:
	var found := RegEx.create_from_string("%[ds%]").search_all(text)
	return "".join(found.map(func(match_: RegExMatch) -> String: return match_.get_string()))


func _every_text_is_translated() -> void:
	for english: String in Texts.WORDS:
		for words: String in Texts.WORDS[english]:
			_check(words != "" and _blanks(words) == _blanks(english), "translation of " + english)
	# What the scripts pass to tr() as it is, and what they build it from.
	var used: Array[String] = ["Perfect", "Good", "Miss"]
	used.append_array(Chart.LABELS.values())
	used.append_array(ResultsView.GROUPS.keys())
	used.append_array(Chart.DIFFICULTIES)
	var quoted := RegEx.create_from_string("(?:\\btr|translate|_fail)\\(\"((?:[^\"\\\\]|\\\\.)*)\"")
	for file in DirAccess.get_files_at("res://scripts"):
		if file.get_extension() == "gd":
			for found in quoted.search_all(FileAccess.get_file_as_string("res://scripts/" + file)):
				used.append(found.get_string(1).c_unescape())
	_check(used.size() > 40, "found the texts, %d" % used.size())
	for english in used:
		_check(Texts.WORDS.has(english), "no translation for " + english)


func _translated() -> void:
	Texts.install()
	TranslationServer.set_locale("fr")
	var pose := {"found": true, "phase": "calibrating", "visible": true, "framing": "ok", "progress": 0.4}
	_check(CameraPlayer.say(CameraPlayer.advice(pose)) == "Ne bouge plus... 40%", "camera advice in French")
	var moves := {"jump": {"hit": 1, "of": 2}, "squat": {"hit": 0, "of": 0}, "run": {"hit": 0, "of": 0}}
	var results: Array[Dictionary] = [{"moves": moves}]
	_check(ResultsView.summary(results) == "Réussite 50%     Sauts 1/2", "results in French")
	TranslationServer.set_locale("es")
	_check(CameraPlayer.say(CameraPlayer.advice(pose)) == "No te muevas... 40%", "and in Spanish")
	TranslationServer.set_locale("en")
	_check(ResultsView.summary(results) == "Hit 50%     Jumps 1/2", "and English back")


## As measured on the first song, 8 s after the game started: the audio had not mixed for 5 s.
func _clock_after_a_wait() -> void:
	_check(SongClock.position_at(0.003, 4.943) < 0.11, "the song does not start seconds ahead")
	_check(is_equal_approx(SongClock.position_at(2.0, 0.008), 2.008), "between mixes, time goes on")
