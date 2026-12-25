extends Node
## Pick a level and a song, watch its moves come to the music, and make them in front of the
## camera (or with the keyboard). Songs of the warm-up mix follow one another. Raised hands
## work the menu: see "Play" in README.md.
##
## Options, given after "--" on the command line:
##   --song=NAME         start this song straight away
##   --difficulty=NAME   easy, medium (default) or hard
##   --keyboard          no camera
##   --flat              the flat track, as before the 3D one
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
const HighwayView := preload("res://scripts/highway_view.gd")
const CameraPlayer := preload("res://scripts/camera_player.gd")
const TimingTest := preload("res://scripts/timing_test.gd")
const StickFigure := preload("res://scripts/stick_figure.gd")
const HandHold := preload("res://scripts/hand_hold.gd")
const ResultsView := preload("res://scripts/results_view.gd")
const Texts := preload("res://scripts/texts.gd")
const Backdrop := preload("res://scripts/backdrop.gd")
const Style := preload("res://scripts/style.gd")
const PoseCard := preload("res://scripts/pose_card.gd")

const KEYS := {KEY_UP: "jump", KEY_DOWN: "squat", KEY_LEFT: "punch_left", KEY_RIGHT: "punch_right"}
const RUN_KEY := KEY_R  # held down to run
const VERDICT_COLORS := {"Perfect": Color("4ade80"), "Good": Color("facc15"), "Miss": Color("f87171")}
const BREAK_S := 3.0  # between two songs of the mix
const HOLD_S := 1.0  # hands held up this long make a choice
const STOP_HOLD_S := 3.0  # and this long during a song stop it
const LATE_S := 1.0  # the tracker reports a move at most this long after it
const GO_S := 1.0  # "Ready!" shows this long before the music
const CHOSEN_COLOR := Color("facc15")  # the menu line selected
const COLUMN_W := 560  # of the menu's names, and of its values: they meet in the middle
const COLUMN_GAP := 28
const ARROW_W := 48  # kept when the arrows do not show, so that the values stay put
const HIGHLIGHT_W := 780  # of the box behind the chosen menu line
const NEXT_S := 2.5  # the card shows a move this long before it is due
const DUE_S := 0.35  # and lights up this long before
const COMBO_FROM := 3  # hits in a row before they are counted on screen

enum Row { START, LEVEL, MUSIC, LANGUAGE, EXIT }  # the menu's lines

# Both may be changed before the game is added to the tree, as the tests do.
var use_camera := true
var launch_tracker := true
var settings_path := "user://settings.cfg"
var on_quit := Callable()  # called instead of quitting, if set

var _songs: Array[Dictionary] = []
var _row := Row.START  # the menu line selected
var _music := 0  # the song chosen in the menu
var _selected := 0  # the song being played: the mix moves it on
var _difficulty := 1
var _language := "en"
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
var _hold := HandHold.new()
var _results: Array[Dictionary] = []  # the songs played since the menu
var _menu_camera := ""  # what the menu last showed of the camera

var _track: Node  # a HighwayView, or a TrackView with --flat
var _backdrop := Backdrop.new()
var _highlight := Panel.new()  # behind the chosen menu line
var _progress_track := ColorRect.new()
var _next_card := PoseCard.new()  # the move to make next
var _how_to := HBoxContainer.new()  # every move, shown while the player finds their place
var _combo_box := VBoxContainer.new()
var _combo_count := Label.new()
var _combo := 0  # hits in a row
var _beats: Array[Vector2] = []  # of the song playing: x the time, y 1 for a bar's start
var _beat := 0  # the next one
var _menu := VBoxContainer.new()
var _lines: Array[Control] = []  # one for each Row
var _names: Array[Label] = []  # its name
var _values := {}  # Row: the value beside the name, for the lines that have one
var _arrows := {}  # Row: the two arrows round that value
var _heading: Label  # the name of the game
var _notice: Label  # under the menu: what went wrong
var _error := ""
var _title := Label.new()
var _score := Label.new()
var _verdict := Label.new()
var _message := Label.new()
var _progress := ColorRect.new()
var _figure := StickFigure.new()
var _hint := Label.new()
var _hold_bar := ColorRect.new()
var _results_view := ResultsView.new()

