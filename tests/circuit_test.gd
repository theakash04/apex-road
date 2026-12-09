extends SceneTree
## Headless check of the circuit: geometry, road projection, lap timing and a
## full lap driven by a simple look-ahead driver. Run:
##   godot --headless --path . --script res://tests/circuit_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _init() -> void:
	_circuit_basics("spielberg", 4310.0)
	var world := CircuitWorld.new()
	var d := world.data
	print("== geometry: %s" % d.track_name)
	print("  length %.1f m, %d nodes, spacing %.3f m, min radius %.1f m" % [d.length, d.count, d.ds, d.min_radius()])
	_check(absf(d.length - 5125.0) < 60.0, "lap length within 60 m of the official 5.125 km")
	_check(d.min_radius() > 12.0, "no corner tighter than 12 m radius (road is 13.2 m wide)")

	# Closest approach between parts of the track that are far apart along the lap.
	var min_gap := INF
	for i in range(0, d.count, 2):
		for j in range(i + 60, d.count, 2):
			if d.count - (j - i) < 60:
				continue
			min_gap = minf(min_gap, d.pos_at(i).distance_to(d.pos_at(j)))
	print("  closest approach between distant sections: %.1f m" % min_gap)
	_check(min_gap > 2.0 * CircuitWorld.ROAD_HALF + 8.0, "distant sections clear each other (no overlapping asphalt/walls)")

	print("== projection")
	var worst_lat := 0.0
	var wrong_idx := 0
	for i in d.count:
		var p := world.project_onto_road(d.px[i], d.pz[i], i)
		worst_lat = maxf(worst_lat, absf(p.lat_offset))
		if p.node_idx != i:
			wrong_idx += 1
	_check(worst_lat < 0.05, "node positions project to lat ~0 (worst %.4f m)" % worst_lat)
	_check(wrong_idx == 0, "node positions project to their own index (%d wrong)" % wrong_idx)

	var side_err := 0.0
	for i in range(0, d.count, 7):
		var p0 := world.project_onto_road(d.px[i], d.pz[i], i)
		var q := Vector3(d.px[i], 0, d.pz[i]) + p0.right * 4.0
		var p := world.project_onto_road(q.x, q.z, i)
		side_err = maxf(side_err, absf(p.lat_offset - 4.0))
	_check(side_err < 0.2, "a point 4 m to the right reads lat +4 (worst error %.3f m)" % side_err)

	var far := world.project_onto_road(d.px[500], d.pz[500], 0)
	_check(far.node_idx == 500, "a stale hint far away still finds the right node")

	print("== lap timing")
	var lt := LapTimer.new()
	var s := world.start_s - 30.0
	for _k in 40:
		lt.update(0.1, fposmod(s, d.length), world.start_s, d.length)
		s += 3.0
	_check(lt.running and lt.lap == 1, "first crossing starts lap 1")
	var rev := LapTimer.new()
	s = world.start_s + 30.0
	for _k in 40:
		rev.update(0.1, fposmod(s, d.length), world.start_s, d.length)
		s -= 3.0
	_check(not rev.running, "driving over the line backwards does not start a lap")

	for id in ["gt3rs", "ar26", "ar23", "ar10", "ar04"]:
		var spec := CarDatabase.by_id(id)
		print("== a lap with a look-ahead driver (%s)" % spec.car_name)
		_drive_lap(world, spec)

	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


## The second circuit: geometry that the pit lane needs, and a lap with both open-wheel cars.
func _circuit_basics(id: String, official_length: float) -> void:
	var world := CircuitWorld.new(id)
	var d := world.data
	print("== circuit %s: %s" % [id, d.track_name])
	print("  length %.1f m, %d nodes, min radius %.1f m, line at %.1f m" % [d.length, d.count, d.min_radius(), world.start_s])
	_check(absf(d.length - official_length) < 60.0, "lap length within 60 m of %.0f m" % official_length)
	_check(d.min_radius() > 12.0, "no corner tighter than 12 m radius")
	var min_gap := INF
	for i in range(0, d.count, 2):
		for j in range(i + 60, d.count, 2):
			if d.count - (j - i) < 60:
				continue
			min_gap = minf(min_gap, d.pos_at(i).distance_to(d.pos_at(j)))
	_check(min_gap > 2.0 * CircuitWorld.ROAD_HALF + 8.0, "distant sections clear each other (%.1f m)" % min_gap)
	# The pit lane runs from 230 m before the line to 290 m after: the road must be straight there.
	var worst_k := 0.0
	var s := world.start_s - 240.0
	while s < world.start_s + 300.0:
		worst_k = maxf(worst_k, absf(float(d.sample(s).curvature)))
		s += 5.0
	_check(worst_k < 1.0 / 400.0, "the road is straight along the pit lane (tightest radius %.0f m)" % (1.0 / maxf(worst_k, 1e-6)))
	for car_id in ["ar26", "ar23", "ar10", "ar04"]:
		var spec := CarDatabase.by_id(car_id)
		print("== a lap with a look-ahead driver (%s, %s)" % [spec.car_name, id])
		_drive_lap(world, spec)


