extends Node3D
## The track in 3D, one lane: moves come down a highway towards the hit line. Two of these, set
## side by side, make the two lanes of two players. A move is on
## the line at its time; the strip of a run lies across it for as long as it lasts.
## It draws behind the 2D screen, so nothing opaque may cover the window meanwhile.

const AHEAD_S := 5.0  # how long a move is visible before it is due
const LENGTH := 34.0  # of highway beyond the hit line
const SPEED := LENGTH / AHEAD_S  # units a second
const WIDTH := 4.0
const PAST_S := 0.5  # a move not judged by then has faded out past the line
const NEAR_S := 1.0  # how far behind the line bar lines are still in sight
const BEATS_PER_BAR := 4
const LABEL_AT := Vector3(2.35, 1.2, 0)
const SIGN_LABEL_AT := Vector3(2.35, 1.6, 0)  # clear of the stick figure when it waits on the line
const Chart := preload("res://scripts/chart.gd")
const GLOVE_X := 0.9  # punches come down their own side of the lane
const FOG := Color("1b0f36")  # the backdrop just under its horizon
# Drawn before every other see-through thing, the outlines of the names (-1) included.
const FLOOR_PRIORITY := -2
const Style := preload("res://scripts/style.gd")

var events: Array[Dictionary] = []:  # from the judge, with verdicts
	set(value):
		events = value
		_build_notes()
var bars: Array[float] = []:  # when each bar starts, if the chart says
	set(value):
		bars = value
		_lines = _divide(value)
var now := 0.0

var _lane := Node3D.new()  # everything but the camera and the fog, so that it can move aside
var _narrow := false  # beside another lane: the names go over the moves
var _notes: Array[Dictionary] = []  # one for each event
var _lines: Array[Vector2] = []  # x: time, y: 1 for the start of a bar, 0 for a beat in it
var _line_nodes: Array[MeshInstance3D] = []
var _line_material := _flat(Color(1, 1, 1, 0.12))
var _glow := _flat(Color(1, 1, 1, 0.12), true)
var _flash := 0.0


## Without a stage, the lane is seen by another's camera.
func _init(stage := true) -> void:
	add_child(_lane)
	if stage:
		_build_stage()
	_build_lane()


## Where across the screen the lane lies, and whether it has a neighbour.
func place(x: float, narrow: bool) -> void:
	_lane.position.x = x
	_narrow = narrow


## Moves everything to where it belongs at time t, and marks what has just been judged.
func show_time(t: float) -> void:
	now = t
	_place_lines()
	for index in events.size():
		_place_note(events[index], _notes[index])


