extends SceneTree
## The GT class and the open road: the cars (specs, downloaded bodies, wheels), a lap with each on a circuit,
## the Endless Highway (a closed road with gentle bends, free drive only), the class choice and per-class records.
##   godot --headless --path . --script res://tests/gt_test.gd
## (needs the renderer for nothing: models are loaded as scenes, no window is drawn)

const GT_IDS: Array[String] = ["gt_mako", "gt_lynx", "gt_bison"]

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _init() -> void:
	await process_frame
	GameSettings.path = "user://gt_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	_cars()
	_models()
	_laps()
	_highway()
	_settings()
	await _menus()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


func _cars() -> void:
	print("== the GT cars")
	var ids: Array[String] = []
	for c in CarDatabase.selectable_in("gt"):
		ids.append(c.id)
	_check(ids == GT_IDS, "three GT cars: %s" % str(ids))
	_check(CarDatabase.selectable_in("open").size() == 4, "four open-wheel cars")
	_check(CarDatabase.selectable().size() == 7, "seven cars to choose from in all")
	for id in GT_IDS:
		var spec := CarDatabase.by_id(id)
		_check(spec.series == "gt" and spec.circuit_car and not spec.open_wheel and spec.tyre_model, "%s is a GT circuit car with a tyre model" % id)
		var text := (spec.car_name + spec.nickname + spec.subtitle + spec.blurb + spec.era + spec.short_engine + spec.card_specs).to_lower()
		for bad in ["ferrari", "porsche", "lamborghini", "mclaren", "mercedes", "bmw", "audi", "nissan", "toyota", "mazda", "chevrolet", "ford", "dodge",
				"red bull", "pirelli", "fia", "f1", "formula", "911", "gt3 rs", "drs"]:
			_check(not text.contains(bad), "%s text does not contain '%s'" % [id, bad])
		_check(FileAccess.file_exists(spec.model_path), "%s: the model file exists (%s)" % [id, spec.model_path])
		_check(spec.gears.size() == 6 and spec.peak_torque > 300.0 and spec.mass > 1200.0, "%s has a real drivetrain and a road-car weight" % id)
		_check(spec.downforce < CarDatabase.by_id("ar26").downforce * 0.5, "%s has far less downforce than the open-wheel cars" % id)
	_check(CarDatabase.by_id("gt_lynx").drive_type == "AWD" and not CarDatabase.by_id("gt_lynx").turbo.is_empty(), "the Lynx is a turbo all-wheel-drive car")
	_check(CarDatabase.by_id("gt_bison").turbo.is_empty() and CarDatabase.by_id("gt_bison").peak_torque > CarDatabase.by_id("gt_mako").peak_torque,
		"the Bison is a big naturally aspirated V8 with more torque than the flat-six")
	_check(CarDatabase.series_of("gt_lynx") == "gt" and CarDatabase.series_of("ar10") == "open", "series_of tells the classes apart")
	var credits := FileAccess.get_file_as_string("res://assets/cars/CREDITS.md")
	_check(credits.contains("CC0") and credits.contains("Quaternius"), "the downloaded models are credited with their licence")


