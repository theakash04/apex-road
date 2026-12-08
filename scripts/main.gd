extends Node3D
## Stage 1 entry point: wires the flat test track, one car, the physics, the
## chase camera, input and a minimal HUD together.

const SUN_ELEV := 12.0
const SUN_AZIM := -36.0

var _world: FlatRoad
var _physics: VehiclePhysics
var _car: CarModel
var _cam_ctrl: CameraController
var _camera: Camera3D
var _sun: DirectionalLight3D
var _input: InputManager
var _hud: Hud
var _elapsed: float = 0.0

# Dev helper: `godot --path . -- --shot=/tmp/x.png` drives forward and saves a screenshot.
var _shot_path := ""
var _shot_frames := 0
var _cam_start := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot_path = arg.substr(7)
		elif arg.begins_with("--cam="):
			_cam_start = int(arg.substr(6))

	_setup_environment()

	_world = FlatRoad.new()
	_world.name = "World"
	add_child(_world)

	var spec := CarDatabase.all()[0]
	_physics = VehiclePhysics.new(spec)
	_car = CarModel.new(spec)
	add_child(_car)

	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.near = 0.12
	_camera.far = 3400.0
	_camera.current = true
	add_child(_camera)
	_cam_ctrl = CameraController.new(_camera)
	_cam_ctrl.mode_idx = _cam_start

	_input = InputManager.new()
	_input.name = "Input"
	add_child(_input)
	_input.shift_requested.connect(_on_shift_requested)

	_hud = Hud.new()
	_hud.name = "Hud"
	add_child(_hud)
	_hud.set_car(spec)

	_physics.collision.connect(func(power: float, _metallic: bool) -> void: _cam_ctrl.add_shake(power * 0.18))

	_place_car()


func _setup_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color.hex(0x153b73ff)
	sky_mat.sky_horizon_color = Color.hex(0xf7a768ff)
	sky_mat.ground_horizon_color = Color.hex(0xdca57cff)
	sky_mat.ground_bottom_color = Color.hex(0x4e3c2eff)
	sky_mat.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.14
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color.hex(0xdca57cff)
	env.fog_density = 0.00125
	env.fog_sky_affect = 0.2
	env.glow_enabled = true
	env.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color.hex(0xffbc70ff)
	_sun.light_energy = 2.4
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 140.0
	add_child(_sun)
	# Same direction maths as the original's applyTimePreset (sun sits ahead, slightly left).
	var e := deg_to_rad(SUN_ELEV)
	var a := deg_to_rad(SUN_AZIM)
	var to_sun := Vector3(cos(e) * sin(a), sin(e), -cos(e) * cos(a)).normalized()
	_sun.global_transform = Transform3D(Basis.looking_at(-to_sun, Vector3.UP), Vector3.ZERO)
	sky_mat.sky_energy_multiplier = 1.0


func _place_car() -> void:
	_physics.reset(Vector3(0, 0, 0), 0.0)
	_physics.current_node_idx = 0
	_cam_ctrl.initialized = false


func _on_shift_requested(delta: int) -> void:
	# Like the web version: touching the paddles switches to manual.
	if not _physics.manual_trans:
		_physics.manual_trans = true
		_hud.toast("TRANSMISSION // MANUAL")
	_physics.request_shift(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle_cam"):
		_hud.toast("CAMERA // " + _cam_ctrl.cycle().to_upper())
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
		_place_car()
		_hud.toast("CAR RESET")
	elif event.is_action_pressed("toggle_hud"):
		_hud.toggle_visible()


func _physics_process(delta: float) -> void:
	var inp := _input.sample()
	if _shot_path != "":
		inp.throttle = 1.0
	_physics.step(delta, inp, _world)


func _process(delta: float) -> void:
	_elapsed += delta
	_car.sync_transform(_physics)
	_car.update_visuals(_physics, delta)
	_world.follow(_physics.pos)
	_cam_ctrl.update(delta, _car, _physics, _elapsed)
	_hud.update(_physics)

	# Keep the sun's shadow box centred on the car.
	_sun.global_position = _physics.pos

	if _shot_path != "":
		_shot_frames += 1
		if _shot_frames == 240:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			get_tree().quit()
