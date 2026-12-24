extends Node
## Pick a song, watch its moves scroll to the music, and make them in front of the camera
## (or with the keyboard). Songs of the warm-up mix follow one another.
##
## Options, given after "--" on the command line:
##   --song=NAME         start this song straight away
##   --difficulty=NAME   easy, medium (default) or hard
##   --keyboard          no camera
##   --synthetic         a fake figure instead of the camera
##   --no-launch         do not start the tracker (run tracker/run.sh yourself)
##   --autoplay          make every move on time, to watch the chart against the music
##   --mute              no sound
##   --report=SECONDS    print timing figures after this much of the song, then quit
##   --screenshot=PATH   with --report, also save a picture of the window

const Chart := preload("res://scripts/chart.gd")
const Judge := preload("res://scripts/judge.gd")
const SongClock := preload("res://scripts/song_clock.gd")
const TrackView := preload("res://scripts/track_view.gd")
const CameraPlayer := preload("res://scripts/camera_player.gd")
const TimingTest := preload("res://scripts/timing_test.gd")
const StickFigure := preload("res://scripts/stick_figure.gd")

const KEYS := {KEY_UP: "jump", KEY_DOWN: "squat"}
const VERDICT_COLORS := {"Perfect": Color("4ade80"), "Good": Color("facc15"), "Miss": Color("f87171")}
const BREAK_S := 3.0  # between two songs of the mix
const MENU_ROWS := 8  # songs listed at once
const LATE_S := 1.0  # the tracker reports a move at most this long after it
const GO_S := 1.0  # "Ready!" shows this long before the music

# Both may be changed before the game is added to the tree, as the tests do.
var use_camera := true
var launch_tracker := true
var settings_path := "user://settings.cfg"

var _songs: Array[Dictionary] = []
var _selected := 0
var _difficulty := 1
var _state := "menu"  # "ready" (calibrating), "play", "break" or "done"
var _judge: Judge
var _clock := SongClock.new()
var _verdict_left := 0.0
var _break_left := 0.0
var _camera: CameraPlayer  # none when playing with the keyboard only
var _by_camera := false  # this song is played with the body
var _offset_s := 0.0  # how late the camera sees moves, from the timing test
var _go_left := 0.0
var _lost := false  # paused until the camera sees the player again
var _timing := false  # the timing test rather than a song
var _jumps: Array[float] = []  # seen during the timing test
var _moves_seen := 0

var _track := TrackView.new()
var _menu := Label.new()
var _title := Label.new()
var _score := Label.new()
var _verdict := Label.new()
var _message := Label.new()
var _progress := ColorRect.new()
var _figure := StickFigure.new()

var _autoplay := false
var _report_s := 0.0
var _screenshot := ""
var _wall_start := 0.0
var _drift_min := INF
var _drift_max := -INF


func _ready() -> void:
	_build_screen()
	add_child(_clock)
	_clock.finished.connect(_on_song_finished)
	_songs = Chart.library(Chart.repo_dir().path_join("charts"))
	var start := ""
	var tracker_args := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg == "--keyboard":
			use_camera = false
		elif arg == "--synthetic":
			tracker_args.append(arg)
		elif arg == "--no-launch":
			launch_tracker = false
		elif arg.begins_with("--song="):
			start = arg.get_slice("=", 1)
		elif arg.begins_with("--difficulty="):
			_difficulty = maxi(Chart.DIFFICULTIES.find(arg.get_slice("=", 1)), 0)
		elif arg == "--autoplay":
			_autoplay = true
			use_camera = false
		elif arg == "--mute":
			AudioServer.set_bus_mute(0, true)
		elif arg.begins_with("--report="):
			_report_s = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	_load_settings()
	if use_camera:
		_camera = CameraPlayer.new()
		add_child(_camera)
		_camera.moved.connect(_on_move)
		_camera.posed.connect(_on_pose)
		_camera.start(tracker_args, launch_tracker)
	_show_menu()
	for index in _songs.size():
		if _songs[index].name == start:
			_selected = index
			_choose()


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		_offset_s = config.get_value("timing", "offset_s", 0.0)


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("timing", "offset_s", _offset_s)
	config.save(settings_path)


func _build_screen() -> void:
	var background := ColorRect.new()
	background.color = Color("111827")
	for control: Control in [background, _track, _figure, _menu, _verdict, _message]:
		control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(control)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress.color = Color("4ade80")
	add_child(_progress)
	_menu.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_menu.add_theme_font_size_override("font_size", 28)
	for label: Label in [_title, _score]:
		label.add_theme_font_size_override("font_size", 28)
		add_child(label)
	_title.position = Vector2(24, 24)
	_score.position = Vector2(24, 64)
	_verdict.add_theme_font_size_override("font_size", 96)  # read from across the room
	_verdict.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.add_theme_font_size_override("font_size", 56)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _set_state(state: String) -> void:
	_state = state
	_menu.visible = state == "menu"
	for control: Control in [_track, _title, _score, _verdict, _progress]:
		control.visible = state != "menu" and state != "ready"
	_figure.visible = _by_camera and state != "menu"
	_place_figure(state == "ready")
	_message.vertical_alignment = VERTICAL_ALIGNMENT_TOP if state == "ready" else VERTICAL_ALIGNMENT_CENTER
	_message.text = ""
	_lost = false


