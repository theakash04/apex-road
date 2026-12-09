extends SceneTree
## The eight camera views and the graphics presets, without touching the real settings file.
##   godot --headless --path . --script res://tests/camera_quality_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	GameSettings.path = "user://camera_quality_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._menus.setup_changed.emit()
	main._menus._start()
	await _frames(20)

	print("== camera views")
	var cc: CameraController = main._cam_ctrl
	_check(CameraController.MODES == ["Chase", "T-Cam", "T-Cam Rear", "Helmet", "Halo", "Nose", "Shoulder", "Orbit"],
		"eight views: chase, T-Cam, T-Cam Rear, helmet, halo, nose, shoulder, orbit")
	var car: CarModel = main._car
	cc.mode_idx = 0
	var seen := {}
	for i in CameraController.MODES.size():
		cc.mode_idx = i
		cc.initialized = false
		main._sync_driver_visibility()
		await _frames(6)
		var cam: Camera3D = main._camera
		var p := cam.global_position
		var ok := is_finite(p.x) and is_finite(p.y) and is_finite(p.z)
		_check(ok, "%s: camera position is finite" % cc.mode_name())
		seen[cc.mode_name()] = p - car.global_position
		_check(car.driver.visible == (cc.mode_name() != "Helmet"), "%s: driver %s" % [cc.mode_name(), "hidden (eye inside the helmet)" if cc.mode_name() == "Helmet" else "visible"])
		_check(main._hud.visor == (1.0 if cc.mode_name() == "Helmet" else 0.0), "%s: visor frame %s" % [cc.mode_name(), "on" if cc.mode_name() == "Helmet" else "off"])
	var tcam: Vector3 = seen["T-Cam"]
	_check(tcam.y > 1.0 and tcam.y < 1.4, "T-Cam sits above the driver's head on the roll hoop (%.2f m up)" % tcam.y)
	var halo: Vector3 = seen["Halo"]
	_check(halo.z < tcam.z and halo.y > 0.8, "halo camera is ahead of the driver, on the halo")
	var nose: Vector3 = seen["Nose"]
	_check(nose.y < 0.6 and nose.z < -2.0, "nose camera is low at the front (%.2f m up)" % nose.y)
	var shoulder: Vector3 = seen["Shoulder"]
	_check(absf(shoulder.x) > 0.5, "shoulder camera is beside the cockpit (%.2f m out)" % shoulder.x)
	_check(main._physics.spec.tcam_color != CarDatabase.by_id("ar23").tcam_color, "the two cars have different T-Cam pod colours")

	print("== helmet turns into corners")
	cc.mode_idx = CameraController.MODES.find("Helmet")
	main._physics.steer_angle = 0.4
	main._physics.g_lat = 3.0
	for i in 30:
		car.update_visuals(main._physics, 1.0 / 60.0)
	_check(car.head_yaw > 0.2, "head yaw follows a left turn (%.2f rad)" % car.head_yaw)
	_check(car.arms.size() == 2, "two arms reach the steering wheel")

	print("== graphics presets")
	_check(GraphicsQuality.PRESETS.size() == GraphicsQuality.NAMES.size(), "four presets")
	var prev_scale := 0.0
	for lv in GraphicsQuality.PRESETS.size():
		GraphicsQuality.apply(lv, root, main._env, main._sun, main._camera)
		var sc: float = root.scaling_3d_scale
		_check(is_equal_approx(sc, GraphicsQuality.PRESETS[lv].scale), "%s: render scale %.0f%%" % [GraphicsQuality.level_name(lv), sc * 100.0])
		_check(sc >= prev_scale, "%s: not lower than the previous preset" % GraphicsQuality.level_name(lv))
		prev_scale = sc
		_check(main._sun.shadow_enabled == GraphicsQuality.PRESETS[lv].shadows, "%s: sun shadows %s" % [GraphicsQuality.level_name(lv), "on" if main._sun.shadow_enabled else "off"])
		await _frames(2)
	_check(GraphicsQuality.resolve(2) == 2 and GraphicsQuality.resolve(-1) >= 0, "AUTO resolves to a preset")
	main._settings.quality = 0
	main._apply_quality()
	_check(root.scaling_3d_scale < 0.6 and not main._env.ssao_enabled, "LOW: half resolution, no ambient occlusion")
	main._cycle_quality()
	_check(main._settings.quality == 1, "F2 steps to the next preset")
	var cf := ConfigFile.new()
	_check(cf.load(GameSettings.path) == OK and int(cf.get_value("graphics", "quality", -9)) == 1, "the choice is saved")
	_check(main._perf != null and main._perf.visible, "FPS counter is shown")

	print("== scenery is culled per cell")
	var trees := 0
	for c in main._world._scenery.get_children():
		if str(c.name).begins_with("Trees_"):
			trees += 1
	_check(trees > 10, "trees are split into %d map cells" % trees)

	print("RESULT: " + ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails > 0 else 0)
