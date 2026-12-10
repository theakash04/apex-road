extends Node3D
## Entry point: wires the circuit, one car, the physics, the chase camera,
## input, lap timing and a minimal HUD together.

## Set before reloading the scene for another circuit: the new scene opens that menu screen again (0 = the title).
static var _reopen_screen := 0
var _circuit_arg := ""      # --circuit=<id>: dev override of the saved circuit
var _world: CircuitWorld
var _lap: LapTimer
var _audio: EngineAudio
var _physics: VehiclePhysics
var _car: CarModel
var _cam_ctrl: CameraController
var _camera: Camera3D
var _sun: DirectionalLight3D
var _env: Environment
var _street_lights: StreetLights
var _time_idx: int = 0
var _input: InputManager
var _hud: Hud
var _perf: PerfOverlay
var _quality_level := 1
var _quality_applied := -99
var _race: RaceStart
var _rules: RaceRules
var _skid: SkidMarks
var _pit_box: PitBox
var _pit_limiter: bool = false        # holds the car at the pit-lane speed limit (L; on by itself in the lane)
var _was_in_lane: bool = false
var _result_timer := -1.0
var _last_inp: Dictionary = {}
var _car_idx: int = 0
var _car_id := ""
var _skip_start := true
var _settings: GameSettings
var _menus: GameMenus
var _mode: int = Mode.PLAYING
var _use_menu := true
var _force_menu := false   # --menu: show the setup screen even for a --shot
var _bot: AutoDriver
var _bot_dir := ""        # --botshots=<dir>: save screenshots while the bot drives
var _bot_every := 5.0     # --botevery=<seconds of driving between shots>
var _bot_count := 12
var _bot_taken := 0
var _bot_clock := 0.0
var _perf_secs := 0.0      # --perflog=<seconds>: drive with the bot, print frame-time stats, quit
var _perf_times: Array[float] = []
var _quality_arg := -2    # --quality=0..3 overrides the saved choice
var _force_pause := false  # --pause: open the pause menu (with --menu / --shot)
var _screen_arg := ""      # --screen=setup|options|controls|results: open that menu screen (dev screenshots)
var _user_muted := false
var _dmg_shown: float = 0.0
var _spark_mesh: Mesh
var _spark_mat: StandardMaterial3D

enum Mode { MENU, PLAYING, PAUSED, RESULTS }
var _elapsed: float = 0.0
var _last_s: float = 0.0

