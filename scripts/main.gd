extends Node3D
## Entry point: wires the circuit, one car, the physics, the chase camera,
## input, lap timing and a minimal HUD together.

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
var _user_muted := false
var _dmg_shown: float = 0.0
var _spark_mesh: Mesh
var _spark_mat: StandardMaterial3D

enum Mode { MENU, PLAYING, PAUSED }
var _elapsed: float = 0.0
var _last_s: float = 0.0

# Dev helper: `godot --path . -- --shot=/tmp/x.png` drives forward and saves a screenshot.
var _shot_path := ""
var _shot_frames := 0
var _cam_start := 0
var _still := false
var _auto_seq := false
var _shot_at_frame := 240
var _orbit_angle := -1.0
var _orbit_h := 1.5
var _orbit_r := -1.0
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
		elif arg == "--nomenu":
			_use_menu = false
		elif arg == "--grid":
			_skip_start = false
		elif arg == "--still":
			_still = true
		elif arg.begins_with("--at="):
			_start_at = float(arg.substr(5))
		elif arg.begins_with("--car="):
			_car_id = arg.substr(6)
		elif arg.begins_with("--cam="):
			_cam_start = int(arg.substr(6))

	# Dev screenshots and the scripted tests skip the setup screen.
	if not _force_menu and (_shot_path != "" or _start_at >= 0.0 or _auto_seq or not _skip_start):
		_use_menu = false
	_settings = GameSettings.load_saved()
	if _use_menu:
		_time_idx = _settings.time_idx
		if _car_id == "":
			_car_id = _settings.car_id

	_setup_environment()

	_world = CircuitWorld.new()
	_world.name = "World"
	add_child(_world)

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
		_audio.synth.trigger_pop(0.7))
	_race.state_changed.connect(_on_race_state)
	_hud.race = _race

	_lap = LapTimer.new()
	_lap.lap_completed.connect(func(time: float, is_best: bool) -> void:
		_hud.toast("LAP  %s%s" % [LapTimer.fmt(time), "   BEST" if is_best else ""]))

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
		_menus.setup_requested.connect(_enter_menu)
		_menus.mute_requested.connect(_toggle_mute)
		_menus.quit_requested.connect(_quit_game)
		_enter_menu()
		if _force_pause:
			_on_start_pressed()
			_toggle_pause()
			if _shot_path != "":
				# The tree is paused, so _process (which normally takes the shot) does not run.
				get_tree().create_timer(1.2).timeout.connect(func() -> void:
					get_viewport().get_texture().get_image().save_png(_shot_path)
					get_tree().quit())


## Build (or rebuild) everything that belongs to one car: physics, body, engine sound, HUD info.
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

	_physics = VehiclePhysics.new(spec)
	_physics.manual_trans = manual
	_physics.tc_mode = tc
	if _physics.tyres != null:
		_physics.tyres.ambient = TimeOfDay.track_temp(_time_idx)
	_car = CarModel.new(spec)
	add_child(_car)
	_physics.collision.connect(func(power: float, _metallic: bool) -> void: _cam_ctrl.add_shake(power * 0.18))
	_physics.impact.connect(_on_impact)

	_audio = EngineAudio.new(spec)
	_audio.name = "Audio"
	add_child(_audio)
	_audio.synth.cabin_mode = _cam_ctrl.cabin_audio()
	_audio.synth.flame.connect(func(_i: float) -> void: pass)  # stage 4 particles hook in here
	_physics.shift_bang.connect(_audio.synth.trigger_shift_bang)
	_physics.exhaust_pop.connect(_audio.synth.trigger_pop)
	_physics.collision.connect(_audio.synth.trigger_collision)

	_hud.set_car(spec)
	_hud.driver_name = _settings.driver_name if _use_menu else "DRIVER"
	_sync_driver_visibility()
	_apply_mute()
	if _mode == Mode.PLAYING and _shot_path == "" and not _user_muted:
		_audio.start_engine(func() -> void:
			_physics.rpm = minf(spec.redline * 0.44, 2850.0))


## Switch to the next car and put it on the grid.
func _next_car() -> void:
	var cars := CarDatabase.selectable()
	_car_idx = (_car_idx + 1) % cars.size()
	_spawn_car(cars[_car_idx])
	_place_car()
	_hud.toast("CAR // %s" % cars[_car_idx].car_name)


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
	_physics.reset(slot.pos, slot.yaw)
	_input.reset_filter()
	var racing_now := _shot_path != "" and _skip_start or _start_at >= 0.0 or _bot != null
	_race.reset(racing_now)
	_physics.launch_hold = not racing_now
	_physics.current_node_idx = 0
	_lap.reset()
	_dmg_shown = 0.0
	_cam_ctrl.initialized = false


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
		if _physics.tyres == null:
			_hud.toast("THIS CAR HAS FIXED TYRES")
		elif absf(_physics.speed) > 3.0:
			_hud.toast("STOP TO CHANGE TYRES")
		else:
			_physics.tyres.fit((_physics.tyres.compound + 1) % TyreModel.NAMES.size())
			_physics.repair()
			_hud.toast("PIT STOP  //  NEW %s TYRES, CAR REPAIRED" % _physics.tyres.compound_name())
			_dmg_shown = 0.0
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
	_hud.boost_on = inp.boost and not _race.is_holding()
	var proj := _physics.step(delta, inp, _world)
	_last_s = proj.s
	_lap.update(delta, proj.s, _world.start_s, _world.data.length)
	var dmg := _physics.damage_total()
	if dmg > _dmg_shown + 0.1:
		_dmg_shown = dmg
		_hud.toast("DAMAGE  %d%%" % int(round(dmg * 100.0)))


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
	_cam_ctrl.orbit_height = 1.35
	_cam_ctrl.orbit_radius = 6.4
	_cam_ctrl.orbit_speed = 0.28
	_cam_ctrl.view_shift = -1.6
	_cam_ctrl.initialized = false
	_place_car()
	_menus.show_setup()
	_apply_mute()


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
	_hud.toast("DRIVER // %s" % _settings.driver_name)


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
	if _time_idx != _settings.time_idx:
		_apply_time(_settings.time_idx)
	_physics.manual_trans = _settings.manual
	_physics.tc_mode = _settings.tc_mode
	if _physics.tyres != null and _physics.tyres.compound != _settings.compound:
		_physics.tyres.fit(_settings.compound)
	_hud.driver_name = _settings.driver_name
	_apply_quality()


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
	_place_car()
	if _shot_path == "" and _start_at < 0.0:
		_race.begin_sequence()
	_hud.toast("RESTART  //  NEW START")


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
