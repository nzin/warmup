extends CanvasLayer
## What lies behind every screen, the 3D track included (see highway_view.gd).

const HORIZON := 0.25  # of the screen's height: where the 3D track disappears
const PARTY_FADE_S := 0.5
const PARTY_COLORS := [Color("db2777"), Color("0284c7"), Color("a16207"), Color("7c3aed")]

var _rect := ColorRect.new()
var _material := ShaderMaterial.new()
var _pulse := 0.0
var _party_left := 0.0
var _color := 0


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


## For this long, each beat floods the background with a new colour. 0 stops it.
func party(seconds: float) -> void:
	_party_left = seconds


func _process(delta: float) -> void:
	_pulse = maxf(_pulse - delta * 3.0, 0.0)
	_party_left = maxf(_party_left - delta, 0.0)
	_material.set_shader_parameter("pulse", _pulse)
	_material.set_shader_parameter("party", minf(_party_left / PARTY_FADE_S, 1.0))
	_material.set_shader_parameter("party_color", PARTY_COLORS[_color])
	_material.set_shader_parameter("aspect", _rect.size.x / maxf(_rect.size.y, 1.0))