## Large while the player finds their place, then small in a corner.
func _place_figure(large: bool) -> void:
	if large:
		_figure.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_figure.anchor_top = 0.3
		_figure.offset_bottom = -24
	else:
		_figure.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		_figure.offset_left = -344
		_figure.offset_top = -204
		_figure.offset_right = -24
		_figure.offset_bottom = -24


func _show_menu() -> void:
	_clock.stop()
	_set_state("menu")
	if _songs.is_empty():
		_menu.text = "No songs found.\n\nSee \"The music\" and \"Make a chart\" in README.md."
		return
	var lines: PackedStringArray = ["WARMUP", "", "<  %s  >" % Chart.DIFFICULTIES[_difficulty], ""]
	var first := clampi(_selected - MENU_ROWS / 2, 0, maxi(_songs.size() - MENU_ROWS, 0))
	for index in range(first, mini(first + MENU_ROWS, _songs.size())):
		lines.append(("> %s <" if index == _selected else "%s") % _songs[index].name)
	lines.append_array(["", "Up / Down: song     Left / Right: difficulty     Enter: play"])
	if _camera:
		lines.append("T: timing test (now %d ms)" % roundi(_offset_s * 1000))
	_menu.text = "\n".join(lines)


## Play the selected song, after calibrating if the camera is in use.
func _choose() -> void:
	_timing = false
	_by_camera = _camera != null
	if _by_camera:
		_begin_ready()
	else:
		_start_song()


func _begin_ready() -> void:
	_camera.calibrate()
	_go_left = GO_S
	_set_state("ready")


func _start_timing() -> void:
	_judge = Judge.new(TimingTest.events())
	_jumps.clear()
	_begin_track("Timing test: jump on each click", TimingTest.click_track())
	_score.text = ""


func _begin_track(title: String, stream: AudioStream) -> void:
	_track.events = _judge.events
	_track.now = 0.0
	_set_state("play")
	_title.text = title
	_verdict.text = ""
	_clock.play(stream)
	_moves_seen = 0
	_wall_start = 0.0
	_drift_min = INF
	_drift_max = -INF


func _start_song() -> void:
	var song := _songs[_selected]
	var difficulty := Chart.DIFFICULTIES[_difficulty]
	var path: String = song.charts.get(difficulty, song.charts.values()[0])
	var stream := AudioStreamMP3.load_from_file(song.song)
	var chart := Chart.read(path)
	if stream == null or chart.is_empty():
		_show_menu()
		_menu.text = "Could not load %s\n\nPress Enter" % song.name
		return
	_judge = Judge.new(chart.events)
	_judge.watched = _by_camera
	_judge.late_s = LATE_S if _by_camera else 0.0
	_begin_track("%s   %s" % [song.name, difficulty], stream)
	_show_score()


func _show_score() -> void:
	var hit: int = _judge.counts.Perfect + _judge.counts.Good
	_score.text = "Hit %d    Missed %d" % [hit, _judge.counts.Miss]


func _show_verdict(verdict: String) -> void:
	if verdict == "":
		return
	_verdict.text = "  " + verdict
	_verdict.modulate = VERDICT_COLORS[verdict]
	_verdict_left = 0.7
	_show_score()


func _process(delta: float) -> void:
	_verdict_left -= delta
	if _verdict_left <= 0.0:
		_verdict.text = ""
	if _state == "break":
		_break_left -= delta
		if _break_left <= 0.0:
			_selected += 1
			_start_song()
		return
	if _state == "ready":
		_wait_for_player(delta)
	if _state != "play":
		return
	if _by_camera:
		_pause_while_away()
	var t := _clock.time()
	if _autoplay and not _clock.is_paused():
		for event in _judge.events:
			if event.t > t:
				break
			if event.verdict == "" and event.move != "still":
				_show_verdict(_judge.press(event.move, t))
	if not _timing:
		for verdict in _judge.update(t):
			_show_verdict(verdict)
	_track.now = t
	_track.queue_redraw()
	var size := get_viewport().get_visible_rect().size
	_progress.size = Vector2(size.x * clampf(t / maxf(_clock.length(), 1.0), 0.0, 1.0), 8.0)
	if _report_s > 0.0:
		_measure(t)


func _wait_for_player(delta: float) -> void:
	var keys := "Esc: back" if _timing else "K: play with the keyboard     Esc: back"
	if _camera.problem == "" and _camera.phase == "ready":
		_message.text = "Ready!"
		_go_left -= delta
		if _go_left <= 0.0:
			if _timing:
				_start_timing()
			else:
				_start_song()
	else:
		_go_left = GO_S
		_message.text = "%s\n%s" % [_camera.guidance, keys]


