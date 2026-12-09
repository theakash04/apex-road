extends SceneTree
## Wall collisions for the open-wheel cars: a car thrown at the barrier at different angles must
## never get through it, must lose speed, take damage where it hit, and swing around on a
## corner hit. Run:  godot --headless --path . --script res://tests/collision_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _run(world: CircuitWorld, car_id: String, angle: float, kmh: float, side: float) -> Dictionary:
	var phys := VehiclePhysics.new(CarDatabase.by_id(car_id))
	var s0 := 1200.0
	var smp: Dictionary = world.data.sample(s0)
	var p2: Vector2 = smp.pos
	var yaw0: float = smp.yaw
	var right := Vector3(cos(yaw0), 0.0, -sin(yaw0))
	var start := Vector3(p2.x, 0.0, p2.y) + right * side * 7.6
	phys.reset(start, yaw0 - angle * side)   # nose turned toward the wall on `side`
	var v := kmh / 3.6
	phys.vel = Vector3(-sin(phys.yaw), 0.0, -cos(phys.yaw)) * v
	phys.gear = 4
	var max_pen := -99.0
	var max_yaw_rate := 0.0
	var hits := [0]
	phys.impact.connect(func(_p: Vector3, _w: float, _m: bool) -> void: hits[0] += 1)
	var input := {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}
	for i in 480:
		var proj := phys.step(1.0 / 120.0, input, world)
		max_pen = maxf(max_pen, absf(proj.lat_offset) - CircuitWorld.WALL_LAT)
		max_yaw_rate = maxf(max_yaw_rate, absf(phys.yaw_rate))
	return {"speed": phys.speed * 3.6, "damage": phys.damage_total(), "pen": max_pen, "yaw": max_yaw_rate,
		"front": phys.damage_front, "rear": phys.damage_rear, "hits": hits[0]}


func _init() -> void:
	var world := CircuitWorld.new()
	root.add_child(world)
	await process_frame
	for car_id in ["ar26", "ar23"]:
		print("== %s" % car_id)
		for angle: float in [0.05, 0.2, 0.5, 1.0]:
			for side: float in [-1.0, 1.0]:
				var r := _run(world, car_id, angle, 250.0, side)
				print("  %4.0f deg %s: speed %.0f km/h  damage %.2f (front %.2f rear %.2f)  peak yaw rate %.2f  centre past wall %.2f m  impacts %d" % [
					rad_to_deg(angle), "left " if side < 0.0 else "right", r.speed, r.damage, r.front, r.rear, r.yaw, r.pen, r.hits])
				_check(r.pen < 0.0, "%s %.0f deg %s: car centre stays on the track side of the wall" % [car_id, rad_to_deg(angle), "L" if side < 0.0 else "R"])
				_check(r.hits > 0, "  and the hit raises impact events (sparks)")
				if angle <= 0.05:
					_check(r.damage < 0.2, "  and a glancing touch only scuffs the car")
				if angle >= 0.5:
					_check(r.damage > 0.15, "  and a hard hit does real damage")
		# A gentle slide along the wall costs a bit of speed but not the car.
		var gentle := _run(world, car_id, 0.05, 250.0, 1.0)
		_check(gentle.speed > 100.0, "%s a 3 degree scrape at 250 km/h leaves the car moving" % car_id)
		_check(gentle.damage < 0.6, "%s a 3 degree scrape is not fatal" % car_id)
		var head_on := _run(world, car_id, 1.2, 250.0, 1.0)
		_check(head_on.speed < 60.0, "%s a 70 degree hit at 250 km/h sheds most of the speed" % car_id)
	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
