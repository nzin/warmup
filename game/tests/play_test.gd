extends SceneTree
## Plays the game with real key events, without a window or sound card (about 25 s):
##   Godot --headless --path game -s tests/play_test.gd
## Needs the songs in assets/songs and their charts.

const Game := preload("res://scripts/game.gd")

var _game := Game.new()
var _failures := 0
var _checks := 0
var _quits := 0


func _init() -> void:
	_game.use_camera = false
	_game.settings_path = OS.get_temp_dir().path_join("warmup-test-settings.cfg")
	DirAccess.remove_absolute(_game.settings_path)
	_game.on_quit = func() -> void: _quits += 1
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


## A menu line as it reads: "Level     < hard >", with the arrows when they show.
func _line(row: int) -> String:
	var title: String = _game._names[row].text
	if not _game._values.has(row):
		return title
	var value: String = _game._values[row].text
	var arrows: bool = _game._arrows[row][0].self_modulate.a > 0.0
	return "%s     %s" % [title, "< %s >" % value if arrows else value]


## Where the names of the menu end, and where its values start.
func _columns() -> Array:
	var ends := {}
	var starts := {}
	for row: int in _game._values:
		var title: Label = _game._names[row]
		ends[roundi(title.global_position.x + title.size.x)] = true
		starts[roundi(_game._values[row].global_position.x)] = true
	return [ends.keys(), starts.keys()]


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _hold_run_key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = Game.RUN_KEY
	event.physical_keycode = Game.RUN_KEY
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


## The new moves with keys: the song's own are swapped for a few that are due at once.
func _punch_and_run() -> void:
	var own: Game.Judge = _game._judges[0]
	var start: float = _game._clock.time() + 0.5
	var events: Array[Dictionary] = [{"t": start, "move": "punch_left", "dur": 0.0},
		{"t": start + 0.6, "move": "punch_right", "dur": 0.0}, {"t": start + 1.2, "move": "run", "dur": 2.0}]
	_game._judges[0] = Game.Judge.new(events)
	_game._tracks[0].events = _game._judges[0].events
	for hit: Array in [[start, KEY_LEFT], [start + 0.6, KEY_RIGHT]]:
		while _game._clock.time() < hit[0]:
			await process_frame
		await _tap(hit[1])
	_hold_run_key(true)
	while _game._clock.time() < start + 3.4:
		await process_frame
	_hold_run_key(false)
	var verdicts := _game._judges[0].events.map(func(event: Dictionary) -> String: return event.verdict)
	_check(verdicts == ["Perfect", "Perfect", "Perfect"], "left, right and R held: punches and a run, got %s" % [verdicts])
	_game._judges[0] = own
	_game._tracks[0].events = own.events


## Messages at the milestones of a combo, set up by hand rather than played.
func _long_combo() -> void:
	_game._combos[0] = 3
	_game._show_verdict(0, "Good")
	_check(_game._cheer.said(0) == "", "nothing at 4")
	_game._show_verdict(0, "Perfect")
	_check(_game._cheer.said(0) == "WARMING UP!", "at 5, got " + _game._cheer.said(0))
	_check(not _game._cheer.cheering(), "no crowd for a small one")
	_game._combos[0] = 39
	_game._show_verdict(0, "Good")
	_check(_game._cheer.said(0) == "CROSSFIT LEGEND!", "at 40, got " + _game._cheer.said(0))
	_check(_game._cheer.cheering(), "the crowd cheers")
	_check(_game._backdrop._energy_goal == 1.0, "and the backdrop is at its liveliest")
	await _wait(3.0)
	_check(_game._cheer.said(0) == "" and _game._cheer.get_child_count() == 0, "gone when its time is up")
	_game._combos[0] = 9
	_game._show_verdict(0, "Miss")
	_check(_game._cheer.said(0) == "", "a short combo lost: nothing")
	_game._combos[0] = 10
	_game._show_verdict(0, "Miss")
	_check(_game._cheer.said(0) == "KEEP GOING!", "a long one lost, got " + _game._cheer.said(0))


