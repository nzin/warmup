extends SceneTree
## Plays the game with real key events, without a window or sound card (about 25 s):
##   Godot --headless --path game -s tests/play_test.gd
## Needs the songs in assets/songs and their charts.

const Game := preload("res://scripts/game.gd")

var _game := Game.new()
var _failures := 0
var _checks := 0


func _init() -> void:
	_game.use_camera = false
	_game.settings_path = OS.get_temp_dir().path_join("warmup-test-settings.cfg")
	root.add_child.call_deferred(_game)
	_run.call_deferred()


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


func _run() -> void:
	await process_frame
	await process_frame
	_check(_game._state == "menu" and _game._songs.size() >= 2, "starts in the menu with songs")
	if _game._songs.size() < 2:
		return _end()

	await _tap(KEY_RIGHT)
	_check(_game._difficulty == 2, "right arrow: harder")
	await _tap(KEY_LEFT)
	await _tap(KEY_DOWN)
	_check(_game._selected == 1, "down arrow: next song")
	await _tap(KEY_UP)
	await _tap(KEY_ENTER)
	_check(_game._state == "play", "enter: play")

	var due: Dictionary = {}
	for event: Dictionary in _game._judge.events:
		if event.move != "still":
			due = event
			break
	var key: Key = KEY_UP if due.move == "jump" else KEY_DOWN
	while _game._clock.time() < due.t:
		await process_frame
	await _tap(key)
	_check(due.verdict == "Perfect", "arrow on time is perfect, got '%s'" % due.verdict)

	await _tap(KEY_SPACE)
	var frozen: float = _game._clock.time()
	await _wait(0.5)
	_check(is_equal_approx(_game._clock.time(), frozen), "space: the song stops")
	await _tap(KEY_SPACE)
	await _wait(0.5)
	_check(_game._clock.time() > frozen + 0.3, "space again: it goes on")

	await _tap(KEY_N)
	_check(_game._state == "break", "n: the song is over")
	await _wait(Game.BREAK_S + 0.5)
	_check(_game._state == "play" and _game._selected == 1, "the next song of the mix follows")
	_check(_game._clock.time() < 1.0, "from its beginning")

	await _tap(KEY_ESCAPE)
	_check(_game._state == "menu", "escape: back to the menu")
	_end()


func _end() -> void:
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