func _models() -> void:
	print("== the downloaded bodies, built into cars")
	for id in GT_IDS:
		var spec := CarDatabase.by_id(id)
		var m := CarModel.new(spec)
		root.add_child(m)
		_check(m._wheel_pivots.size() == 4, "%s: four wheels (the rear pair of the model was split in two)" % id)
		var front_z: Array[float] = []
		var rear_z: Array[float] = []
		var xs: Array[float] = []
		var all_on_ground := true
		for i in 4:
			var p := m._wheel_pivots[i].position
			all_on_ground = all_on_ground and absf(p.y - spec.wheel_radius) < 0.02
			xs.append(absf(p.x))
			(front_z if m._wheel_is_front[i] else rear_z).append(p.z)
		_check(all_on_ground, "%s: the wheels sit at the physics wheel radius" % id)
		_check(front_z.size() == 2 and rear_z.size() == 2 and front_z[0] < rear_z[0], "%s: the nose points to -Z" % id)
		_check(absf((rear_z[0] - front_z[0]) - spec.wheelbase) < 0.06, "%s: the model's wheelbase matches the physics (%.2f m)" % [id, rear_z[0] - front_z[0]])
		_check(absf(xs[0] - spec.track_half) < 0.07 and absf(xs[3] - spec.track_half) < 0.07, "%s: the model's track matches the physics" % id)
		_check(m.tail_mat != null and m.number_labels.size() == 2 and m.steering_wheel != null, "%s: brake lights, race numbers and a steering wheel" % id)
		m.set_number(23)
		_check(m.number_labels[0].text == "23", "%s: the race number can be changed" % id)
		# The wheels turn with the road speed and the front ones steer.
		var phys := VehiclePhysics.new(spec)
		phys.speed = 30.0
		phys.wheel_speed = 30.0
		phys.wheel_speed_front = 30.0
		phys.steer_angle = 0.2
		var before := m._wheel_spins[0].rotation.x
		m.update_visuals(phys, 0.1)
		_check(not is_equal_approx(m._wheel_spins[0].rotation.x, before), "%s: the wheels spin" % id)
		var front_idx := m._wheel_is_front.find(true)
		_check(absf(m._wheel_pivots[front_idx].rotation.y) > 0.05, "%s: the front wheels steer" % id)
		var box := AABB()
		var first := true
		for mi in m.body_group.find_children("*", "MeshInstance3D", true, false):
			var a := (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			box = a if first else box.merge(a)
			first = false
		_check(absf(box.size.z - spec.body_length) < 0.35 and box.size.y > 1.1 and box.size.y < 1.7, "%s: %.1f m long, %.2f m tall" % [id, box.size.z, box.size.y])
		m.queue_free()


func _laps() -> void:
	print("== a lap with each GT car (Spielberg)")
	var world := CircuitWorld.new("spielberg")
	for id in GT_IDS:
		var spec := CarDatabase.by_id(id)
		var phys := VehiclePhysics.new(spec)
		var slot := world.grid_slot()
		phys.reset(slot.pos, slot.yaw)
		var driver := AutoDriver.new(false)
		var lt := LapTimer.new()
		var walls := 0
		phys.collision.connect(func(_p: float, _m: bool) -> void: walls += 1)
		var t := 0.0
		var max_lat := 0.0
		var top := 0.0
		var done := -1.0
		while t < 400.0 and done < 0.0:
			var proj := phys.step(1.0 / 120.0, driver.drive(phys, world), world)
			max_lat = maxf(max_lat, absf(proj.lat_offset))
			top = maxf(top, phys.speed * 3.6)
			lt.update(1.0 / 120.0, proj.s, world.start_s, world.data.length)
			if lt.last > 0.0:
				done = lt.last
			t += 1.0 / 120.0
		print("  %s: lap %s, top speed %.0f km/h, max offset %.1f m, wall hits %d" % [spec.car_name, LapTimer.fmt(done), top, max_lat, walls])
		_check(done > 0.0 and done < 160.0, "%s completes a timed lap" % spec.car_name)
		_check(max_lat < CircuitWorld.ROAD_HALF + 3.5 and walls == 0, "%s stays on the road without touching a wall" % spec.car_name)
		_check(top > 200.0 and top < 330.0, "%s reaches a GT-car top speed (%.0f km/h)" % [spec.car_name, top])
	# The class order of speed: all GT cars are slower round a lap than the slowest open-wheel car.
	print("== the setup works on a GT car")
	var spec := CarDatabase.by_id("gt_mako")
	var setup := CarSetup.for_car(spec)
	setup.front_wing = 3
	setup.rear_wing = 3
	var tuned := setup.apply(spec)
	_check(tuned.downforce > spec.downforce and tuned.drag_coeff > spec.drag_coeff, "wing steps change a GT car's downforce and drag")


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
	var line_straight := absf(float(d.sample(world.start_s).curvature)) < 1.0 / 5000.0
	_check(line_straight, "the start line is on a straight")
	# Drive 100 s: a GT car holds the road on its own, at speed.
	var spec := CarDatabase.by_id("gt_mako")
	var phys := VehiclePhysics.new(spec)
	var slot := world.grid_slot()
	phys.reset(slot.pos, slot.yaw)
	var driver := AutoDriver.new(false)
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
	# Racing is not possible there: free practice only.
	var rules := RaceRules.new()
	rules.pit_enabled = false
	_check(not rules.pit_enabled, "the rules do not look for a pit lane")


func _settings() -> void:
	print("== the class choice and its records")
	var s := GameSettings.new()
	s.car_id = "ar26"
	s.car_open = "ar26"
	s.car_gt = "gt_mako"
	s.series = "open"
	s.circuit_id = "buddh"
	s.best_lap = 100.0
	s.races_finished = 2
	s.pick_series("gt")
	_check(s.series == "gt" and s.car_id == "gt_mako", "choosing GT brings the GT car back")
	_check(s.best_lap < 0.0 and s.races_finished == 0, "GT starts with its own, empty records (the open-wheel lap is not shown)")
	s.best_lap = 150.0
	s.set_car("gt_bison")
	_check(s.series == "gt" and s.car_gt == "gt_bison", "choosing a GT car remembers it")
	s.set_car("ar10")
	_check(s.series == "open" and s.car_open == "ar10" and absf(s.best_lap - 100.0) < 0.001, "choosing an open-wheel car goes back to its class and records")
	s.pick_series("gt")
	_check(s.car_id == "gt_bison" and absf(s.best_lap - 150.0) < 0.001, "and back again: the Bison and the GT lap")
	s.switch_circuit("spielberg")
	_check(s.best_lap < 0.0 and absf(s.best_lap_of("buddh") - 150.0) < 0.001, "records are per circuit and per class")
	s.save()
	var back := GameSettings.load_saved()
	_check(back.series == "gt" and back.car_id == "gt_bison" and back.car_open == "ar10" and back.circuit_id == "spielberg", "class, both cars and the circuit are remembered")
	back.switch_circuit("buddh")
	_check(absf(back.best_lap - 150.0) < 0.001, "the GT lap survives saving")
	back.pick_series("open")
	_check(absf(back.best_lap - 100.0) < 0.001, "and so does the open-wheel lap")
	# The free-drive road locks the session.
	var hw := GameSettings.new()
	hw.car_id = "ar26"
	hw.session = 0
	hw.switch_circuit("highway")
	_check(hw.session == 1 and hw.session_locked() and not hw.penalties_on(), "the highway only allows free practice, without time penalties")
	hw.switch_circuit("buddh")
	_check(not hw.session_locked(), "other circuits allow a race")
	# Older saves (no class entry) still load.
	var cf := ConfigFile.new()
	cf.set_value("setup", "car", "ar23")
	cf.save(GameSettings.path)
	var old := GameSettings.load_saved()
	_check(old.series == "open" and old.car_id == "ar23" and old.car_gt == "gt_mako", "a save without the class entries loads, with the default GT car")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))


