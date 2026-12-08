extends SceneTree
## Headless smoke test for the ported physics. Run:
##   godot --headless --path . --script res://tests/physics_smoke.gd

func _init() -> void:
	var spec := CarDatabase.all()[0]
	var world := FlatRoad.new()
	var p := VehiclePhysics.new(spec)
	var inp := {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}
	var dt := 1.0 / 120.0
	var t := 0.0
	var marks := {3.0: false, 6.0: false, 10.0: false, 15.0: false}
	var t100 := -1.0
	var last_gear := p.gear
	var shifts := 0
	while t < 20.0:
		p.step(dt, inp, world)
		t += dt
		if p.gear != last_gear:
			shifts += 1
			last_gear = p.gear
		if t100 < 0.0 and p.speed * 3.6 >= 100.0:
			t100 = t
		for k in marks:
			if not marks[k] and t >= k:
				marks[k] = true
				print("t=%4.1fs  v=%6.1f km/h  gear=%d  rpm=%5.0f  z=%7.1f  x=%5.2f" % [t, p.speed * 3.6, p.gear, p.rpm, p.pos.z, p.pos.x])
	print("0-100 km/h: %.2fs   shifts: %d   top: %.0f km/h" % [t100, shifts, p.peak_kmh])

	# Braking
	inp.throttle = 0.0
	inp.brake = 1.0
	var tb := 0.0
	while p.speed > 0.5 and tb < 20.0:
		p.step(dt, inp, world)
		tb += dt
	print("brake to stop: %.2fs  (gear %d)" % [tb, p.gear])

	# Corner: accelerate to ~100 km/h, then steer left
	p.reset(Vector3.ZERO, 0.0)
	inp.brake = 0.0
	inp.throttle = 0.6
	for i in 120 * 8:
		p.step(dt, inp, world)
	print("pre-corner %.0f km/h" % (p.speed * 3.6))
	inp.steer = 1.0
	for i in 120 * 2:
		p.step(dt, inp, world)
	print("after 2s left: yaw=%.2f rad  x=%.2f  gLat=%.2f  drift=%.1f deg  steer=%.3f" % [p.yaw, p.pos.x, p.g_lat, p.drift_angle_deg, p.steer_angle])
	quit()
