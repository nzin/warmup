extends Control
## Large symbol for the move just detected: up for jump, down for squat, a fist for a punch,
## arrowheads while running.

const SHOW_S := 0.8
const Chart := preload("res://scripts/chart.gd")

var place := 0.82  # across the screen, from 0 to 1

var _move := ""
var _left := 0.0
var _running := false


func flash(move: String) -> void:
	_move = move
	_left = SHOW_S
	queue_redraw()


func set_running(running: bool) -> void:
	if running != _running:
		_running = running
		queue_redraw()


func _process(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			queue_redraw()


func _draw() -> void:
	var shown := _move if _left > 0.0 else ("run" if _running else "")
	if shown == "":
		return
	var center := Vector2(size.x * place, size.y * 0.5)
	var r := size.y * 0.16
	var color: Color = Chart.COLORS[shown]
	match shown:
		"jump":
			draw_colored_polygon([center + Vector2(0, -r), center + Vector2(r, r), center + Vector2(-r, r)], color)
		"squat":
			draw_colored_polygon([center + Vector2(-r, -r), center + Vector2(r, -r), center + Vector2(0, r)], color)
		"punch_left", "punch_right":
			# The stick figure faces the player like a mirror: the same side for the fist.
			var fist := center + Vector2(-r * 0.5 if shown == "punch_left" else r * 0.5, 0)
			draw_circle(fist, r * 0.75, color)
			draw_rect(Rect2(fist + Vector2(-r * 0.45, r * 0.7), Vector2(r * 0.9, r * 0.3)), color.darkened(0.3))
		"run":
			for up in [-0.5, 0.3]:
				var tip := center + Vector2(0, r * (up - 0.4))
				draw_polyline([tip + Vector2(-r, r * 0.8), tip, tip + Vector2(r, r * 0.8)], color, r * 0.3)
	draw_string(ThemeDB.fallback_font, center + Vector2(-r * 2, r + 64), Chart.LABELS[shown],
		HORIZONTAL_ALIGNMENT_CENTER, r * 4, 56, color)