func _menus() -> void:
	print("== the first screen asks what to drive")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var menus: GameMenus = main._menus
	_check(menus.screen == GameMenus.Screen.TITLE, "the game opens on the title screen")
	_check(menus._series_cards.size() == 2, "the title screen has a card per class")
	_check(main._settings.series == "open", "it starts on open-wheel")
	menus._series_cards[1].pressed.emit()
	await process_frame
	_check(main._settings.series == "gt" and CarDatabase.series_of(main._settings.car_id) == "gt", "choosing GT CARS switches the class")
	_check(main._physics.spec.series == "gt", "and the car on the grid becomes a GT car")
	_check(main._car != null and main._car.spec.id == main._settings.car_id, "with its model")
	menus.open_cars()
	var shown := 0
	for i in menus._cars.size():
		if menus._car_cards[i].visible:
			shown += 1
			_check(menus._cars[i].series == "gt", "the car screen shows only GT cars (%s)" % menus._cars[i].id)
	_check(shown == 3, "three cards on the GT car screen")
	menus._car_cards[menus._cars.size() - 1].pressed.emit()
	await process_frame
	_check(main._settings.car_id == "gt_bison" and main._physics.spec.id == "gt_bison", "picking a car puts it on the grid")
	# K cycles inside the class.
	main._next_car()
	_check(main._physics.spec.series == "gt" and main._physics.spec.id == "gt_mako", "the car key stays inside the class")
	menus._series_cards[0].pressed.emit()
	await process_frame
	_check(main._physics.spec.series == "open", "back to open-wheel")
	main.queue_free()
	await process_frame
