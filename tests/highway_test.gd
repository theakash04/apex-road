extends SceneTree
## The open-wheel car lineup, the RC-13's downloaded body, the Endless Highway (a closed road with gentle bends,
## free drive only) and the track-limits switch.
##   godot --headless --path . --script res://tests/highway_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _init() -> void:
	await process_frame
	GameSettings.path = "user://highway_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	_cars()
	_model()
	_highway()
	_settings()
	await _menus()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _cars() -> void:
	print("== the cars")
	var ids: Array[String] = []
	for c in CarDatabase.selectable():
		ids.append(c.id)
		_check(c.open_wheel and c.tyre_model, "%s is an open-wheeler with a tyre model" % c.id)
	_check(ids == ["ar26", "ar23", "ar10", "ar04", "rc13"], "five cars to choose from: %s" % str(ids))
	for c in CarDatabase.all():
		_check(not c.id.begins_with("gt_"), "%s is not a removed GT car" % c.id)
	_check(not FileAccess.file_exists("res://assets/cars/coupe_a.glb"), "the GT models are gone")


func _model() -> void:
	print("== the RC-13's downloaded body")
	var spec := CarDatabase.by_id("rc13")
	_check(FileAccess.file_exists(spec.model_path), "the model file exists")
	var m := CarModel.new(spec)
	root.add_child(m)
	_check(m._wheel_pivots.size() == 4, "four wheels (the rear pair of the model was split in two)")
	var front_z: Array[float] = []
	var rear_z: Array[float] = []
	for i in 4:
		(front_z if m._wheel_is_front[i] else rear_z).append(m._wheel_pivots[i].position.z)
		_check(absf(m._wheel_pivots[i].position.y - spec.wheel_radius) < 0.03, "wheel %d sits at the physics wheel radius" % i)
	_check(front_z.size() == 2 and rear_z.size() == 2 and front_z[0] < rear_z[0], "the nose points to -Z")
	_check(absf((rear_z[0] - front_z[0]) - spec.wheelbase) < 0.2, "the model's wheelbase matches the physics (%.2f m)" % (rear_z[0] - front_z[0]))
	_check(m.number_labels.size() >= 3, "race number decals")
	var phys := VehiclePhysics.new(spec)
	phys.speed = 30.0
	phys.wheel_speed = 30.0
	phys.wheel_speed_front = 30.0
	phys.steer_angle = 0.2
	var before := m._wheel_spins[0].rotation.x
	m.update_visuals(phys, 0.1)
	_check(not is_equal_approx(m._wheel_spins[0].rotation.x, before), "the wheels spin")
	_check(absf(m._wheel_pivots[m._wheel_is_front.find(true)].rotation.y) > 0.05, "the front wheels steer")
	m.queue_free()


