extends Node
## Shows the game, or with --tracker or --record after "--", the camera tracker screen.

const Game := preload("res://scripts/game.gd")
const TrackerView := preload("res://scripts/tracker_view.gd")
const TRACKER_OPTIONS := ["--tracker", "--record"]


func _ready() -> void:
	var tracker := Array(OS.get_cmdline_user_args()).any(func(arg: String) -> bool: return arg in TRACKER_OPTIONS)
	add_child(TrackerView.new() if tracker else Game.new())
