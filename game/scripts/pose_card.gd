extends Control
## A framed picture of a move with its name, to show what to do.

const Chart := preload("res://scripts/chart.gd")
const Style := preload("res://scripts/style.gd")
const PoseArt := preload("res://scripts/pose_art.gd")

var move := "":
	set(value):
		if value != move:
			move = value
			queue_redraw()
var now_due := false:  # brighter: it is time
	set(value):
		if value != now_due:
			now_due = value
			queue_redraw()


func _process(_delta: float) -> void:
	if move == "run" and is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if move == "":
		return
	var color: Color = Chart.COLORS[move]
	var fill := Color(color.darkened(0.82), 0.82)
	if now_due:
		fill = Color(color.darkened(0.6), 0.9)
	draw_style_box(Style.box(fill, color.lightened(0.3) if now_due else color, 0.6 if now_due else 0.25), Rect2(Vector2.ZERO, size))
	var name_h := size.y * 0.17
	var floor_y := (size.y - name_h) * 0.94
	draw_set_transform(Vector2(size.x / 2.0, floor_y), 0.0, Vector2(1.0, 0.16))
	draw_circle(Vector2.ZERO, size.x * 0.34, Color(color, 0.3))
	draw_set_transform(Vector2.ZERO)
	var time := Time.get_ticks_msec() / 1000.0
	PoseArt.draw(self, move, Rect2(size.x * 0.08, size.y * 0.05, size.x * 0.84, size.y - name_h - size.y * 0.06), color, time)
	var words := tr(Chart.LABELS[move])
	var font_size := int(name_h * 0.82)
	var wide := Style.HEADLINE.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	font_size = int(font_size * minf(1.0, (size.x - 16.0) / maxf(wide, 1.0)))
	var base := Vector2(0, size.y - name_h * 0.3)
	draw_string_outline(Style.HEADLINE, base, words, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 8, Style.OUTLINE)
	draw_string(Style.HEADLINE, base, words, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, color.lightened(0.55))
