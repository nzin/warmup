extends CanvasLayer
## What lies behind every screen, the 3D track included (see highway_view.gd).

const HORIZON := 0.25  # of the screen's height: where the 3D track disappears

var _rect := ColorRect.new()
var _material := ShaderMaterial.new()
var _pulse := 0.0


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


func _process(delta: float) -> void:
	_pulse = maxf(_pulse - delta * 3.0, 0.0)
	_material.set_shader_parameter("pulse", _pulse)
	_material.set_shader_parameter("aspect", _rect.size.x / maxf(_rect.size.y, 1.0))