var _autoplay := false
var _report_s := 0.0
var _screenshot := ""
var _wall_start := 0.0
var _drift_min := INF
var _drift_max := -INF


func _ready() -> void:
	Texts.install()
	_build_screen()
	add_child(_clock)
	_clock.finished.connect(_end_song.bind(true))
	_songs = Chart.library(Chart.repo_dir().path_join("charts"))
	_load_settings()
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
	if use_camera:
		_camera = CameraPlayer.new()
		add_child(_camera)
		_camera.moved.connect(_on_move)
		_camera.posed.connect(_on_pose)
		_camera.start(tracker_args, launch_tracker)
	_show_menu()
	for index in _songs.size():
		if _songs[index].name == start:
			_music = index
			_choose()


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(settings_path) == OK:
		_offset_s = config.get_value("timing", "offset_s", 0.0)
		_difficulty = clampi(config.get_value("game", "difficulty", 1), 0, Chart.DIFFICULTIES.size() - 1)
		_language = config.get_value("game", "language", "en")
		var song: String = config.get_value("game", "song", "")
		for index in _songs.size():
			if _songs[index].name == song:
				_music = index
	_set_language(_language if _language in Texts.LANGUAGES else "en")


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("timing", "offset_s", _offset_s)
	config.set_value("game", "difficulty", _difficulty)
	config.set_value("game", "language", _language)
	if _music < _songs.size():
		config.set_value("game", "song", _songs[_music].name)
	config.save(settings_path)


func _build_screen() -> void:
	_track = TrackView.new() if "--flat" in OS.get_cmdline_user_args() else HighwayView.new()
	add_child(_backdrop)
	_highlight.add_theme_stylebox_override("panel", Style.box(Color(0.19, 0.11, 0.36, 0.96), CHOSEN_COLOR, 0.3, 22))
	add_child(_highlight)
	for node: Node in [_track, _figure, _menu, _message]:
		if node is Control:
			node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(node)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress_track.color = Color(1, 1, 1, 0.12)
	_progress.color = Color("f472b6")
	add_child(_progress_track)
	add_child(_progress)
	_build_menu()
	for label: Label in [_title, _score]:
		Style.headline(label, 36 if label == _title else 32)
		add_child(label)
	_title.position = Vector2(24, 24)
	_score.position = Vector2(24, 70)
	Style.headline(_verdict, 80)  # read from across the room
	_verdict.visible = false
	add_child(_verdict)
	_build_cards()
	Style.headline(_message, 64)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_menu.anchor_bottom = 0.85  # the hint goes below
	_menu.offset_top = 180  # below the stick figure, which a long title would reach
	_results_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results_view.anchor_bottom = 0.92
	add_child(_results_view)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hint.offset_bottom = -20
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_font_size_override("font_size", 26)
	Style.outlined(_hint)
	add_child(_hint)
	_hold_bar.color = Color("facc15")
	_hold_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	add_child(_hold_bar)


## The next move's card in a corner, a card for every move, and the combo count.
func _build_cards() -> void:
	_next_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_next_card.offset_left = -248
	_next_card.offset_right = -24
	_next_card.offset_top = 28
	_next_card.offset_bottom = 348
	add_child(_next_card)
	_how_to.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_how_to.offset_top = -274
	_how_to.offset_bottom = -82
	_how_to.alignment = BoxContainer.ALIGNMENT_CENTER
	_how_to.add_theme_constant_override("separation", 22)
	for move in Chart.MOVES:
		var card := PoseCard.new()
		card.custom_minimum_size = Vector2(150, 192)
		card.move = move
		_how_to.add_child(card)
	add_child(_how_to)
	_combo_box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_combo_box.offset_top = -160
	_combo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_combo_box.add_theme_constant_override("separation", -22)
	var word := Label.new()
	word.text = "COMBO"  # the same in the three languages
	for label: Label in [_combo_count, word]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Style.headline(label, 92 if label == _combo_count else 30)
		_combo_box.add_child(label)
	add_child(_combo_box)


