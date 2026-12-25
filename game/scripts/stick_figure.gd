extends Control
## Draws each tracked body as a stick figure, mirrored like a mirror would show it.

const Style := preload("res://scripts/style.gd")
const BONES: Array[Vector2i] = [
	Vector2i(11, 12), Vector2i(11, 13), Vector2i(13, 15), Vector2i(12, 14), Vector2i(14, 16),
	Vector2i(11, 23), Vector2i(12, 24), Vector2i(23, 24),
	Vector2i(23, 25), Vector2i(25, 27), Vector2i(24, 26), Vector2i(26, 28),
	Vector2i(27, 29), Vector2i(29, 31), Vector2i(28, 30), Vector2i(30, 32),
]
const MIN_VISIBILITY := 0.5
const READY := Color("4ade80")  # the tracker sees this body well
const WAITING := Color("fbbf24")  # it does not, yet

var numbered := false  # write each player's number over their head

var _people := {}  # player: {"points", "color"}
var _aspect := 16.0 / 9.0


func show_pose(pose: Dictionary) -> void:
	_aspect = pose.get("aspect", _aspect)
	var is_ready: bool = pose.get("visible", false) and pose.get("phase", "") == "ready"
	_people[int(pose.get("player", 0))] = {
		"points": pose.get("points", []), "color": READY if is_ready else WAITING}
	queue_redraw()


## Forget everyone, until they are seen again.
func clear() -> void:
	_people.clear()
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
	for player: int in _people:
		_draw_person(rect, player, _people[player].points, _people[player].color)


func _draw_person(rect: Rect2, player: int, points: Array, color: Color) -> void:
	if points.size() < 33:
		return
	for bone in BONES:
		var a: Array = points[bone.x]
		var b: Array = points[bone.y]
		if a[2] >= MIN_VISIBILITY and b[2] >= MIN_VISIBILITY:
			draw_line(_to_screen(a, rect), _to_screen(b, rect), color, 8.0, true)
	var nose: Array = points[0]
	if nose[2] >= MIN_VISIBILITY:
		var shoulders := _to_screen(points[11], rect).distance_to(_to_screen(points[12], rect))
		var head := _to_screen(nose, rect)
		draw_circle(head, shoulders * 0.35, color)
		if numbered:
			var tall := clampi(int(rect.size.y * 0.1), 18, 56)  # smaller with the picture
			draw_string(ThemeDB.fallback_font, head + Vector2(-100, -shoulders * 0.35 - tall * 0.25), str(player + 1),
				HORIZONTAL_ALIGNMENT_CENTER, 200, tall, color)
