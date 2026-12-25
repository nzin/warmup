extends RefCounted
## The charts made by analyze/make_chart.py: which songs there are, and their moves.

const DIFFICULTIES: Array[String] = ["easy", "medium", "hard"]
const MOVES: Array[String] = ["jump", "squat", "punch_left", "punch_right", "run", "still"]
const HELD: Array[String] = ["run", "still"]  # these last a while: "dur" seconds
const LABELS := {"jump": "JUMP", "squat": "SQUAT", "punch_left": "LEFT PUNCH",
	"punch_right": "RIGHT PUNCH", "run": "RUN", "still": "STILL"}  # pass them to tr()
const COLORS := {"jump": Color("38bdf8"), "squat": Color("f472b6"), "punch_left": Color("fb923c"),
	"punch_right": Color("a78bfa"), "run": Color("2dd4bf"), "still": Color("a3a3a3")}
const MIX_FOLDER := "assets/songs"  # the warm-up mix, cut into songs


static func repo_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


## Where a chart's "song" points: "~/..." is the home folder, a relative path the repository.
static func song_path(song: String) -> String:
	var path := song
	if song.begins_with("~/"):
		path = OS.get_environment("HOME").path_join(song.substr(2))
	elif not song.is_absolute_path():
		path = repo_dir().path_join(song)
	if not FileAccess.file_exists(path):  # the repository may have moved since
		var moved := repo_dir().path_join(MIX_FOLDER).path_join(song.get_file())
		if FileAccess.file_exists(moved):
			return moved
	return path


## {"song": path, "events": [{"t", "move", "dur"}], "bars": [t]} with times in order and the
## offset applied. "bars", when each bar starts, may be empty. Empty if the file is not a chart.
static func read(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary and data.get("song") is String and data.get("events") is Array):
		return {}
	var offset: float = data.get("offset_s", 0.0)
	var events: Array[Dictionary] = []
	for event: Variant in data.events:
		if not (event is Dictionary and event.get("move") in MOVES and event.has("t")):
			return {}
		events.append({"t": event.t + offset, "move": event.move, "dur": float(event.get("dur", 0.0))})
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.t < b.t)
	var bars: Array[float] = []
	if data.get("bars") is Array:
		for t: Variant in data.bars:
			bars.append(float(t) + offset)
	return {"song": song_path(data.song), "events": events, "bars": bars}


## {chart name: title to show}, from an optional file edited by hand.
static func _titles(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


## Songs that have both a chart and a sound file: the mix first, in order, then the others.
## Each is {"name", "title", "song", "in_mix", "charts": {difficulty: chart path}}.
## "name" is the chart files' and sets the order; "title" is what the player sees.
static func library(folder: String) -> Array[Dictionary]:
	var songs := {}
	var titles := _titles(folder.path_join("titles.json"))
	for file in DirAccess.get_files_at(folder):
		var difficulty := file.get_basename().get_extension()
		if file.get_extension() != "json" or difficulty not in DIFFICULTIES:
			continue
		var chart := read(folder.path_join(file))
		if chart.is_empty() or not FileAccess.file_exists(chart.song):
			continue
		var title := file.get_basename().get_basename()
		if not songs.has(title):
			var in_mix: bool = chart.song.get_base_dir().ends_with(MIX_FOLDER)
			songs[title] = {"name": title, "title": str(titles.get(title, title)), "song": chart.song, "in_mix": in_mix, "charts": {}}
		songs[title].charts[difficulty] = folder.path_join(file)
	var found: Array[Dictionary] = []
	found.assign(songs.values())
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.in_mix != b.in_mix:
			return a.in_mix
		return a.name.naturalnocasecmp_to(b.name) < 0)
	return found