## The name of the game, a line for each Row, and room for a notice, large enough to read
## from across the room. Start and Exit are centred; the other lines are in two columns.
func _build_menu() -> void:
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_theme_constant_override("separation", 8)
	_heading = _menu_label("", 88)
	Style.headline(_heading, 88, Color(1.0, 0.3, 0.75, 0.35))
	var rainbow := ShaderMaterial.new()
	rainbow.shader = preload("res://ui/title.gdshader")
	_heading.material = rainbow
	_menu.add_child(_heading)
	for row in Row.size():
		var line: Control
		if row == Row.START or row == Row.EXIT:
			line = _menu_label()
			_names.append(line)
		else:
			line = _columns(row)
		_lines.append(line)
		_menu.add_child(line)
	_notice = _menu_label("", 28)
	_menu.add_child(_notice)


## A line with its name ending left of the middle, and its value starting right of it.
func _columns(row: int) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", COLUMN_GAP)
	var title := _menu_label()
	title.custom_minimum_size.x = COLUMN_W
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_names.append(title)
	line.add_child(title)
	var column := HBoxContainer.new()
	column.custom_minimum_size.x = COLUMN_W
	column.add_theme_constant_override("separation", 0)
	var left := _menu_label("<")
	var value := _menu_label()
	var right := _menu_label(">")
	left.custom_minimum_size.x = ARROW_W
	right.custom_minimum_size.x = ARROW_W
	left.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for label: Label in [left, value, right]:
		column.add_child(label)
	line.add_child(column)
	_values[row] = value
	_arrows[row] = [left, right]
	return line


func _menu_label(text := "", font_size := 44) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	Style.outlined(label)
	return label


func _set_state(state: String) -> void:
	_state = state
	_menu.visible = state == "menu"
	var on_track := state == "play" or state == "break"
	for control: Control in [_title, _score, _progress, _progress_track]:
		control.visible = on_track
	for control: Control in [_verdict, _combo_box, _next_card]:
		control.visible = false  # shown when there is something to say
	_how_to.visible = state == "ready"
	_highlight.visible = state == "menu"
	_track.visible = on_track
	_results_view.visible = false
	_figure.visible = _by_camera and state != "menu" and state != "done"
	_place_figure("ready" if state == "ready" else "corner")
	_message.vertical_alignment = VERTICAL_ALIGNMENT_TOP if state == "ready" else VERTICAL_ALIGNMENT_CENTER
	_message.text = ""
	_hint.text = ""
	_hold.reset()
	_hold_bar.size = Vector2.ZERO
	_lost = false


## Large while the player finds their place, else small in a corner: the top one in the menu.
## "ready" leaves room below for the cards of the moves.
func _place_figure(where: String) -> void:
	if where == "large" or where == "ready":
		_figure.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_figure.anchor_top = 0.27
		_figure.offset_bottom = -296 if where == "ready" else -72
		return
	var top := where == "top"
	_figure.set_anchors_preset(Control.PRESET_TOP_RIGHT if top else Control.PRESET_BOTTOM_RIGHT)
	_figure.offset_left = -312 if top else -344
	_figure.offset_right = -24
	_figure.offset_top = 24 if top else -204
	_figure.offset_bottom = 186 if top else -24


func _show_menu() -> void:
	_clock.stop()
	_row = Row.START
	_error = ""
	_set_state("menu")
	_draw_menu()


