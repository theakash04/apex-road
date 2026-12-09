extends SceneTree
## Throws cars at the barriers around the pit lane from random places, angles and speeds, with random
## steering, and checks that no car centre ever ends up inside a barrier or on the wrong side of it.
##   godot --headless --path . --script res://tests/wall_fuzz_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _init() -> void:
	for id in CircuitCatalog.ids():
		if CircuitCatalog.is_open_road(id):
			continue        # an open road has no pit lane or barriers
		print("== random approaches on %s" % id)
		await _fuzz(id)
	print("RESULT: " + ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails > 0 else 0)


func _fuzz(circuit_id: String) -> void:
	var world := CircuitWorld.new(circuit_id)
	root.add_child(world)
	await process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var bad := 0
	var bad_msgs: Array[String] = []
	var runs := 140
	for run in runs:
		var car_id: String = ["ar26", "ar23"][run % 2]
		var phys := VehiclePhysics.new(CarDatabase.by_id(car_id))
		# Start anywhere from before the entry road to after the exit road.
		var r0 := rng.randf_range(PitLane.ENTRY_START - 40.0, PitLane.EXIT_END + 40.0)
		var lat0 := rng.randf_range(-17.0, 4.0)
		if lat0 > -PitLane.WALL_OUT - 0.8 and lat0 < -PitLane.WALL_IN + 0.8:
			lat0 = -PitLane.WALL_OUT - 1.5      # not inside the wall to begin with
		var smp: Dictionary = world.data.sample(fposmod(world.start_s + r0, world.data.length))
		var p2: Vector2 = smp.pos
		var yaw0: float = smp.yaw
		var right := Vector3(cos(yaw0), 0.0, -sin(yaw0))
		phys.reset(Vector3(p2.x, 0.0, p2.y) + right * lat0, yaw0 + rng.randf_range(-0.6, 0.6))
		var kmh := rng.randf_range(40.0, 300.0)
		phys.vel = Vector3(-sin(phys.yaw), 0.0, -cos(phys.yaw)) * (kmh / 3.6)
		phys.gear = 4
		var steer_bias := rng.randf_range(-0.5, 0.5)
		var inp := {"throttle": rng.randf_range(0.0, 1.0), "brake": 0.0, "steer": steer_bias, "handbrake": 0.0, "neutral_rev": false, "boost": false}
		var side0: float = signf(lat0 + PitLane.WALL_MID)     # which side of the pit wall it began on
		for i in 600:
			if i % 60 == 0:
				inp.steer = clampf(steer_bias + rng.randf_range(-0.4, 0.4), -1.0, 1.0)
			var proj := phys.step(1.0 / 120.0, inp, world)
			var r := PitLane.rel(proj.s, world.start_s, world.data.length)
			if PitLane.has_wall(r + 2.0) and PitLane.has_wall(r - 2.0):
				# Past the first moment the centre must not sit inside the wall, nor swap sides.
				var inside: bool = proj.lat_offset > -PitLane.WALL_OUT and proj.lat_offset < -PitLane.WALL_IN
				var side_now: float = signf(proj.lat_offset + PitLane.WALL_MID)
				if inside or (side_now != side0 and PitLane.has_wall(r - 12.0) and PitLane.has_wall(r + 12.0) and r > PitLane.ENTRY_END + 12.0 and i > 0 and r0 > PitLane.ENTRY_END + 12.0):
					bad += 1
					if bad_msgs.size() < 6:
						bad_msgs.append("run %d %s r0=%.0f lat0=%.1f %.0f km/h  t=%d  r=%.0f lat=%.2f" % [run, car_id, r0, lat0, kmh, i, r, proj.lat_offset])
					break
			if proj.lat_offset < -PitLane.GARAGE_LAT - 0.3 and PitLane.has_wall(r):
				bad += 1
				if bad_msgs.size() < 6:
					bad_msgs.append("run %d through the garages r=%.0f lat=%.2f" % [run, r, proj.lat_offset])
				break
	for m in bad_msgs:
		print("   " + m)
	_check(bad == 0, "%d of %d runs ended inside or through a barrier" % [bad, runs])
	world.queue_free()