func _run() -> void:
	await process_frame
	await process_frame
	_check(_game._state == "menu" and _game._songs.size() >= 2, "starts in the menu with songs")
	if _game._songs.size() < 2:
		return _end()

	_check(_game._row == Game.Row.START and _line(Game.Row.START) == "> Start <", "on Start")
	await _tap(KEY_RIGHT)
	_check(_game._difficulty == 1 and _game._music == 0, "left and right do nothing there")
	var columns := _columns()
	_check(columns[0].size() == 1 and columns[1].size() == 1, "names and values in two columns, got %s" % [columns])
	_check(columns[1][0] == columns[0][0] + Game.COLUMN_GAP + Game.ARROW_W, "with one gap between them, got %s" % [columns])
	await _tap(KEY_DOWN)
	_check(_columns() == columns, "which stay put when the arrows show")
	_check(_line(Game.Row.PLAYERS) == "Players     < 1 >", "one player, got " + _line(Game.Row.PLAYERS))
	await _tap(KEY_DOWN)
	await _tap(KEY_RIGHT)
	_check(_game._difficulty == 2 and _line(Game.Row.LEVEL) == "Level     < hard >", "level, right: harder")
	await _tap(KEY_LEFT)
	await _tap(KEY_DOWN)
	await _tap(KEY_RIGHT)
	_check(_game._music == 1 and _game._songs[1].title in _line(Game.Row.MUSIC), "music, right: next song")
	await _tap(KEY_LEFT)
	await _tap(KEY_LEFT)
	_check(_game._music == _game._songs.size() - 1, "left from the first song: the last")
	await _tap(KEY_RIGHT)
	await _tap(KEY_DOWN)
	await _tap(KEY_RIGHT)
	_check(_line(Game.Row.LANGUAGE) == "Langue     < Français >", "language: French, got " + _line(Game.Row.LANGUAGE))
	_check(_columns() == columns, "and with longer words, %s" % [_columns()])
	_check(_game._heading.text == "BOUGES TON POPOTIN" and root.title == "Bouges ton popotin",
		"the game's French name, got %s / %s" % [_game._heading.text, root.title])
	_check(_line(Game.Row.START) == "Commencer" and _line(Game.Row.LEVEL) == "Niveau     moyen", "all the menu in it")
	var config := ConfigFile.new()
	config.load(_game.settings_path)
	_check(config.get_value("game", "language", "") == "fr", "which is remembered")
	_check(config.get_value("game", "song", "") == _game._songs[0].name, "as is the song")
	await _tap(KEY_RIGHT)
	_check(_line(Game.Row.LANGUAGE) == "Idioma     < Español >", "then Spanish")
	await _tap(KEY_RIGHT)
	_check(_line(Game.Row.LANGUAGE) == "Language     < English >", "then English again")
	_check(_game._heading.text == "SHAKE YOUR BOOTY", "under its English name")
	for step in 4:
		await _tap(KEY_UP)
	await _tap(KEY_ENTER)
	_check(_game._state == "play", "enter on Start: play")

	var due: Dictionary = {}
	for event: Dictionary in _game._judges[0].events:
		if event.move == "jump" or event.move == "squat":
			due = event
			break
	var key: Key = KEY_UP if due.move == "jump" else KEY_DOWN
	while _game._clock.time() < due.t:
		await process_frame
	await _tap(key)
	_check(due.verdict == "Perfect", "arrow on time is perfect, got '%s'" % due.verdict)
	await _punch_and_run()
	await _long_combo()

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

	_game._combos[0] = 19
	_game._show_verdict(0, "Perfect")
	await _tap(KEY_ESCAPE)
	_check(_game._state == "menu", "escape: back to the menu")
	_check(_game._cheer.said(0) == "", "with no message left over")
	_check(not _game._cheer.cheering() and _game._backdrop._energy_goal == 0.0
		and _game._backdrop._hue_goal == 0.0, "and the crowd quiet, the backdrop as usual")

	# The last song of the mix, skipped after one hit, ends in the results.
	var last: int = 0
	while last + 1 < _game._songs.size() and _game._songs[last + 1].in_mix:
		last += 1
	_game._music = last
	await _tap(KEY_ENTER)
	for event: Dictionary in _game._judges[0].events:
		if event.move == "jump" or event.move == "squat":
			due = event
			break
	while _game._clock.time() < due.t:
		await process_frame
	await _tap(KEY_UP if due.move == "jump" else KEY_DOWN)
	await _tap(KEY_N)
	_check(_game._state == "done" and _game._results_view.visible, "after the last song: results")
	_check(_game._results.size() == 1 and _game._results[0].counts.Perfect >= 1, "with what was played")
	await _tap(KEY_ENTER)
	_check(_game._state == "menu", "enter: back to the menu")
	await _two_players()

	_check(_game._row == Game.Row.START and _game._music == last, "back on Start, the same song chosen")
	await _tap(KEY_UP)
	_check(_game._row == Game.Row.EXIT, "up from Start: Exit")
	await _tap(KEY_ENTER)
	_check(_quits == 1, "enter on Exit quits")
	_end()


