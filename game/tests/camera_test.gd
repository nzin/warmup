extends SceneTree
## Plays the game by camera, this script standing in for the tracker over UDP, without a
## window or sound card (about 50 s):
##   Godot --headless --path game -s tests/camera_test.gd
## Needs the songs in assets/songs and their charts. Uses the tracker's port: close the game.

const Game := preload("res://scripts/game.gd")
const TimingTest := preload("res://scripts/timing_test.gd")
const TrackerLink := preload("res://scripts/tracker_link.gd")

const OFFSET_S := 0.2  # how late this player's jumps and camera are
const AGE_S := 0.6  # a move is reported this long after it was made

var _game := Game.new()
var _udp := PacketPeerUDP.new()
var _failures := 0
var _checks := 0

# What the stand-in tracker does.
var _phase := "ready"
var _raised := "none"
var _quits := 0
var _calibrations := 0
var _plan: Array[Dictionary] = []  # moves to make: {"t": song time, "move", "player"}
var _tracked := 1  # how many the stand-in tracker numbers
var _asked := []  # the numbers of players it was told
var _notes: Array = []  # what it was told to write down
var _phases := ["ready", "ready"]  # of two players
var _raised_by_second := "none"
var _settings := OS.get_temp_dir().path_join("warmup-camera-test.cfg")


func _init() -> void:
	DirAccess.remove_absolute(_settings)
	_game.launch_tracker = false
	_game.record_play = true
	_game.on_quit = func() -> void: _quits += 1
	_game.settings_path = _settings
	_udp.set_dest_address("127.0.0.1", TrackerLink.PORT)
	root.add_child.call_deferred(_game)
	_run.call_deferred()


func _send(message: Dictionary) -> void:
	_udp.put_packet(JSON.stringify(message).to_utf8_buffer())


## Like the tracker: a pose every frame, and each move some time after it was made.
func _process(_delta: float) -> bool:
	while _udp.get_available_packet_count() > 0:
		var command: Variant = JSON.parse_string(_udp.get_packet().get_string_from_utf8())
		if command is Dictionary and command.get("type") == "calibrate":
			_calibrations += 1
			_phase = "calibrating"
			create_timer(0.5).timeout.connect(func() -> void: _phase = "ready")
		elif command is Dictionary and command.get("type") == "players":
			_tracked = int(command.count)
			_asked.append(_tracked)
		elif command is Dictionary and command.get("type") == "note":
			_notes.append(command.note)
	for player in _tracked:
		var pose := {"type": "pose", "age_ms": 40, "found": true, "visible": true, "framing": "ok",
			"phase": _phase, "progress": 0.5, "raised": _raised, "aspect": 1.78, "points": []}
		if _tracked == 2:
			pose.player = player
			pose.phase = _phases[player] if _phase == "ready" else _phase
			pose.raised = _raised if player == 0 else _raised_by_second
		_send(pose)
	if _game._state == "play" and not _game._clock.is_paused():
		var t: float = _game._clock.time()
		while not _plan.is_empty() and t >= _plan[0].t + OFFSET_S + AGE_S:
			var made: Dictionary = _plan.pop_front()
			# Like the tracker, which dates a jump once its wind-up is over.
			var dated: float = made.t + OFFSET_S + (Game.Judge.JUMP_WINDUP_S if made.move == "jump" else 0.0)
			var move := {"type": "move", "move": made.move, "age_ms": roundi((t - dated) * 1000)}
			if _tracked == 2:
				move.player = made.get("player", 0)
			_send(move)
	return false


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAILED: " + what)


