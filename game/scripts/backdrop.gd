extends CanvasLayer
## What lies behind every screen, the 3D track included (see highway_view.gd).

const HORIZON := 0.25  # of the screen's height: where the 3D track disappears
const PARTY_FADE_S := 0.5
const PARTY_COLORS := [Color("db2777"), Color("0284c7"), Color("a16207"), Color("7c3aed")]
const HOME_HUE := 275.0  # degrees: the violet the backdrop is painted in
# The hue of each song of the mix, which builds up from cool blues to a red peak and back.
const SONG_HUES := {"warmup-01": 225.0, "warmup-02": 200.0, "warmup-03": 175.0, "warmup-04": 150.0,
	"warmup-05": 275.0, "warmup-06": 305.0, "warmup-07": 35.0, "warmup-08": 345.0, "warmup-09": 320.0,
	"warmup-10": 95.0, "warmup-11": 250.0, "warmup-12": 215.0, "warmup-13": 185.0}
const TURN_S := 1.5  # to slide from one song's colours to the next

var _rect := ColorRect.new()
var _material := ShaderMaterial.new()
var _pulse := 0.0
var _party_left := 0.0
var _color := 0
var _hue := 0.0  # turns from the home colour, now
var _hue_goal := 0.0
var _energy := 0.0
var _energy_goal := 0.0


func _init() -> void:
	layer = -1
	_material.shader = preload("res://ui/backdrop.gdshader")
	_material.set_shader_parameter("horizon", HORIZON)
	_rect.material = _material
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)


## Lights the horizon for a moment: 1 for the start of a bar, less for a beat.
func beat(strength: float) -> void:
	_pulse = strength
	_color = (_color + 1) % PARTY_COLORS.size()


## The colours of the song of this name, or the usual ones for "". Another song than the mix's
## gets a hue of its own, always the same.
func song(name: String) -> void:
	var degrees: float = SONG_HUES.get(name, float(name.hash() % 360) if name else HOME_HUE)
	_hue_goal = wrapf((degrees - HOME_HUE) / 360.0, -0.5, 0.5)


## How lively, from 0 to 1: brighter lights, more of them, more windows lit.
func energy(amount: float) -> void:
	_energy_goal = clampf(amount, 0.0, 1.0)


## For this long, each beat floods the background with a new colour. 0 stops it.
func party(seconds: float) -> void:
	_party_left = seconds


func _process(delta: float) -> void:
	_pulse = maxf(_pulse - delta * 3.0, 0.0)
	_party_left = maxf(_party_left - delta, 0.0)
	_material.set_shader_parameter("pulse", _pulse)
	_material.set_shader_parameter("party", minf(_party_left / PARTY_FADE_S, 1.0))
	_material.set_shader_parameter("party_color", PARTY_COLORS[_color])
	var turn := wrapf(_hue_goal - _hue, -0.5, 0.5)  # the short way round
	_hue = wrapf(_hue + turn * minf(delta * 3.0 / TURN_S, 1.0), -0.5, 0.5)
	_energy = move_toward(_energy, _energy_goal, delta)
	_material.set_shader_parameter("hue", _hue)
	_material.set_shader_parameter("energy", _energy)
	_material.set_shader_parameter("aspect", _rect.size.x / maxf(_rect.size.y, 1.0))
