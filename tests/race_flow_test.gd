extends SceneTree
## A whole race through Main: a 1-lap race driven by the test bot finishes with a chequered flag and the
## results screen; a wrecked car retires (DNF) and the results show it; a practice session ends from the
## pause menu; restarting from the results works.
##   godot --headless --path . --script res://tests/race_flow_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _wait_until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func _init() -> void:
	GameSettings.path = "user://race_flow_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	Engine.max_physics_steps_per_frame = 40

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	print("== a one-lap race, driven by the bot")
	main._settings.session = 0
	main._settings.laps_idx = 0       # 1 lap
	main._settings.car_id = "ar26"
	main._menus._start()
	await _frames(5)
	_check(main._mode == main.Mode.PLAYING and main._rules.session == RaceRules.Session.RACE and main._rules.total_laps == 1,
		"race of 1 lap started from the setup screen")
	_check(main._rules.phase == RaceRules.Phase.GRID, "the race clock waits for the lights")
	# Skip the start procedure: lights out now.
	main._race.reset(true)
	main._physics.launch_hold = false
	main._rules.begin_race(main._physics.tyres.compound)
	main._bot = AutoDriver.new()
	Engine.time_scale = 6.0
	var finished := await _wait_until(func() -> bool: return main._rules.phase == RaceRules.Phase.FINISHED, 9000)
	_check(finished, "the bot finishes the lap and gets the chequered flag (laps=%d, race time %.1f s)" % [main._rules.laps_completed, main._rules.race_time])
	_check(main._rules.laps.size() == 1, "one lap recorded")
	var shown := await _wait_until(func() -> bool: return main._mode == main.Mode.RESULTS, 2400)
	_check(shown and main._menus.is_results_open(), "the results screen opens after the flag")
	_check(main._rules.last_result.status == "FINISHED" and main._rules.last_result.total_time > 60.0, "classified: total time %.1f s" % float(main._rules.last_result.total_time))
	_check(main._settings.races_finished == 1 and main._settings.best_race.has(1), "the race is saved in the records")
	Engine.time_scale = 1.0
	main._bot = null

	print("== restart from the results")
	main._restart_race()
	await _frames(5)
	_check(main._mode == main.Mode.PLAYING and main._rules.phase == RaceRules.Phase.GRID and not main._menus.is_results_open(),
		"RACE AGAIN is back on the grid with the HUD")
	_check(main._rules.laps.is_empty() and is_equal_approx(main._rules.penalty_seconds, 0.0), "the new race starts clean")

	print("== a wrecked car retires")
	main._race.reset(true)
	main._physics.launch_hold = false
	main._rules.begin_race(main._physics.tyres.compound)
	main._physics.speed = 30.0
	main._physics.damage_left = 1.0
	await _frames(10)
	_check(main._rules.phase == RaceRules.Phase.RETIRED, "collapsed suspension retires the car")
	var lowest := 999.0
	var stopped_at := -1.0
	for i in 1500:
		await physics_frame
		lowest = minf(lowest, main._physics.speed)
		if stopped_at < 0.0 and main._physics.speed < 0.5:
			stopped_at = main._physics.pos.z
	print("  retired car: lowest speed %.2f m/s, rolled to z=%.1f, now z=%.1f" % [lowest, stopped_at, main._physics.pos.z])
	_check(lowest > -0.3, "the retired car slows down and never reverses back to the pit")
	_check(stopped_at != -1.0 and absf(main._physics.pos.z - stopped_at) < 1.0, "once stopped it stays where it is")
	_check(main._physics.parking_brake, "the parking brake holds it")
	var shown2 := await _wait_until(func() -> bool: return main._mode == main.Mode.RESULTS, 1200)
	_check(shown2 and main._rules.last_result.status == "DNF", "DNF classification on the results screen")
	_check(main._settings.races_finished == 1, "a DNF is not counted as a finished race")

	print("== practice: no retirement, END SESSION from the pause menu")
	main._settings.session = 1
	main._restart_race()
	await _frames(5)
	main._race.reset(true)
	main._physics.launch_hold = false
	main._rules.begin_race(main._physics.tyres.compound)
	main._physics.damage_left = 1.0
	main._physics.damage_right = 1.0
	await _frames(30)
	_check(main._rules.phase == RaceRules.Phase.RACING, "a wrecked car does not retire in practice")
	print("   (pit stop with the HUD drawing)")
	main._physics.speed = 0.0
	main._physics.vel = Vector3.ZERO
	main._try_pit(0)
	_check(main._rules.in_pit_stop() and main._physics.launch_hold, "pit stop started, the car is held")
	await _frames(60)
	await _wait_until(func() -> bool: return not main._rules.in_pit_stop(), 2400)
	_check(main._physics.tyres.compound == 0 and main._physics.damage_left == 0.0 and not main._physics.launch_hold, "stop finished: soft tyres, repaired, released")
	main._toggle_pause()
	main._on_retire_requested()
	await _frames(20)
	_check(main._mode == main.Mode.RESULTS and main._rules.last_result.status == "SESSION", "END SESSION shows the session summary")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