func _tap(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _until(done: Callable, limit_s: float) -> bool:
	var end := Time.get_ticks_msec() + int(limit_s * 1000)
	while not done.call() and Time.get_ticks_msec() < end:
		await process_frame
	return done.call()


## Holds hands up for a moment, then puts them down.
func _raise(hands: String, seconds: float = Game.HOLD_S + 0.3) -> void:
	await _wait(0.4)
	_raised = hands
	await _wait(seconds)
	_raised = "none"
	await _wait(0.4)


func _run() -> void:
	await _wait(0.5)
	if _game._songs.is_empty():
		_check(false, "needs songs")
		return _end()

	# The timing test: a player 200 ms late on every click.
	_plan.assign(TimingTest.events().map(func(event: Dictionary) -> Dictionary:
		return {"t": event.t, "move": "jump"}))
	await _tap(KEY_T)
	_check(_game._state == "ready", "t: wait for the player")
	_check(await _until(func() -> bool: return _game._state == "play", 5.0), "calibrated: the test starts")
	_check(_calibrations == 1, "the tracker was asked to calibrate, %d times" % _calibrations)
	_check(await _until(func() -> bool: return _game._state == "done", 30.0), "the test ends")
	_check(absf(_game._offset_s - OFFSET_S) < 0.05, "offset measured: %.3f" % _game._offset_s)
	var config := ConfigFile.new()
	_check(config.load(_settings) == OK and config.has_section_key("timing", "offset_s"), "and saved")
	await _tap(KEY_ENTER)

	# A song: the same player makes its first moves.
	await _tap(KEY_ENTER)
	_check(await _until(func() -> bool: return _game._state == "play", 5.0), "the song starts")
	var events: Array = _game._judges[0].events
	var asked: Array = events.slice(0, 2)
	_plan.assign(asked.map(func(event: Dictionary) -> Dictionary:
		return {"t": event.t, "move": event.move}))
	var last: float = asked[-1].t
	_check(await _until(func() -> bool: return _game._clock.time() > last + 2.0, last + 10.0), "plays on")
	for event: Dictionary in asked:
		_check(event.verdict == "Perfect", "%s on time, reported late: '%s'" % [event.move, event.verdict])
	var noted := func(key: String) -> Array:
		return _notes.filter(func(data: Dictionary) -> bool: return data.has(key))
	_check(noted.call("song").size() == 1, "saving the game: the song is noted")
	_check(noted.call("due").size() >= 2 and noted.call("due")[0].due == asked[0].move
		and is_equal_approx(noted.call("due")[0].at, asked[0].t), "each move as it comes")
	_check(noted.call("move").size() == 2 and noted.call("move")[0].verdict == "Perfect", "and each one seen")

	# Walking away stops the music until calibrated again.
	_phase = "framing"
	await _wait(0.3)
	var stopped: float = _game._clock.time()
	await _wait(0.5)
	_check(_game._clock.is_paused() and is_equal_approx(_game._clock.time(), stopped), "away: paused")
	await _tap(KEY_SPACE)
	_check(_game._clock.is_paused(), "space does not play on without the player")
	_phase = "ready"
	await _wait(0.5)
	_check(not _game._clock.is_paused() and _game._clock.time() > stopped, "back: plays on")

	await _tap(KEY_K)
	_check(not _game._by_camera, "k: keyboard from here on")
	await _tap(KEY_ESCAPE)
	_check(_game._state == "menu", "escape: menu")

	await _hands_only()
	_end()


## From the menu and back again without a key.
func _hands_only() -> void:
	_game._music = 0
	await _raise("right")
	_check(_game._row == Game.Row.PLAYERS, "right hand: next line")
	await _raise("right")
	var level: int = _game._difficulty
	await _raise("left", 3.0)
	_check(_game._difficulty == (level + 1) % 3, "left hand: next difficulty, once per raise")
	await _raise("right")
	await _raise("left")
	_check(_game._row == Game.Row.MUSIC and _game._music == 1, "left hand on Music: next song")
	await _raise("right")
	await _raise("left")
	_check(_game._language == "fr", "left hand on Language: French")
	var config := ConfigFile.new()
	config.load(_settings)
	_check(config.get_value("game", "difficulty", -1) == _game._difficulty
		and config.get_value("game", "language", "") == "fr", "both are remembered")
	await _raise("left")
	await _raise("left")
	await _raise("right")
	await _raise("right")
	_check(_game._language == "en" and _game._row == Game.Row.START, "and round to Start")
	await _two_players()

	await _raise("both", 0.5)
	_check(_game._state == "menu", "hands up briefly: nothing")
	await _raise("both")
	_check(await _until(func() -> bool: return _game._state == "play", 5.0), "both hands: play")

	# Let the first move go by, then stop with both hands.
	var first: Dictionary = _game._judges[0].events[0]
	await _until(func() -> bool: return first.verdict != "", first.t + first.dur + 5.0)
	await _raise("right", 4.0)
	_check(_game._state == "play", "one hand does not stop a song")
	await _raise("both", 1.5)
	_check(_game._state == "play", "nor both hands for a moment")
	await _raise("both", Game.STOP_HOLD_S + 0.5)
	_check(_game._state == "done" and _game._results.size() == 1, "both hands held: results")
	await _raise("both")
	_check(_game._state == "menu", "both hands again: menu")

	while _game._row != Game.Row.EXIT:
		await _raise("right")
	_check(_quits == 0, "Exit is only selected")
	await _raise("both")
	_check(_quits == 1, "both hands on Exit: quit")


## Two in front of the camera: the tracker is told, and each is judged on their own.
func _two_players() -> void:
	await _raise("right")
	await _raise("left", 3.0)
	_check(_game._players == 2, "left hand on Players: two, once per raise")
	_check(_asked == [2], "the tracker was told, once: %s" % [_asked])
	_raised_by_second = "right"
	await _wait(Game.HOLD_S + 0.3)
	_raised_by_second = "none"
	await _wait(0.4)
	_check(_game._row == Game.Row.LEVEL, "the second player's hands work the menu too")
	while _game._row != Game.Row.START:
		await _raise("right")

	_phases = ["ready", "framing"]
	await _raise("both")
	await _wait(1.0)
	_check(_game._state == "ready", "waits for the second player")
	_check("Player 2: " in _game._message.text, "saying who, got " + _game._message.text)
	_phases = ["ready", "ready"]
	_check(await _until(func() -> bool: return _game._state == "play", 5.0), "both in place: play")

	var mine: Dictionary = _game._judges[0].events[0]
	var theirs: Dictionary = _game._judges[1].events[1]
	_plan.assign([{"t": mine.t, "move": mine.move, "player": 0}, {"t": theirs.t, "move": theirs.move, "player": 1}])
	await _until(func() -> bool: return _game._clock.time() > theirs.t + 2.0, theirs.t + 10.0)
	_check(mine.verdict == "Perfect" and _game._judges[1].events[0].verdict == "Miss", "the first one's move")
	_check(theirs.verdict == "Perfect" and _game._judges[0].events[1].verdict == "Miss", "and the second's")

	_phases = ["ready", "framing"]
	await _wait(0.3)
	_check(_game._clock.is_paused(), "one leaves: paused")
	_phases = ["ready", "ready"]
	await _wait(0.5)
	_check(not _game._clock.is_paused(), "back: plays on")

	await _tap(KEY_ESCAPE)
	await _tap(KEY_T)
	_check(await _until(func() -> bool: return _game._state == "play", 5.0), "the timing test starts")
	_check(_tracked == 1 and _game._judges.size() == 1, "which one player takes")
	await _tap(KEY_ESCAPE)
	_check(await _until(func() -> bool: return _tracked == 2, 3.0), "and two again in the menu")
	await _raise("right")
	await _raise("left")
	_check(_game._players == 1 and await _until(func() -> bool: return _tracked == 1, 3.0), "back to one")
	await _raise("right")
	while _game._row != Game.Row.START:
		await _raise("right")


func _end() -> void:
	DirAccess.remove_absolute(_settings)
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