# Dev helper: `godot --path . -- --shot=/tmp/x.png` drives forward and saves a screenshot.
var _shot_path := ""
var _shot_frames := 0
var _cam_start := 0
var _still := false
var _dev_retired := false   # --retired: shoot the retired-car camera
var _auto_seq := false
var _shot_at_frame := 240
var _orbit_angle := -1.0
var _orbit_h := 1.5
var _orbit_r := -1.0
var _dev_free := false    # --free: free practice with damage and penalties off (dev shots)
var _start_lat := 0.0     # --lat=<metres right of the centre line> for --at (negative = left, the pit lane)
var _start_at := -1.0   # --at=<metres along the lap>: start there instead of on the grid


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot_path = arg.substr(7)
		elif arg.begins_with("--time="):
			_time_idx = int(arg.substr(7))
		elif arg.begins_with("--oa="):
			_orbit_angle = float(arg.substr(5))
		elif arg.begins_with("--oh="):
			_orbit_h = float(arg.substr(5))
		elif arg.begins_with("--or="):
			_orbit_r = float(arg.substr(5))
		elif arg == "--seq":
			_auto_seq = true
			_skip_start = false
		elif arg.begins_with("--frames="):
			_shot_at_frame = int(arg.substr(9))
		elif arg == "--bot":
			_bot = AutoDriver.new()
			_use_menu = false
		elif arg.begins_with("--perflog="):
			_perf_secs = float(arg.substr(10))
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # measure the real frame cost
			if _bot == null:
				_bot = AutoDriver.new()
			_use_menu = false
		elif arg.begins_with("--quality="):
			_quality_arg = int(arg.substr(10))
		elif arg.begins_with("--botshots="):
			_bot_dir = arg.substr(11)
		elif arg.begins_with("--botevery="):
			_bot_every = float(arg.substr(11))
		elif arg.begins_with("--botcount="):
			_bot_count = int(arg.substr(11))
		elif arg == "--menu":
			_force_menu = true
		elif arg == "--pause":
			_force_pause = true
		elif arg.begins_with("--screen="):
			_screen_arg = arg.substr(9)
			_force_menu = true
		elif arg == "--nomenu":
			_use_menu = false
		elif arg == "--grid":
			_skip_start = false
		elif arg == "--still":
			_still = true
		elif arg == "--retired":
			_dev_retired = true
		elif arg.begins_with("--at="):
			_start_at = float(arg.substr(5))
		elif arg == "--free":
			_dev_free = true
		elif arg.begins_with("--circuit="):
			_circuit_arg = arg.substr(10)
		elif arg.begins_with("--lat="):
			_start_lat = float(arg.substr(6))
		elif arg.begins_with("--car="):
			_car_id = arg.substr(6)
		elif arg.begins_with("--cam="):
			_cam_start = int(arg.substr(6))

	# Dev screenshots and the scripted tests skip the setup screen.
	if not _force_menu and (_shot_path != "" or _start_at >= 0.0 or _auto_seq or not _skip_start):
		_use_menu = false
	_settings = GameSettings.load_saved()
	if _circuit_arg != "":
		_settings.switch_circuit(_circuit_arg)
	if _car_id != "":
		_settings.set_car(_car_id)
	if _dev_free:
		_settings.session = 1
		_settings.free_damage = false
		_settings.free_penalties = false
	if _use_menu:
		_time_idx = _settings.time_idx
		if _car_id == "":
			_car_id = _settings.car_id

	_setup_environment()

	_world = CircuitWorld.new(_settings.circuit_id)
	_world.name = "World"
	add_child(_world)

	_skid = SkidMarks.new()
	add_child(_skid)

	_street_lights = StreetLights.new()
	_street_lights.name = "StreetLights"
	add_child(_street_lights)
	_street_lights.build(_world.data)
	_street_lights.set_on(TimeOfDay.has_lamps(_time_idx))

	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.near = 0.12
	_camera.far = 3400.0
	_camera.current = true
	add_child(_camera)
	_cam_ctrl = CameraController.new(_camera)
	_cam_ctrl.mode_idx = _cam_start
	_cam_ctrl.orbit_height = _orbit_h
	_cam_ctrl.orbit_radius = _orbit_r
	if _orbit_angle >= 0.0:
		_cam_ctrl.orbit_angle = _orbit_angle
		_cam_ctrl.orbit_speed = 0.0

	_input = InputManager.new()
	_input.name = "Input"
	add_child(_input)
	_input.shift_requested.connect(_on_shift_requested)

	_perf = PerfOverlay.new()
	_perf.name = "Perf"
	add_child(_perf)
	_perf.visible = _settings.show_fps

	_hud = Hud.new()
	_hud.name = "Hud"
	add_child(_hud)
	_hud.set_track(_world.data, _world.start_s)

	_race = RaceStart.new()
	add_child(_race)
	var line := _world.slot_at(_world.start_s)
	_race.build(line.pos as Vector3, line.yaw as float, _world.ROAD_HALF)
	_race.lights_out.connect(func() -> void:
		_physics.launch_hold = false
		_rules.begin_race(_physics.tyres.compound if _physics.tyres != null else -1)
		_audio.synth.trigger_pop(0.7))
	_race.state_changed.connect(_on_race_state)
	_hud.race = _race

	_lap = LapTimer.new()
	_rules = RaceRules.new()
	_rules.configure(_settings.session as RaceRules.Session, _settings.race_laps())
	_rules.set_track(_world.start_s, _world.data.length)
	_rules.message.connect(func(text: String, sev: int) -> void: _hud.message(text, sev))
	_rules.finished.connect(_on_session_finished)
	_rules.pit_stop_started.connect(func(_s: float) -> void: _physics.launch_hold = true)
	_rules.pit_stop_finished.connect(_on_pit_finished)
	_rules.lap_deleted.connect(func() -> void: _hud.toast("LAP TIME DELETED"))
	_hud.rules = _rules
	_hud.update_lap(_lap)
	_pit_box = PitBox.new()
	_pit_box.name = "PitBox"
	add_child(_pit_box)
	_rules.pit_enabled = not _world.open_road
	if not _world.open_road:
		_pit_box.build(_world, _rules.box_s(), RaceRules.PIT_BOX_LENGTH, RaceRules.PIT_BOX_FROM, RaceRules.PIT_BOX_TO)
	_lap.lap_completed.connect(_on_lap_completed)

	var cars := CarDatabase.selectable()
	if _car_id != "":
		for i in cars.size():
			if cars[i].id == _car_id:
				_car_idx = i
	_spawn_car(cars[_car_idx])

	_place_car()
	_apply_quality()
	if _auto_seq:
		_race.begin_sequence()

	if _use_menu:
		_menus = GameMenus.new(_settings)
		_menus.name = "Menus"
		add_child(_menus)
		_menus.start_requested.connect(_on_start_pressed)
		_menus.setup_changed.connect(_on_setup_changed)
		_menus.resume_requested.connect(_toggle_pause)
		_menus.pause_toggled.connect(_toggle_pause)
		_menus.restart_requested.connect(_restart_race)
		_menus.setup_requested.connect(_enter_setup)
		_menus.mute_requested.connect(_toggle_mute)
		_menus.quit_requested.connect(_quit_game)
		_menus.retire_requested.connect(_on_retire_requested)
		_menus.menu_requested.connect(_enter_menu)
		_menus.screen_changed.connect(_on_screen_changed)
		_menus.circuit_changed.connect(_on_circuit_changed)
		_menus.set_track(_world.data, _world.start_s)
		_enter_menu()
		if _reopen_screen == GameMenus.Screen.SETUP:
			_menus.show_setup()
		_reopen_screen = 0
		match _screen_arg:
			"setup":
				_menus.show_setup()
			"options":
				_menus.show_options()
			"controls":
				_menus.show_controls()
			"circuits":
				_menus.open_circuits(GameMenus.Screen.TITLE)
			"cars":
				_menus.open_cars()
			"tune":
				_menus.open_tune()
			"results", "dnf":
				_debug_results(_screen_arg == "dnf")
		if _force_pause:
			_on_start_pressed()
			_toggle_pause()
			if _shot_path != "":
				# The tree is paused, so _process (which normally takes the shot) does not run.
				get_tree().create_timer(1.2).timeout.connect(func() -> void:
					get_viewport().get_texture().get_image().save_png(_shot_path)
					get_tree().quit())


