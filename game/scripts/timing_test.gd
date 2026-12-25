extends RefCounted
## "Jump on each click": measures how far behind the music the camera sees your jumps,
## which covers the camera's delay, the speakers' and your own habit.

const Judge := preload("res://scripts/judge.gd")
const CLICKS := 8
const FIRST_S := 4.0
const EVERY_S := 2.0
const CLICK_S := 0.05
const TONE_HZ := 1000.0
const RATE := 44100
const NEAR_S := 0.8  # a jump further from every click than this is not an answer to one
const ENOUGH := 5


static func click_time(index: int) -> float:
	return FIRST_S + index * EVERY_S


## The clicks as jumps, to show them on the track.
static func events() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for index in CLICKS:
		found.append({"t": click_time(index), "move": "jump", "dur": 0.0})
	return found


static func click_track() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(int((click_time(CLICKS - 1) + EVERY_S) * RATE) * 2)
	for index in CLICKS:
		var first := int(click_time(index) * RATE)
		for sample in int(CLICK_S * RATE):
			data.encode_s16((first + sample) * 2, int(20000.0 * sin(TAU * TONE_HZ * sample / RATE)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = data
	return stream


## From the times jumps were seen: {"count": clicks answered, "offset_s": the median lag,
## less the wind-up that the judge allows a jump anyway}.
## Without enough answers there is no "offset_s".
static func measure(jumps: Array[float]) -> Dictionary:
	var lags: Array[float] = []
	for index in CLICKS:
		var best := INF
		for jump in jumps:
			if absf(jump - click_time(index)) < absf(best):
				best = jump - click_time(index)
		if absf(best) <= NEAR_S:
			lags.append(best)
	var result := {"count": lags.size()}
	if lags.size() >= ENOUGH:
		lags.sort()
		var middle := lags.size() / 2
		var median := lags[middle] if lags.size() % 2 else (lags[middle - 1] + lags[middle]) / 2.0
		result.offset_s = clampf(median - Judge.JUMP_WINDUP_S, -0.2, 0.6)
	return result
