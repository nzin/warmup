extends Control
## What a player is told when their combo reaches 5, 10, 20 and 40 moves, and every 20 after
## that: louder each time. The big ones stay above the track, clear of the moves to come.

const Style := preload("res://scripts/style.gd")

const LEVELS := {5: 1, 10: 2, 20: 3, 40: 4}  # combo: how much to make of it
const EVERY := 20  # past the last of them, again at each of these
const BROKE := -1  # a long combo lost: a kind word
const MOURNED := 10  # the shortest combo worth one
const SECONDS := {BROKE: 1.2, 1: 1.0, 2: 1.5, 3: 2.0, 4: 2.4}
const CROWD := preload("res://sounds/crowd_cheer.wav")  # see sounds/CREDITS.md
const CROWD_DB := -6.0  # under the music
const COLORS := [Color("f472b6"), Color("38bdf8"), Color("facc15"), Color("a78bfa"), Color("4ade80")]


## How much to make of a combo that has just reached this many: 0 for nothing.
static func level_for(combo: int) -> int:
	if LEVELS.has(combo):
		return LEVELS[combo]
	return 3 if combo > EVERY * 2 and combo % EVERY == 0 else 0


func words(combo: int) -> String:
	match combo:
		5:
			return tr("Warming up!")
		10:
			return tr("Shake it!")
		20:
			return tr("Booty on fire!")
		40:
			return tr("Crossfit legend!")
	return tr("Unstoppable! ×%d") % combo


var _crowd := AudioStreamPlayer.new()  # cheers the big ones


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crowd.stream = CROWD
	_crowd.volume_db = CROWD_DB
	add_child(_crowd, false, Node.INTERNAL_MODE_BACK)  # not one of the messages


## After a move of one of `lanes` players, whose combo went from `before` to `combo`.
## Returns the level of what is now shown, or 0.
func follow(player: int, before: int, combo: int, lanes: int) -> int:
	var lost := combo == 0 and before >= MOURNED
	var level := BROKE if lost else level_for(combo) if combo > before else 0
	if level == 0:
		return 0
	for show in get_children():
		if show.player == player:
			_drop(show)
	var show := Show.new()
	show.player = player
	show.level = level
	show.two = lanes == 2
	add_child(show)
	show.start(tr("Keep going!") if lost else words(combo))
	if level >= 3 and is_inside_tree():
		_crowd.play()
	return level


## Whether the crowd is cheering.
func cheering() -> bool:
	return _crowd.playing


## What a player is being told, or "".
func said(player: int) -> String:
	for show in get_children():
		if show.player == player:
			return show.label.text
	return ""


func clear() -> void:
	_crowd.stop()
	for show in get_children():
		_drop(show)


func _drop(show: Node) -> void:
	remove_child(show)
	show.queue_free()