## A key where it is on the keyboard, which is how the first of two players is read.
func _tap_at(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame


## Two at one keyboard: a lane and a score each. Ends back in the menu, on Start.
func _two_players() -> void:
	var last: int = _game._music
	await _tap(KEY_DOWN)
	await _tap(KEY_RIGHT)
	_check(_line(Game.Row.PLAYERS) == "Players     < 2 >", "players: two, got " + _line(Game.Row.PLAYERS))
	_check("Player 1: W A S D, E to run" in _game._hint.text, "with their keys, got " + _game._hint.text)
	var config := ConfigFile.new()
	config.load(_game.settings_path)
	_check(config.get_value("game", "players", 0) == 2, "which is remembered")
	await _tap(KEY_ENTER)
	_check(_game._state == "play" and _game._judges.size() == 2, "two judges")
	_check(_game._tracks[0].visible and _game._tracks[1].visible, "two lanes")
	_check(_game._tracks[0]._lane.position.x < 0.0 and _game._tracks[1]._lane.position.x > 0.0, "side by side")
	_check(_game._scores[1].visible and _game._scores[1].text.begins_with("Player 2"), "and two scores")

	var due: Dictionary = {}
	for event: Dictionary in _game._judges[0].events:
		if event.move == "jump" or event.move == "squat":
			due = event
			break
	var index: int = _game._judges[0].events.find(due)
	var second: Dictionary = _game._judges[1].events[index]
	while _game._clock.time() < due.t:
		await process_frame
	await _tap_at(KEY_W if due.move == "jump" else KEY_S)
	_check(due.verdict == "Perfect" and second.verdict == "", "the first one's key is theirs alone, got '%s' '%s'" % [
		due.verdict, second.verdict])
	_game._combos = [4, 9]
	_game._show_verdict(0, "Perfect")
	_game._show_verdict(1, "Perfect")
	_check(_game._cheer.said(0) == "WARMING UP!" and _game._cheer.said(1) == "SHAKE IT!",
		"a message each, got %s / %s" % [_game._cheer.said(0), _game._cheer.said(1)])
	await _tap(KEY_UP if due.move == "jump" else KEY_DOWN)
	_check(second.verdict != "", "the arrows are the second's")

	await _tap(KEY_N)
	var result: Dictionary = _game._results[0]
	_check(_game._state == "done" and result.counts.Perfect == 1 and result.has("other"), "a result each")
	_check(result.other.counts.Perfect + result.other.counts.Good == 1, "both counted")
	var view: Game.ResultsView = _game._results_view
	_check(view._grid.columns == 7 and view._summary.text.begins_with("Player 1: Hit"), "side by side")
	_check("\nPlayer 2: Hit" in view._summary.text, "and summed up, got " + view._summary.text)
	await _tap(KEY_ENTER)
	await _tap(KEY_DOWN)
	await _tap(KEY_LEFT)
	_check(_line(Game.Row.PLAYERS) == "Players     < 1 >" and _game._music == last, "back to one")
	await _tap(KEY_UP)
	await _tap(KEY_ENTER)
	_check(_game._judges.size() == 1 and not _game._tracks[1].visible, "one lane again")
	_check(_game._tracks[0]._lane.position.x == 0.0, "in the middle")
	await _tap(KEY_ESCAPE)


func _end() -> void:
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)
