extends RefCounted
## Draws a person making a move, as a dark shape with a bright rim. The person faces the
## player like a mirror: their left arm is on the left of the screen.
##
## Points are in heights of the figure: x from its middle, y from the top.

const INSIDE := Color(0.05, 0.035, 0.12)


## The joints of a move. Arms are [shoulder, elbow, wrist], legs [hip, knee, ankle], the
## left one first. `time` moves the runner.
static func joints(move: String, time: float) -> Dictionary:
	var pose := {
		"head": Vector2(0, 0.12),
		"arms": [[Vector2(-0.12, 0.27), Vector2(-0.18, 0.42), Vector2(-0.19, 0.55)],
			[Vector2(0.12, 0.27), Vector2(0.18, 0.42), Vector2(0.19, 0.55)]],
		"legs": [[Vector2(-0.07, 0.55), Vector2(-0.09, 0.73), Vector2(-0.10, 0.92)],
			[Vector2(0.07, 0.55), Vector2(0.09, 0.73), Vector2(0.10, 0.92)]],
		"fists": [],
	}
	match move:
		"jump":
			pose.head = Vector2(0, 0.09)
			pose.arms = [[Vector2(-0.12, 0.23), Vector2(-0.24, 0.16), Vector2(-0.27, 0.02)],
				[Vector2(0.12, 0.23), Vector2(0.24, 0.16), Vector2(0.27, 0.02)]]
			pose.legs = [[Vector2(-0.07, 0.50), Vector2(-0.15, 0.64), Vector2(-0.09, 0.79)],
				[Vector2(0.07, 0.50), Vector2(0.15, 0.64), Vector2(0.09, 0.79)]]
		"squat":
			pose.head = Vector2(0, 0.27)
			pose.arms = [[Vector2(-0.12, 0.42), Vector2(-0.20, 0.55), Vector2(-0.03, 0.50)],
				[Vector2(0.12, 0.42), Vector2(0.20, 0.55), Vector2(0.03, 0.50)]]
			pose.legs = [[Vector2(-0.07, 0.66), Vector2(-0.25, 0.75), Vector2(-0.21, 0.92)],
				[Vector2(0.07, 0.66), Vector2(0.25, 0.75), Vector2(0.21, 0.92)]]
		"punch_left", "punch_right":
			# Guard with both, then one fist comes at the viewer: short arm, large fist.
			pose.arms = [[Vector2(-0.12, 0.27), Vector2(-0.19, 0.42), Vector2(-0.07, 0.36)],
				[Vector2(0.12, 0.27), Vector2(0.19, 0.42), Vector2(0.07, 0.36)]]
			var arm := 0 if move == "punch_left" else 1
			var side := -1.0 if move == "punch_left" else 1.0
			pose.arms[arm] = [Vector2(side * 0.12, 0.27), Vector2(side * 0.24, 0.32), Vector2(side * 0.20, 0.30)]
			pose.fists = [Vector2(side * 0.21, 0.30)]
			pose.legs = [[Vector2(-0.07, 0.55), Vector2(-0.13, 0.73), Vector2(-0.16, 0.92)],
				[Vector2(0.07, 0.55), Vector2(0.13, 0.73), Vector2(0.16, 0.92)]]
		"run":
			var swing := sin(time * 8.0)
			for index in 2:
				var side := -1.0 if index == 0 else 1.0
				var lift := maxf(swing * side, 0.0)
				pose.legs[index] = [Vector2(side * 0.07, 0.55), Vector2(side * (0.09 + 0.05 * lift), 0.73 - 0.13 * lift),
					Vector2(side * 0.10, 0.92 - 0.17 * lift)]
				var pump := swing * -side
				pose.arms[index] = [Vector2(side * 0.12, 0.27), Vector2(side * 0.20, 0.40 - 0.03 * pump),
					Vector2(side * 0.13, 0.40 - 0.11 * pump)]
	return pose


static func draw(canvas: CanvasItem, move: String, area: Rect2, color: Color, time := 0.0) -> void:
	var height := minf(area.size.y, area.size.x / 0.7)
	var origin := Vector2(area.get_center().x, area.position.y + (area.size.y - height) / 2.0)
	var pose := joints(move, time)
	var at := func(point: Vector2) -> Vector2: return origin + point * height
	var rim := maxf(height * 0.016, 2.0)
	var limb := func(points: Array, width: float, tint: Color, grow: float) -> void:
		var path := PackedVector2Array()
		for point: Vector2 in points:
			path.append(at.call(point))
		for index in path.size() - 1:
			canvas.draw_line(path[index], path[index + 1], tint, width * height + grow, true)
		for point in path:
			canvas.draw_circle(point, (width * height + grow) / 2.0, tint)
	var torso := [pose.arms[0][0], pose.arms[1][0], pose.legs[1][0], pose.legs[0][0]]
	# The body as one shape, then each arm over it, so that an arm in front still shows.
	for pass_: Array in [[color, rim * 2.0], [INSIDE, 0.0]]:
		for leg: Array in pose.legs:
			limb.call(leg, 0.085, pass_[0], pass_[1])
		limb.call(torso + [torso[0]], 0.075, pass_[0], pass_[1])
		canvas.draw_colored_polygon(PackedVector2Array(torso.map(at)), pass_[0])
		canvas.draw_circle(at.call(pose.head), height * 0.082 + pass_[1] / 2.0, pass_[0])
	for arm: Array in pose.arms:
		limb.call(arm, 0.058, color, rim * 2.0)
		limb.call(arm, 0.058, INSIDE, 0.0)

	for fist: Vector2 in pose.fists:
		var centre: Vector2 = at.call(fist)
		canvas.draw_circle(centre, height * 0.098 + rim, color.lightened(0.45))
		canvas.draw_circle(centre, height * 0.098, color)
		var side := signf(fist.x)
		for turn: float in [-0.75, 0.0, 0.75]:  # it is coming at you
			var way := Vector2(side, -0.35).rotated(turn)
			canvas.draw_line(centre + way * height * 0.13, centre + way * height * 0.19, color.lightened(0.45), rim, true)
	if move == "jump":
		for x: float in [-0.09, 0.0, 0.09]:
			canvas.draw_line(at.call(Vector2(x, 0.88)), at.call(Vector2(x, 0.97 - absf(x) * 0.4)), color, rim, true)
