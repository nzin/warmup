extends Node
## Plays a song and tells where it is, in the chart's seconds, as the player hears it.

signal finished

## Godot's MP3 decoder starts 529 samples later than the one the charts were timed with.
const DECODER_DELAY_S := 531.0 / 44100.0
# Sound is mixed every few milliseconds, but not while nothing has played for a while: the
# time since the last mix is then the whole wait, and the song would start that far ahead.
const MAX_SINCE_MIX_S := 0.1

var _player := AudioStreamPlayer.new()
var _latency := 0.0
var _decoder_delay := 0.0
var _time := 0.0


func _ready() -> void:
	add_child(_player)
	_player.finished.connect(finished.emit)


func play(stream: AudioStream) -> void:
	_latency = AudioServer.get_output_latency()  # slow to ask: once per song
	_decoder_delay = DECODER_DELAY_S if stream is AudioStreamMP3 else 0.0
	_time = -_latency - _decoder_delay
	_player.stream = stream
	_player.stream_paused = false
	_player.play()


func stop() -> void:
	_player.stop()


func set_paused(paused: bool) -> void:
	_player.stream_paused = paused


func is_paused() -> bool:
	return _player.stream_paused


func length() -> float:
	return _player.stream.get_length() if _player.stream else 0.0


## Never goes backwards. The audio position moves in steps, so the time since the last
## step is added.
func time() -> float:
	if _player.playing and not _player.stream_paused:
		var position := position_at(_player.get_playback_position(), AudioServer.get_time_since_last_mix())
		_time = maxf(_time, position - _latency - _decoder_delay)
	return _time


## Where the sound is, between the steps the player's own position moves in.
static func position_at(playback_s: float, since_mix_s: float) -> float:
	return playback_s + minf(since_mix_s, MAX_SINCE_MIX_S)
