extends Control
## Draws the tracked body as a stick figure, mirrored like a mirror would show it.

const Style := preload("res://scripts/style.gd")
const BONES: Array[Vector2i] = [
	Vector2i(11, 12), Vector2i(11, 13), Vector2i(13, 15), Vector2i(12, 14), Vector2i(14, 16),
	Vector2i(11, 23), Vector2i(12, 24), Vector2i(23, 24),
	Vector2i(23, 25), Vector2i(25, 27), Vector2i(24, 26), Vector2i(26, 28),
	Vector2i(27, 29), Vector2i(29, 31), Vector2i(28, 30), Vector2i(30, 32),
]
const MIN_VISIBILITY := 0.5

var _points: Array = []
var _aspect := 16.0 / 9.0
var _color := Color.WHITE


func show_pose(pose: Dictionary) -> void:
	_points = pose.get("points", [])
	_aspect = pose.get("aspect", _aspect)
	var is_ready: bool = pose.get("visible", false) and pose.get("phase", "") == "ready"
	_color = Color("4ade80") if is_ready else Color("fbbf24")
	queue_redraw()


## The camera frame, scaled to fit this control without distortion.
func _frame_rect() -> Rect2:
	var frame := Vector2(_aspect, 1.0)
	frame *= minf(size.x / frame.x, size.y / frame.y)
	return Rect2((size - frame) / 2.0, frame)


func _to_screen(point: Array, rect: Rect2) -> Vector2:
	return rect.position + Vector2(1.0 - point[0], point[1]) * rect.size


func _draw() -> void:
	var rect := _frame_rect()
	draw_style_box(Style.box(Color(0.04, 0.03, 0.12, 0.72), Color(0.55, 0.5, 0.95, 0.7), 0.2), rect)
	if _points.size() < 33:
		return
	for bone in BONES:
		var a: Array = _points[bone.x]
		var b: Array = _points[bone.y]
		if a[2] >= MIN_VISIBILITY and b[2] >= MIN_VISIBILITY:
			draw_line(_to_screen(a, rect), _to_screen(b, rect), _color, 8.0, true)
	var nose: Array = _points[0]
	if nose[2] >= MIN_VISIBILITY:
		var shoulders := _to_screen(_points[11], rect).distance_to(_to_screen(_points[12], rect))
		draw_circle(_to_screen(nose, rect), shoulders * 0.35, _color)
