shader_type spatial;
// Open ground (infield and outfield). One large plane that follows the car;
// the pattern comes from WORLD position so it never appears to slide.

uniform vec3 grass_low : source_color = vec3(0.17, 0.36, 0.16);
uniform vec3 grass_high : source_color = vec3(0.34, 0.44, 0.2);
uniform vec3 dry_patch : source_color = vec3(0.45, 0.4, 0.26);

#include "res://shaders/surface_common.gdshaderinc"

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float big = apex_detail > 0 ? vnoise(wpos.xz * 0.02) : 0.4;
	float n1 = apex_detail > 0 ? vnoise(wpos.xz * 0.8) : 0.5;
	float n2 = apex_detail > 1 ? vnoise(wpos.xz * 6.0) : 0.5;
	vec3 gt = sample_notile(grass_tex, wpos.xz, 5.0).rgb;
	float gl = dot(gt, vec3(0.333));
	vec3 base = mix(grass_low, grass_high, clamp(n1 * 0.7 + n2 * 0.5, 0.0, 1.0));
	// The photo gives the detail (blades, litter); the procedural colour keeps it green and varied.
	vec3 grass = base * (0.45 + 1.15 * gl) * 1.15;
	grass = mix(grass, gt * 0.85, 0.22);
	grass = mix(grass, dry_patch * (0.85 + 0.3 * n2), smoothstep(0.55, 0.8, big) * 0.7);
	if (apex_detail > 0) {
		NORMAL = normalize((VIEW_MATRIX * vec4(sample_normal_notile(grass_nor, wpos.xz, 5.0, 1.0), 0.0)).xyz);
	}
	ALBEDO = grass;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