func _highway() -> void:
	print("== the Endless Highway")
	var world := CircuitWorld.new("highway")
	var d := world.data
	_check(world.open_road and CircuitCatalog.is_free_only("highway") and CircuitCatalog.is_open_road("highway"), "it is an open road and free drive only")
	_check(not CircuitCatalog.is_free_only("buddh") and not CircuitCatalog.is_open_road("spielberg"), "the race circuits are neither")
	print("  length %.1f km, %d nodes, tightest radius %.0f m" % [d.length / 1000.0, d.count, d.min_radius()])
	_check(d.length > 30000.0 and d.length < 36000.0, "about 33 km long")
	_check(d.min_radius() > 1000.0, "no bend tighter than 1 km radius")
	var gap := d.pos_at(0).distance_to(d.pos_at(d.count - 1))
	_check(gap < d.ds * 1.5, "the loop is closed (the last node is one step from the first: %.1f m)" % gap)
	var straight_share := 0.0
	for i in d.count:
		if absf(d.curvature[i]) < 1.0 / 3000.0:
			straight_share += 1.0
	_check(straight_share / d.count > 0.6, "most of the road is almost straight (%.0f %%)" % (100.0 * straight_share / d.count))
	_check(world.wall_limits(world.start_s, 0.0) == Vector2(-70.0, 70.0), "no pit lane or barrier beside the road: the limit is 70 m away")
	_check(not world.is_pit_paved(world.start_s, -12.0), "no pit lane")
	_check(absf(float(d.sample(world.start_s).curvature)) < 1.0 / 5000.0, "the start line is on a straight")
	# Drive 100 s: an open-wheeler holds the road on its own, at speed.
	var spec := CarDatabase.by_id("ar26")
	var phys := VehiclePhysics.new(spec)
	var slot := world.grid_slot()
	phys.reset(slot.pos, slot.yaw)
	var driver := AutoDriver.new(true)
	var max_lat := 0.0
	var walls := 0
	phys.collision.connect(func(_p: float, _m: bool) -> void: walls += 1)
	var travelled := 0.0
	var last_s := -1.0
	for i in 12000:
		var proj := phys.step(1.0 / 120.0, driver.drive(phys, world), world)
		max_lat = maxf(max_lat, absf(proj.lat_offset))
		if last_s >= 0.0:
			travelled += fposmod(proj.s - last_s + d.length * 0.5, d.length) - d.length * 0.5
		last_s = proj.s
	print("  100 s: %.1f km along the road at %.0f km/h, max offset %.1f m" % [travelled / 1000.0, phys.speed * 3.6, max_lat])
	_check(walls == 0 and max_lat < CircuitWorld.ROAD_HALF + 3.0, "the car stays on the road")
	_check(travelled > 5000.0, "and covers more than 5 km in 100 s")


func _settings() -> void:
	print("== settings and records")
	var s := GameSettings.new()
	s.car_id = "ar26"
	s.circuit_id = "buddh"
	s.best_lap = 100.0
	s.switch_circuit("spielberg")
	_check(s.best_lap < 0.0 and absf(s.best_lap_of("buddh") - 100.0) < 0.001, "records are per circuit")
	_check(s.track_limits and s.track_limits_on(), "track limits are enforced by default")
	s.track_limits = false
	_check(not s.track_limits_on(), "the TRACK LIMITS switch turns them off in a race")
	s.session = 1
	_check(s.track_limits_on(), "free practice has its own PENALTIES switch instead")
	s.session = 0
	s.save()
	var back := GameSettings.load_saved()
	_check(back.car_id == "ar26" and back.circuit_id == "spielberg" and not back.track_limits, "the car, circuit and track-limits switch are remembered")
	back.switch_circuit("buddh")
	_check(absf(back.best_lap - 100.0) < 0.001, "the lap survives saving")
	var hw := GameSettings.new()
	hw.car_id = "ar26"
	hw.session = 0
	hw.switch_circuit("highway")
	_check(hw.session == 1 and hw.session_locked() and not hw.penalties_on(), "the highway only allows free practice, without time penalties")
	hw.switch_circuit("buddh")
	_check(not hw.session_locked(), "other circuits allow a race")
	# A save that still names a removed GT car loads with the default car.
	var cf := ConfigFile.new()
	cf.set_value("setup", "car", "gt_mako")
	cf.save(GameSettings.path)
	var old := GameSettings.load_saved()
	_check(old.car_id == CarDatabase.default_car().id, "a save naming a removed GT car falls back to the default car")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))


func _menus() -> void:
	print("== the menus")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var menus: GameMenus = main._menus
	_check(menus.screen == GameMenus.Screen.TITLE, "the game opens on the title screen")
	menus.open_cars()
	_check(menus._car_cards.size() == 5, "five cards on the car screen")
	menus._car_cards[4].pressed.emit()
	await process_frame
	_check(main._settings.car_id == "rc13" and main._physics.spec.id == "rc13", "picking the RC-13 puts it on the grid")
	main._next_car()
	_check(main._physics.spec.id == "ar26", "the car key cycles round to the first car")
	main.queue_free()
	await process_frame
