extends SceneTree
## Race rules: track limits, penalties, damage retirement, stopped car, pit stops, the tyre rule,
## the chequered flag and practice mode.   godot --headless --path . --script res://tests/race_rules_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _proj(s: float, lat: float) -> RoadProjection:
	var p := RoadProjection.new()
	p.s = s
	p.lat_offset = lat
	p.right = Vector3.RIGHT
	return p


func _car() -> VehiclePhysics:
	var p := VehiclePhysics.new(CarDatabase.by_id("ar26"))
	p.reset(Vector3.ZERO, 0.0)
	return p


func _rules(session: RaceRules.Session, laps: int) -> RaceRules:
	var r := RaceRules.new()
	r.configure(session, laps)
	r.set_track(1000.0, 5000.0)
	return r


func _init() -> void:
	var timer := LapTimer.new()
	timer.running = true

	print("== track limits")
	var r := _rules(RaceRules.Session.RACE, 3)
	var msgs: Array[String] = []
	r.message.connect(func(t: String, _s: int) -> void: msgs.append(t))
	r.begin_race(1)
	var car := _car()
	r.update(0.01, car, _proj(0.0, 3.0), timer)
	_check(not r.beyond_line and not timer.lap_invalid, "inside the lines: nothing happens")
	r.update(0.01, car, _proj(0.0, 6.4), timer)
	_check(not r.beyond_line, "half over the line (wheels still partly on it) is allowed")
	r.update(0.01, car, _proj(0.0, 9.0), timer)
	_check(r.beyond_line and timer.lap_invalid and r.warnings == 1, "all four wheels beyond the line: warning 1 and the lap is deleted")
	r.update(0.01, car, _proj(0.0, 9.0), timer)
	_check(r.warnings == 1, "staying out is one warning, not one per step")
	r.update(0.01, car, _proj(0.0, 0.0), timer)
	r.update(0.01, car, _proj(0.0, -9.0), timer)
	_check(r.warnings == 2, "going out on the other side is warning 2")
	r.update(0.01, car, _proj(0.0, 0.0), timer)
	r.update(0.01, car, _proj(0.0, 9.0), timer)
	_check(r.warnings == 0 and is_equal_approx(r.penalty_seconds, 5.0), "the third warning is a 5 s penalty and the count restarts")
	_check(msgs.any(func(m: String) -> bool: return m.contains("PENALTY")), "race control announces the penalty")

	print("== track limits switched off (race)")
	var r_off := _rules(RaceRules.Session.RACE, 3)
	r_off.track_limits_enabled = false
	r_off.begin_race(1)
	var timer_off := LapTimer.new()
	timer_off.running = true
	for _i in 4:
		r_off.update(0.01, car, _proj(0.0, 9.0), timer_off)
		r_off.update(0.01, car, _proj(0.0, 0.0), timer_off)
	_check(not r_off.beyond_line and r_off.warnings == 0 and not timer_off.lap_invalid and r_off.penalty_seconds == 0.0,
		"leaving the track costs nothing: no warning, no deleted lap, no penalty")

	print("== a rotated car is judged wheel by wheel")
	var r2 := _rules(RaceRules.Session.RACE, 3)
	r2.begin_race(1)
	var sideways := _car()
	sideways.yaw = PI * 0.5    # car across the track: its length spans the lateral axis
	_check(not r2.wheels_beyond_line(sideways, _proj(0.0, 7.6)), "a sideways car with one end on the track is not beyond the line")
	_check(r2.wheels_beyond_line(sideways, _proj(0.0, 11.0)), "a sideways car fully outside is")

	print("== damage retires the car")
	var r3 := _rules(RaceRules.Session.RACE, 3)
	var results: Array[Dictionary] = []
	r3.finished.connect(func(res: Dictionary) -> void: results.append(res))
	r3.begin_race(1)
	var c3 := _car()
	c3.damage_front = 1.0
	c3.damage_rear = 0.5
	r3.update(0.01, c3, _proj(0.0, 0.0), timer)
	_check(r3.phase == RaceRules.Phase.RACING, "a destroyed front wing alone does not end the race")
	_check(not r3.damage_critical and c3.damage_total() < 0.4, "...and wing damage alone is not structural (no flag)")
	c3.damage_left = 0.7
	r3.update(0.01, c3, _proj(0.0, 0.0), timer)
	_check(r3.damage_critical and r3.phase == RaceRules.Phase.RACING, "a badly hurt corner shows the black-and-orange flag")
	r3.laps_completed += 1
	r3.update(0.01, c3, _proj(0.0, 0.0), timer)
	_check(r3.phase == RaceRules.Phase.RETIRED and str(r3.retire_reason).begins_with("IGNORED"), "ignoring the flag for a whole lap retires the car")
	r3 = _rules(RaceRules.Session.RACE, 3)
	results.clear()
	r3.finished.connect(func(res: Dictionary) -> void: results.append(res))
	r3.begin_race(1)
	c3.damage_left = 0.98
	c3.damage_right = 0.0
	c3.damage_front = 0.0
	c3.damage_rear = 0.0
	_check(c3.damage_total() < 1.0, "98 % on one corner alone is not yet 100 % damage")
	c3.damage_left = 1.0
	c3.damage_left = 1.0
	r3.update(0.01, c3, _proj(0.0, 0.0), timer)
	_check(r3.phase == RaceRules.Phase.RETIRED and results.size() == 1, "a collapsed corner retires the car")
	_check(results[0].status == "DNF" and str(results[0].reason).begins_with("SUSPENSION"), "the classification says DNF: suspension failure")

	print("== a stopped car retires")
	var r4 := _rules(RaceRules.Session.RACE, 3)
	var got4: Array[Dictionary] = []
	r4.finished.connect(func(res: Dictionary) -> void: got4.append(res))
	r4.begin_race(1)
	var c4 := _car()
	for i in int(RaceRules.STOPPED_WARN / 0.1) + 2:
		r4.update(0.1, c4, _proj(0.0, 0.0), timer)
	_check(r4.phase == RaceRules.Phase.RACING and r4.stopped_for > 9.9, "10 s stopped: only a warning")
	for i in int((RaceRules.STOPPED_RETIRE - RaceRules.STOPPED_WARN) / 0.1) + 2:
		r4.update(0.1, c4, _proj(0.0, 0.0), timer)
	_check(r4.phase == RaceRules.Phase.RETIRED and got4.size() == 1 and got4[0].reason == "STOPPED ON TRACK", "20 s stopped: retired")

	print("== pit stop")
	var r5 := _rules(RaceRules.Session.RACE, 5)
	r5.begin_race(1)
	var c5 := _car()
	c5.damage_left = 0.4
	c5.damage_front = 0.3
	c5.tyres.fit(1)
	var box_s := r5.box_s()
	r5.update(0.01, c5, _proj(box_s - 400.0, 0.0), timer)
	_check(r5.box_ahead > 300.0, "the box is ahead of the car")
	_check(r5.request_pit(c5, 2) != "", "no pit stop outside the box in a race")
	r5.update(0.01, c5, _proj(box_s, -15.5), timer)
	_check(r5.in_pit_box, "in the box")
	_check(r5.request_pit(c5, 2) == "", "a pit stop starts in the box when stopped")
	_check(r5.in_pit_stop() and r5.pit_total > RaceRules.PIT_TYRE_SECONDS + 1.0, "repairs add time to the tyre change (%.1f s)" % r5.pit_total)
	var done: Array[bool] = [false]
	r5.pit_stop_finished.connect(func() -> void: done[0] = true)
	for i in 200:
		r5.update(0.05, c5, _proj(box_s, -15.5), timer)
	_check(done[0] and c5.tyres.compound == 2 and c5.damage_left == 0.0 and c5.damage_front == 0.0, "new hard tyres, car repaired")
	_check(r5.compounds_used.size() == 2 and r5.pit_stops == 1, "two compounds used, one stop")

	print("== penalties are served in the pit box")
	var r9 := _rules(RaceRules.Session.RACE, 5)
	var m9: Array[String] = []
	r9.message.connect(func(t: String, _s: int) -> void: m9.append(t))
	r9.begin_race(1)
	var c9 := _car()
	c9.tyres.fit(1)
	r9.add_penalty(5.0, "TEST")
	r9.add_penalty(5.0, "TEST 2")
	_check(is_equal_approx(r9.penalty_owed, 10.0) and is_equal_approx(r9.penalty_seconds, 10.0), "two 5 s penalties are owed")
	_check(m9.any(func(m: String) -> bool: return m.contains("SERVE IT IN THE PIT BOX")), "race control says to serve them in the pit")
	var box9 := r9.box_s()
	r9.update(0.01, c9, _proj(box9, -15.5), timer)
	_check(r9.request_pit(c9, 2) == "", "a stop starts with penalties owed")
	_check(is_equal_approx(r9.pit_total, RaceRules.PIT_TYRE_SECONDS + 10.0), "the stop is held for the owed seconds first (%.1f s)" % r9.pit_total)
	_check(r9.is_serving_penalty(), "serving first")
	var tyre_before := c9.tyres.compound
	for i in int(9.0 / 0.05):
		r9.update(0.05, c9, _proj(box9, -15.5), timer)
	_check(r9.is_serving_penalty() and c9.tyres.compound == tyre_before and r9.penalty_owed > 0.0, "after 9 s the penalty is still being served and the car is untouched")
	for i in int(5.0 / 0.05):
		r9.update(0.05, c9, _proj(box9, -15.5), timer)
	_check(r9.penalty_owed == 0.0 and r9.penalty_seconds == 0.0 and is_equal_approx(r9.penalty_served, 10.0), "served: nothing is added to the race time")
	_check(m9.any(func(m: String) -> bool: return m.contains("PENALTY SERVED")), "race control confirms it")
	_check(not r9.in_pit_stop() and c9.tyres.compound == 2, "then the tyres were changed and the stop ended")
	_check(r9.penalties.size() == 2 and r9.penalties.all(func(p: Dictionary) -> bool: return p.served), "both penalties are marked served")
	r9.add_penalty(20.0, "NOT SERVABLE", false)
	_check(r9.penalty_owed == 0.0 and is_equal_approx(r9.penalty_seconds, 20.0), "a penalty that cannot be served is added at once")

	print("== pit lane: speed limit, track limits, stopped car")
	var line := 1000.0
	var mid := line + 100.0          # inside the lane, past the entry ramp
	var r8 := _rules(RaceRules.Session.RACE, 3)
	var m8: Array[String] = []
	r8.message.connect(func(t: String, _s: int) -> void: m8.append(t))
	r8.begin_race(1)
	var c8 := _car()
	c8.speed = 70.0 / 3.6
	r8.update(0.01, c8, _proj(mid, -12.0), timer)
	_check(r8.in_pit_lane and r8.pit_lane_visits == 1, "inside the lane")
	_check(not r8.pit_speeding and r8.penalty_seconds == 0.0, "70 km/h is under the limit")
	r8.update(0.01, c8, _proj(mid, -3.0), timer)
	_check(not r8.in_pit_lane, "on the track side of the pit wall is not the lane")
	c8.speed = 130.0 / 3.6
	r8.update(0.01, c8, _proj(mid, -3.0), timer)
	_check(r8.penalty_seconds == 0.0, "no penalty for speed on the track")
	r8.update(0.01, c8, _proj(mid, -12.0), timer)
	_check(r8.pit_speeding and is_equal_approx(r8.penalty_seconds, RaceRules.PIT_SPEEDING_PENALTY), "130 km/h in the lane: +5 s")
	r8.update(0.01, c8, _proj(mid + 3.0, -12.0), timer)
	_check(is_equal_approx(r8.penalty_seconds, RaceRules.PIT_SPEEDING_PENALTY), "only one penalty per visit")
	c8.speed = 0.0
	for i in 250:
		r8.update(0.1, c8, _proj(mid, -12.0), timer)
	_check(r8.phase == RaceRules.Phase.RACING, "stopped in the lane for 25 s: still racing")
	r8.update(0.01, c8, _proj(mid, -16.0), timer)
	_check(not r8.beyond_line and r8.warnings == 0, "the garage side of the lane is not off the track")
	r8.update(0.01, c8, _proj(line + 600.0, -9.0), timer)     # past the exit road: no lane any more
	_check(not r8.in_pit_lane, "past the exit road the lane has ended")
	var rp8 := _rules(RaceRules.Session.PRACTICE, 3)
	rp8.begin_race(1)
	var cp8 := _car()
	cp8.speed = 130.0 / 3.6
	rp8.update(0.01, cp8, _proj(mid, -12.0), timer)
	_check(rp8.penalty_seconds == 0.0, "practice: a warning, no penalty")

	print("== tyre rule and the chequered flag")
	var r6 := _rules(RaceRules.Session.RACE, 3)
	var fin: Array[Dictionary] = []
	r6.finished.connect(func(res: Dictionary) -> void: fin.append(res))
	r6.begin_race(1)
	var c6 := _car()
	r6.race_time = 300.0
	r6.on_lap(95.0, true, c6)
	r6.on_lap(94.0, true, c6)
	_check(r6.phase == RaceRules.Phase.RACING, "two of three laps: still racing")
	r6.on_lap(96.0, false, c6)
	_check(r6.phase == RaceRules.Phase.FINISHED and fin.size() == 1, "the flag falls after the last lap")
	_check(is_equal_approx(r6.penalty_seconds, RaceRules.TYRE_RULE_PENALTY), "one compound only: +20 s")
	_check(is_equal_approx(float(fin[0].best_lap), 94.0), "the best lap ignores the deleted lap")
	_check(is_equal_approx(float(fin[0].total_time), float(fin[0].race_time) + 20.0), "total time = race time + penalties")
	var r7 := _rules(RaceRules.Session.RACE, 1)
	r7.begin_race(1)
	r7.on_lap(95.0, true, c6)
	_check(r7.penalty_seconds == 0.0, "a one-lap race has no tyre rule")

	print("== practice mode")
	var rp := _rules(RaceRules.Session.PRACTICE, 3)
	var finp: Array[Dictionary] = []
	rp.finished.connect(func(res: Dictionary) -> void: finp.append(res))
	rp.begin_race(1)
	var cp := _car()
	cp.damage_left = 1.0
	cp.damage_right = 1.0
	cp.damage_front = 1.0
	rp.update(0.01, cp, _proj(0.0, 0.0), timer)
	for i in 400:
		rp.update(0.1, cp, _proj(0.0, 0.0), timer)
	_check(rp.phase == RaceRules.Phase.RACING, "no retirement in practice, however wrecked or still")
	rp.update(0.01, cp, _proj(0.0, 9.0), timer)
	_check(rp.penalty_seconds == 0.0, "no time penalties in practice")
	rp.on_lap(90.0, true, cp)
	rp.on_lap(91.0, true, cp)
	rp.on_lap(92.0, true, cp)
	_check(rp.phase == RaceRules.Phase.RACING, "practice does not end by itself")
	_check(rp.request_pit(cp, 0) == "", "a practice pit stop works anywhere once stopped")
	rp.end_practice(cp)
	_check(rp.phase == RaceRules.Phase.FINISHED and finp.size() == 1 and finp[0].status == "SESSION", "END SESSION shows the summary")

	print("== lap timer: deleted laps, sectors, delta")
	var t := LapTimer.new()
	var length := 5000.0
	var start := 1000.0
	var best_events: Array[bool] = []
	t.lap_completed.connect(func(_time: float, b: bool) -> void: best_events.append(b))
	# Drive 3 laps at a constant speed; the second one is deleted halfway.
	var speed := 50.0
	var s := start - 12.0
	var lap_no := 0
	var dt := 1.0 / 60.0
	var elapsed := 0.0
	var last_lap_marker := -1
	while t.lap < 4 and elapsed < 700.0:
		s += speed * dt
		elapsed += dt
		t.update(dt, fposmod(s, length), start, length)
		if t.lap == 2 and not t.lap_invalid and t.lap_time > 20.0:
			t.invalidate()
		if t.lap == 3 and last_lap_marker != 3:
			last_lap_marker = 3
			speed = 52.0   # lap 3 is faster, so a delta shows up
	_check(t.lap >= 4 and best_events.size() == 3, "three laps timed")
	_check(best_events[0] and not best_events[1] and best_events[2], "lap 1 is best, deleted lap 2 is not, faster lap 3 is")
	_check(not t.last_valid or t.last > 0.0, "last lap time kept")
	_check(t.best > 0.0 and t.best < 100.5 and t.best > 95.0, "best lap is the 52 m/s lap (%.2f s)" % t.best)
	_check(t.best_sectors[0] > 0.0 and t.best_sectors[1] > 0.0 and t.best_sectors[2] > 0.0, "all three sector bests are recorded")

	print("== records")
	GameSettings.path = "user://race_rules_test.cfg"
	var gs := GameSettings.new()
	var broke := gs.record_result({"status": "FINISHED", "session": 0, "total_laps": 3, "total_time": 300.0, "best_lap": 99.0})
	_check(broke.lap and broke.race and gs.races_finished == 1, "first race sets both records")
	broke = gs.record_result({"status": "FINISHED", "session": 0, "total_laps": 3, "total_time": 310.0, "best_lap": 100.0})
	_check(not broke.lap and not broke.race, "a slower race breaks nothing")
	broke = gs.record_result({"status": "DNF", "session": 0, "total_laps": 3, "total_time": 0.0, "best_lap": 98.0})
	_check(broke.lap and not broke.race and gs.races_finished == 2, "a DNF can set a best lap but not a race record and is not counted")
	var back := GameSettings.load_saved()
	_check(is_equal_approx(back.best_lap, 98.0) and back.best_race.has(3), "records are saved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))

	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
