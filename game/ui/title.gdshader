// Colours the white of a headline from orange through pink to blue; outlines keep theirs.
shader_type canvas_item;

uniform float from_x = 0.0; // where the words start and end, in the label's own pixels
uniform float to_x = 1280.0;

varying float across;

void vertex() {
	across = VERTEX.x;
}

void fragment() {
	if (COLOR.r + COLOR.g + COLOR.b > 2.4) {
		float k = clamp((across - from_x) / max(to_x - from_x, 1.0), 0.0, 1.0);
		vec3 pink = vec3(1.0, 0.48, 0.78);
		COLOR.rgb = k < 0.5 ? mix(vec3(1.0, 0.80, 0.42), pink, k * 2.0) : mix(pink, vec3(0.52, 0.80, 1.0), k * 2.0 - 1.0);
	}
}
