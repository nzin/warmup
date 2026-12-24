extends CenterContainer
## The songs just played, a row each, with totals and a count for each kind of move.

const FONT_SIZE := 26
const MOVE_NAMES := {"jump": "Jumps", "squat": "Squats", "still": "Still"}

var _grid := GridContainer.new()
var _summary := Label.new()


func _ready() -> void:
	var column := VBoxContainer.new()
	add_child(column)
	var heading := _label("RESULTS", 40)
	column.add_child(heading)
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.add_theme_constant_override("h_separation", 48)
	_grid.add_theme_constant_override("v_separation", 0)
	column.add_child(_grid)
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.add_theme_font_size_override("font_size", 32)
	column.add_child(_summary)


## Each result is {"name", "counts": the judge's, "moves": the judge's by_move()}.
func show_results(results: Array[Dictionary]) -> void:
	for cell in _grid.get_children():
		_grid.remove_child(cell)
		cell.queue_free()
	_row(["Song", "Perfect", "Good", "Missed"])
	var total := {"Perfect": 0, "Good": 0, "Miss": 0}
	for result in results:
		var counts: Dictionary = result.counts
		_row([result.name, counts.Perfect, counts.Good, counts.Miss])
		for verdict: String in total:
			total[verdict] += counts[verdict]
	if results.size() > 1:
		_row(["Total", total.Perfect, total.Good, total.Miss])
	_summary.text = summary(results)


## "Hit 87%     Jumps 40/45     Squats 30/33     Still 10/10"
static func summary(results: Array[Dictionary]) -> String:
	var parts: PackedStringArray = []
	var hit := 0
	var of := 0
	for move: String in MOVE_NAMES:
		var move_hit := 0
		var move_of := 0
		for result in results:
			move_hit += result.moves[move].hit
			move_of += result.moves[move].of
		hit += move_hit
		of += move_of
		if move_of > 0:
			parts.append("%s %d/%d" % [MOVE_NAMES[move], move_hit, move_of])
	parts.insert(0, "Hit %d%%" % roundi(100.0 * hit / maxi(of, 1)))
	return "     ".join(parts)


func _row(values: Array) -> void:
	for index in values.size():
		var cell := _label(str(values[index]), FONT_SIZE)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if index == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		_grid.add_child(cell)


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
