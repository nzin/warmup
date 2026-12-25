extends Node
## Pick a level and a song, watch its moves come to the music, and make them in front of the
## camera (or with the keyboard). Songs of the warm-up mix follow one another. Raised hands
## work the menu: see "Play" in README.md. Two can play side by side, a lane and a score each.
##
## Options, given after "--" on the command line:
##   --song=NAME         start this song straight away
##   --difficulty=NAME   easy, medium (default) or hard
##   --keyboard          no camera
##   --players=N         1 or 2, instead of the number last chosen
##   --record-play       the tracker saves your body points, to see why moves were missed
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
const Silhouette := preload("res://scripts/silhouette.gd")
const HandHold := preload("res://scripts/hand_hold.gd")
const ResultsView := preload("res://scripts/results_view.gd")
const Texts := preload("res://scripts/texts.gd")
const Backdrop := preload("res://scripts/backdrop.gd")
const Style := preload("res://scripts/style.gd")
const PoseCard := preload("res://scripts/pose_card.gd")
const Cheer := preload("res://scripts/cheer.gd")

const KEYS := {KEY_UP: "jump", KEY_DOWN: "squat", KEY_LEFT: "punch_left", KEY_RIGHT: "punch_right"}
const RUN_KEY := KEY_R  # held down to run
# With two at the keyboard, the second takes the arrows and Enter, and the first these, by
# where they are on the keyboard: W, A, S, D and E on a QWERTY one.
const LEFT_KEYS := {KEY_W: "jump", KEY_A: "punch_left", KEY_S: "squat", KEY_D: "punch_right"}
const LEFT_RUN_KEY := KEY_E
const SECOND_RUN_KEY := KEY_ENTER
const LANE_X := 2.5  # with two lanes, how far each is from the middle
const TWO_HINT_PX := 34  # room for the line that gives the keys of two players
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
const PARTY_S := 4.0  # the background flashes this long for a big combo
const LIVELIEST := 40.0  # the combo at which the background is at its liveliest

enum Row { START, PLAYERS, LEVEL, MUSIC, LANGUAGE, EXIT }  # the menu's lines

# Both may be changed before the game is added to the tree, as the tests do.
var use_camera := true
var launch_tracker := true
var settings_path := "user://settings.cfg"
var on_quit := Callable()  # called instead of quitting, if set
var record_play := false  # the tracker saves what it sees, with what the song asked for

var _songs: Array[Dictionary] = []
var _row := Row.START  # the menu line selected
var _music := 0  # the song chosen in the menu
var _selected := 0  # the song being played: the mix moves it on
var _difficulty := 1
var _players := 1  # chosen in the menu
var _lanes := 1  # of what is being played: one for each player, one for the timing test
var _language := "en"
var _state := "menu"  # "ready" (calibrating), "play", "break" or "done"
var _judges: Array[Judge] = []  # one for each lane
var _clock := SongClock.new()
var _verdict_lefts := [0.0, 0.0]
var _break_left := 0.0
var _camera: CameraPlayer  # none when playing with the keyboard only
var _by_camera := false  # this song is played with the body
var _noted := 0  # moves asked for that the tracker has been told of
var _offset_s := 0.0  # how late the camera sees moves, from the timing test
var _go_left := 0.0
var _lost := false  # paused until the camera sees the player again
var _timing := false  # the timing test rather than a song
var _jumps: Array[float] = []  # seen during the timing test
var _moves_seen := 0
var _hold := HandHold.new()
var _results: Array[Dictionary] = []  # the songs played since the menu
var _menu_camera := ""  # what the menu last showed of the camera

var _tracks: Array[Node] = []  # HighwayViews, or TrackViews with --flat
var _backdrop := Backdrop.new()
var _cheer := Cheer.new()  # what a long combo earns
var _highlight := Panel.new()  # behind the chosen menu line
var _progress_track := ColorRect.new()
var _next_cards: Array[PoseCard] = []  # the move to make next
var _how_to := HBoxContainer.new()  # every move, shown while the player finds their place
var _combo_boxes: Array[VBoxContainer] = []
var _combo_counts: Array[Label] = []
var _combos := [0, 0]  # hits in a row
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
var _scores: Array[Label] = []
var _verdicts: Array[Label] = []
var _message := Label.new()
var _progress := ColorRect.new()
var _figure := Silhouette.new()  # copies the player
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
		elif arg == "--record-play":
			record_play = true
		elif arg.begins_with("--players="):
			_players = clampi(arg.get_slice("=", 1).to_int(), 1, 2)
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
		_camera.players = _players
		if _players == 2:
			tracker_args.append_array(["--players", "2"])
		if record_play:
			tracker_args.append("--save-play")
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
		_players = clampi(config.get_value("game", "players", 1), 1, 2)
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
	config.set_value("game", "players", _players)
	if _music < _songs.size():
		config.set_value("game", "song", _songs[_music].name)
	config.save(settings_path)


