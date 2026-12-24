extends Control
## One lane of moves falling towards the hit line. A move's centre is on the line at its time;
## a "still" bar lies across the line for as long as it lasts.

const AHEAD_S := 3.5  # how long a move is visible before it is due
const HIT_AT := 0.8  # the line's height, as a share of the screen
const COLORS := {"jump": Color("38bdf8"), "squat": Color("f472b6"), "still": Color("a3a3a3")}

var events: Array[Dictionary] = []  # from the judge, with verdicts
var now := 0.0


func _draw() -> void:
	var hit_y := size.y * HIT_AT
	var speed := hit_y / AHEAD_S
	var center := size.x / 2.0
	var r := size.y * 0.065
	var lane := r * 5.0
	draw_rect(Rect2(center - lane / 2.0, 0, lane, size.y), Color(1, 1, 1, 0.05))
	draw_line(Vector2(center - lane * 0.75, hit_y), Vector2(center + lane * 0.75, hit_y), Color.WHITE, 8.0)

	for event in events:
		var y: float = hit_y - (event.t - now) * speed
		if y < -r:
			break  # not in sight yet, nor are the ones after it
		var top: float = y - event.dur * speed
		if top - r > size.y or (event.move == "still" and now > event.t + event.dur):
			continue
		var color: Color = COLORS[event.move]
		if event.verdict == "Miss":
			color.a = 0.3
		elif event.verdict != "" and event.move != "still":
			continue  # done: clear it away
		var at := Vector2(center, y)
		match event.move:
			"jump":
				draw_colored_polygon([at + Vector2(0, -r), at + Vector2(r * 1.2, r), at + Vector2(-r * 1.2, r)], color)
			"squat":
				draw_colored_polygon([at + Vector2(-r * 1.2, -r), at + Vector2(r * 1.2, -r), at + Vector2(0, r)], color)
			"still":
				_draw_still(center, r, top, minf(y, hit_y), color)
		var label_y := minf(y, hit_y) if event.move == "still" else y
		draw_string(ThemeDB.fallback_font, Vector2(center + lane * 0.85, label_y + r * 0.35),
			event.move.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(r), color)


## The part of the bar that is still to come, with a pause sign.
func _draw_still(center: float, r: float, top: float, bottom: float, color: Color) -> void:
	if bottom <= top:
		return
	draw_rect(Rect2(center - r, top, r * 2.0, bottom - top), Color(color, color.a * 0.45))
	draw_rect(Rect2(center - r, bottom - 6.0, r * 2.0, 6.0), color)
	for side: float in [-1.0, 1.0]:
		draw_rect(Rect2(center + side * r * 0.3 - r * 0.15, bottom - r * 1.3, r * 0.3, r), color)
