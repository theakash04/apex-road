shader_type spatial;
// Open ground (infield and outfield). One large plane that follows the car;
// the pattern comes from WORLD position so it never appears to slide.

uniform vec3 grass_low : source_color = vec3(0.14, 0.22, 0.11);
uniform vec3 grass_high : source_color = vec3(0.24, 0.29, 0.14);
uniform vec3 dry_patch : source_color = vec3(0.32, 0.29, 0.20);

#include "res://shaders/surface_common.gdshaderinc"

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float nk = notile_weight(wpos.xz);
	float n1 = apex_detail > 0 ? vnoise(wpos.xz * 0.7) : 0.5;
	float n2 = apex_detail > 1 ? vnoise(wpos.xz * 4.5) : 0.5;
	vec3 gt = sample_notile_k(grass_tex, wpos.xz, 5.0, nk).rgb;
	float gl = dot(gt, vec3(0.333));
	vec3 base = mix(grass_low, grass_high, clamp(n1 * 0.65 + n2 * 0.35, 0.0, 1.0));
	// Natural desaturated turf using the photo detail with subtle dry patches.
	vec3 grass = base * (0.52 + 0.95 * gl);
	grass = mix(grass, gt * 0.72, 0.28);
	grass = mix(grass, dry_patch * (0.85 + 0.3 * n2), smoothstep(0.45, 0.78, nk) * 0.55);
	if (apex_detail > 1) {
		NORMAL = normalize((VIEW_MATRIX * vec4(sample_normal_notile_k(grass_nor, wpos.xz, 5.0, 0.85, nk), 0.0)).xyz);
	}
	ALBEDO = grass;
	ROUGHNESS = 0.95;
	SPECULAR = 0.18;
}