## Build (or rebuild) everything that belongs to one car: physics, body, engine sound, HUD info.
## The car as the driver set it up in the garage (wings, brake bias, gearing).
func _tuned(spec: CarSpec) -> CarSpec:
	return _settings.setup_for(spec).apply(spec)


func _spawn_car(spec: CarSpec) -> void:
	var manual := false
	var tc := 1
	if _physics != null:
		manual = _physics.manual_trans
		tc = _physics.tc_mode
	if _audio != null:
		remove_child(_audio)
		_audio.queue_free()
	if _car != null:
		remove_child(_car)
		_car.queue_free()

	_physics = VehiclePhysics.new(_tuned(spec))
	_physics.manual_trans = manual
	_physics.tc_mode = tc
	if _physics.tyres != null:
		_physics.tyres.ambient = TimeOfDay.track_temp(_time_idx)
	_car = CarModel.new(spec)
	add_child(_car)
	if _cam_ctrl != null:
		_cam_ctrl.set_car_kind(_car.driver != null)
	if _car.fx != null:
		_car.fx.skid = _skid
	_physics.collision.connect(func(power: float, _metallic: bool) -> void: _cam_ctrl.add_shake(power * 0.18))
	_physics.impact.connect(_on_impact)

	_audio = EngineAudio.new(spec)
	_audio.name = "Audio"
	add_child(_audio)
	_audio.synth.cabin_mode = _cam_ctrl.cabin_audio()
	_audio.synth.flame.connect(_car.flame_burst)
	_physics.flame.connect(_car.flame_burst)
	_physics.shift_bang.connect(_audio.synth.trigger_shift_bang)
	_physics.exhaust_pop.connect(_audio.synth.trigger_pop)
	_physics.collision.connect(_audio.synth.trigger_collision)

	_hud.set_car(spec)
	_hud.driver_name = _settings.driver_name if _use_menu else "DRIVER"
	_hud.driver_number = _settings.driver_number
	_hud.helmet_color = _settings.helmet_color()
	_car.set_helmet_color(_settings.helmet_color())
	_car.set_number(_settings.driver_number)
	_sync_driver_visibility()
	_apply_mute()
	if _mode == Mode.PLAYING and _shot_path == "" and not _user_muted:
		_audio.start_engine(func() -> void:
			_physics.rpm = minf(spec.redline * 0.44, 2850.0))


## Switch to the next car and put it on the grid.
func _next_car() -> void:
	var cars := CarDatabase.selectable()
	var at := 0
	for i in cars.size():
		if cars[i].id == _physics.spec.id:
			at = (i + 1) % cars.size()
	_settings.set_car(cars[at].id)
	_spawn_car(cars[at])
	_place_car()
	_hud.toast("CAR // %s" % cars[at].car_name)


func _setup_environment() -> void:
	_env = Environment.new()
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	add_child(_sun)
	_apply_time(_time_idx)


