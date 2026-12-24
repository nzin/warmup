extends Node
## The player as the camera tracker sees them.

signal moved(move: String, age_s: float)
signal posed(pose: Dictionary)

const TrackerLink := preload("res://scripts/tracker_link.gd")

var phase := "framing"  # the tracker's: "framing", "calibrating" or "ready"
var problem := ""  # why the camera cannot be used, or ""
var guidance := "Starting the camera..."
var raised := "none"  # hands up: "left", "right", "both" or "none"
var seeing := false  # pictures are arriving

var _link := TrackerLink.new()
var _recalibrating := false
var _asked_at := 0


func _ready() -> void:
	add_child(_link)
	_link.pose_received.connect(_on_pose)
	_link.move_received.connect(func(move: String, age_ms: int) -> void: moved.emit(move, age_ms / 1000.0))
	_link.status_received.connect(_on_status)


func start(tracker_args: PackedStringArray, launch: bool) -> void:
	if _link.listen() != OK:
		_fail("Port %d is busy. Is another copy running?" % TrackerLink.PORT)
	elif launch and _link.launch(tracker_args) != OK:
		_fail("Tracker not installed. Run \"uv sync\" in the tracker folder.")


## Forget where the player stood, ready for a new start.
func calibrate() -> void:
	if phase == "ready":
		_recalibrating = true
		phase = "framing"
		guidance = "Hold still..."
		_ask()


## What to tell the player, from a pose message.
static func advice(pose: Dictionary) -> String:
	if not pose.found:
		return "No one in view"
	if pose.phase == "ready":
		return "Ready" if pose.visible else "I cannot see your hips"
	if pose.get("raised", "none") != "none":
		return "Lower your arms"
	match pose.framing:
		"out_of_view":
			return "Step back until your hips show"
		"no_room":
			return "I need room below your hips: step back or tilt the screen"
	return "Hold still... %d%%" % roundi(pose.progress * 100)


func _ask() -> void:
	_asked_at = Time.get_ticks_msec()
	_link.send({"type": "calibrate"})


func _fail(why: String) -> void:
	if problem == "":
		problem = why
		guidance = why
		phase = "framing"
		raised = "none"
		seeing = false


func _on_pose(pose: Dictionary) -> void:
	seeing = true
	raised = pose.get("raised", "none")
	if _recalibrating and pose.phase == "ready":  # sent before the request arrived
		if Time.get_ticks_msec() - _asked_at > 1000:
			_ask()
	else:
		_recalibrating = false
		phase = pose.phase
		guidance = advice(pose)
	posed.emit(pose)


func _on_status(state: String, detail: String) -> void:
	if state == "error" or state == "camera_unavailable":
		_fail(detail)
	elif state == "waiting_camera":
		guidance = detail


func _process(_delta: float) -> void:
	if _link.has_stopped():
		_fail("The tracker stopped. See %s" % ProjectSettings.globalize_path("user://tracker.log"))
