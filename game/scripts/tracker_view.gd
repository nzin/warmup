extends Node
## Milestone 1: framing, calibration and the moves the tracker detects.
##
## Options, given after "--" on the command line:
##   --record           spoken session that saves your body points (no video)
##   --jumps            with --record: a session of jumps only
##   --duo              try the tracker with two players side by side
##   --synthetic        fake figure, no camera
##   --no-launch        do not start the tracker (run tracker/run.sh yourself)
##   --report=SECONDS   measure for that long, print a summary and quit
##   --screenshot=PATH  with --report, also save a picture of the window

const CameraPlayer := preload("res://scripts/camera_player.gd")
const TrackerLink := preload("res://scripts/tracker_link.gd")
const StickFigure := preload("res://scripts/stick_figure.gd")
const MoveSymbol := preload("res://scripts/move_symbol.gd")
const Backdrop := preload("res://scripts/backdrop.gd")

const WARMUP_S := 1.0  # left out of the report while the camera settles
const GIVE_UP_S := 120.0
const RUNNING_STATES := ["starting", "waiting_camera", "tracking", "recording"]
const SYMBOL_PLACES := [[0.82], [0.13, 0.87]]  # by number of players

var _link := TrackerLink.new()
var _figure := StickFigure.new()
var _players := 1
var _symbols: Array[MoveSymbol] = []
var _statuses: Array[Label] = []  # what to tell each player
var _tallies: Array[Label] = []  # the moves of each, with two players
var _stats := Label.new()
var _cue := Label.new()

var _window_start := 0.0
var _window_count := 0
var _fps := 0.0
var _last_status := "starting"

var _report_s := 0.0
var _screenshot := ""
var _started_at := 0.0
var _first_pose_at := -1.0
var _poses := 0
var _found := [0, 0]
var _visible := [0, 0]
var _age_total := 0.0
var _moves: Array[Dictionary] = [{}, {}]  # move: how often, for each player
var _in_view := [false, false]
var _done := false


func _ready() -> void:
	var tracker_args := PackedStringArray()
	var launch := true
	for arg in OS.get_cmdline_user_args():
		if arg in ["--synthetic", "--record", "--jumps", "--quiet"]:
			tracker_args.append(arg)
		elif arg == "--duo":
			_players = 2
			tracker_args.append_array(["--players", "2"])
		elif arg == "--no-launch":
			launch = false
		elif arg.begins_with("--report="):
			_report_s = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	_started_at = _now()
	_build_screen()

	add_child(_link)
	_link.pose_received.connect(_on_pose)
	_link.move_received.connect(_on_move)
	_link.status_received.connect(_on_status)
	if _link.listen() != OK:
		_on_status("error", "Port %d is busy. Is another copy running?" % TrackerLink.PORT)
	elif launch and _link.launch(tracker_args) != OK:
		_on_status("error", "Tracker not installed. Run \"uv sync\" in the tracker folder.")


func _build_screen() -> void:
	add_child(Backdrop.new())
	_figure.numbered = _players > 1
	for player in _players:
		var symbol := MoveSymbol.new()
		symbol.place = SYMBOL_PLACES[_players - 1][player]
		_symbols.append(symbol)
	for control: Control in [_figure] + _symbols + [_cue]:
		control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(control)
	for player in _players:
		var status := _column(player, 44 if _players == 1 else 36)  # read from across the room
		status.offset_top = 16
		_statuses.append(status)
	_statuses[0].text = "Starting the tracker..."
	_stats.add_theme_font_size_override("font_size", 20 if _players == 1 else 28)
	if _players == 1:
		_stats.position = Vector2(24, 80)
	else:
		_stats.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		_stats.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_stats.offset_bottom = -64
		_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for player in _players:
			var tally := _column(player, 28)
			tally.anchor_top = 1.0
			tally.anchor_bottom = 1.0
			tally.grow_vertical = Control.GROW_DIRECTION_BEGIN
			tally.offset_bottom = -16
			_tallies.append(tally)
			_show_tally(player)
	add_child(_stats)
	_cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cue.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_cue.add_theme_font_size_override("font_size", 72)
	if _players > 1:
		_cue.offset_bottom = -150  # above the frame rate and the counts