func _build_screen() -> void:
	var flat := "--flat" in OS.get_cmdline_user_args()
	for player in 2:  # the second highway shares the first's camera and fog
		_tracks.append(TrackView.new() if flat else HighwayView.new(player == 0))
	add_child(_backdrop)
	_highlight.add_theme_stylebox_override("panel", Style.box(Color(0.19, 0.11, 0.36, 0.96), CHOSEN_COLOR, 0.3, 22))
	add_child(_highlight)
	for node: Node in _tracks + [_figure, _menu, _message]:
		if node is Control:
			node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(node)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_progress_track.color = Color(1, 1, 1, 0.12)
	_progress.color = Color("f472b6")
	add_child(_progress_track)
	add_child(_progress)
	_build_menu()
	Style.headline(_title, 36)
	add_child(_title)
	for player in 2:
		var score := Label.new()
		Style.headline(score, 32)
		_scores.append(score)
		add_child(score)
		var verdict := Label.new()
		Style.headline(verdict, 80)  # read from across the room
		verdict.visible = false
		_verdicts.append(verdict)
		add_child(verdict)
	_build_cards()
	add_child(_cheer)
	Style.headline(_message, 64)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_menu.anchor_bottom = 0.9  # the hint goes below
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
	_set_lanes(1)


## For each player, the next move's card in a corner and the combo count; and between them a
## card for every move.
func _build_cards() -> void:
	for player in 2:
		var card := PoseCard.new()
		_next_cards.append(card)
		add_child(card)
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
	for player in 2:
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_theme_constant_override("separation", -22)
		var count := Label.new()
		var word := Label.new()
		word.text = "COMBO"  # the same in the three languages
		for label: Label in [count, word]:
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			Style.headline(label, 92 if label == count else 30)
			box.add_child(label)
		_combo_boxes.append(box)
		_combo_counts.append(count)
		add_child(box)


## One lane and its figures for each player: where everything goes on the screen.
func _set_lanes(count: int) -> void:
	_lanes = count
	var two := count == 2
	for player in 2:
		var track := _tracks[player]
		if track is Control:
			track.anchor_left = player * 0.5 if two else 0.0
			track.anchor_right = (player + 1) * 0.5 if two else 1.0
			track.offset_left = 0
			track.offset_right = 0
		else:
			track.place(LANE_X * (player * 2 - 1) if two else 0.0, two)

		var right := player == 1
		var score := _scores[player]
		_to_side(score, right, 24, 0)
		score.offset_top = 24 if two else 70
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
		var card := _next_cards[player]
		_to_side(card, right or not two, 24, 170 if two else 224)
		card.offset_top = 128 if two else 28
		card.offset_bottom = 352 if two else 348
		var box := _combo_boxes[player]
		if two:
			_to_side(box, right, 0, 240)
			box.anchor_top = 1.0
			box.anchor_bottom = 1.0
		else:
			box.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			box.offset_left = 0
			box.offset_right = 0
		box.offset_top = -160
		box.offset_bottom = 0
		_verdicts[player].add_theme_font_size_override("font_size", 52 if two else 80)

	_title.anchor_right = 1.0 if two else 0.0
	_title.offset_left = 0 if two else 24
	_title.offset_right = 0 if two else 24
	_title.offset_top = 16 if two else 24
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if two else HORIZONTAL_ALIGNMENT_LEFT
	_message.add_theme_font_size_override("font_size", 44 if two else 64)
	_figure.numbered = two


## Puts a control against the left or right edge of the screen, `gap` from it.
func _to_side(control: Control, right: bool, gap: float, width: float) -> void:
	var edge := 1.0 if right else 0.0
	control.anchor_left = edge
	control.anchor_right = edge
	control.grow_horizontal = Control.GROW_DIRECTION_BEGIN if right else Control.GROW_DIRECTION_END
	control.offset_left = -gap - width if right else gap
	control.offset_right = -gap if right else gap + width


