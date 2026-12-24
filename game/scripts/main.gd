extends Node
## Milestone 1: framing, calibration and the moves the tracker detects.
##
## Options, given after "--" on the command line:
##   --record           spoken session that saves your body points (no video)
##   --synthetic        fake figure, no camera
##   --no-launch        do not start the tracker (run tracker/run.sh yourself)
##   --report=SECONDS   measure for that long, print a summary and quit
##   --screenshot=PATH  with --report, also save a picture of the window

const TrackerLink := preload("res://scripts/tracker_link.gd")
const StickFigure := preload("res://scripts/stick_figure.gd")
const MoveSymbol := preload("res://scripts/move_symbol.gd")

const WARMUP_S := 1.0  # left out of the report while the camera settles
const GIVE_UP_S := 120.0
const RUNNING_STATES := ["starting", "waiting_camera", "tracking", "recording"]

var _link := TrackerLink.new()
var _figure := StickFigure.new()
var _symbol := MoveSymbol.new()
var _status := Label.new()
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
var _found := 0
var _visible := 0
var _age_total := 0.0
var _moves := {"jump": 0, "squat": 0}
var _done := false


func _ready() -> void:
	_build_screen()
	var tracker_args := PackedStringArray()
	var launch := true
	for arg in OS.get_cmdline_user_args():
		if arg == "--synthetic" or arg == "--record" or arg == "--quiet":
			tracker_args.append(arg)
		elif arg == "--no-launch":
			launch = false
		elif arg.begins_with("--report="):
			_report_s = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--screenshot="):
			_screenshot = arg.trim_prefix("--screenshot=")
	_started_at = _now()

	add_child(_link)
	_link.pose_received.connect(_on_pose)
	_link.move_received.connect(_on_move)
	_link.status_received.connect(_on_status)
	if _link.listen() != OK:
		_on_status("error", "Port %d is busy. Is another copy running?" % TrackerLink.PORT)
	elif launch and _link.launch(tracker_args) != OK:
		_on_status("error", "Tracker not installed. Run \"uv sync\" in the tracker folder.")


func _build_screen() -> void:
	var background := ColorRect.new()
	background.color = Color("111827")
	for control: Control in [background, _figure, _symbol, _cue]:
		control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(control)
	_status.position = Vector2(24, 16)
	_status.add_theme_font_size_override("font_size", 44)  # read from across the room
	_status.text = "Starting the tracker..."
	add_child(_status)
	_stats.position = Vector2(24, 80)
	_stats.add_theme_font_size_override("font_size", 20)
	add_child(_stats)
	_cue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cue.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_cue.add_theme_font_size_override("font_size", 72)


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
		_status.text = "Recording finished. %s" % detail
	elif state != "starting":
		_status.text = detail


func _guidance(pose: Dictionary) -> String:
	if not pose.found:
		return "No one in view"
	if pose.phase == "ready":
		return "Ready" if pose.visible else "I cannot see your hips"
	match pose.framing:
		"out_of_view":
			return "Step back until your hips show"
		"no_room":
			return "I need room below your hips: step back or tilt the screen"
	return "Hold still... %d%%" % roundi(pose.progress * 100)


func _on_pose(pose: Dictionary) -> void:
	var now := _now()
	_figure.show_pose(pose)
	_symbol.set_still(pose.still)
	_status.text = _guidance(pose)

	_window_count += 1
	if now - _window_start >= 1.0:
		_fps = _window_count / (now - _window_start)
		_window_start = now
		_window_count = 0
	_stats.text = "%.0f poses per second, %d ms old" % [_fps, pose.age_ms]

	if _first_pose_at < 0.0:
		_first_pose_at = now
		print("STATUS tracking")
		_last_status = "tracking"
	if now - _first_pose_at >= WARMUP_S:
		_poses += 1
		_found += int(pose.found)
		_visible += int(pose.visible)
		_age_total += pose.age_ms


func _on_move(move: String, age_ms: int) -> void:
	_symbol.flash(move)
	_moves[move] = _moves.get(move, 0) + 1
	print("MOVE %s age_ms=%d" % [move, age_ms])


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
	print("REPORT poses=%d fps=%.1f found=%d%% visible=%d%% age_ms=%.0f jumps=%d squats=%d last_status=%s" % [
		_poses, _poses / seconds, 100 * _found / count, 100 * _visible / count,
		_age_total / count, _moves.jump, _moves.squat, _last_status])
	if _screenshot != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_screenshot)
	get_tree().quit()
