extends Node
## The player, or two, as the camera tracker sees them.

signal moved(move: String, age_s: float, player: int)
signal posed(pose: Dictionary)

const TrackerLink := preload("res://scripts/tracker_link.gd")
const SWITCH_AGAIN_MS := 500  # ask the tracker again if it still counts otherwise

## How many are playing. The tracker is told, and poses from before it knew are ignored.
var players := 1:
	set(value):
		if value == players:
			return
		var held := raised  # hands still up must not count as newly raised
		players = value
		_phases = ["framing", "framing"]
		_advices = [["Hold still..."], ["Hold still..."]]
		_hands = [held, "none"]
		_recalibrating = [false, false]
var phase: String:  # the tracker's: "framing", "calibrating" or "ready" (all are)
	get:
		for player in players:
			if _phases[player] != "ready":
				return _phases[player]
		return "ready"
var problem: String:  # why the camera cannot be used, or ""
	get:
		return say(_problem)
var guidance: String:  # what to tell the players now
	get:
		return _guidance()
var raised: String:  # hands up: "left", "right", "both" or "none". Anyone's count.
	get:
		var up := "none"
		for player in players:
			if _hands[player] == "both":
				return "both"
			if up == "none":
				up = _hands[player]
		return up
var seeing := false  # pictures are arriving

# What to say, in English with the values to fill in, so that it follows the language.
var _problem := []
var _starting := ["Starting the camera..."]  # until the first picture
var _phases := ["framing", "framing"]
var _advices := [["Hold still..."], ["Hold still..."]]
var _hands := ["none", "none"]
var _recalibrating := [false, false]
var _link := TrackerLink.new()
var _asked_at := 0
var _switched_at := -SWITCH_AGAIN_MS


func _ready() -> void:
	add_child(_link)
	_link.pose_received.connect(_on_pose)
	_link.move_received.connect(_on_move)
	_link.status_received.connect(_on_status)


func start(tracker_args: PackedStringArray, launch: bool) -> void:
	if _link.listen() != OK:
		_fail("Port %d is busy. Is another copy running?", [TrackerLink.PORT])
	elif launch and _link.launch(tracker_args) != OK:
		_fail("Tracker not installed. Run \"uv sync\" in the tracker folder.")


## Something for the tracker to write down, when it saves the game.
func note(data: Dictionary) -> void:
	_link.send({"type": "note", "note": data})


## Forget where the players stood, ready for a new start.
func calibrate() -> void:
	var ask := false
	for player in players:
		if _phases[player] == "ready":
			_recalibrating[player] = true
			_phases[player] = "framing"
			_advices[player] = ["Hold still..."]
			ask = true
	if ask:
		_ask()


## What to tell a player, from a pose message.
static func advice(pose: Dictionary) -> Array:
	if not pose.found:
		return ["No one in view"]
	if pose.phase == "ready":
		return ["Ready" if pose.visible else "I cannot see your hips"]
	if pose.get("raised", "none") != "none":
		return ["Lower your arms"]
	match pose.framing:
		"out_of_view":
			return ["Step back until your hips show"]
		"no_room":
			return ["I need room below your hips: step back or tilt the screen"]
	return ["Hold still... %d%%", roundi(pose.progress * 100)]


## A message and its values as a sentence, in the language of the game.
static func say(message: Array) -> String:
	if message.is_empty():
		return ""
	var words := str(TranslationServer.translate(message[0]))
	return words if message.size() == 1 else words % message.slice(1)


func _guidance() -> String:
	if _problem:
		return say(_problem)
	if not seeing:
		return say(_starting)
	if players == 1:
		return say(_advices[0])
	var lines: PackedStringArray = []
	for player in players:
		var words := say(_advices[player])
		lines.append(str(TranslationServer.translate("Player %d: %s")) % [player + 1, words])
	return "\n".join(lines)


func _ask() -> void:
	_asked_at = Time.get_ticks_msec()
	_link.send({"type": "calibrate"})


func _fail(why: String, values: Array = []) -> void:
	if _problem.is_empty():
		_problem = [why] + values
		_phases = ["framing", "framing"]
		_hands = ["none", "none"]
		seeing = false


func _on_pose(pose: Dictionary) -> void:
	seeing = true
	var tracked := 2 if pose.has("player") else 1  # it numbers them only when there are two
	if tracked != players:
		if Time.get_ticks_msec() - _switched_at >= SWITCH_AGAIN_MS:
			_switched_at = Time.get_ticks_msec()
			_link.send({"type": "players", "count": players})
		return
	var player := int(pose.get("player", 0))
	_hands[player] = pose.get("raised", "none")
	if _recalibrating[player] and pose.phase == "ready":  # sent before the request arrived
		if Time.get_ticks_msec() - _asked_at > 1000:
			_ask()
	else:
		_recalibrating[player] = false
		_phases[player] = pose.phase
		_advices[player] = advice(pose)
	posed.emit(pose)


func _on_move(move: String, age_ms: int, player: int) -> void:
	if player < players:
		moved.emit(move, age_ms / 1000.0, player)


func _on_status(state: String, detail: String) -> void:
	if state == "error" or state == "camera_unavailable":
		_fail(detail)
	elif state == "waiting_camera":
		_starting = [detail]


func _process(_delta: float) -> void:
	if _link.has_stopped():
		_fail("The tracker stopped. See %s", [ProjectSettings.globalize_path("user://tracker.log")])
