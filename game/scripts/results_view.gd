extends CenterContainer
## The songs just played, a row each, with totals and a count for each kind of move.

const Style := preload("res://scripts/style.gd")
const FONT_SIZE := 26
const GROUPS := {"Jumps": ["jump"], "Squats": ["squat"], "Punches": ["punch_left", "punch_right"],
	"Run": ["run"]}  # the counts shown, and the moves in each

var _grid := GridContainer.new()
var _summary := Label.new()
var _heading: Label


func _ready() -> void:
	var card := PanelContainer.new()
	var style := Style.box(Color(0.05, 0.035, 0.13, 0.82), Color("a78bfa"), 0.3, 28)
	style.set_content_margin_all(28)
	card.add_theme_stylebox_override("panel", style)
	add_child(card)
	var column := VBoxContainer.new()
	card.add_child(column)
	_heading = _label("", 40)
	Style.headline(_heading, 72)
	column.add_child(_heading)
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_grid.add_theme_constant_override("h_separation", 48)
	_grid.add_theme_constant_override("v_separation", 0)
	column.add_child(_grid)
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.add_theme_font_size_override("font_size", 32)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.custom_minimum_size.x = 1100
	column.add_child(_summary)


## Each result is {"name", "counts": the judge's, "moves": the judge's by_move()}, and with
## two players "other": {"counts", "moves"} for the second.
func show_results(results: Array[Dictionary]) -> void:
	for cell in _grid.get_children():
		_grid.remove_child(cell)
		cell.queue_free()
	var two: bool = not results.is_empty() and results[0].has("other")
	var sides: Array = [results]  # one list of results for each player
	if two:
		sides.append(results.map(func(result: Dictionary) -> Dictionary: return result.other))
	_heading.text = tr("RESULTS")
	_heading.add_theme_font_size_override("font_size", 56 if two else 72)
	_grid.columns = 1 + 3 * sides.size()
	_grid.add_theme_constant_override("h_separation", 28 if two else 48)
	var small := FONT_SIZE - 4 if two and results.size() > 8 else FONT_SIZE  # a whole mix fits
	if two:
		_row(["", "", tr("Player %d") % 1, "", "", tr("Player %d") % 2, ""], small)
	var header := [tr("Song")]
	for side in sides:
		header.append_array([tr("Perfect"), tr("Good"), tr("Missed")])
	_row(header, small)
	var totals: Array = sides.map(func(_side: Array) -> Dictionary: return {"Perfect": 0, "Good": 0, "Miss": 0})
	for index in results.size():
		var row := [results[index].name]
		for player in sides.size():
			var counts: Dictionary = sides[player][index].counts
			row.append_array([counts.Perfect, counts.Good, counts.Miss])
			for verdict: String in totals[player]:
				totals[player][verdict] += counts[verdict]
		_row(row, small)
	if results.size() > 1:
		var row := [tr("Total")]
		for total: Dictionary in totals:
			row.append_array([total.Perfect, total.Good, total.Miss])
		_row(row, small)
	var lines: PackedStringArray = []
	for player in sides.size():
		var items := summary(sides[player]).split("     ")
		for index in items.size():
			items[index] = items[index].replace(" ", "\u00a0")  # a count stays with its name
		var line := "     ".join(items)
		lines.append(line if not two else tr("Player %d: %s") % [player + 1, line])
	_summary.text = "\n".join(lines)
	_summary.add_theme_font_size_override("font_size", 21 if two else 32)  # a line a player
	_summary.custom_minimum_size.x = 1220 if two else 1100


## "Hit 87%     Jumps 40/45     Squats 30/33     Run 10/10"
static func summary(results: Array) -> String:
	var parts: PackedStringArray = []
	var hit := 0
	var of := 0
	for group: String in GROUPS:
		var group_hit := 0
		var group_of := 0
		for result in results:
			for move: String in GROUPS[group]:
				if result.moves.has(move):
					group_hit += result.moves[move].hit
					group_of += result.moves[move].of
		hit += group_hit
		of += group_of
		if group_of > 0:
			parts.append("%s %d/%d" % [TranslationServer.translate(group), group_hit, group_of])
	parts.insert(0, str(TranslationServer.translate("Hit %d%%")) % roundi(100.0 * hit / maxi(of, 1)))
	return "     ".join(parts)


func _row(values: Array, font_size := FONT_SIZE) -> void:
	for index in values.size():
		var cell := _label(str(values[index]), font_size)
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if index == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		_grid.add_child(cell)


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
