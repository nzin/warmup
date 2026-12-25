// A night skyline with two slow spotlights and a floor grid. Kept dark and low in contrast,
// and lowest in the middle, so that the track and the words stay the brightest things.
shader_type canvas_item;

uniform float horizon = 0.25;
uniform float aspect = 1.6;
uniform float pulse = 0.0; // 1 on a beat, fading
uniform float party = 0.0; // 1 while a big combo is celebrated
uniform vec3 party_color : source_color = vec3(0.86, 0.15, 0.47);
uniform float hue = 0.0; // turns round the colour wheel: the song's colours
uniform float energy = 0.0; // 0 to 1, with the combo

float hash(float n) {
	return fract(sin(n * 91.3458) * 47453.5453);
}

float beam(vec2 uv, vec2 from, float towards) {
	vec2 to = (uv - from) * vec2(aspect, 1.0);
	float angle = atan(to.x, to.y);
	return smoothstep(0.13, 0.0, abs(angle - towards)) * smoothstep(1.25, 0.05, length(to));
}

// The same brightness, another colour: a turn of the two colour axes of YIQ.
vec3 turned(vec3 color, float turns) {
	const mat3 to_yiq = mat3(vec3(0.299, 0.596, 0.211), vec3(0.587, -0.274, -0.523), vec3(0.114, -0.322, 0.312));
	const mat3 to_rgb = mat3(vec3(1.0), vec3(0.956, -0.272, -1.106), vec3(0.621, -0.647, 1.703));
	vec3 yiq = to_yiq * color;
	float angle = -turns * TAU;
	yiq.yz = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * yiq.yz;
	float away = min(abs(turns) * 10.0, 1.0); // other colours look darker than violet: lift them
	return max(to_rgb * (yiq * vec3(1.0, 1.25, 1.25)), vec3(0.0)) * away * 1.3 + max(to_rgb * yiq, vec3(0.0)) * (1.0 - away);
}

float grid_line(float v) {
	return 1.0 - smoothstep(0.0, fwidth(v) * 1.5, abs(fract(v - 0.5) - 0.5));
}

void fragment() {
	vec2 uv = UV;
	vec3 sky = mix(vec3(0.028, 0.026, 0.078), vec3(0.135, 0.058, 0.230), pow(clamp(uv.y / horizon, 0.0, 1.0), 2.0));
	float down = clamp((uv.y - horizon) / (1.0 - horizon), 0.0, 1.0);
	vec3 color = uv.y < horizon ? sky : mix(vec3(0.085, 0.044, 0.155), vec3(0.028, 0.030, 0.072), min(down * 1.6, 1.0));

	// Two rows of towers, the far one paler, with a few lit windows
	float to_side = smoothstep(0.08, 0.45, abs(uv.x - 0.5));
	for (int row = 0; row < 2; row++) {
		float columns = row == 0 ? 44.0 : 27.0;
		float x = uv.x * columns + float(row) * 0.37;
		float tower = floor(x);
		float height = (0.035 + 0.14 * hash(tower + float(row) * 57.0)) * (0.3 + 0.7 * to_side) * (row == 0 ? 1.0 : 0.65);
		if (uv.y < horizon && uv.y > horizon - height && fract(x) < 0.92) {
			color = row == 0 ? vec3(0.090, 0.050, 0.170) : vec3(0.045, 0.030, 0.100);
			vec2 cell = vec2(floor(fract(x) * 4.0), floor((horizon - uv.y) * 90.0));
			float seed = hash(tower * 13.0 + cell.x * 7.0 + cell.y * 3.0 + float(row));
			vec2 inside = fract(vec2(fract(x) * 4.0, (horizon - uv.y) * 90.0));
			if (seed > 0.86 - 0.22 * energy && inside.x > 0.3 && inside.x < 0.75 && inside.y > 0.3 && inside.y < 0.7) {
				float lit = 0.6 + 0.4 * sin(TIME * (0.2 + seed) + seed * 40.0);
				color += (seed > 0.93 ? vec3(0.30, 0.55, 0.75) : vec3(0.70, 0.35, 0.65)) * 0.35 * lit;
			}
		}
	}

	float lights = 0.11 + 0.07 * energy;
	color += vec3(0.55, 0.20, 0.75) * lights * beam(uv, vec2(0.08, -0.06), 0.55 + 0.28 * sin(TIME * 0.21));
	color += vec3(0.15, 0.50, 0.80) * lights * beam(uv, vec2(0.92, -0.06), -0.55 + 0.28 * sin(TIME * 0.17 + 2.0));
	// Two more, quicker, come on as the combo grows
	color += vec3(0.80, 0.25, 0.55) * 0.14 * energy * beam(uv, vec2(0.3, -0.06), 0.2 + 0.55 * sin(TIME * 1.1));
	color += vec3(0.20, 0.65, 0.70) * 0.14 * energy * beam(uv, vec2(0.7, -0.06), -0.2 + 0.55 * sin(TIME * 0.9 + 2.0));
	color += vec3(0.62, 0.27, 0.92) * (0.15 + 0.11 * pulse * (1.0 + 1.5 * energy)) * exp(-abs(uv.y - horizon) * 24.0) * (1.0 - 0.5 * to_side);

	if (uv.y > horizon) {
		float depth = 0.12 / max(uv.y - horizon, 0.002);
		float across = grid_line((uv.x - 0.5) * aspect * depth * 3.0);
		float along = grid_line(depth * 4.0 + TIME * 0.35);
		color += vec3(0.45, 0.35, 0.95) * (0.075 + 0.03 * pulse) * max(across, along) * smoothstep(0.015, 0.22, uv.y - horizon);
	}

	color = turned(color, hue);
	color += party_color * party * (0.07 + 0.2 * pulse);

	vec2 off = uv - 0.5;
	color *= 1.0 - 0.55 * dot(off, off);
	COLOR = vec4(color, 1.0);
}
