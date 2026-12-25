extends RefCounted
## The look shared by the screens: the headline font, glowing words and rounded boxes.

const HEADLINE: Font = preload("res://ui/headline_font.tres")
const OUTLINE := Color("2a0f52")


## Large condensed letters with a dark rim and a shadow that lifts them off the background.
static func headline(label: Label, font_size: int, glow := Color(0.0, 0.0, 0.05, 0.55)) -> void:
	label.add_theme_font_override("font", HEADLINE)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", OUTLINE)
	label.add_theme_constant_override("outline_size", maxi(font_size / 6, 6))
	label.add_theme_color_override("font_shadow_color", glow)
	label.add_theme_constant_override("shadow_outline_size", maxi(font_size / 6, 6))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", maxi(font_size / 14, 3))


## A thin dark rim, so that small words read over the background.
static func outlined(label: Label) -> void:
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.09, 0.9))
	label.add_theme_constant_override("outline_size", 8)


static func box(fill: Color, border: Color, glow := 0.3, radius := 18) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(border, glow)
	style.shadow_size = 14
	return style
