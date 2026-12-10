shader_type sky;
// Gradient sky with soft sun/moon disc, optional stars, and lightweight procedural fBm cloud layers.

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
uniform float cloud_cover = 0.48;   // 0..1
uniform vec3 cloud_dark : source_color = vec3(0.34, 0.37, 0.42);
uniform vec3 cloud_lit : source_color = vec3(0.95, 0.86, 0.76);

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	const mat2 m = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		v += a * noise2(p);
		p = m * p * 2.05 + vec2(11.3, 7.1);
		a *= 0.48;
	}
	return v;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float h = d.y;
	vec3 col = mix(horizon_color, mid_color, smoothstep(0.0, 0.24, h));
	col = mix(col, top_color, smoothstep(0.16, 0.78, h));
	col = mix(col, mix(horizon_color, ground_color, smoothstep(0.0, 0.35, -h)), step(h, 0.0));

	if (stars > 0.0 && h > 0.0) {
		vec3 q = d * 520.0;
		vec3 cell = floor(q);
		float s = step(0.9992, hash13(cell));
		float tw = 0.5 + 0.5 * hash13(cell + 7.0);
		float r = length(fract(q) - 0.5);
		col += vec3(s * tw * stars * smoothstep(0.5, 0.15, r) * smoothstep(0.02, 0.3, h));
	}

	vec3 sd = normalize(sun_dir);
	float c = dot(d, sd);
	float disc = smoothstep(cos(sun_size * 1.25), cos(sun_size), c);
	float halo = pow(max(c, 0.0), 180.0) * sun_glow;
	col += sun_color * (disc * 2.6 + halo);

	// Procedural cloud layer projected onto an upper dome plane, faded near the horizon.
	if (cloud_cover > 0.01 && h > 0.015) {
		vec2 uv = d.xz / (h + 0.16);
		float n = fbm3(uv * 1.35 + vec2(1.4, -0.8));
		float detail = noise2(uv * 4.6 + vec2(-2.1, 3.4));
		float density = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover * 0.25, n * 0.8 + detail * 0.25);
		float fade = smoothstep(0.015, 0.16, h);
		float sun_rim = pow(max(c, 0.0), 6.0) * 0.55 + 0.45 * (1.0 - detail);
		vec3 ccol = mix(cloud_dark, cloud_lit, clamp(sun_rim * 0.85, 0.0, 1.0));
		ccol = mix(ccol, horizon_color, (1.0 - fade) * 0.6);
		col = mix(col, ccol, density * fade * 0.88);
	}

	COLOR = col * sky_energy;
}