func _drive_lap(world: CircuitWorld, spec: CarSpec) -> void:
	var d := world.data
	var lat_a := 38.0 * spec.grip_rear / 2.05 if spec.open_wheel else 14.0
	var look := 260 if spec.open_wheel else 150
	var v_cap := 95.0 if spec.open_wheel else 90.0
	var phys := VehiclePhysics.new(spec)
	var slot := world.grid_slot()
	phys.reset(slot.pos, slot.yaw)
	var lt := LapTimer.new()
	var dt := 1.0 / 120.0
	var t := 0.0
	var proj: RoadProjection
	var max_lat := 0.0
	var max_g := 0.0
	var tsum := Vector2.ZERO
	var tmax := Vector2.ZERO
	var tn := 0
	var wall_hits := 0
	phys.collision.connect(func(_p: float, _m: bool) -> void: wall_hits += 1)
	var done_time := -1.0
	while t < 400.0 and done_time < 0.0:
		proj = world.project_onto_road(phys.pos.x, phys.pos.z, phys.current_node_idx)
		var v := maxf(phys.speed, 1.0)
		# Aim at a point ahead on the centre line.
		var ahead := d.sample(proj.s + 8.0 + v * 0.55)
		var target: Vector2 = ahead.pos
		var want := atan2(-(target.x - phys.pos.x), -(target.y - phys.pos.z))
		var err := wrapf(want - phys.yaw, -PI, PI)
		var steer := clampf(err * 2.2, -1.0, 1.0)
		# Speed limit from the tightest curvature in the next ~150 m.
		var k := 0.0
		for a in range(0, look, 10):
			k = maxf(k, absf(d.sample(proj.s + a)["curvature"] as float))
		var vmax := minf(sqrt(lat_a / maxf(k, 1e-4)), v_cap)
		var throttle := clampf((vmax - v) * 0.25, 0.0, 1.0)
		var brake := clampf((v - vmax) * 0.25, 0.0, 1.0)
		var inp := {"throttle": throttle, "brake": brake, "steer": steer, "handbrake": 0.0, "neutral_rev": false, "boost": false}
		proj = phys.step(dt, inp, world)
		max_lat = maxf(max_lat, absf(proj.lat_offset))
		max_g = maxf(max_g, absf(phys.g_lat))
		if phys.tyres != null:
			var tf := (phys.tyres.temp[0] + phys.tyres.temp[1]) * 0.5
			var tr := (phys.tyres.temp[2] + phys.tyres.temp[3]) * 0.5
			tsum += Vector2(tf, tr)
			tmax = Vector2(maxf(tmax.x, tf), maxf(tmax.y, tr))
			tn += 1
		lt.update(dt, proj.s, world.start_s, d.length)
		if lt.last > 0.0:
			done_time = lt.last
		t += dt
	print("  sim time %.1f s, lap time %s, max lateral offset %.2f m, peak lateral %.1f g, collisions %d" % [t, LapTimer.fmt(lt.last), max_lat, max_g, wall_hits])
	if phys.tyres != null:
		print("  tyres after the lap (%s): temp FL %.0f FR %.0f RL %.0f RR %.0f C, wear %.1f%% %.1f%% %.1f%% %.1f%%" % [
			phys.tyres.compound_name(), phys.tyres.temp[0], phys.tyres.temp[1], phys.tyres.temp[2], phys.tyres.temp[3],
			phys.tyres.wear[0] * 100.0, phys.tyres.wear[1] * 100.0, phys.tyres.wear[2] * 100.0, phys.tyres.wear[3] * 100.0])
	if tn > 0:
		print("  mean tyre temp front %.0f rear %.0f C, max front %.0f rear %.0f C" % [tsum.x / tn, tsum.y / tn, tmax.x, tmax.y])
	_check(done_time > 0.0, "a full lap completes and is timed")
	_check(max_lat < CircuitWorld.ROAD_HALF + 3.5, "the car stays inside the walls")