func _draw_menu() -> void:
	var names := [tr("Start"), tr("Level"), tr("Music"), tr("Language"), tr("Exit")]
	var values := {Row.LEVEL: tr(Chart.DIFFICULTIES[_difficulty]),
		Row.MUSIC: _songs[_music].title if _music < _songs.size() else "-", Row.LANGUAGE: Texts.NAMES[_language]}
	for row in Row.size():
		var chosen := row == _row
		_names[row].text = names[row]
		if values.has(row):
			_values[row].text = values[row]
			for arrow: Label in _arrows[row]:
				arrow.self_modulate.a = 1.0 if chosen else 0.0
		elif chosen:
			_names[row].text = "> %s <" % names[row]
		_lines[row].modulate = CHOSEN_COLOR if chosen else Color.WHITE
	_heading.text = tr("Shake Your Booty").to_upper()
	var wide := get_viewport().get_visible_rect().size.x
	var words := Style.HEADLINE.get_string_size(_heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 88).x
	(_heading.material as ShaderMaterial).set_shader_parameter("from_x", (wide - words) / 2.0)
	(_heading.material as ShaderMaterial).set_shader_parameter("to_x", (wide + words) / 2.0)
	_notice.text = _error
	if _songs.is_empty():
		_notice.text = tr("No songs found.") + "\n" + tr("See \"The music\" and \"Make a chart\" in README.md.")

	_menu_camera = _camera_state()
	_figure.visible = _menu_camera == "seeing"
	_place_figure("top")
	var keys := tr("Keys: arrows and Enter")
	if _camera == null:
		_hint.text = tr("Up / Down: move     Left / Right: change     Enter: choose")
		return
	if _camera.problem == "":
		keys += tr("     T: timing test (now %d ms)") % roundi(_offset_s * 1000)
	if _menu_camera == "seeing":
		_hint.text = tr("Raise both hands: choose     Right hand: next line     Left hand: change") + "\n" + keys
	else:
		_hint.text = "%s\n%s" % [_camera.guidance, keys]


func _camera_state() -> String:
	if _camera == null:
		return ""
	if _camera.problem != "":
		return _camera.problem
	return "seeing" if _camera.seeing else "starting"


func _quit() -> void:
	if on_quit.is_valid():
		on_quit.call()
	else:
		get_tree().quit()


## Exit, from its line; from any other, play, after calibrating if the camera is in use.
func _choose() -> void:
	if _row == Row.EXIT:
		_quit()
		return
	if _songs.is_empty():
		return
	_selected = _music
	_results.clear()
	_combo = 0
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
	_hint.text = tr("Raise both hands or Esc: back") + ("" if _timing else tr("     K: play with the keyboard"))


func _start_timing() -> void:
	_judge = Judge.new(TimingTest.events())
	_jumps.clear()
	_begin_track(tr("Timing test: jump on each click"), TimingTest.click_track())
	_score.text = ""


func _begin_track(title: String, stream: AudioStream, bars: Array[float] = []) -> void:
	_track.events = _judge.events
	_track.bars = bars
	_track.show_time(0.0)
	_set_state("play")
	_title.text = title
	_beats = HighwayView._divide(bars)
	_beat = 0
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
		_error = tr("Could not load %s") % song.title
		_draw_menu()
		return
	_judge = Judge.new(chart.events)
	_judge.watched = _by_camera
	_judge.late_s = LATE_S if _by_camera else 0.0
	_begin_track("%s   %s" % [song.title, tr(difficulty)], stream, chart.bars)
	_show_score()


func _show_score() -> void:
	var hit: int = _judge.counts.Perfect + _judge.counts.Good
	_score.text = tr("Hit %d    Missed %d") % [hit, _judge.counts.Miss]


func _show_verdict(verdict: String) -> void:
	if verdict == "":
		return
	_combo = 0 if verdict == "Miss" else _combo + 1
	_flash_badge(tr(verdict), VERDICT_COLORS[verdict])
	_show_score()


## A tilted badge that pops up beside the track.
func _flash_badge(words: String, color: Color) -> void:
	_verdict.text = words.to_upper()
	var style := Style.box(Color(color.darkened(0.78), 0.85), color, 0.55)
	style.content_margin_left = 30
	style.content_margin_right = 30
	_verdict.add_theme_stylebox_override("normal", style)
	_verdict.add_theme_color_override("font_color", color.lightened(0.55))
	_verdict.visible = true
	_verdict.size = _verdict.get_combined_minimum_size()
	_verdict.position = get_viewport().get_visible_rect().size * Vector2(0.2, 0.33) - _verdict.size / 2.0
	_verdict.pivot_offset = _verdict.size / 2.0
	_verdict.rotation = -0.09
	_verdict.scale = Vector2.ONE * 1.35
	create_tween().tween_property(_verdict, "scale", Vector2.ONE, 0.18)
	_verdict_left = 0.7