## Push the chosen graphics preset into the renderer, scenery and street lamps.
func _apply_quality(force: bool = false) -> void:
	var setting := _quality_arg if _quality_arg > -2 else _settings.quality
	if setting == _quality_applied and not force:
		return
	_quality_applied = setting
	_quality_level = GraphicsQuality.resolve(setting)
	var p: Dictionary = GraphicsQuality.PRESETS[_quality_level]
	GraphicsQuality.apply(_quality_level, get_viewport(), _env, _sun, _camera)
	if _world != null:
		_world.set_quality(p)
	if _street_lights != null:
		_street_lights.set_active_lamps(int(p.lamps))
	if _perf != null:
		_perf.quality_name = GraphicsQuality.setting_name(setting) if setting < 0 else GraphicsQuality.level_name(setting)


func _cycle_quality() -> void:
	var cur := GraphicsQuality.resolve(_settings.quality)
	_settings.quality = (cur + 1) % GraphicsQuality.NAMES.size()
	_settings.save()
	_apply_quality()
	var scale3d: float = GraphicsQuality.PRESETS[_quality_level].scale
	_hud.toast("GRAPHICS // %s   (3D at %d%%)" % [GraphicsQuality.level_name(_quality_level), int(scale3d * 100.0)])
	if _menus != null:
		_menus.refresh_graphics()


func _apply_time(idx: int) -> void:
	_time_idx = idx
	TimeOfDay.apply(idx, _env, _sun)
	if _world != null:
		_apply_quality(true)   # the sky/lighting preset resets the shadow and occlusion settings
	if _physics != null and _physics.tyres != null:
		_physics.tyres.ambient = TimeOfDay.track_temp(idx)
	if _street_lights != null:
		_street_lights.set_on(TimeOfDay.has_lamps(idx))


func _sync_driver_visibility() -> void:
	if _car.driver != null:
		_car.driver.visible = not _cam_ctrl.hides_driver()
	_hud.visor = 1.0 if _cam_ctrl.shows_visor() else 0.0
	_hud.set_camera("CAM  %s" % _cam_ctrl.mode_name().to_upper(), _cam_ctrl.tag_color(_physics.spec))


func _place_car() -> void:
	var slot := _world.grid_slot() if _start_at < 0.0 else _world.slot_at(_start_at)
	if _skid != null:
		_skid.clear()
	var at_pos: Vector3 = slot.pos
	if _start_at >= 0.0:
		var yw: float = slot.yaw
		at_pos += Vector3(cos(yw), 0.0, -sin(yw)) * _start_lat
	_physics.reset(at_pos, slot.yaw)
	_input.reset_filter()
	var racing_now := _shot_path != "" and _skip_start or _start_at >= 0.0 or _bot != null
	_race.reset(racing_now)
	_physics.launch_hold = not racing_now
	_physics.current_node_idx = 0
	_lap.reset_records()
	_rules.configure(_settings.session as RaceRules.Session, _settings.race_laps())
	_apply_free_options()
	_rules.reset()
	if racing_now:
		_rules.begin_race(_physics.tyres.compound if _physics.tyres != null else -1)
	_result_timer = -1.0
	_hud.clear_messages()
	_dmg_shown = 0.0
	_cam_ctrl.initialized = false
	if _dev_retired:
		_retire_camera()


func _on_race_state(state: int) -> void:
	match state:
		RaceStart.State.WARMUP:
			_hud.toast("WARM-UP: ENGINE TO TEMPERATURE")
		RaceStart.State.LIGHTS:
			_hud.toast("FIVE LIGHTS")


