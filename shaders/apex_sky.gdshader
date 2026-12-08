shader_type sky;
// Gradient sky with a small soft sun (or moon) disc and optional stars. Written
// to avoid the big orange glare of a wide sun halo: the disc is small and the
// glow around it is tight and low.

uniform vec3 top_color : source_color = vec3(0.09, 0.25, 0.55);
uniform vec3 mid_color : source_color = vec3(0.37, 0.62, 0.85);
uniform vec3 horizon_color : source_color = vec3(0.8, 0.88, 0.95);
uniform vec3 ground_color : source_color = vec3(0.25, 0.27, 0.25);
uniform vec3 sun_dir = vec3(0.0, 0.7, -0.7);
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.88);
uniform float sun_size = 0.018;     // angular radius, radians
uniform float sun_glow = 0.10;      // strength of the tight halo
uniform float stars = 0.0;          // 0..1
uniform float sky_energy = 1.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.22, h));
	col = mix(col, top_color, smoothstep(0.15, 0.75, h));
	col = mix(col, mix(horizon_color, ground_color, smoothstep(0.0, 0.35, -h)), step(h, 0.0));

	if (stars > 0.0 && h > 0.0) {
		vec3 q = d * 520.0;
		vec3 cell = floor(q);
		float s = step(0.9992, hash13(cell));
		float tw = 0.5 + 0.5 * hash13(cell + 7.0);
		// round, soft points: fade by distance from the cell centre
		float r = length(fract(q) - 0.5);
		col += vec3(s * tw * stars * smoothstep(0.5, 0.15, r) * smoothstep(0.02, 0.3, h));
	}

	vec3 sd = normalize(sun_dir);
	float c = dot(d, sd);
	float disc = smoothstep(cos(sun_size * 1.25), cos(sun_size), c);
	float halo = pow(max(c, 0.0), 220.0) * sun_glow;
	col += sun_color * (disc * 3.0 + halo);

	COLOR = col * sky_energy;
}
