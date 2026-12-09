class_name TimeOfDay
extends RefCounted
## Time-of-day presets (the original has golden / noon / dusk / night). Applies
## sky, sun (or moon), ambient light, fog, exposure and glow to the scene.
##
## The default is a calm midday: the sun is high and small, with no wide
## orange halo, so the picture is not washed out by glare.

const PRESETS: Array[Dictionary] = [
	{
		"id": "day", "name": "Midday",
		"sun_elev": 52.0, "sun_azim": 150.0,
		"sun_color": Color(1.0, 0.96, 0.9), "sun_energy": 1.55,
		"sky_top": Color(0.10, 0.28, 0.60), "sky_mid": Color(0.36, 0.60, 0.86), "sky_horizon": Color(0.78, 0.87, 0.95),
		"ground": Color(0.28, 0.30, 0.27),
		"ambient": 0.85, "fog_color": Color(0.74, 0.83, 0.92), "fog_density": 0.00055,
		"exposure": 1.0, "glow": 0.0, "stars": 0.0, "sun_size": 0.016, "lamps": false,
	},
	{
		"id": "golden", "name": "Golden hour",
		"sun_elev": 17.0, "sun_azim": 140.0,
		"sun_color": Color(1.0, 0.74, 0.46), "sun_energy": 1.7,
		"sky_top": Color(0.10, 0.25, 0.52), "sky_mid": Color(0.42, 0.55, 0.75), "sky_horizon": Color(0.96, 0.68, 0.45),
		"ground": Color(0.27, 0.22, 0.18),
		"ambient": 0.7, "fog_color": Color(0.86, 0.68, 0.52), "fog_density": 0.0009,
		"exposure": 1.0, "glow": 0.05, "stars": 0.0, "sun_size": 0.02, "lamps": false,
	},
	{
		"id": "dusk", "name": "Dusk",
		"sun_elev": 5.0, "sun_azim": 135.0,
		"sun_color": Color(1.0, 0.45, 0.25), "sun_energy": 0.9,
		"sky_top": Color(0.04, 0.06, 0.18), "sky_mid": Color(0.22, 0.18, 0.40), "sky_horizon": Color(0.90, 0.38, 0.28),
		"ground": Color(0.12, 0.09, 0.11),
		"ambient": 0.5, "fog_color": Color(0.42, 0.27, 0.34), "fog_density": 0.0013,
		"exposure": 1.05, "glow": 0.2, "stars": 0.35, "sun_size": 0.022, "lamps": true,
	},
	{
		"id": "night", "name": "Night",
		"sun_elev": 38.0, "sun_azim": 200.0,   # this is the moon
		"sun_color": Color(0.62, 0.74, 1.0), "sun_energy": 0.22,
		"sky_top": Color(0.006, 0.012, 0.04), "sky_mid": Color(0.02, 0.04, 0.10), "sky_horizon": Color(0.07, 0.11, 0.2),
		"ground": Color(0.02, 0.03, 0.05),
		"ambient": 0.3, "fog_color": Color(0.04, 0.07, 0.13), "fog_density": 0.0016,
		"exposure": 1.1, "glow": 0.45, "stars": 1.0, "sun_size": 0.02, "lamps": true,
	},
]


static func preset_name(idx: int) -> String:
	return PRESETS[idx]["name"]


## Asphalt temperature (deg C) for the tyre model: hot at midday, cool at night.
static func track_temp(idx: int) -> float:
	return [41.0, 34.0, 28.0, 22.0][clampi(idx, 0, 3)]


static func has_lamps(idx: int) -> bool:
	return PRESETS[idx]["lamps"]


static func is_dark(idx: int) -> bool:
	return PRESETS[idx]["id"] in ["dusk", "night"]


## Direction FROM the scene TO the sun.
static func sun_direction(idx: int) -> Vector3:
	var p: Dictionary = PRESETS[idx]
	var e := deg_to_rad(p["sun_elev"] as float)
	var a := deg_to_rad(p["sun_azim"] as float)
	return Vector3(cos(e) * sin(a), sin(e), -cos(e) * cos(a)).normalized()


static func apply(idx: int, env: Environment, sun: DirectionalLight3D) -> void:
	var p: Dictionary = PRESETS[idx]
	var to_sun := sun_direction(idx)

	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/apex_sky.gdshader")
	mat.set_shader_parameter("top_color", p["sky_top"])
	mat.set_shader_parameter("mid_color", p["sky_mid"])
	mat.set_shader_parameter("horizon_color", p["sky_horizon"])
	mat.set_shader_parameter("ground_color", p["ground"])
	mat.set_shader_parameter("sun_dir", to_sun)
	mat.set_shader_parameter("sun_color", p["sun_color"])
	mat.set_shader_parameter("sun_size", p["sun_size"])
	mat.set_shader_parameter("sun_glow", 0.10)
	mat.set_shader_parameter("stars", p["stars"])
	var sky := Sky.new()   # a new Sky regenerates the ambient/reflection radiance
	sky.sky_material = mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = p["ambient"]
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = p["exposure"]
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = p["fog_color"]
	env.fog_density = p["fog_density"]
	env.fog_sky_affect = 0.0
	# Screen-space ambient occlusion darkens creases and the gap between the car and the road.
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.ssao_detail = 0.6
	env.ssao_light_affect = 0.35
	env.adjustment_enabled = true          # a little more punch and colour
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	env.glow_enabled = (p["glow"] as float) > 0.0
	env.glow_intensity = p["glow"]
	env.glow_strength = 0.8
	env.glow_hdr_threshold = 1.1
	env.glow_bloom = 0.0

	sun.light_color = p["sun_color"]
	sun.light_energy = p["sun_energy"]
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.06
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.5
	sun.shadow_blur = 0.8
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.global_transform = Transform3D(Basis.looking_at(-to_sun, Vector3.UP), sun.global_position)