func _on_shift_requested(delta: int) -> void:
	# Like the web version: touching the paddles switches to manual.
	if not _physics.manual_trans:
		_physics.manual_trans = true
		_hud.toast("TRANSMISSION // MANUAL")
	_physics.request_shift(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle_quality"):
		_cycle_quality()
		return
	if event.is_action_pressed("toggle_fps"):
		_settings.show_fps = not _settings.show_fps
		_perf.visible = _settings.show_fps
		_settings.save()
		return
	if _mode != Mode.PLAYING:
		return
	if event.is_action_pressed("cycle_cam"):
		var cam_name := _cam_ctrl.cycle()
		_sync_driver_visibility()
		_audio.synth.cabin_mode = _cam_ctrl.cabin_audio()
		_hud.toast("CAMERA // " + cam_name.to_upper())
	elif event.is_action_pressed("toggle_trans"):
		_physics.manual_trans = not _physics.manual_trans
		_hud.toast("TRANSMISSION // " + ("MANUAL" if _physics.manual_trans else "AUTOMATIC"))
	elif event.is_action_pressed("cycle_tc"):
		_physics.tc_mode = (_physics.tc_mode + 1) % 3
		_hud.toast("TRACTION CONTROL // " + ["OFF", "SPORT", "ON"][_physics.tc_mode])
	elif event.is_action_pressed("parking_brake"):
		_physics.parking_brake = not _physics.parking_brake
		_hud.toast("PARKING BRAKE // " + ("ENGAGED" if _physics.parking_brake else "RELEASED"))
	elif event.is_action_pressed("reset_car"):
		_restart_race()
	elif event.is_action_pressed("toggle_sound"):
		_toggle_mute()
		_hud.toast("SOUND // " + ("OFF" if _user_muted else "ON"))
	elif event.is_action_pressed("change_car"):
		if absf(_physics.speed) > 3.0:
			_hud.toast("STOP TO CHANGE CAR")
		else:
			_next_car()
	elif event.is_action_pressed("change_tyres"):
		_try_pit(-1)
	elif event.is_action_pressed("pit_limiter"):
		_pit_limiter = not _pit_limiter
		_hud.toast("PIT LIMITER // %s (%d km/h)" % ["ON" if _pit_limiter else "OFF", int(PitLane.SPEED_LIMIT_KMH)])
	elif event.is_action_pressed("pit_soft"):
		_try_pit(0)
	elif event.is_action_pressed("pit_medium"):
		_try_pit(1)
	elif event.is_action_pressed("pit_hard"):
		_try_pit(2)
	elif event.is_action_pressed("start_race"):
		_race.begin_sequence()
	elif event.is_action_pressed("cycle_time"):
		_apply_time((_time_idx + 1) % TimeOfDay.PRESETS.size())
		_hud.toast("TIME // " + TimeOfDay.preset_name(_time_idx).to_upper())
	elif event.is_action_pressed("toggle_hud"):
		_hud.toggle_visible()


func _physics_process(delta: float) -> void:
	if _mode == Mode.MENU:
		return   # the car waits on the grid while the setup screen is up
	var inp := _input.sample(delta, absf(_physics.speed) * 3.6)
	if _bot != null:
		inp = _bot.drive(_physics, _world)
	if _shot_path != "":
		inp.throttle = 0.0 if _still else 1.0
		if _still:
			inp.brake = 0.0
			_physics.parking_brake = true
	_race.update(delta, _physics, inp.throttle)
	if _race.state == RaceStart.State.WARMUP:
		inp.throttle = maxf(inp.throttle, _race.warmup_throttle())
	if _race.is_holding():
		# Held by the launch clutch: you can rev, but not move, brake or steer.
		_physics.launch_hold = true
		inp.brake = 0.0
		inp.steer = 0.0
	if _rules.in_pit_stop():
		# The crew works on a stationary car: hold it, no steering, no revving.
		_physics.launch_hold = true
		inp.brake = 0.0
		inp.steer = 0.0
		inp.throttle = 0.0
	_update_pit_limiter(inp)
	if _rules.phase == RaceRules.Phase.RETIRED or _mode == Mode.RESULTS:
		# Out of the race: no more driving. The car slows to a stop and then stays put with the parking
		# brake on (brake input at a standstill would otherwise engage reverse and drive it backwards).
		inp.throttle = 0.0
		inp.steer = 0.0
		inp.brake = 0.45 if _physics.speed > 1.5 else 0.0
		inp.handbrake = 0.0
		if _physics.speed < 1.5:
			_physics.parking_brake = true
	_hud.boost_on = inp.boost and not _race.is_holding()
	_hud.set_inputs(inp)
	var proj := _physics.step(delta, inp, _world)
	_last_s = proj.s
	_lap.update(delta, proj.s, _world.start_s, _world.data.length)
	_rules.update(delta, _physics, proj, _lap)
	_pit_box.set_active(_rules.in_pit_box and absf(_physics.speed) < 1.0)
	var dmg := _physics.damage_total()
	if dmg > _dmg_shown + 0.1:
		_dmg_shown = dmg
		_hud.toast("DAMAGE  %d%%" % int(round(dmg * 100.0)))
	if _result_timer > 0.0:
		_result_timer -= delta
		if _result_timer <= 0.0:
			_show_results()


## The pit limiter comes on by itself at the pit entry and goes off at the exit; L toggles it.
func _update_pit_limiter(inp: Dictionary) -> void:
	if _rules.in_pit_lane and not _was_in_lane and not _pit_limiter:
		_pit_limiter = true
		_hud.toast("PIT LIMITER // ON (%d km/h)  L TO SWITCH" % int(PitLane.SPEED_LIMIT_KMH))
	elif _was_in_lane and not _rules.in_pit_lane and _pit_limiter and _rules.pit_entry_ahead < 0.0:
		_pit_limiter = false
		_hud.toast("PIT LIMITER // OFF")
	_was_in_lane = _rules.in_pit_lane
	_hud.pit_limiter = _pit_limiter
	if _pit_limiter:
		var limit := (PitLane.SPEED_LIMIT_KMH - 1.5) / 3.6
		inp.throttle = minf(inp.throttle, clampf((limit - _physics.speed) * 0.5, 0.0, 1.0))


func _process(delta: float) -> void:
	_elapsed += delta
	_car.sync_transform(_physics)
	_car.update_visuals(_physics, delta)
	_world.follow(_physics.pos)
	_cam_ctrl.update(delta, _car, _physics, _elapsed)
	_hud.update(_physics)
	_hud.update_lap(_lap)
	_audio.synth.update(_physics, delta)

	# Keep the sun's shadow box centred on the car.
	_sun.global_position = _physics.pos
	_street_lights.update(_last_s)

	if _bot != null and _bot_dir != "":
		_bot_clock += delta
		if _bot_clock >= _bot_every:
			_bot_clock = 0.0
			DirAccess.make_dir_recursive_absolute(_bot_dir)
			get_viewport().get_texture().get_image().save_png("%s/bot_%02d_s%04d.png" % [_bot_dir, _bot_taken, int(_last_s)])
			_bot_taken += 1
			if _bot_taken >= _bot_count:
				get_tree().quit()

	if _perf_secs > 0.0:
		if _elapsed > 3.0:
			_perf_times.append(delta)
		if _elapsed > 3.0 + _perf_secs:
			_print_perf()
			get_tree().quit()

	if _shot_path != "":
		_shot_frames += 1
		if _shot_frames == _shot_at_frame:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			get_tree().quit()


# ---------------------------------------------------------------- menus, pause, quit

## Show the setup screen: the car waits on the grid, the camera orbits it beside the panel.
func _enter_menu() -> void:
	_mode = Mode.MENU
	get_tree().paused = false
	_hud.visible = false
	_apply_settings_to_car()
	_cam_ctrl.mode_idx = CameraController.MODES.find("Orbit")
	_cam_ctrl.initialized = false
	_place_car()
	_menus.show_title()
	_apply_mute()


## Another circuit was chosen on the title or setup screen: rebuild everything for it and come back to that screen.
func _on_circuit_changed() -> void:
	_reopen_screen = _menus.screen
	get_tree().reload_current_scene()


## Straight to the garage (CHANGE SETUP from the pause menu or the results).
func _enter_setup() -> void:
	_enter_menu()
	_menus.show_setup()


## The camera frames the car differently behind each menu screen.
func _on_screen_changed(screen: int) -> void:
	if _mode != Mode.MENU:
		return
	match screen:
		GameMenus.Screen.TITLE, GameMenus.Screen.OPTIONS, GameMenus.Screen.CONTROLS:
			# Hero shot: the car low and to the right of the menu column.
			_cam_ctrl.orbit_height = 0.9
			_cam_ctrl.orbit_radius = 7.4
			_cam_ctrl.orbit_speed = 0.18
			_cam_ctrl.orbit_center = INF
			_cam_ctrl.view_shift = -0.35
		GameMenus.Screen.SETUP:
			# The car in the middle, between the two panels.
			_cam_ctrl.orbit_height = 1.5
			_cam_ctrl.orbit_radius = 9.0
			_cam_ctrl.orbit_speed = 0.3
			_cam_ctrl.orbit_center = INF
			_cam_ctrl.view_shift = 0.0


## START RACE: apply the choices, drop onto the grid and run the whole start procedure.
func _on_start_pressed() -> void:
	_mode = Mode.PLAYING
	_apply_settings_to_car()
	_menus.hide_all()
	_hud.visible = true
	_hud.driver_name = _settings.driver_name
	_cam_ctrl.mode_idx = 0
	_cam_ctrl.orbit_radius = -1.0
	_cam_ctrl.orbit_height = 1.5
	_cam_ctrl.orbit_center = INF
	_cam_ctrl.view_shift = 0.0
	_cam_ctrl.initialized = false
	_place_car()
	_sync_driver_visibility()
	_audio.synth.cabin_mode = false
	_apply_mute()
	if _shot_path == "" and not _user_muted:
		var spec := _physics.spec
		_audio.start_engine(func() -> void:
			_physics.rpm = minf(spec.redline * 0.44, 2850.0))
	_race.begin_sequence()
	if _settings.session == 0:
		_hud.banner("%d LAP RACE" % _settings.race_laps(), UiStyle.INK, 3.5)
	else:
		_hud.banner("FREE PRACTICE", UiStyle.CYAN, 3.0)


## Live preview while choosing: swap the car, tyres and sky behind the panel.
func _on_setup_changed() -> void:
	_apply_settings_to_car()


func _apply_settings_to_car() -> void:
	if _physics.spec.id != _settings.car_id:
		var cars := CarDatabase.selectable()
		for i in cars.size():
			if cars[i].id == _settings.car_id:
				_car_idx = i
				_spawn_car(cars[i])
				_place_car()
	_physics.spec = _tuned(CarDatabase.by_id(_settings.car_id))
	if _time_idx != _settings.time_idx:
		_apply_time(_settings.time_idx)
	_physics.manual_trans = _settings.manual
	_physics.tc_mode = _settings.tc_mode
	if _physics.tyres != null and _physics.tyres.compound != _settings.compound:
		_physics.tyres.fit(_settings.compound)
	_hud.driver_name = _settings.driver_name
	_hud.driver_number = _settings.driver_number
	_hud.helmet_color = _settings.helmet_color()
	_car.set_helmet_color(_settings.helmet_color())
	_rules.configure(_settings.session as RaceRules.Session, _settings.race_laps())
	_apply_free_options()
	if _perf != null:
		_perf.visible = _settings.show_fps
	_apply_quality()


## Damage, penalties and tyre wear can be switched off in free practice (the setup screen).
func _apply_free_options() -> void:
	_physics.damage_enabled = _settings.damage_on()
	_rules.penalties_enabled = _settings.penalties_on()
	_rules.track_limits_enabled = _settings.track_limits_on()
	if _physics.tyres != null:
		_physics.tyres.wear_enabled = _settings.tyre_wear_on()


func _toggle_pause() -> void:
	if _mode == Mode.PLAYING:
		_mode = Mode.PAUSED
		get_tree().paused = true
		_menus.show_pause()
		_apply_mute()
	elif _mode == Mode.PAUSED:
		_mode = Mode.PLAYING
		get_tree().paused = false
		_menus.hide_all()
		_apply_mute()


func _restart_race() -> void:
	if _mode == Mode.PAUSED:
		_toggle_pause()
	elif _mode == Mode.RESULTS:
		_mode = Mode.PLAYING
		_menus.hide_all()
		_hud.visible = true
		_apply_mute()
	_place_car()
	if _shot_path == "" and _start_at < 0.0:
		_race.begin_sequence()
	_hud.toast("NEW START")
	if _settings.session == 0:
		_hud.banner("%d LAP RACE" % _settings.race_laps(), UiStyle.INK, 3.5)


func _toggle_mute() -> void:
	_user_muted = not _user_muted
	_hud.info_extra = "MUTED" if _user_muted else ""
	_apply_mute()


## One place decides whether the engine is audible: only while racing, and not when muted.
func _apply_mute() -> void:
	if _audio == null:
		return
	var silent := _user_muted or _shot_path != "" or _bot != null or (_use_menu and _mode != Mode.PLAYING)
	_audio.synth.set_muted(silent)
	if _menus != null:
		_menus.muted = _user_muted


func _print_perf() -> void:
	var sorted := _perf_times.duplicate()
	sorted.sort()
	var total := 0.0
	for t: float in sorted:
		total += t
	var n := sorted.size()
	if n == 0:
		return
	var worst := sorted.slice(int(n * 0.99))
	var wsum := 0.0
	for t: float in worst:
		wsum += t
	print("PERF frames=%d  avg %.1f fps (%.2f ms)  1%% low %.1f fps  max %.1f ms  res %s" % [
		n, float(n) / total, total / float(n) * 1000.0, 1.0 / maxf(wsum / maxf(worst.size(), 1), 0.0001),
		float(sorted[n - 1]) * 1000.0, str(get_viewport().get_visible_rect().size)])


func _quit_game() -> void:
	get_tree().paused = false
	get_tree().quit()


# ---------------------------------------------------------------- rules, pit stops, results

func _on_lap_completed(time: float, is_best: bool) -> void:
	var valid := _lap.last_valid
	_rules.on_lap(time, valid, _physics, _lap.last_sectors)
	if not valid:
		_hud.message("LAP %d  %s  DELETED" % [_lap.lap - 1, LapTimer.fmt(time)], RaceRules.Severity.WARNING)
	elif is_best:
		_hud.message("LAP %d  %s  FASTEST LAP" % [_lap.lap - 1, LapTimer.fmt(time)], RaceRules.Severity.GOOD)
	else:
		_hud.message("LAP %d  %s" % [_lap.lap - 1, LapTimer.fmt(time)], RaceRules.Severity.INFO)


## Pit stop request: `compound` 0..2, or -1 for the next set.
func _try_pit(compound: int) -> void:
	var refused := _rules.request_pit(_physics, compound)
	if refused != "":
		_hud.toast(refused)
	else:
		_dmg_shown = 0.0


func _on_pit_finished() -> void:
	_physics.launch_hold = _race.is_holding()
	_dmg_shown = 0.0


## Chequered flag, retirement, or the end of a practice session.
func _on_session_finished(result: Dictionary) -> void:
	if result.status == "DNF":
		_hud.banner("RETIRED", Color(1.0, 0.4, 0.35), 4.0, true)
		_result_timer = 4.0
		_retire_camera()
	elif result.status == "FINISHED" and int(result.session) == 0:
		_hud.banner("CHEQUERED FLAG", Color.WHITE, 4.0, true)
		_result_timer = 5.0
	else:
		_result_timer = 0.05


## A retired car stays where it stopped and the camera circles it slowly until the results appear.
func _retire_camera() -> void:
	_cam_ctrl.mode_idx = CameraController.MODES.find("Orbit")
	_cam_ctrl.orbit_height = 2.6
	_cam_ctrl.orbit_radius = 7.5
	_cam_ctrl.orbit_speed = 0.35
	# Stay on the track side of the wreck: a car stopped against a barrier is hidden from the other side.
	var proj: RoadProjection = _world.project_onto_road(_physics.pos.x, _physics.pos.z, _physics.current_node_idx)
	var to_road := -proj.right * signf(proj.lat_offset) if absf(proj.lat_offset) > 0.5 else Vector3.ZERO
	_cam_ctrl.orbit_center = atan2(to_road.x, to_road.z) if to_road != Vector3.ZERO else INF
	_cam_ctrl.view_shift = 0.0
	_cam_ctrl.initialized = false
	_sync_driver_visibility()


func _show_results() -> void:
	if _mode == Mode.RESULTS or _menus == null:
		return
	_mode = Mode.RESULTS
	_result_timer = -1.0
	var broke := _settings.record_result(_rules.last_result)
	_hud.clear_banner()
	_hud.visible = false
	_menus.show_results(_rules.last_result, broke)
	_apply_mute()


## Dev: a made-up classification for `--screen=results` / `--screen=dnf` screenshots.
func _debug_results(dnf: bool) -> void:
	var laps: Array[Dictionary] = []
	for t: float in [96.412, 94.871, 118.2, 93.905, 94.33]:
		laps.append({"time": t, "valid": t < 100.0, "sectors": [t * 0.31, t * 0.4, t * 0.29]})
	var pens: Array[Dictionary] = [{"seconds": 5.0, "reason": "TRACK LIMITS: THIRD WARNING", "lap": 2}]
	var compounds: Array[int] = [1, 2]
	var result := {
		"status": "DNF" if dnf else "FINISHED", "reason": "SUSPENSION FAILURE (LEFT SIDE)", "session": 0, "total_laps": 5,
		"laps_completed": 3 if dnf else 5, "race_time": 497.9, "penalty_seconds": 5.0, "total_time": 502.9,
		"penalties": pens, "laps": laps, "best_lap": 93.905, "pit_stops": 1, "compounds": compounds,
		"warnings": 3, "top_speed": 331.0,
	}
	_menus.show_results(result, {"lap": true, "race": true})


## RETIRE (race) or END SESSION (practice) from the pause menu.
func _on_retire_requested() -> void:
	_toggle_pause()
	if _rules.session == RaceRules.Session.RACE:
		if _rules.is_over():
			return
		_rules.retire("DRIVER RETIRED")
	else:
		_rules.end_practice(_physics)


# ---------------------------------------------------------------- impacts

## Sparks where the carbon meets the barrier: a burst thrown forward along the car's travel.
func _on_impact(at: Vector3, power: float, _metallic: bool) -> void:
	if _spark_mesh == null:
		var qm := BoxMesh.new()
		qm.size = Vector3(0.035, 0.035, 0.16)
		_spark_mesh = qm
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.albedo_color = Color(1.0, 0.72, 0.25)
		_spark_mat.emission_enabled = true
		_spark_mat.emission = Color(1.0, 0.55, 0.12)
		_spark_mat.emission_energy_multiplier = 4.0
	var p := CPUParticles3D.new()
	p.mesh = _spark_mesh
	p.material_override = _spark_mat
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(8.0 + power * 36.0)
	p.lifetime = 0.5 + power * 0.35
	p.direction = (_physics.vel.normalized() * 0.55 + Vector3.UP * 0.85)
	p.spread = 48.0
	p.initial_velocity_min = 2.0 + power * 3.0
	p.initial_velocity_max = 6.0 + power * 12.0
	p.gravity = Vector3(0, -12.0, 0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)