## The name of the game, a line for each Row, and room for a notice, large enough to read
## from across the room. Start and Exit are centred; the other lines are in two columns.
func _build_menu() -> void:
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.add_theme_constant_override("separation", 2)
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
	for control: Control in [_title, _progress, _progress_track]:
		control.visible = on_track
	for player in 2:
		var playing := on_track and player < _lanes
		_scores[player].visible = playing
		_tracks[player].visible = playing
		for control: Control in [_verdicts[player], _combo_boxes[player], _next_cards[player]]:
			control.visible = false  # shown when there is something to say
	_how_to.visible = state == "ready"
	if not on_track:  # between two songs of the mix, let it finish
		_cheer.clear()
		_backdrop.party(0.0)
		_backdrop.energy(0.0)
	if state == "menu":
		_backdrop.song("")
	var lift := TWO_HINT_PX if _lanes == 2 else 0  # the hint takes a second line
	_how_to.offset_top = -274 - lift
	_how_to.offset_bottom = -82 - lift
	_highlight.visible = state == "menu"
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
## "ready" leaves room below for the cards of the moves. Between two lanes, the corner is the
## top middle of the screen.
func _place_figure(where: String) -> void:
	if where == "large" or where == "ready":
		_figure.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_figure.anchor_top = 0.27
		_figure.offset_bottom = -296 if where == "ready" else -72
		if where == "ready" and _lanes == 2:
			_figure.offset_bottom -= TWO_HINT_PX
		return
	if where == "corner" and _lanes == 2 and (_state == "play" or _state == "break"):
		_figure.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_figure.offset_left = -100
		_figure.offset_right = 100
		_figure.offset_top = 66
		_figure.offset_bottom = 178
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
	_timing = false
	_use_players(_players)
	_set_state("menu")
	_draw_menu()