## A label across the screen, or with two players, across that player's half.
func _column(player: int, font_size: int) -> Label:
	var label := Label.new()
	label.anchor_left = float(player) / _players
	label.anchor_right = float(player + 1) / _players
	label.offset_left = 24
	label.offset_right = -24
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if player == 1:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label


func _show_tally(player: int) -> void:
	var made := _moves[player]
	_tallies[player].text = "Player %d:  jumps %d,  squats %d,  punches %d" % [
		player + 1, made.get("jump", 0), made.get("squat", 0), _punches(player)]


func _punches(player: int) -> int:
	return _moves[player].get("punch_left", 0) + _moves[player].get("punch_right", 0)


func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


func _on_status(state: String, detail: String) -> void:
	if state != _last_status:
		print("STATUS %s %s" % [state, detail])
		_last_status = state
	if state == "recording":
		_cue.text = detail
	elif state == "recording_done":
		_cue.text = ""
		_statuses[0].text = "Recording finished. %s" % detail
	elif state != "starting":
		_statuses[0].text = detail
		if _players > 1:
			_statuses[1].text = ""


func _on_pose(pose: Dictionary) -> void:
	var now := _now()
	var player := int(pose.get("player", 0))
	if player >= _players:
		return
	_figure.show_pose(pose)
	_symbols[player].set_running(pose.get("running", false))
	_statuses[player].text = CameraPlayer.say(CameraPlayer.advice(pose))
	_in_view[player] = pose.found

	if player == 0:  # one message per picture and player: count the pictures
		_window_count += 1
		if now - _window_start >= 1.0:
			_fps = _window_count / (now - _window_start)
			_window_start = now
			_window_count = 0
	if _players == 1:
		_stats.text = "%.0f poses per second, %d ms old" % [_fps, pose.age_ms]
	else:
		_stats.text = "%.0f pictures per second, %d ms old, %d in view" % [
			_fps, pose.age_ms, _in_view.count(true)]

	if _first_pose_at < 0.0:
		_first_pose_at = now
		print("STATUS tracking")
		_last_status = "tracking"
	if now - _first_pose_at >= WARMUP_S:
		_found[player] += int(pose.found)
		_visible[player] += int(pose.visible)
		if player == 0:
			_poses += 1
			_age_total += pose.age_ms


func _on_move(move: String, age_ms: int, player: int) -> void:
	if player >= _players:
		return
	_symbols[player].flash(move)
	_moves[player][move] = _moves[player].get(move, 0) + 1
	if _players > 1:
		_show_tally(player)
	print("MOVE %s age_ms=%d%s" % [move, age_ms, "" if _players == 1 else " player=%d" % (player + 1)])


func _process(_delta: float) -> void:
	if _link.has_stopped() and _last_status in RUNNING_STATES:
		_on_status("stopped", "The tracker stopped. See %s" % ProjectSettings.globalize_path("user://tracker.log"))
	if _report_s <= 0.0 or _done:
		return
	var now := _now()
	var measured := _first_pose_at >= 0.0 and now - _first_pose_at >= WARMUP_S + _report_s
	if measured or _last_status in ["stopped", "error", "camera_unavailable"] or now - _started_at > GIVE_UP_S:
		_done = true
		_finish()


func _finish() -> void:
	var seconds := maxf(_now() - _first_pose_at - WARMUP_S, 0.001)
	var count := maxi(_poses, 1)
	for player in _players:
		print("REPORT%s poses=%d fps=%.1f found=%d%% visible=%d%% age_ms=%.0f jumps=%d squats=%d punches=%d last_status=%s" % [
			"" if _players == 1 else " player=%d" % (player + 1), _poses, _poses / seconds,
			100 * _found[player] / count, 100 * _visible[player] / count, _age_total / count,
			_moves[player].get("jump", 0), _moves[player].get("squat", 0), _punches(player), _last_status])
	if _screenshot != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_screenshot)
	get_tree().quit()
