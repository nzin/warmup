extends "res://scripts/stick_figure.gd"
## Each tracked body as a smooth neon silhouette that copies it, one colour for each player,
## with a short trail of light behind what moves. Amber while the tracker is not ready.

const COLORS := [Color("f43f8e"), Color("22d3ee")]  # one for each player
const BACK := Color("120e26")  # the panel behind, which the glow and the trail fade into
const TRAIL_S := 0.2  # how far back the trail goes
const GHOSTS := [1.0, 0.5]  # where along the trail a ghost is drawn, the oldest first

var _trails := {}  # player: [[time in s, points]], the oldest first


func show_pose(pose: Dictionary) -> void:
	var player := int(pose.get("player", 0))
	var points: Array = pose.get("points", [])
	var now := Time.get_ticks_msec() / 1000.0
	var trail: Array = _trails.get_or_add(player, [])
	if points.size() < 33:
		trail.clear()  # gone: no trail to where they come back
	else:
		trail.append([now, points])
	while not trail.is_empty() and now - trail[0][0] > TRAIL_S:
		trail.pop_front()
	super(pose)


func clear() -> void:
	_trails.clear()
	super()


func _draw_person(rect: Rect2, player: int, points: Array, color: Color) -> void:
	if points.size() < 33:
		return
	var neon: Color = WAITING if color == WAITING else COLORS[player % COLORS.size()]
	if [11, 12, 23, 24].any(func(i: int) -> bool: return points[i][2] < MIN_VISIBILITY):
		super(rect, player, points, neon)  # too close for a whole body: show what there is
		return
	var at := _places(rect, points)
	if at.torso < 4.0:
		return

	var trail: Array = _trails.get(player, [])
	for ghost in GHOSTS.size():
		var then := _ago(trail, TRAIL_S * GHOSTS[ghost])
		if then.size() >= 33 and [11, 12, 23, 24].all(func(i: int) -> bool: return then[i][2] >= MIN_VISIBILITY):
			_body(_places(rect, then), BACK.lerp(neon, 0.3 + 0.14 * ghost))
	_body(at, BACK.lerp(neon, 0.28), 0.14)  # the glow, in two rings
	_body(at, BACK.lerp(neon, 0.55), 0.06)
	_body(at, neon)

	if numbered:
		var tall := clampi(int(rect.size.y * 0.1), 18, 56)
		draw_string(ThemeDB.fallback_font, at.head + Vector2(-100, -at.torso * 0.42), str(player + 1),
			HORIZONTAL_ALIGNMENT_CENTER, 200, tall, neon)


## The points of the trail as they were that long before the latest, or the oldest kept.
func _ago(trail: Array, seconds: float) -> Array:
	for i in range(trail.size() - 1, -1, -1):
		if trail[-1][0] - trail[i][0] >= seconds * 0.9:
			return trail[i][1]
	return trail[0][1] if not trail.is_empty() else []


## Where the joints are on the screen, those in sight, with the head and the size of the trunk.
func _places(rect: Rect2, points: Array) -> Dictionary:
	var at := {}
	for index in [0, 11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28]:
		if points[index][2] >= MIN_VISIBILITY:
			at[index] = _to_screen(points[index], rect)
	at.chest = (at[11] + at[12]) / 2.0
	at.waist = (at[23] + at[24]) / 2.0
	at.torso = at.chest.distance_to(at.waist)
	at.head = at.chest.lerp(at[0], 1.05) if at.has(0) else at.chest - (at.waist - at.chest) * 0.55
	# The feet are often out of the picture: there are still legs, straight under the hips.
	var down: Vector2 = at.waist - at.chest
	for leg: Array in [[23, 25, 27], [24, 26, 28]]:
		if not at.has(leg[1]):
			at[leg[1]] = at[leg[0]] + down * 0.75
		if not at.has(leg[2]):
			at[leg[2]] = at[leg[1]] + down * 0.7
	return at


## The whole body in one colour, `grow` of a trunk wider all round for the glow.
func _body(at: Dictionary, color: Color, grow := 0.0) -> void:
	var t: float = at.torso
	var g := grow * t * 2.0
	for leg: Array in [[23, 25, 27], [24, 26, 28]]:
		_capsule(at[leg[0]], at[leg[1]], t * 0.34 + g, t * 0.24 + g, color)
		_capsule(at[leg[1]], at[leg[2]], t * 0.24 + g, t * 0.14 + g, color)
	var chest: Vector2 = at.chest
	var waist: Vector2 = at.waist
	var half: Vector2 = (at[11] - at[12]) * 0.34
	_capsule(chest + half, waist + half * 0.35, t * 0.36 + g, t * 0.32 + g, color)
	_capsule(chest - half, waist - half * 0.35, t * 0.36 + g, t * 0.32 + g, color)
	_capsule(chest.lerp(waist, 0.1), waist, t * 0.5 + g, t * 0.34 + g, color)
	for arm: Array in [[11, 13, 15], [12, 14, 16]]:
		if not at.has(arm[1]):
			continue
		_capsule(at[arm[0]], at[arm[1]], t * 0.22 + g, t * 0.16 + g, color)
		if at.has(arm[2]):
			_capsule(at[arm[1]], at[arm[2]], t * 0.16 + g, t * 0.11 + g, color)
			draw_circle(at[arm[2]], t * 0.095 + g / 2.0, color, true, -1.0, true)
	draw_circle(at.head, t * 0.23 + g / 2.0, color, true, -1.0, true)


## A limb: round at both ends, and wider at one than at the other.
func _capsule(from: Vector2, to: Vector2, from_width: float, to_width: float, color: Color) -> void:
	draw_circle(from, from_width / 2.0, color, true, -1.0, true)
	draw_circle(to, to_width / 2.0, color, true, -1.0, true)
	if from.distance_to(to) > 1.0:
		var across := (to - from).orthogonal().normalized() / 2.0
		draw_colored_polygon(PackedVector2Array([from + across * from_width, to + across * to_width,
			to - across * to_width, from - across * from_width]), color)