## The card shows the move being held, or the one due next.
func _show_next(t: float) -> void:
	var move := ""
	var due := false
	for event in _judge.events:
		if event.t - t > NEXT_S:
			break
		var over: float = event.t + (event.dur if event.move in Chart.HELD else 0.4)
		if event.verdict == "" and t <= over:
			move = event.move
			due = t >= event.t - DUE_S
			break
	_next_card.move = move
	_next_card.now_due = due
	_next_card.visible = move != ""


## The horizon lights up with the music.
func _follow_beats(t: float) -> void:
	while _beat < _beats.size() and _beats[_beat].x <= t:
		if t - _beats[_beat].x < 0.2:
			_backdrop.beat(1.0 if _beats[_beat].y == 1.0 else 0.45)
		_beat += 1


func _move_highlight(delta: float) -> void:
	var line := _lines[_row].get_global_rect()
	var at := Vector2(line.get_center().x - HIGHLIGHT_W / 2.0, line.position.y)
	_highlight.size = Vector2(HIGHLIGHT_W, line.size.y)
	var near := absf(_highlight.position.y - at.y) < 300.0
	_highlight.position = _highlight.position.lerp(at, minf(delta * 18.0, 1.0)) if near else at


func _process(delta: float) -> void:
	_verdict_left -= delta
	if _verdict_left <= 0.0:
		_verdict.visible = false
	if _state == "menu":
		_move_highlight(delta)
	if _camera:
		_follow_hands(minf(delta, 0.1))
	if _state == "menu" and _camera_state() != _menu_camera:
		_draw_menu()
	if _state == "break" and _hold.progress == 0.0:  # raised hands hold the break
		_break_left -= delta
		if _break_left <= 0.0:
			_selected += 1
			_start_song()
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
			if event.verdict == "" and event.move not in Chart.HELD:
				_show_verdict(_judge.press(event.move, t))
	if not _by_camera and not _clock.is_paused():
		_judge.watch(t, false, _autoplay or Input.is_physical_key_pressed(RUN_KEY))
	if not _timing:
		for verdict in _judge.update(t):
			_show_verdict(verdict)
	_track.show_time(t)
	_follow_beats(t)
	_show_next(t)
	_combo_box.visible = _combo >= COMBO_FROM and _hint.text == "" and not _timing
	_combo_count.text = str(_combo)
	var size := get_viewport().get_visible_rect().size
	_progress_track.size = Vector2(size.x, 8.0)
	_progress.size = Vector2(size.x * clampf(t / maxf(_clock.length(), 1.0), 0.0, 1.0), 8.0)
	if _report_s > 0.0:
		_measure(t)


## Raised hands choose in the menu, go back from the other screens and, held longer,
## stop a song.
func _follow_hands(delta: float) -> void:
	var playing := _state == "play" or _state == "break"
	var raised := _camera.raised
	if _state != "menu" and raised != "both":
		raised = "none"
	var chosen := _hold.feed(raised, delta, STOP_HOLD_S if playing else HOLD_S)
	_hold_bar.size = Vector2(get_viewport().get_visible_rect().size.x * _hold.progress, 16)
	_hold_bar.position.y = get_viewport().get_visible_rect().size.y - 16
	if playing:
		_hint.text = tr("Keep both hands up to stop") if _hold.progress > 0.2 else ""
	if chosen == "":
		return
	if _state == "menu":
		if chosen == "both":
			_choose()
		elif chosen == "right":
			_move_row(1)
		else:
			_change(1)
	elif playing:
		_stop()
	else:
		_show_menu()


func _move_row(step: int) -> void:
	_row = wrapi(_row + step, 0, Row.size()) as Row
	_draw_menu()


## Left or right on the selected line: another level, song or language.
func _change(step: int) -> void:
	match _row:
		Row.LEVEL:
			_difficulty = wrapi(_difficulty + step, 0, Chart.DIFFICULTIES.size())
		Row.MUSIC:
			_music = wrapi(_music + step, 0, maxi(_songs.size(), 1))
		Row.LANGUAGE:
			_set_language(Texts.LANGUAGES[wrapi(Texts.LANGUAGES.find(_language) + step, 0, Texts.LANGUAGES.size())])
		_:
			return
	_save_settings()
	_draw_menu()


