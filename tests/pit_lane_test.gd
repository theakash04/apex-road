extends SceneTree
## The pit lane: barrier geometry (pit wall, garages, ramps), the paved surface, and a full pass
## entry -> box -> stop -> exit driven by a simple pilot, with the rules watching.
##   godot --headless --path . --script res://tests/pit_lane_test.gd

var _fails := 0
var _dbg := false


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _spawn(world: CircuitWorld, r: float, lat: float, yaw_off: float, kmh: float) -> VehiclePhysics:
	var phys := VehiclePhysics.new(CarDatabase.by_id("ar26"))
	var smp: Dictionary = world.data.sample(fposmod(world.start_s + r, world.data.length))
	var p2: Vector2 = smp.pos
	var yaw0: float = smp.yaw
	var right := Vector3(cos(yaw0), 0.0, -sin(yaw0))
	phys.reset(Vector3(p2.x, 0.0, p2.y) + right * lat, yaw0 + yaw_off)
	phys.vel = Vector3(-sin(phys.yaw), 0.0, -cos(phys.yaw)) * (kmh / 3.6)
	phys.gear = 4
	return phys


const COAST := {"throttle": 0.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}


## Thrown at a barrier with no input: returns the extreme centre offset reached on that side.
func _throw(world: CircuitWorld, lat: float, yaw_off: float, kmh: float) -> Dictionary:
	var phys := _spawn(world, 100.0, lat, yaw_off, kmh)
	var hits := [0]
	phys.impact.connect(func(_p: Vector3, _w: float, _m: bool) -> void: hits[0] += 1)
	var lo := 99.0
	var hi := -99.0
	for i in 360:
		var proj := phys.step(1.0 / 120.0, COAST, world)
		lo = minf(lo, proj.lat_offset)
		hi = maxf(hi, proj.lat_offset)
	return {"lo": lo, "hi": hi, "hits": hits[0], "damage": phys.damage_total(), "speed": phys.speed * 3.6}


func _target_lat(r: float, box_phase: int) -> float:
	var lane := -12.1
	if r < PitLane.ENTRY_START - 12.0:
		return -4.6 * smoothstep(-285.0, -245.0, r)      # hug the left of the track before the ramp
	var enter := smoothstep(PitLane.ENTRY_START - 12.0, PitLane.ENTRY_END - 30.0, r)
	enter = lerpf(4.0 / 11.5, 1.0, enter)
	var leave := 1.0 - smoothstep(PitLane.EXIT_START - 10.0, PitLane.EXIT_END - 15.0, r)
	var lat := lane * minf(enter, leave)
	if box_phase < 2 and r > 10.0:
		lat = lerpf(lane, -16.1, smoothstep(10.0, 45.0, r))
	return lat


