extends SceneTree
## The four cars and the garage's car setup: specs, builds, and that each setup step does what it says.
##   godot --headless --path . --script res://tests/car_setup_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


## Speed (km/h) after `secs` of full throttle on the flat road.
func _speed_after(spec: CarSpec, secs: float) -> float:
	var p := VehiclePhysics.new(spec)
	var world := FlatRoad.new()
	var inp := {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}
	for i in int(secs * 120.0):
		p.step(1.0 / 120.0, inp, world)
	return p.speed * 3.6


## Distance (m) to stop from 250 km/h with full brakes.
func _brake_distance(spec: CarSpec) -> float:
	var p := VehiclePhysics.new(spec)
	var world := FlatRoad.new()
	var inp := {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}
	var guard := 0
	while p.speed * 3.6 < 250.0 and guard < 20000:
		guard += 1
		p.step(1.0 / 120.0, inp, world)
	inp.throttle = 0.0
	inp.brake = 1.0
	var z0 := p.pos.z
	var n := 0
	while p.speed > 1.0 and n < 3000:
		n += 1
		p.step(1.0 / 120.0, inp, world)
	return absf(p.pos.z - z0)


## Steady lateral acceleration (g) held for a second at `kmh` at a fixed moderate steer.
func _lateral_g(spec: CarSpec, kmh: float) -> float:
	var p := VehiclePhysics.new(spec)
	var world := FlatRoad.new()
	var inp := {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}
	var guard := 0
	while p.speed * 3.6 < kmh and guard < 20000:
		guard += 1
		p.step(1.0 / 120.0, inp, world)
	var sum := 0.0
	var n := 0
	for i in 360:
		inp.steer = 0.3
		inp.throttle = 0.35
		p.step(1.0 / 120.0, inp, world)
		if i >= 240:
			sum += absf(p.speed * p.yaw_rate) / 9.81
			n += 1
	return sum / float(n)