## The music waits for a player who has left the picture, until they are calibrated again.
func _pause_while_away() -> void:
	var away := _camera.phase != "ready"
	if away and not _clock.is_paused():
		_lost = true
		_clock.set_paused(true)
		_place_figure(true)
	if _lost and away:
		_message.text = "%s\n%s" % [_camera.guidance, "Esc: back" if _timing else "K: go on with the keyboard     Esc: back"]
	elif _lost:
		_resume()


func _resume() -> void:
	_lost = false
	_clock.set_paused(false)
	_message.text = ""
	_place_figure(false)


func _use_keyboard() -> void:
	_by_camera = false
	if _state == "ready":
		_start_song()
		return
	_judge.watched = false
	_judge.late_s = 0.0
	_figure.visible = false
	if _lost:
		_resume()


func _on_move(move: String, age_s: float) -> void:
	if _state != "play" or not _by_camera or _clock.is_paused():
		return
	var t := _clock.time() - age_s
	_moves_seen += 1
	if not _timing:
		_show_verdict(_judge.press(move, t - _offset_s))
	elif move == "jump":
		_jumps.append(t)
		_verdict.text = "  Jump"
		_verdict.modulate = VERDICT_COLORS.Perfect
		_verdict_left = 0.7


func _on_pose(pose: Dictionary) -> void:
	_figure.show_pose(pose)
	if _state == "play" and _by_camera and not _timing and not _clock.is_paused():
		_judge.watch(_clock.time() - pose.age_ms / 1000.0 - _offset_s, pose.calm)


func _finish_timing() -> void:
	var result := TimingTest.measure(_jumps)
	_set_state("done")
	if result.has("offset_s"):
		_offset_s = result.offset_s
		_save_settings()
		_message.text = "Timing set to %d ms, from %d jumps\n\nEnter: back to the songs" % [roundi(_offset_s * 1000), result.count]
	else:
		_message.text = "I saw %d of %d jumps: timing unchanged\n\nEnter: back to the songs" % [result.count, TimingTest.CLICKS]


func _on_song_finished() -> void:
	if _timing:
		_finish_timing()
		return
	_judge.update(_clock.length() + 10.0)
	_show_score()
	var song := _songs[_selected]
	var next_in_mix: bool = song.in_mix and _selected + 1 < _songs.size() and _songs[_selected + 1].in_mix
	var summary := "%d perfect, %d good, %d missed" % [_judge.counts.Perfect, _judge.counts.Good, _judge.counts.Miss]
	_set_state("break" if next_in_mix else "done")
	_break_left = BREAK_S
	if next_in_mix:
		_message.text = "%s\n\nNext: %s" % [summary, _songs[_selected + 1].name]
	else:
		_message.text = "%s\n\nEnter: back to the songs" % summary


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if _state == "menu":
		_menu_key(key.keycode)
	elif key.keycode == KEY_ESCAPE or (_state == "done" and key.keycode == KEY_ENTER):
		_show_menu()
	elif key.keycode == KEY_K and _by_camera and not _timing and _state != "done":
		_use_keyboard()
	elif _state == "play":
		if KEYS.has(key.keycode) and not _clock.is_paused() and not _timing:
			_show_verdict(_judge.press(KEYS[key.keycode], _clock.time()))
		elif key.keycode == KEY_SPACE and not _lost:
			_clock.set_paused(not _clock.is_paused())
			_message.text = "Paused" if _clock.is_paused() else ""
		elif key.keycode == KEY_N:
			_clock.stop()
			_on_song_finished()


func _menu_key(code: Key) -> void:
	if _songs.is_empty():
		return
	match code:
		KEY_UP, KEY_DOWN:
			_selected = wrapi(_selected + (1 if code == KEY_DOWN else -1), 0, _songs.size())
		KEY_LEFT, KEY_RIGHT:
			_difficulty = wrapi(_difficulty + (1 if code == KEY_RIGHT else -1), 0, Chart.DIFFICULTIES.size())
		KEY_ENTER, KEY_SPACE:
			_choose()
			return
		KEY_T:
			if _camera and _camera.problem == "":
				_timing = true
				_by_camera = true
				_begin_ready()
				return
		_:
			return
	_show_menu()


## Compares the song's clock with the computer's: they should move together.
func _measure(t: float) -> void:
	var wall := Time.get_ticks_usec() / 1_000_000.0
	if t < 1.0:
		return
	if _wall_start == 0.0:
		_wall_start = wall - t
	var drift := t - (wall - _wall_start)
	_drift_min = minf(_drift_min, drift)
	_drift_max = maxf(_drift_max, drift)
	if t < _report_s:
		return
	_report_s = 0.0
	print("REPORT song=%s seconds=%.1f camera=%s moves_seen=%d perfect=%d good=%d miss=%d clock_spread_ms=%.0f last_drift_ms=%.0f" % [
		_songs[_selected].name, t, _by_camera, _moves_seen, _judge.counts.Perfect, _judge.counts.Good, _judge.counts.Miss,
		(_drift_max - _drift_min) * 1000.0, drift * 1000.0])
	if _screenshot != "" and DisplayServer.get_name() != "headless":
		RenderingServer.force_draw()  # a hidden window may not redraw by itself
		get_viewport().get_texture().get_image().save_png(_screenshot)
	get_tree().quit()