func _init() -> void:
	var world := CircuitWorld.new()
	root.add_child(world)
	await process_frame

	print("== barrier geometry")
	var len := world.data.length
	var lim: Vector2 = world.wall_limits(world.start_s - 500.0, 0.0)
	_check(is_equal_approx(lim.x, -CircuitWorld.WALL_LAT) and is_equal_approx(lim.y, CircuitWorld.WALL_LAT), "far from the pit lane: the normal barriers")
	lim = world.wall_limits(world.start_s + 100.0, -3.0)
	_check(is_equal_approx(lim.x, -PitLane.WALL_IN) and is_equal_approx(lim.y, CircuitWorld.WALL_LAT), "track side of the pit wall: left barrier is the pit wall")
	lim = world.wall_limits(world.start_s + 100.0, -12.0)
	_check(is_equal_approx(lim.x, -PitLane.GARAGE_LAT) and is_equal_approx(lim.y, -PitLane.WALL_OUT), "lane side: held between the pit wall and the garages")
	lim = world.wall_limits(world.start_s - 200.0, -9.0)
	_check(lim.x < -CircuitWorld.WALL_LAT - 0.5 and lim.x > -PitLane.GARAGE_LAT - 0.01, "entry ramp: the left barrier is moved out (%.1f m)" % lim.x)
	_check(world.is_pit_paved(world.start_s + 100.0, -12.0) and not world.is_pit_paved(world.start_s + 100.0, -19.0), "the lane is paved, past the garages is not")
	_check(not world.is_pit_paved(world.start_s - 600.0, -9.0), "no paving outside the pit zone")

	print("== the pit wall and garages stop the car")
	var a := _throw(world, -6.0, 0.3, 200.0)        # track side, nose turned left at the wall
	_check(a.lo > -PitLane.WALL_IN - 0.02 and a.hits > 0 and a.damage > 0.05, "from the track: stopped by the pit wall (%.2f m, damage %.2f)" % [a.lo, a.damage])
	var b := _throw(world, -10.5, -0.3, 80.0)       # lane side, nose turned right at the wall
	_check(b.hi < -PitLane.WALL_OUT + 0.02 and b.hits > 0, "from the lane: stopped by the pit wall (%.2f m)" % b.hi)
	var c := _throw(world, -15.0, 0.3, 80.0)        # lane side, nose turned left at the garages
	_check(c.lo > -PitLane.GARAGE_LAT - 0.02 and c.hits > 0, "from the lane: stopped by the garages (%.2f m)" % c.lo)
	var d := _throw(world, -3.0, -0.2, 200.0)       # right-hand barrier still there
	_check(d.hi < CircuitWorld.WALL_LAT, "right-hand barrier unchanged (%.2f m)" % d.hi)

	print("== a pass through the lane")
	var rules := RaceRules.new()
	rules.configure(RaceRules.Session.RACE, 3)
	rules.set_track(world.start_s, len)
	rules.begin_race(1)
	var timer := LapTimer.new()
	timer.running = true
	var msgs: Array[String] = []
	rules.message.connect(func(t: String, _s: int) -> void: msgs.append(t))
	var phys := _spawn(world, -285.0, -2.0, 0.0, 80.0)
	phys.damage_front = 0.3
	phys.tyres.fit(1)
	var hits := [0]
	phys.impact.connect(func(_p: Vector3, _w: float, _m: bool) -> void: hits[0] += 1)
	var box_phase := 0       # 0 approach, 1 stopped / stop running, 2 stop done
	var max_lane_speed := 0.0
	var max_err := 0.0
	var in_lane_steps := 0
	var off_pave := 0
	var reached_box := false
	var finished_stop := false
	var min_lat := 0.0
	var dt := 1.0 / 120.0
	var stop_clock := 0.0
	var end_r := 0.0
	var proj2: RoadProjection = phys.step(dt, COAST, world)
	var inp := COAST.duplicate()
	for i in 120 * 150:
		var r := PitLane.rel(proj2.s, world.start_s, len)
		var tgt := _target_lat(r, box_phase)
		var track_yaw: float = world.data.sample(proj2.s).yaw
		var yaw_rel := wrapf(phys.yaw - track_yaw, -PI, PI)
		var kmh := absf(phys.speed) * 3.6
		var want_kmh := 110.0
		if PitLane.in_zone(r) or r > PitLane.ENTRY_START - 120.0:
			want_kmh = 74.0
		if r > PitLane.EXIT_END - 20.0:
			want_kmh = 120.0
		if box_phase == 0 and r > 20.0:
			want_kmh = clampf((PitLane.BOX_R - r) * 1.2, 0.0, 74.0)
		if box_phase == 1:
			want_kmh = 0.0
		inp["throttle"] = clampf((want_kmh - kmh) * 0.05, 0.0, 1.0)
		inp["brake"] = clampf((kmh - want_kmh) * 0.08, 0.0, 1.0) if want_kmh < 5.0 or kmh > want_kmh + 4.0 else 0.0
		inp["steer"] = clampf((proj2.lat_offset - tgt) * 0.03 - yaw_rel * 0.8, -1.0, 1.0)
		var proj := phys.step(dt, inp, world)
		proj2 = proj
		rules.update(dt, phys, proj, timer)
		if rules.in_pit_lane:
			in_lane_steps += 1
			max_lane_speed = maxf(max_lane_speed, kmh)
			if not world.is_pit_paved(proj.s, proj.lat_offset):
				off_pave += 1
		min_lat = minf(min_lat, proj.lat_offset)
		if box_phase == 0 and rules.in_pit_box and kmh < 3.0:
			reached_box = true
			box_phase = 1
			stop_clock = 0.0
			var refused := rules.request_pit(phys, 2)
			_check(refused == "", "the pit stop starts in the box (%s)" % refused)
		if box_phase == 1:
			stop_clock += dt
			if not rules.in_pit_stop() and stop_clock > 0.5:
				box_phase = 2
				finished_stop = true
		if r > PitLane.EXIT_END + 40.0:
			end_r = r
			max_err = absf(proj.lat_offset)
			break
	_check(reached_box, "the car reached the box and stopped in it")
	_check(finished_stop and phys.tyres.compound == 2 and phys.damage_total() < 0.001, "tyres changed and the car repaired")
	_check(in_lane_steps > 120 * 20, "spent a good while in the lane (%.0f s)" % (in_lane_steps * dt))
	_check(max_lane_speed < PitLane.SPEED_LIMIT_KMH + PitLane.SPEED_TOLERANCE_KMH, "stayed under the limit (max %.0f km/h)" % max_lane_speed)
	_check(rules.penalty_seconds == 0.0 and rules.warnings_total == 0, "no penalties, no track-limit warnings %s" % str(msgs))
	_check(hits[0] == 0, "touched nothing on the way (%d impacts)" % hits[0])
	_check(off_pave == 0, "the whole lane was paved")
	_check(end_r > PitLane.EXIT_END, "reached the end of the exit road (r = %.0f m)" % end_r)
	_check(max_err < 3.0, "back on the track after the exit road (%.1f m from the centre line)" % max_err)
	_check(not rules.in_pit_lane and rules.pit_lane_visits == 1, "one visit counted, lane left")
	print("RESULT: " + ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails > 0 else 0)
