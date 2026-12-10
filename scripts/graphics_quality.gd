class_name GraphicsQuality
extends RefCounted
## Graphics presets, so the game can run on an integrated GPU (Intel UHD) as well as on a big one.
##
## The biggest lever is the 3D render scale: the scene is drawn at a fraction of the window size and
## upscaled with FSR 1.0 (the HUD and menus stay sharp at the full window resolution). The rest
## trade shadows, ambient occlusion, anti-aliasing, texture filtering, the procedural surface
## detail (`apex_detail` shader global), tree and spectator draw distance and the street lamps.
##
## `AUTO` (-1) picks a preset from the GPU type and the window size.

const AUTO := -1
const NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH", "ULTRA"]

const PRESETS: Array[Dictionary] = [
	{   # LOW: half-resolution FSR, no shadows or occlusion: fast on any integrated GPU
		"scale": 0.55, "msaa": 0, "ssao": 0, "glow": false,
		"shadows": false, "shadow_size": 1024, "splits": 1, "shadow_dist": 50.0, "soft": 0,
		"aniso": 2, "detail": 0, "tree_range": 340.0, "stand_range": 540.0, "stand_shadows": false,
		"lamps": 2, "far": 1800.0, "fence": 0,
	},
	{   # MEDIUM: 75% FSR, crisp 2-split sun shadows, high FPS on integrated GPUs
		"scale": 0.75, "msaa": 0, "ssao": 0, "glow": true,
		"shadows": true, "shadow_size": 2048, "splits": 2, "shadow_dist": 80.0, "soft": 1,
		"aniso": 4, "detail": 1, "tree_range": 550.0, "stand_range": 850.0, "stand_shadows": false,
		"lamps": 4, "far": 2400.0, "fence": 1,
	},
	{   # HIGH: full resolution, 2x MSAA, 2-split shadows (no heavy SSAO so it stays fluid)
		"scale": 1.0, "msaa": 1, "ssao": 0, "glow": true,
		"shadows": true, "shadow_size": 2048, "splits": 2, "shadow_dist": 100.0, "soft": 2,
		"aniso": 8, "detail": 2, "tree_range": 780.0, "stand_range": 1200.0, "stand_shadows": false,
		"lamps": 6, "far": 2800.0, "fence": 2,
	},
	{   # ULTRA: full resolution, 2x MSAA, SSAO, 4K 4-split shadows
		"scale": 1.0, "msaa": 1, "ssao": 1, "glow": true,
		"shadows": true, "shadow_size": 4096, "splits": 4, "shadow_dist": 130.0, "soft": 2,
		"aniso": 16, "detail": 2, "tree_range": 950.0, "stand_range": 1500.0, "stand_shadows": true,
		"lamps": 10, "far": 3200.0, "fence": 2,
	},
]


static func level_name(level: int) -> String:
	return NAMES[clampi(level, 0, NAMES.size() - 1)]


static func setting_name(setting: int) -> String:
	if setting < 0:
		return "AUTO (%s)" % level_name(auto_level())
	return level_name(setting)


## The preset a setting resolves to (AUTO looks at the GPU).
static func resolve(setting: int) -> int:
	return auto_level() if setting < 0 else clampi(setting, 0, NAMES.size() - 1)


## Integrated GPUs get LOW (MEDIUM on a small window), discrete ones HIGH.
static func auto_level() -> int:
	var integrated := RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	if DisplayServer.get_name() == "headless":
		return 1
	if integrated or RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		var win := DisplayServer.window_get_size()
		return 1 if win.x * win.y <= 1_600_000 else 0
	return 2


## Push a preset into the viewport, environment and sun. `camera` gets its draw distance.
static func apply(level: int, viewport: Viewport, env: Environment, sun: DirectionalLight3D, camera: Camera3D) -> void:
	var p: Dictionary = PRESETS[clampi(level, 0, PRESETS.size() - 1)].duplicate()
	# Dev tuning: APEX_GFX="scale=0.6,shadows=0,ssao=1" overrides single preset values.
	for kv in OS.get_environment("APEX_GFX").split(",", false):
		var parts := kv.split("=")
		if parts.size() == 2 and p.has(parts[0]):
			p[parts[0]] = type_convert(parts[1], typeof(p[parts[0]]))
	var scale: float = p.scale
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 0.999 else Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = scale
	viewport.texture_mipmap_bias = log(scale) / log(2.0) * 0.8   # sharper textures when upscaling
	viewport.anisotropic_filtering_level = [Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_4X,
		Viewport.ANISOTROPY_8X, Viewport.ANISOTROPY_16X][clampi(int(log(float(p.aniso)) / log(2.0)), 0, 4)]
	viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][p.msaa]

	if env != null:
		var ssao: int = p.ssao
		env.ssao_enabled = ssao > 0
		if ssao > 0:
			var qualities: Array[RenderingServer.EnvironmentSSAOQuality] = [
				RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, RenderingServer.ENV_SSAO_QUALITY_LOW,
				RenderingServer.ENV_SSAO_QUALITY_MEDIUM]
			RenderingServer.environment_set_ssao_quality(qualities[ssao - 1], ssao < 2, 0.5, 2, 50.0, 300.0)
		env.glow_enabled = env.glow_enabled and p.glow

	if sun != null:
		sun.shadow_enabled = p.shadows
		sun.directional_shadow_max_distance = p.shadow_dist
		match int(p.splits):
			1:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			2:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			_:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.shadow_blur = 0.8 if p.soft >= 2 else 1.0
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality([
		RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][p.soft])

	if camera != null:
		camera.far = p.far
	RenderingServer.global_shader_parameter_set("apex_detail", int(p.detail))
