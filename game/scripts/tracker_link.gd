extends Node
## Starts the Python tracker and receives its messages over UDP on this machine.

signal pose_received(pose: Dictionary)
signal status_received(state: String, detail: String)
signal move_received(move: String, age_ms: int, player: int)  # 0, or 1 for a second one

const PORT := 9870

var _udp := PacketPeerUDP.new()
var _pid := -1
var _tracker_port := 0  # known once the tracker has spoken


func listen() -> Error:
	return _udp.bind(PORT, "127.0.0.1")


## Runs the tracker inside a sandbox that blocks the internet (see local-only.sb).
func launch(extra_args: PackedStringArray) -> Error:
	var tracker_dir := ProjectSettings.globalize_path("res://").path_join("../tracker").simplify_path()
	var python := tracker_dir.path_join(".venv/bin/python")
	if not FileAccess.file_exists(python):
		return ERR_FILE_NOT_FOUND
	var args := PackedStringArray([
		"-f", tracker_dir.path_join("local-only.sb"),
		python, tracker_dir.path_join("main.py"),
		"--port", str(PORT),
		"--parent-pid", str(OS.get_process_id()),
		"--log-file", ProjectSettings.globalize_path("user://tracker.log"),
	])
	args.append_array(extra_args)
	_pid = OS.create_process("/usr/bin/sandbox-exec", args)
	return OK if _pid > 0 else FAILED


func send(command: Dictionary) -> void:
	if _tracker_port > 0:
		_udp.set_dest_address("127.0.0.1", _tracker_port)
		_udp.put_packet(JSON.stringify(command).to_utf8_buffer())


## True when a tracker was started here and has since exited.
func has_stopped() -> bool:
	return _pid > 0 and not OS.is_process_running(_pid)


func _process(_delta: float) -> void:
	while _udp.get_available_packet_count() > 0:
		var message: Variant = JSON.parse_string(_udp.get_packet().get_string_from_utf8())
		_tracker_port = _udp.get_packet_port()
		if not message is Dictionary:
			continue
		match message.get("type"):
			"pose":
				pose_received.emit(message)
			"move":
				move_received.emit(message.get("move", ""), int(message.get("age_ms", 0)),
					int(message.get("player", 0)))
			"status":
				status_received.emit(message.get("state", ""), message.get("detail", ""))


func _exit_tree() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_udp.close()
