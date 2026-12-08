extends SceneTree
## Race-start procedure: states, light timing, launch-clutch hold, release at lights out.
##   godot --headless --path . --script res://tests/race_start_test.gd

var _fails := 0

func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		_fails += 1


func _init() -> void:
	var spec := CarDatabase.default_car()
	var world := FlatRoad.new()
	var p := VehiclePhysics.new(spec)
	var race := RaceStart.new()
	var dt := 1.0 / 120.0
	var log := {"out_t": -1.0, "lit_times": []}
	var clock: Array[float] = [0.0]
	race.lights_out.connect(func() -> void:
		log.out_t = clock[0]
		p.launch_hold = false)
	race.lights_changed.connect(func(n: int) -> void:
		if n > 0:
			log.lit_times.append(clock[0]))
	race.reset(false)
	p.launch_hold = true
	_check(race.state == RaceStart.State.GRID, "starts on the grid")

	# Rev on the grid: the engine warms up, the car does not move.
	var inp := {"throttle": 1.0, "brake": 0.0, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}
	var temp0 := race.engine_temp
	for i in 120 * 3:
		race.update(dt, p, 1.0)
		p.launch_hold = true
		p.step(dt, inp, world)
		clock[0] += dt
	_check(race.engine_temp > temp0 + 0.15, "revving warms the engine (%.2f -> %.2f)" % [temp0, race.engine_temp])
	_check(absf(p.speed) < 0.5, "held by the launch clutch while revving")
	_check(p.rpm > spec.redline * 0.6, "engine revs high on the grid (%.0f rpm)" % p.rpm)
	_check(p.power_scale > 0.9, "a warm engine makes more power (scale %.3f)" % p.power_scale)

	# Sequence
	inp.throttle = 0.0
	race.begin_sequence()
	_check(race.state == RaceStart.State.WARMUP, "ENTER starts the warm-up")
	var max_auto := 0.0
	var t_seq := 0.0
	var states_seen := {}
	while race.state != RaceStart.State.RACING and t_seq < 30.0:
		race.update(dt, p, inp.throttle)
		max_auto = maxf(max_auto, race.warmup_throttle())
		inp.throttle = maxf(0.0, race.warmup_throttle())
		p.launch_hold = p.launch_hold or race.is_holding()
		p.step(dt, inp, world)
		states_seen[race.state] = true
		clock[0] += dt
		t_seq += dt
	_check(max_auto > 0.9, "warm-up blips the throttle to the top (%.2f)" % max_auto)
	_check(states_seen.has(RaceStart.State.LIGHTS) and states_seen.has(RaceStart.State.HOLD) and states_seen.has(RaceStart.State.GO), "goes through LIGHTS, HOLD and GO")
	var lit: Array = log.lit_times
	_check(lit.size() == 5, "five red lights come on (%d events)" % lit.size())
	if lit.size() == 5:
		var ok := true
		for i in 4:
			if absf((lit[i + 1] - lit[i]) - 1.0) > 0.03:
				ok = false
		_check(ok, "one light per second")
		var hold: float = log.out_t - lit[4]
		_check(hold >= 1.0 + 0.2 - 0.03 and hold <= 1.0 + 3.0 + 0.05, "lights out %.2fs after the fifth light (1 s + 0.2..3.0 s random hold)" % hold)
	_check(not p.launch_hold, "launch clutch released at lights out")
	_check(race.state == RaceStart.State.RACING, "ends in RACING (took %.1fs)" % t_seq)

	# The hold time is random: collect a few samples and check they differ.
	var holds: Array[float] = []
	for k in 6:
		var r2 := RaceStart.new()
		r2.reset(false)
		var tt := 0.0
		var t5 := -1.0
		var tout := -1.0
		var pp := VehiclePhysics.new(spec)
		r2.begin_sequence()
		while r2.state != RaceStart.State.RACING and tt < 30.0:
			r2.update(dt, pp, 0.0)
			tt += dt
			if t5 < 0.0 and r2.lit == 5:
				t5 = tt
			if tout < 0.0 and r2.green:
				tout = tt
		holds.append(tout - t5)
	var distinct := {}
	for h in holds:
		distinct[snappedf(h, 0.05)] = true
	_check(distinct.size() >= 3, "the lights-out delay is random (%s)" % str(holds.map(func(h: float) -> String: return "%.2f" % h)))

	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
