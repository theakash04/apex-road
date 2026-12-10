shader_type spatial;
// Surfaces of a road ribbon whose UV is (lateral offset in metres, arc length
// in metres). `kind` picks the surface: 0 asphalt, 1 kerb, 2 gravel.

uniform int kind = 0;
uniform float road_half = 6.6;
uniform float start_s = 0.0;
uniform vec3 asphalt_color : source_color = vec3(0.145, 0.148, 0.155);
uniform vec3 line_color : source_color = vec3(0.84, 0.84, 0.80);
uniform vec3 gravel_color : source_color = vec3(0.32, 0.30, 0.26);
uniform vec3 kerb_red : source_color = vec3(0.56, 0.09, 0.08);
uniform vec3 kerb_white : source_color = vec3(0.78, 0.78, 0.74);

#include "res://shaders/surface_common.gdshaderinc"

uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n1 = apex_detail > 0 ? vnoise(wpos.xz * 0.8) : 0.5;
	float grain = apex_detail > 1 ? vnoise(wpos.xz * 40.0) : 0.5;
	float nk = notile_weight(wpos.xz);
	float lat = UV.x;
	float s = UV.y;
	float aa = max(fwidth(lat), 0.01);
	vec3 col;
	float rough = 0.84;
	vec3 nmap_n = vec3(0.0, 1.0, 0.0);
	bool use_nmap = false;

	if (kind == 0) {
		vec3 tex = sample_notile_k(asphalt_tex, wpos.xz, 4.0, nk).rgb;
		if (apex_detail > 1) {
			float fine = sample_notile_k(asphalt_tex, wpos.xz, 0.9, nk).g;
			tex = mix(tex, vec3(fine), 0.25);
		}
		col = asphalt_color * 4.8 * tex * (0.88 + 0.24 * n1);
		nmap_n = sample_normal_notile_k(asphalt_nor, wpos.xz, 4.0, 0.75, nk);
		use_nmap = true;
		// Darker rubbered-in racing groove with slightly lower roughness for subtle sky sheen.
		float band = smoothstep(0.8, 2.0, abs(lat)) * (1.0 - smoothstep(3.6, 5.0, abs(lat)));
		col *= 1.0 - 0.16 * band;
		rough = mix(0.76, 0.56, band * 0.6);
		// Solid white edge lines.
		float edge = smoothstep(road_half - 0.62 - aa, road_half - 0.62, abs(lat))
				* (1.0 - smoothstep(road_half - 0.32, road_half - 0.32 + aa, abs(lat)));
		col = mix(col, line_color * (0.86 + 0.14 * grain), edge);
		rough = mix(rough, 0.72, edge);
		// Chequered start/finish line across the track.
		float d = s - start_s;
		float on_line = step(0.0, d) * step(d, 1.2);
		float chk = mod(floor(lat / 0.6) + floor(d / 0.6), 2.0);
		col = mix(col, mix(vec3(0.04), vec3(0.84), chk), on_line);
	} else if (kind == 1) {
		float stripe = step(0.5, fract(s / 3.0));
		float wear = 0.86 + 0.14 * n1;
		col = mix(kerb_white, kerb_red, stripe) * wear * (0.92 + 0.08 * grain);
		rough = 0.74;
	} else {
		vec3 gt = sample_notile_k(gravel_tex, wpos.xz, 2.6, nk).rgb;
		col = gravel_color * 2.0 * gt * (0.82 + 0.36 * n1);
		if (apex_detail > 0) {
			nmap_n = sample_normal_notile_k(gravel_nor, wpos.xz, 2.6, 1.1, nk);
			use_nmap = true;
		}
		rough = 0.96;
	}

	if (use_nmap) {
		NORMAL = normalize((VIEW_MATRIX * vec4(nmap_n, 0.0)).xyz);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
