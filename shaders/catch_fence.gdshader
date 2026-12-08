shader_type spatial;
render_mode cull_disabled, shadows_disabled, specular_disabled, depth_draw_never;
// Chain-link catch fence above the barrier. UV = (metres along the track, height in metres).
// Close up it is a diamond lattice with anti-aliased wires; as the cells shrink toward a pixel
// it cross-fades to the average coverage, so it never turns into shimmering dots.

global uniform int apex_detail;
uniform vec3 wire_color : source_color = vec3(0.5, 0.52, 0.57);
uniform float cell = 0.12;       // diamond size in metres
uniform float wire = 0.006;      // wire thickness in metres

void fragment() {
	float top = 1.0 - smoothstep(3.4, 4.0, UV.y);
	ALBEDO = wire_color;
	ROUGHNESS = 0.7;
	METALLIC = 0.2;
	if (apex_detail == 0) {
		ALPHA = 0.3 * top;   // low: a flat see-through film instead of the lattice
	} else {
		vec2 g = UV / cell;
		vec2 d = vec2(g.x + g.y, g.x - g.y) * 0.7071;
		vec2 f = abs(fract(d) - 0.5);                 // 0 at the wire, 0.5 mid-cell
		float px = max(fwidth(d.x), fwidth(d.y));     // pixel size in lattice units
		float w = wire / cell;
		float line = 1.0 - smoothstep(w, w + px * 1.2, min(f.x, f.y));
		float avg = clamp(4.0 * w, 0.0, 1.0);         // average coverage of the lattice
		float k = smoothstep(0.12, 0.45, px);
		ALPHA = mix(line, avg, k) * 0.8 * top;
	}
}