func _set_language(language: String) -> void:
	_language = language
	TranslationServer.set_locale(language)
	get_window().title = tr("Shake Your Booty")


func _wait_for_player(delta: float) -> void:
	if _camera.problem == "" and _camera.phase == "ready":
		_message.text = tr("Ready!")
		_go_left -= delta
		if _go_left <= 0.0:
			if _timing:
				_start_timing()
			else:
				_start_song()
	else:
		_go_left = GO_S
		_message.text = _camera.guidance


## The music waits for a player who has left the picture, until they are calibrated again.
func _pause_while_away() -> void:
	var away := _camera.phase != "ready"
	if away and not _clock.is_paused():
		_lost = true
		_clock.set_paused(true)
		_place_figure("large")
	if _lost and away:
		_message.text = "%s\n%s" % [_camera.guidance, tr("Esc: back" if _timing else "K: go on with the keyboard     Esc: back")]
	elif _lost:
		_resume()


func _resume() -> void:
	_lost = false
	_clock.set_paused(false)
	_message.text = ""
	_place_figure("corner")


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
		_flash_badge(tr("Jump"), VERDICT_COLORS.Perfect)


func _on_pose(pose: Dictionary) -> void:
	_figure.show_pose(pose)
	if _state == "play" and _by_camera and not _timing and not _clock.is_paused():
		_judge.watch(_clock.time() - pose.age_ms / 1000.0 - _offset_s, pose.calm, pose.get("running", false))


func _finish_timing() -> void:
	var result := TimingTest.measure(_jumps)
	_set_state("done")
	if result.has("offset_s"):
		_offset_s = result.offset_s
		_save_settings()
		_message.text = tr("Timing set to %d ms, from %d jumps") % [roundi(_offset_s * 1000), result.count]
	else:
		_message.text = tr("I saw %d of %d jumps: timing unchanged") % [result.count, TimingTest.CLICKS]
	_hint.text = tr("Raise both hands, or press Enter: back to the menu")


## The song is over: played to its end, or skipped.
func _end_song(complete: bool) -> void:
	if _timing:
		_finish_timing()
		return
	if complete:
		_judge.update(_clock.length() + 10.0)
	_show_score()
	_keep_result()
	var song := _songs[_selected]
	var next_in_mix: bool = song.in_mix and _selected + 1 < _songs.size() and _songs[_selected + 1].in_mix
	if not next_in_mix:
		_show_results()
		return
	_set_state("break")
	_break_left = BREAK_S
	_message.text = tr("%d perfect, %d good, %d missed\n\nNext: %s") % [
		_judge.counts.Perfect, _judge.counts.Good, _judge.counts.Miss, _songs[_selected + 1].title]


## Enough for today: show what was played.
func _stop() -> void:
	_clock.stop()
	if _timing:
		_show_menu()
		return
	if _state == "play":
		_keep_result()
	if _results.is_empty():
		_show_menu()
	else:
		_show_results()


func _keep_result() -> void:
	var counts := _judge.counts
	if counts.Perfect + counts.Good + counts.Miss > 0:
		_results.append({"name": _songs[_selected].title, "counts": counts.duplicate(), "moves": _judge.by_move()})


func _show_results() -> void:
	_clock.stop()
	_set_state("done")
	_results_view.visible = true
	_results_view.show_results(_results)
	if _camera and _camera.problem == "":
		_hint.text = tr("Back to the menu: raise both hands, or press Enter")
	else:
		_hint.text = tr("Back to the menu: press Enter")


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
			_message.text = tr("Paused") if _clock.is_paused() else ""
		elif key.keycode == KEY_N:
			_clock.stop()
			_end_song(false)


func _menu_key(code: Key) -> void:
	match code:
		KEY_UP, KEY_DOWN:
			_move_row(1 if code == KEY_DOWN else -1)
		KEY_LEFT, KEY_RIGHT:
			_change(1 if code == KEY_RIGHT else -1)
		KEY_ENTER, KEY_SPACE:
			_choose()
		KEY_T:
			if _camera and _camera.problem == "":
				_timing = true
				_by_camera = true
				_begin_ready()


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