## One message with its effects, gone when its time is up.
class Show extends Control:
	const FONT_SIZES := {BROKE: [40, 34], 1: [44, 36], 2: [62, 44], 3: [70, 46], 4: [74, 48]}  # one lane, two
	const FADE_S := 0.25
	const SKY_Y := 0.175  # of the screen's height: above where the track begins
	const BALL_Y := 52.0
	# With two lanes, of the screen's width: between a player's card and the camera's figure.
	const TWO_X := [0.287, 0.713]
	const TWO_WIDE := 0.265

	var player := 0
	var level := 1
	var two := false
	var label := Label.new()
	var _age := 0.0
	var _middle := Vector2.ZERO  # of the message
	var _sparks: Array[Dictionary] = []
	var _confetti: Array[Dictionary] = []


	func start(text: String) -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var screen := get_viewport_rect().size
		var font_size: int = FONT_SIZES[level][1 if two else 0]
		var color := Color("93c5fd") if level == BROKE else Color("f9a8d4") if level == 1 else Color("fde047")
		label.text = text.to_upper()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", color)
		if level >= 3:
			var box := Style.box(Color(0.12, 0.03, 0.22, 0.88), COLORS[0] if level == 3 else COLORS[2], 0.6)
			box.content_margin_left = 30 if not two else 14
			box.content_margin_right = box.content_margin_left
			label.add_theme_stylebox_override("normal", box)
		Style.headline(label, font_size)
		add_child(label)  # only then does it measure itself with its own letters
		# A long sentence gets smaller letters rather than reach the cards.
		var widest := screen.x * (TWO_WIDE if two else 0.55)
		while label.get_combined_minimum_size().x > widest and font_size > 22:
			font_size -= 2
			Style.headline(label, font_size)
		label.size = label.get_combined_minimum_size()
		_middle = _place(screen, label.size.x)
		label.position = _middle - label.size / 2.0
		label.pivot_offset = label.size / 2.0
		label.scale = Vector2.ONE * (1.6 if level >= 3 else 1.35)
		create_tween().tween_property(label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
		if level >= 2:
			_throw_sparks()
		if level == 4:
			_throw_confetti(screen)


	## The small ones beside or in place of the combo count at the bottom, the others in the sky.
	func _place(screen: Vector2, width: float) -> Vector2:
		if level >= 2:
			var across: float = 0.5 if not two else TWO_X[player]
			return screen * Vector2(across, SKY_Y)
		var count := Vector2(screen.x * 0.5 if not two else (screen.x - 120.0 if player else 120.0), screen.y - 95.0)
		if level == 1:  # beside the number, towards the middle of the screen
			count.x += (-1.0 if two and player else 1.0) * (75.0 + width / 2.0)
		return count


	func _throw_sparks() -> void:
		for index in 26 * (level - 1):
			var angle := randf() * TAU
			_sparks.append({"v": Vector2(cos(angle) * 1.6, sin(angle)) * randf_range(90.0, 260.0),
				"color": COLORS.pick_random(), "size": randf_range(5.0, 10.0)})


	func _throw_confetti(screen: Vector2) -> void:
		var left := 0.0 if not two else player * screen.x / 2.0
		var width := screen.x if not two else screen.x / 2.0
		for index in (80 if two else 160):
			_confetti.append({"at": Vector2(left + randf() * width, randf_range(-0.35, 0.12) * screen.y),
				"speed": randf_range(130.0, 330.0), "sway": randf() * TAU, "turn": randf_range(-9.0, 9.0),
				"color": COLORS.pick_random(), "size": Vector2(randf_range(8.0, 14.0), randf_range(4.0, 8.0))})


	func _process(delta: float) -> void:
		_age += delta
		var left: float = SECONDS[level] - _age
		if left <= 0.0:
			visible = false
			get_parent().remove_child(self)
			queue_free()
			return
		modulate.a = clampf(left / FADE_S, 0.0, 1.0)
		queue_redraw()


	func _draw() -> void:
		for spark in _sparks:
			var at: Vector2 = _middle + spark.v * _age + Vector2(0.0, 130.0) * _age * _age
			var bright := clampf(1.0 - _age / 1.3, 0.0, 1.0)
			draw_circle(at, spark.size * bright, Color(spark.color, bright))
		var height := get_viewport_rect().size.y
		for piece in _confetti:
			var at: Vector2 = piece.at + Vector2(sin(piece.sway + _age * 4.0) * 18.0, piece.speed * _age)
			# Gone before it could hide the moves coming up the track.
			var bright := clampf(1.0 - (at.y / height - 0.25) / 0.2, 0.0, 1.0)
			if bright <= 0.0:
				continue
			draw_set_transform(at, piece.turn * _age)
			draw_rect(Rect2(-piece.size / 2.0, piece.size), Color(piece.color, bright))
		draw_set_transform(Vector2.ZERO)
		if level == 4:
			_draw_ball(Vector2(_middle.x, BALL_Y), 32.0 if two else 38.0)


	## A mirror ball that drops on its string, turning and catching the light.
	func _draw_ball(at: Vector2, radius: float) -> void:
		at.y -= (1.0 - ease(clampf(_age / 0.35, 0.0, 1.0), 0.4)) * (BALL_Y + radius)
		draw_line(Vector2(at.x, 0.0), at - Vector2(0.0, radius), Color(0.8, 0.8, 0.95, 0.7), 2.0)
		draw_circle(at, radius + 7.0, Color(0.75, 0.6, 1.0, 0.18))
		draw_circle(at, radius, Color("3b2f63"))
		var rows := 7
		for row in rows:
			var from := -PI / 2.0 + PI * row / rows
			var to := from + PI / rows
			for column in 8:  # the front half, turning
				var west := -PI / 2.0 + fposmod(column * PI / 8.0 + _age * 1.4, PI)
				var east := minf(west + PI / 8.0, PI / 2.0)
				var glint := 0.45 + 0.55 * pow(absf(sin(column * 2.3 + row * 1.7 + _age * 6.0)), 3.0)
				var tile := PackedVector2Array([
					at + Vector2(sin(west) * cos(from), sin(from)) * radius,
					at + Vector2(sin(east) * cos(from), sin(from)) * radius,
					at + Vector2(sin(east) * cos(to), sin(to)) * radius,
					at + Vector2(sin(west) * cos(to), sin(to)) * radius])
				var shade := Color("6d5aa8").lerp(Color("f5f3ff"), glint)
				for corner in 4:  # a hair apart, to show the joints
					tile[corner] = tile[corner].lerp(at + (tile[corner] - at) * 0.93, 0.35)
				if _wide(tile):
					draw_colored_polygon(tile, shade)


	## A sliver at the ball's edge has no area to fill.
	func _wide(tile: PackedVector2Array) -> bool:
		return absf(tile[1].x - tile[0].x) + absf(tile[2].x - tile[3].x) > 2.0
