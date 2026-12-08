// Shared helpers for the track and ground shaders: cheap value noise and a texture lookup
// that hides the tiling by blending two differently scaled / rotated samples.

// 0 = low, 1 = medium, 2 = high. Set from GraphicsQuality (a shader global, see project.godot).
global uniform int apex_detail;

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

// Two samples of the same texture at different scale and rotation, blended by low-frequency
// noise, so the repeat is not visible from a low camera.
vec4 sample_notile(sampler2D tex, vec2 world_xz, float tile_m) {
	vec2 uv1 = world_xz / tile_m;
	if (apex_detail == 0) {
		return texture(tex, uv1);   // low: one lookup, the repeat is accepted
	}
	const mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	vec2 uv2 = rot * world_xz / (tile_m * 2.7) + vec2(0.37, 0.61);
	float k = smoothstep(0.35, 0.65, vnoise(world_xz * 0.045));
	return mix(texture(tex, uv1), texture(tex, uv2), k);
}

// Same blend for a GL-convention normal map; returns a world-space normal for a flat,
// up-facing surface (tangent u = +x, tangent v = +z).
vec3 sample_normal_notile(sampler2D nmap, vec2 world_xz, float tile_m, float strength) {
	vec2 uv1 = world_xz / tile_m;
	if (apex_detail == 0) {
		vec3 n = texture(nmap, uv1).xyz * 2.0 - 1.0;
		return normalize(vec3(n.x * strength, 1.0, -n.y * strength));
	}
	const mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	mat2 inv_rot = transpose(rot);
	vec2 uv2 = rot * world_xz / (tile_m * 2.7) + vec2(0.37, 0.61);
	float k = smoothstep(0.35, 0.65, vnoise(world_xz * 0.045));
	vec3 n1 = texture(nmap, uv1).xyz * 2.0 - 1.0;
	vec3 n2 = texture(nmap, uv2).xyz * 2.0 - 1.0;
	vec2 xy2 = inv_rot * n2.xy;      // undo the rotation of the second sample
	vec2 xy = mix(n1.xy, xy2, k) * strength;
	return normalize(vec3(xy.x, 1.0, -xy.y));
}