func _draw_menu() -> void:
	var names := [tr("Start"), tr("Players"), tr("Level"), tr("Music"), tr("Language"), tr("Exit")]
	var values := {Row.PLAYERS: str(_players), Row.LEVEL: tr(Chart.DIFFICULTIES[_difficulty]),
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
		if _players == 2:
			_hint.text += "\n" + _two_keys()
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


## Who has which keys, when two play without the camera.
func _two_keys() -> String:
	var names: PackedStringArray = []
	for key: Key in LEFT_KEYS.keys() + [LEFT_RUN_KEY]:
		var shown := key  # as printed on this keyboard
		if DisplayServer.get_name() != "headless":
			shown = DisplayServer.keyboard_get_keycode_from_physical(key)
		names.append(OS.get_keycode_string(shown if shown != KEY_NONE else key))
	return tr("Player 1: %s, %s to run     Player 2: arrows, Enter to run") % [" ".join(names.slice(0, 4)), names[4]]


func _use_players(count: int) -> void:
	_figure.clear()
	_figure.numbered = count == 2
	if _camera:
		_camera.players = count


## Exit, from its line; from any other, play, after calibrating if the camera is in use.
func _choose() -> void:
	if _row == Row.EXIT:
		_quit()
		return
	if _songs.is_empty():
		return
	_selected = _music
	_results.clear()
	_combos = [0, 0]
	_timing = false
	_set_lanes(_players)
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
	if _lanes == 2:
		_hint.text += "\n" + _two_keys()


func _start_timing() -> void:
	_judges = [Judge.new(TimingTest.events())]
	_jumps.clear()
	_begin_track(tr("Timing test: jump on each click"), TimingTest.click_track())
	_scores[0].text = ""


func _begin_track(title: String, stream: AudioStream, bars: Array[float] = []) -> void:
	for player in _lanes:
		_tracks[player].events = _judges[player].events
		_tracks[player].bars = bars
		_tracks[player].show_time(0.0)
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
	_judges.clear()
	for player in _lanes:
		var judge := Judge.new(chart.events)
		judge.late_s = LATE_S if _by_camera else 0.0
		judge.windup_s = Judge.JUMP_WINDUP_S if _by_camera else 0.0
		_judges.append(judge)
	_begin_track("%s   %s" % [song.title, tr(difficulty)], stream, chart.bars)
	_noted = 0
	_note({"song": song.name, "difficulty": difficulty, "offset_s": _offset_s})
	_backdrop.song(song.name)
	_show_scores()


## Kept beside the body points, when the game is being saved.
func _note(data: Dictionary) -> void:
	if record_play and _by_camera:
		_camera.note(data)


## Each move as the song reaches it, to find it among the body points.
func _note_due(t: float) -> void:
	var events := _judges[0].events  # the same for both players
	while _noted < events.size() and events[_noted].t <= t:
		_note({"due": events[_noted].move, "at": events[_noted].t, "song_t": t})
		_noted += 1


func _show_scores() -> void:
	for player in _lanes:
		var counts := _judges[player].counts
		var words := tr("Hit %d    Missed %d") % [counts.Perfect + counts.Good, counts.Miss]
		_scores[player].text = words if _lanes == 1 else "%s\n%s" % [tr("Player %d") % (player + 1), words]


func _show_verdict(player: int, verdict: String) -> void:
	if verdict == "":
		return
	var before: int = _combos[player]
	_combos[player] = 0 if verdict == "Miss" else before + 1
	_flash_badge(player, tr(verdict), VERDICT_COLORS[verdict])
	if _cheer.follow(player, before, _combos[player], _lanes) >= 3:
		_backdrop.party(PARTY_S)
	_backdrop.energy(float(_combos.slice(0, _lanes).max()) / LIVELIEST)
	_show_scores()


## A tilted badge that pops up beside the player's track.
func _flash_badge(player: int, words: String, color: Color) -> void:
	var badge := _verdicts[player]
	badge.text = words.to_upper()
	var style := Style.box(Color(color.darkened(0.78), 0.85), color, 0.55)
	style.content_margin_left = 30 if _lanes == 1 else 18
	style.content_margin_right = style.content_margin_left
	badge.add_theme_stylebox_override("normal", style)
	badge.add_theme_color_override("font_color", color.lightened(0.55))
	badge.visible = true
	badge.size = badge.get_combined_minimum_size()
	var at := Vector2(0.2, 0.33) if _lanes == 1 else Vector2(0.11 + 0.78 * player, 0.57)
	badge.position = get_viewport().get_visible_rect().size * at - badge.size / 2.0
	badge.pivot_offset = badge.size / 2.0
	badge.rotation = -0.09
	badge.scale = Vector2.ONE * 1.35
	create_tween().tween_property(badge, "scale", Vector2.ONE, 0.18)
	_verdict_lefts[player] = 0.7


## The card shows the move being held, or the one due next.
func _show_next(player: int, t: float) -> void:
	var move := ""
	var due := false
	for event in _judges[player].events:
		if event.t - t > NEXT_S:
			break
		var over: float = event.t + (event.dur if event.move in Chart.HELD else 0.4)
		if event.verdict == "" and t <= over:
			move = event.move
			due = t >= event.t - DUE_S
			break
	var card := _next_cards[player]
	card.move = move
	card.now_due = due
	card.visible = move != ""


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
	for player in 2:
		_verdict_lefts[player] -= delta
		if _verdict_lefts[player] <= 0.0:
			_verdicts[player].visible = false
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
	if not _timing and not _clock.is_paused():
		_note_due(t)
	for player in _lanes:
		_follow_lane(player, t)
	_follow_beats(t)
	var size := get_viewport().get_visible_rect().size
	_progress_track.size = Vector2(size.x, 8.0)
	_progress.size = Vector2(size.x * clampf(t / maxf(_clock.length(), 1.0), 0.0, 1.0), 8.0)
	if _report_s > 0.0:
		_measure(t)


## One player's moves at time t: judged, drawn and counted.
func _follow_lane(player: int, t: float) -> void:
	var judge := _judges[player]
	if _autoplay and not _clock.is_paused():
		for event in judge.events:
			if event.t > t:
				break
			if event.verdict == "" and event.move not in Chart.HELD:
				_show_verdict(player, judge.press(event.move, t))
	if not _by_camera and not _clock.is_paused():
		judge.watch(t, _autoplay or Input.is_physical_key_pressed(_run_key(player)))
	if not _timing:
		for verdict in judge.update(t):
			_show_verdict(player, verdict)
	_tracks[player].show_time(t)
	_show_next(player, t)
	_combo_boxes[player].visible = _combos[player] >= COMBO_FROM and _hint.text == "" and not _timing
	_combo_counts[player].text = str(_combos[player])


func _run_key(player: int) -> Key:
	if _lanes == 1:
		return RUN_KEY
	return LEFT_RUN_KEY if player == 0 else SECOND_RUN_KEY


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


## Left or right on the selected line: another number of players, level, song or language.
func _change(step: int) -> void:
	match _row:
		Row.PLAYERS:
			_players = wrapi(_players + step, 1, 3)
			_use_players(_players)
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
	for judge in _judges:
		judge.late_s = 0.0
		judge.windup_s = 0.0
	_figure.visible = false
	if _lost:
		_resume()


func _on_move(move: String, age_s: float, player: int) -> void:
	if _state != "play" or not _by_camera or _clock.is_paused() or player >= _lanes:
		return
	var t := _clock.time() - age_s
	_moves_seen += 1
	if not _timing:
		var judge := _judges[player]
		var off := judge.lateness(move, t - _offset_s)
		var verdict := judge.press(move, t - _offset_s)
		# In Godot's log, to tell a move the camera missed from one that came too late.
		print("MOVE player=%d %s at %.2f s, %+.2f s from due: %s" % [
			player + 1, move, t - _offset_s, off, verdict if verdict else "not counted"])
		_note({"move": move, "player": player, "song_t": t - _offset_s, "verdict": verdict})
		_show_verdict(player, verdict)
	elif move == "jump":
		_jumps.append(t)
		_flash_badge(0, tr("Jump"), VERDICT_COLORS.Perfect)


func _on_pose(pose: Dictionary) -> void:
	_figure.show_pose(pose)
	var player := int(pose.get("player", 0))
	if _state == "play" and _by_camera and not _timing and not _clock.is_paused() and player < _lanes:
		_judges[player].watch(_clock.time() - pose.age_ms / 1000.0 - _offset_s, pose.get("running", false))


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
		for judge in _judges:
			judge.update(_clock.length() + 10.0)
	_show_scores()
	_keep_result()
	var song := _songs[_selected]
	var next_in_mix: bool = song.in_mix and _selected + 1 < _songs.size() and _songs[_selected + 1].in_mix
	if not next_in_mix:
		_show_results()
		return
	_set_state("break")
	_break_left = BREAK_S
	var lines: PackedStringArray = []
	for player in _lanes:
		var counts := _judges[player].counts
		var line := tr("%d perfect, %d good, %d missed") % [counts.Perfect, counts.Good, counts.Miss]
		lines.append(line if _lanes == 1 else tr("Player %d: %s") % [player + 1, line])
	_message.text = "%s\n\n%s" % ["\n".join(lines), tr("Next: %s") % _songs[_selected + 1].title]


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
	var played := _judges.any(func(judge: Judge) -> bool:
		return judge.counts.Perfect + judge.counts.Good + judge.counts.Miss > 0)
	if not played:
		return
	if _by_camera:
		for player in _lanes:  # beside the MOVE lines: what was asked for
			for event in _judges[player].events:
				if event.verdict != "":
					print("DUE player=%d %s at %.2f s: %s" % [player + 1, event.move, event.t, event.verdict])
	var result := {"name": _songs[_selected].title, "counts": _judges[0].counts.duplicate(),
		"moves": _judges[0].by_move()}
	if _lanes == 2:  # the second player's, beside the first's
		result.other = {"counts": _judges[1].counts.duplicate(), "moves": _judges[1].by_move()}
	_results.append(result)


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
		return
	var two_play := _state == "play" and _lanes == 2
	if two_play and LEFT_KEYS.has(key.physical_keycode):
		_press(0, LEFT_KEYS[key.physical_keycode])
	elif key.keycode == KEY_ESCAPE or (_state == "done" and key.keycode == KEY_ENTER):
		_show_menu()
	elif key.keycode == KEY_K and _by_camera and not _timing and _state != "done":
		_use_keyboard()
	elif _state == "play":
		if KEYS.has(key.keycode):
			_press(_lanes - 1, KEYS[key.keycode])  # the arrows are the second player's
		elif key.keycode == KEY_SPACE and not _lost:
			_clock.set_paused(not _clock.is_paused())
			_message.text = tr("Paused") if _clock.is_paused() else ""
		elif key.keycode == KEY_N:
			_clock.stop()
			_end_song(false)


## A move made with a key.
func _press(player: int, move: String) -> void:
	if not _clock.is_paused() and not _timing:
		_show_verdict(player, _judges[player].press(move, _clock.time()))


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
				_set_lanes(1)  # one jumps for the timing test
				_use_players(1)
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
	for player in _lanes:
		var counts := _judges[player].counts
		print("REPORT%s song=%s seconds=%.1f camera=%s moves_seen=%d perfect=%d good=%d miss=%d clock_spread_ms=%.0f last_drift_ms=%.0f" % [
			"" if _lanes == 1 else " player=%d" % (player + 1), _songs[_selected].name, t, _by_camera, _moves_seen,
			counts.Perfect, counts.Good, counts.Miss, (_drift_max - _drift_min) * 1000.0, drift * 1000.0])
	if _screenshot != "" and DisplayServer.get_name() != "headless":
		RenderingServer.force_draw()  # a hidden window may not redraw by itself
		get_viewport().get_texture().get_image().save_png(_screenshot)
	get_tree().quit()