func _init() -> void:
	GameSettings.path = "user://car_setup_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))

	print("== the cars")
	var ids: Array[String] = []
	for c in CarDatabase.selectable_in("open"):
		ids.append(c.id)
	_check(ids == ["ar26", "ar23", "ar10", "ar04", "rc13"], "five open-wheel cars: %s" % str(ids))
	for id in ids:
		var spec := CarDatabase.by_id(id)
		var text := (spec.car_name + spec.nickname + spec.subtitle + spec.blurb + spec.era + spec.short_engine).to_lower()
		for bad in ["ferrari", "mercedes", "red bull", "mclaren", "honda", "renault", "bmw", "pirelli", "fia", "f1", "formula 1", "drs"]:
			_check(not text.contains(bad), "%s text does not contain '%s'" % [id, bad])
		_check(spec.era != "" and spec.nickname != "" and spec.blurb != "", "%s has an era, nickname and blurb" % id)
		var model := CarModel.new(spec)
		root.add_child(model)
		_check(model.number_labels.size() >= 3, "%s model builds with race number decals" % id)
		model.set_number(44)
		_check(model.number_labels[0].text == "44", "%s race number can be changed" % id)
		model.queue_free()
	var v10 := CarDatabase.by_id("ar04")
	var v8 := CarDatabase.by_id("ar10")
	_check(v10.turbo.is_empty() and v8.turbo.is_empty(), "both older cars are naturally aspirated")
	_check(v10.redline > v8.redline and v8.redline > CarDatabase.by_id("ar26").redline, "the V10 revs higher than the V8, which revs higher than the hybrid V6")
	_check(v10.mass < v8.mass and v8.mass < CarDatabase.by_id("ar26").mass, "the older cars are lighter")
	_check(v10.rim_radius < 0.2 and v8.rim_radius < 0.2, "the older cars have 13-inch wheels (taller tyres)")
	_check(v10.audio.primary_harmonics[0][0] == 5 and v8.audio.primary_harmonics[0][0] == 4, "engine note orders: V10 = 5, V8 = 4 per revolution")

	print("== setup")
	var spec := CarDatabase.by_id("ar26")
	var std := CarSetup.for_car(spec).apply(spec)
	_check(is_equal_approx(std.downforce, spec.downforce) and is_equal_approx(std.final_drive, spec.final_drive)
		and is_equal_approx(std.brake_bias, spec.brake_bias) and is_equal_approx(std.aero_front_share, spec.aero_front_share), "the standard setup changes nothing")
	var high := CarSetup.for_car(spec)
	high.front_wing = 4
	high.rear_wing = 4
	var low := CarSetup.for_car(spec)
	low.front_wing = -4
	low.rear_wing = -4
	var hi_spec := high.apply(spec)
	var lo_spec := low.apply(spec)
	_check(hi_spec.downforce > spec.downforce and hi_spec.drag_coeff > spec.drag_coeff, "more wing: more downforce and more drag")
	_check(lo_spec.downforce < spec.downforce and lo_spec.drag_coeff < spec.drag_coeff, "less wing: less downforce and less drag")
	_check(CarDatabase.by_id("ar26").downforce == spec.downforce, "the database car is not modified (the setup works on a copy)")
	var nose := CarSetup.for_car(spec)
	nose.front_wing = 4
	_check(nose.apply(spec).aero_front_share > spec.aero_front_share, "front wing only: more of the downforce on the front axle")
	var tail := CarSetup.for_car(spec)
	tail.rear_wing = 4
	_check(tail.apply(spec).aero_front_share < spec.aero_front_share, "rear wing only: more of the downforce on the rear axle")
	var short := CarSetup.for_car(spec)
	short.gearing = -3
	_check(short.apply(spec).final_drive < spec.final_drive, "negative gearing steps shorten the final drive")
	var wild := CarSetup.new()
	wild.front_wing = 99
	wild.brake_bias = 5
	wild.gearing = -99
	wild.clamp_values()
	_check(wild.front_wing == CarSetup.WING_MAX and wild.brake_bias == CarSetup.BIAS_MIN and wild.gearing == CarSetup.GEAR_MIN, "values are clamped to their ranges")

	print("== setup effects on the road")
	var v_std := _speed_after(spec, 30.0)
	var v_low := _speed_after(lo_spec, 30.0)
	var v_high := _speed_after(hi_spec, 30.0)
	print("  speed after 30 s: low drag %.0f, standard %.0f, high downforce %.0f km/h" % [v_low, v_std, v_high])
	_check(v_low > v_std and v_std > v_high, "low drag is fastest on the straight, high downforce slowest")
	var g_std := _lateral_g(spec, 220.0)
	var g_high := _lateral_g(hi_spec, 220.0)
	var g_low := _lateral_g(lo_spec, 220.0)
	print("  lateral g at 220 km/h: low drag %.2f, standard %.2f, high downforce %.2f" % [g_low, g_std, g_high])
	_check(g_high > g_std and g_std > g_low, "high downforce corners harder at speed")
	var b_std := _brake_distance(spec)
	var front_heavy := CarSetup.for_car(spec)
	front_heavy.brake_bias = CarSetup.BIAS_MAX
	var b_front := _brake_distance(front_heavy.apply(spec))
	var rear_heavy := CarSetup.for_car(spec)
	rear_heavy.brake_bias = CarSetup.BIAS_MIN
	var b_rear := _brake_distance(rear_heavy.apply(spec))
	print("  braking distance from 250 km/h: bias 52 %% = %.0f m, standard %.0f m, bias 72 %% = %.0f m" % [b_rear, b_std, b_front])
	_check(absf(b_front - b_std) > 0.5 and absf(b_rear - b_std) > 0.5, "the brake bias changes the braking distance")
	var s_short := CarSetup.for_car(spec)
	s_short.gearing = -3
	var s_long := CarSetup.for_car(spec)
	s_long.gearing = 3
	var a_short := _speed_after(s_short.apply(spec), 3.0)
	var a_long := _speed_after(s_long.apply(spec), 3.0)
	print("  speed after 3 s: short gears %.0f, long gears %.0f km/h" % [a_short, a_long])
	_check(absf(a_short - a_long) > 1.0, "the gearing changes the acceleration")

	print("== the setup is saved")
	var settings := GameSettings.new()
	settings.car_id = "ar04"
	settings.tune_front_wing = 2
	settings.tune_rear_wing = -1
	settings.tune_bias = 61
	settings.tune_gear = 1
	settings.save()
	var back := GameSettings.load_saved()
	_check(back.tune_front_wing == 2 and back.tune_rear_wing == -1 and back.tune_bias == 61 and back.tune_gear == 1, "wings, bias and gearing are remembered")
	var su := back.setup_for(v10)
	_check(su.front_wing == 2 and su.brake_bias == 61, "the saved bias replaces the car's own")
	back.reset_setup()
	_check(back.setup_for(v10).is_default(v10), "reset gives the standard setup (the car's own brake bias)")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