func _process(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	_glow.albedo_color.a = 0.12 + maxf(_flash - 0.45, 0.0) * 2.5


func _place_note(event: Dictionary, note: Dictionary) -> void:
	var verdict: String = event.verdict
	if verdict != note.verdict:
		note.verdict = verdict
		if verdict != "Miss":
			_burst(Chart.COLORS[event.move])
			_flash = 0.7

	var node: Node3D = note.node
	var ahead: float = event.t - now
	var held: bool = event.move in Chart.HELD
	if held:
		node.visible = ahead <= AHEAD_S and now < event.t + event.dur
	else:
		node.visible = ahead <= AHEAD_S and ahead > -PAST_S and verdict in ["", "Miss"]
	if not node.visible:
		return

	var alpha := 0.3 if verdict == "Miss" else 1.0
	if held:
		node.position.z = minf(-ahead * SPEED, 0.0)  # while held, the sign waits on the line
		var length: float = minf(event.dur, event.t + event.dur - now) * SPEED
		var strip: MeshInstance3D = note.strip
		(strip.mesh as BoxMesh).size.z = length
		strip.position.z = -length / 2.0
	else:
		node.position.z = -ahead * SPEED
		alpha *= clampf(1.0 + ahead / PAST_S, 0.0, 1.0)
	note.label.visible = not _narrow or ahead > 0.0  # over the move, it would loom past the line
	_fade(note, alpha)


func _fade(note: Dictionary, alpha: float) -> void:
	for part: Array in note.parts:
		var material: StandardMaterial3D = part[0]
		var color: Color = part[1]
		color.a *= alpha
		material.albedo_color = color
		material.transparency = (BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0
				else BaseMaterial3D.TRANSPARENCY_DISABLED)
	var label: Label3D = note.label
	label.modulate.a = alpha
	label.outline_modulate.a = alpha


func _place_lines() -> void:
	var used := 0
	for line in _lines:
		var ahead := line.x - now
		if ahead > AHEAD_S:
			break
		if ahead < -NEAR_S:
			continue
		if used == _line_nodes.size():
			_line_nodes.append(_box(_lane, Vector3(WIDTH, 0.02, 0.05), Vector3.ZERO, _line_material))
		var node := _line_nodes[used]
		node.visible = true
		node.position = Vector3(0, -0.01, -ahead * SPEED)
		node.scale.z = 3.0 if line.y == 1.0 else 1.0
		used += 1
	for index in range(used, _line_nodes.size()):
		_line_nodes[index].visible = false


## The bar starts, and between them the beats: a half bar gets fewer.
static func _divide(starts: Array[float]) -> Array[Vector2]:
	var lengths: Array[float] = []
	for index in starts.size() - 1:
		lengths.append(starts[index + 1] - starts[index])
	lengths.sort()
	var beat: float = lengths[lengths.size() / 2] / BEATS_PER_BAR if lengths else 0.0
	var found: Array[Vector2] = []
	for index in starts.size():
		found.append(Vector2(starts[index], 1))
		if index + 1 == starts.size() or beat <= 0.0:
			continue
		var parts := maxi(roundi((starts[index + 1] - starts[index]) / beat), 1)
		for part in range(1, parts):
			found.append(Vector2(lerpf(starts[index], starts[index + 1], float(part) / parts), 0))
	return found


func _build_stage() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CANVAS  # the backdrop shows behind
	environment.background_canvas_max_layer = -1
	environment.fog_enabled = true  # the far end melts into the dark
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = FOG
	environment.fog_depth_begin = 20.0
	environment.fog_depth_end = 44.0
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	var camera := Camera3D.new()
	camera.position = Vector3(0, 4.6, 6.4)
	camera.fov = 52.0
	camera.rotation.x = -atan2(4.4, 11.9)  # towards a point just above the highway, 5.5 beyond the line
	add_child(camera)


func _build_lane() -> void:
	var long := LENGTH + 12.0
	var middle := -LENGTH / 2.0 + 6.0
	# The floor is a little see-through, so Godot sorts it with the names and lines by how far
	# their middles are, and would paint it over those further than its own.
	var floor_material := _flat(Color(0.075, 0.07, 0.19, 0.9))
	floor_material.render_priority = FLOOR_PRIORITY
	_box(_lane, Vector3(WIDTH, 0.05, long), Vector3(0, -0.06, middle), floor_material)
	for side: float in [-1.0, 1.0]:  # neon edges, a different colour each side
		var edge := Color("38bdf8") if side < 0.0 else Color("e879f9")
		_box(_lane, Vector3(0.09, 0.14, long), Vector3(side * WIDTH / 2.0, 0.02, middle), _flat(edge))
		_box(_lane, Vector3(0.55, 0.02, long), Vector3(side * WIDTH / 2.0, -0.02, middle), _flat(Color(edge, 0.22), true))
		_box(_lane, Vector3(0.03, 0.01, long), Vector3(side * WIDTH / 6.0, -0.025, middle), _flat(Color(edge, 0.12), true))
	_box(_lane, Vector3(WIDTH + 0.5, 0.06, 0.09), Vector3(0, 0.02, 0), _flat(Color.WHITE))
	_box(_lane, Vector3(WIDTH, 0.02, 0.9), Vector3.ZERO, _glow)
	var pad := _flat(Color(0.8, 0.85, 1.0, 0.55), true)  # where to watch: a frame on the line
	for z: float in [-0.55, 0.55]:
		_box(_lane, Vector3(2.5, 0.03, 0.06), Vector3(0, 0.03, z), pad)
	for x: float in [-1.25, 1.25]:
		_box(_lane, Vector3(0.06, 0.03, 1.16), Vector3(x, 0.03, 0), pad)


func _build_notes() -> void:
	for note in _notes:
		note.node.free()
	_notes.clear()
	_flash = 0.0
	for event in events:
		_notes.append(_build_note(event))


func _build_note(event: Dictionary) -> Dictionary:
	var color: Color = Chart.COLORS[event.move]
	var words := tr(Chart.LABELS[event.move])
	var node := Node3D.new()
	node.visible = false
	_lane.add_child(node)
	var note := {"node": node, "parts": [], "strip": null, "label": null, "verdict": ""}
	if event.move == "run":
		note.strip = _box(node, Vector3(1.9, 0.08, 1.0), Vector3(0, 0.04, 0), _part(note, Color(color, 0.45)))
		var bright := color.lightened(0.3)
		_chevrons(node, _part(note, bright))
		note.label = _label(node, words, bright, SIGN_LABEL_AT)
	elif event.move.begins_with("punch"):
		var side := -1.0 if event.move == "punch_left" else 1.0
		_glove(node, note, side, color)
		note.label = _label(node, words, color, Vector3(side * LABEL_AT.x, LABEL_AT.y, 0))
		if side < 0.0:
			note.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	else:
		_prism(node, note, event.move == "jump", color)
		note.label = _label(node, words, color, LABEL_AT)
	if _narrow:  # no room at the sides
		note.label.position = Vector3(0, 2.1, 0)
		note.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.label.pixel_size = 0.0048
	return note


## Two arrowheads pointing up the screen, one above the other: run.
func _chevrons(node: Node3D, material: StandardMaterial3D) -> void:
	for y: float in [0.45, 1.05]:
		for side: float in [-1.0, 1.0]:
			var arm := _box(node, Vector3(0.95, 0.24, 0.3), Vector3(side * 0.33, y, 0), material)
			arm.rotation.z = -side * 0.65


## A boxing glove on its side of the lane: a ball, its thumb towards the middle, and a cuff.
func _glove(node: Node3D, note: Dictionary, side: float, color: Color) -> void:
	var x := side * GLOVE_X
	var glove := _part(note, color)
	_ball(node, 0.55, Vector3(x, 0.95, 0), glove)
	_ball(node, 0.24, Vector3(x - side * 0.5, 0.8, 0.2), _part(note, color.lightened(0.25)))
	_box(node, Vector3(0.66, 0.36, 0.5), Vector3(x, 0.3, 0), _part(note, color.darkened(0.45)))


## A material of one note's own, so that the note can fade by itself.
func _part(note: Dictionary, color: Color) -> StandardMaterial3D:
	var material := _flat(color)
	note.parts.append([material, color])
	return material


## A triangle standing on the highway, with some thickness: up for jump, down for squat.
func _prism(node: Node3D, note: Dictionary, up: bool, color: Color) -> void:
	var width := 2.1
	var height := 1.5
	var depth := 0.3
	var tip := Vector2(0, height if up else 0.1)
	var base_y := 0.1 if up else height
	var corners: Array[Vector2] = [Vector2(-width / 2.0, base_y), tip, Vector2(width / 2.0, base_y)]
	var front := SurfaceTool.new()
	front.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner in corners:
		front.add_vertex(Vector3(corner.x, corner.y, depth / 2.0))
	var sides := SurfaceTool.new()
	sides.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in 3:
		var a := corners[index]
		var b := corners[(index + 1) % 3]
		var near_a := Vector3(a.x, a.y, depth / 2.0)
		var near_b := Vector3(b.x, b.y, depth / 2.0)
		var back := Vector3(0, 0, -depth)
		for point: Vector3 in [near_a, near_b, near_b + back, near_a, near_b + back, near_a + back]:
			sides.add_vertex(point)
	for part: Array in [[front, color], [sides, color.darkened(0.45)]]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = part[0].commit()
		mesh.material_override = _part(note, part[1])
		node.add_child(mesh)


func _label(parent: Node3D, text: String, color: Color, at: Vector3) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.font = Style.HEADLINE
	label.font_size = 100
	label.outline_size = 28
	label.outline_modulate = Style.OUTLINE
	label.pixel_size = 0.0065
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.position = at
	parent.add_child(label)
	return label


## Sparks off the line when a move is hit.
func _burst(color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.08, 0.08, 0.08)
	mesh.material = _flat(color.lightened(0.35))
	var particles := CPUParticles3D.new()
	particles.mesh = mesh
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = 55
	particles.lifetime = 0.7
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(1.1, 0.1, 0.1)
	particles.direction = Vector3.UP
	particles.spread = 55.0
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 7.0
	particles.position = Vector3(0, 0.3, 0)
	particles.finished.connect(particles.queue_free)
	_lane.add_child(particles)
	particles.emitting = true


static func _flat(color: Color, additive := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if color.a < 1.0 or additive:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return material


static func _ball(parent: Node3D, radius: float, at: Vector3, material: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)


static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)
	return node
