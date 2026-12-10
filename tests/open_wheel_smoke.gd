extends SceneTree
## Performance numbers for any car on the flat test road. Run:
##   godot --headless --path . --script res://tests/open_wheel_smoke.gd -- --car=ar26

func _init() -> void:
	var id := "ar26"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--car="):
			id = a.substr(6)
	var spec := CarDatabase.by_id(id)
	print("== ", spec.car_name, " (", spec.mass, " kg) ==")
	var world := FlatRoad.new()
	var p := VehiclePhysics.new(spec)
	var inp := {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": spec.flap}
	var dt := 1.0 / 120.0
	var t := 0.0
	var marks := {100.0: -1.0, 200.0: -1.0, 300.0: -1.0}
	var shifts: Array[String] = []
	var last_gear := p.gear
	var peak_g := 0.0
	while t < 40.0:
		p.step(dt, inp, world)
		t += dt
		peak_g = maxf(peak_g, p.g_long)
		if p.gear != last_gear:
			shifts.append("%d>%d@%.1fs/%.0fkmh/%.0frpm" % [last_gear, p.gear, t, p.speed * 3.6, p.rpm])
			last_gear = p.gear
		for k: float in marks:
			if marks[k] < 0.0 and p.speed * 3.6 >= k:
				marks[k] = t
	print("0-100: %.2fs  0-200: %.2fs  0-300: %.2fs  top: %.0f km/h in 40 s  peak accel %.2f g  aero_x=%.2f" % [marks[100.0], marks[200.0], marks[300.0], p.peak_kmh, peak_g, p.aero_x])
	print("shifts: ", ", ".join(shifts))

	# Braking from 300 km/h (or 90 % of top speed)
	var v0 := minf(300.0, p.peak_kmh * 0.9)
	p.reset(Vector3.ZERO, 0.0)
	inp.throttle = 1.0
	var guard := 0
	while p.speed * 3.6 < v0 and guard < 12000:
		guard += 1
		p.step(dt, inp, world)
	inp.throttle = 0.0
	inp.brake = 1.0
	var z0 := p.pos.z
	var tb := 0.0
	var gmax := 0.0
	var t100 := -1.0
	var d100 := 0.0
	while p.speed > 0.5 and tb < 20.0:
		p.step(dt, inp, world)
		tb += dt
		gmax = maxf(gmax, -p.g_long)
		if t100 < 0.0 and p.speed * 3.6 <= 100.0:
			t100 = tb
			d100 = absf(p.pos.z - z0)
	print("brake %.0f->0: %.2fs  %.0f m  (peak %.2f g)  [to 100 km/h: %.2fs %.0f m]" % [v0, tb, absf(p.pos.z - z0), gmax, t100, d100])

	# Lateral g at three speeds (steady turn on the flat road)
	for kmh in [100.0, 200.0, 280.0]:
		p.reset(Vector3.ZERO, 0.0)
		inp.brake = 0.0
		inp.throttle = 1.0
		var guard2 := 0
		while p.speed * 3.6 < kmh and guard2 < 12000:
			guard2 += 1
			p.step(dt, inp, world)
		inp.steer = 0.0
		var gl := 0.0
		var steer := 0.0
		# slowly ramp the steering and record the grip limit
		var peak_lat := 0.0
		for i in 120 * 6:
			steer = minf(1.0, i / 240.0)
			inp.steer = steer
			inp.throttle = 1.0 if p.speed * 3.6 < kmh else 0.15
			p.step(dt, inp, world)
			p.pos.x = 0.0      # a skid-pad: stay on the road however far the car turns
			peak_lat = maxf(peak_lat, absf(p.g_lat))
			gl = p.g_lat
		print("corner @%3.0f km/h: peak %.2f g, end %.2f g, speed %.0f, drift %.1f deg" % [kmh, peak_lat, gl, p.speed * 3.6, p.drift_angle_deg])
	quit()
