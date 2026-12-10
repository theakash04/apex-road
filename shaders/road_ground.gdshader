shader_type spatial;
// One big plane that follows the car. Everything (asphalt, lane markings,
// gravel shoulder, grass) is derived from WORLD position, so the plane can
// slide along with the car without the markings ever appearing to move.

uniform float road_half = 6.6;
uniform float shoulder_width = 2.4;
uniform vec3 asphalt_color : source_color = vec3(0.145, 0.148, 0.155);
uniform vec3 line_color : source_color = vec3(0.84, 0.84, 0.80);
uniform vec3 gravel_color : source_color = vec3(0.30, 0.28, 0.25);
uniform vec3 grass_low : source_color = vec3(0.14, 0.22, 0.11);
uniform vec3 grass_high : source_color = vec3(0.24, 0.29, 0.14);

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ax = abs(wpos.x);
	float aa = max(fwidth(wpos.x), 0.01);

	// --- surfaces ---
	float n1 = vnoise(wpos.xz * 0.8);
	float n2 = vnoise(wpos.xz * 6.0);
	float grain = vnoise(wpos.xz * 40.0);
	vec3 asphalt = asphalt_color * (0.85 + 0.3 * n1) * (0.92 + 0.16 * grain);
	vec3 gravel = gravel_color * (0.8 + 0.4 * n2);
	vec3 grass = mix(grass_low, grass_high, clamp(n1 * 0.7 + n2 * 0.5, 0.0, 1.0)) * (0.9 + 0.2 * grain);

	float on_road = 1.0 - smoothstep(road_half - aa, road_half + aa, ax);
	float on_shoulder = 1.0 - smoothstep(road_half + shoulder_width - aa, road_half + shoulder_width + aa, ax);

	vec3 col = mix(grass, gravel, on_shoulder);
	col = mix(col, asphalt, on_road);

	// --- markings ---
	// Solid edge lines
	float edge_line = smoothstep(road_half - 0.55 - aa, road_half - 0.55, ax)
					* (1.0 - smoothstep(road_half - 0.40, road_half - 0.40 + aa, ax));
	// Dashed centre line: 4 m dash every 12 m
	float dash = step(mod(wpos.z, 12.0), 4.0);
	float centre = (1.0 - smoothstep(0.08 - aa, 0.08 + aa, ax)) * dash;
	float mark = clamp(edge_line + centre, 0.0, 1.0) * on_road;
	col = mix(col, line_color * (0.8 + 0.2 * grain), mark);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.82, on_road) ;
	SPECULAR = mix(0.2, 0.5, on_road);
}
