extends Control
## Large symbol for the move just detected: up for jump, down for squat, bars for still.

const SHOW_S := 0.8
const COLORS := {"jump": Color("38bdf8"), "squat": Color("f472b6"), "still": Color("a3a3a3")}

var _move := ""
var _left := 0.0
var _still := false


func flash(move: String) -> void:
	_move = move
	_left = SHOW_S
	queue_redraw()


func set_still(still: bool) -> void:
	if still != _still:
		_still = still
		queue_redraw()


func _process(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			queue_redraw()


func _draw() -> void:
	var shown := _move if _left > 0.0 else ("still" if _still else "")
	if shown == "":
		return
	var center := Vector2(size.x * 0.82, size.y * 0.5)
	var r := size.y * 0.16
	var color: Color = COLORS[shown]
	match shown:
		"jump":
			draw_colored_polygon([center + Vector2(0, -r), center + Vector2(r, r), center + Vector2(-r, r)], color)
		"squat":
			draw_colored_polygon([center + Vector2(-r, -r), center + Vector2(r, -r), center + Vector2(0, r)], color)
		"still":
			for side in [-1.0, 1.0]:
				draw_rect(Rect2(center + Vector2(side * r * 0.5 - r * 0.25, -r), Vector2(r * 0.5, r * 2)), color)
	draw_string(ThemeDB.fallback_font, center + Vector2(-r * 2, r + 64), shown.to_upper(),
		HORIZONTAL_ALIGNMENT_CENTER, r * 4, 56, color)
