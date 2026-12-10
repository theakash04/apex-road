class_name RaceStart
extends Node3D
## Standing-start procedure: five red lights, lights out.
##
##   GRID      Parked on the grid with the engine idling. Rev it with the throttle to warm it up.
##   WARMUP    ENTER / G: the engine auto-revs in blips for a few seconds (pre-start warm-up).
##   LIGHTS    Five red lights come on, one per second (like a motorsport start gantry).
##   HOLD      All five lit. After a random 0.2-3.0 s they go out.
##   GO        Lights out: green on the gantry, the launch clutch is released, you race.
##   RACING    Normal driving.
##
## The car is held on the grid by the launch clutch (`VehiclePhysics.launch_hold`), so a
## jump start cannot happen. Instead your reaction time after the lights go out is shown.
## Engine temperature rises while you rev and cools slowly; a cold engine makes up to 10%
## less power, so warming it up before the start pays off.

signal state_changed(state: int)
signal lights_changed(lit: int)
signal lights_out

enum State { GRID, WARMUP, LIGHTS, HOLD, GO, RACING }

const LIGHT_INTERVAL := 1.0
const HOLD_MIN := 0.2
const HOLD_MAX := 3.0
const WARMUP_TIME := 4.2
const GREEN_TIME := 2.0
const TEMP_START := 0.22

var state: State = State.GRID
var lit: int = 0                  # red lights currently on (0..5)
var green: bool = false
var engine_temp: float = TEMP_START   # 0 cold .. 1 optimal
var reaction_time: float = -1.0
## True when the driver already had the throttle down at lights-out (revs held).
var launch_held: bool = false
var launch_rpm: float = 0.0
var message: String = ""
var enabled: bool = true

var _t: float = 0.0
var _hold_for: float = 1.0
var _rng := RandomNumberGenerator.new()
var _lamp_mat_on: StandardMaterial3D
var _lamp_mat_off: StandardMaterial3D
var _lamp_green: StandardMaterial3D
var _lamps: Array[Array] = []     # per column: [MeshInstance3D, MeshInstance3D]
var _built: bool = false


func _init() -> void:
	name = "RaceStart"
	_rng.randomize()


## Build the gantry across the track at the start line. `slot` provides pos (Vector3) and yaw.
func build(pos: Vector3, yaw: float, half_width: float) -> void:
	var tang := Vector3(-sin(yaw), 0, -cos(yaw))
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	position = pos
	basis = Basis(right, Vector3.UP, -tang)   # local -Z = direction of travel

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.10, 0.12)
	dark.metallic = 0.65
	dark.roughness = 0.42
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.24, 0.26, 0.29)
	steel.metallic = 0.72
	steel.roughness = 0.38

	var span := half_width + 2.8
	for side in [-1.0, 1.0]:
		_add_box(Vector3(0.45, 8.2, 0.45), Vector3(side * span, 4.1, 0), steel)
		_add_box(Vector3(0.22, 8.2, 0.22), Vector3(side * (span + 0.55), 4.1, 0), steel)
	_add_box(Vector3(span * 2.0 + 1.4, 0.85, 0.75), Vector3(0, 7.95, 0), dark)
	_add_box(Vector3(span * 2.0 + 1.4, 0.14, 0.82), Vector3(0, 8.42, 0), steel)
	_add_box(Vector3(span * 2.0 + 1.4, 0.08, 0.82), Vector3(0, 7.50, 0), steel)

	_lamp_mat_on = StandardMaterial3D.new()
	_lamp_mat_on.albedo_color = Color(1, 0.1, 0.06)
	_lamp_mat_on.emission_enabled = true
	_lamp_mat_on.emission = Color(1, 0.08, 0.04)
	_lamp_mat_on.emission_energy_multiplier = 14.0
	_lamp_mat_off = StandardMaterial3D.new()
	_lamp_mat_off.albedo_color = Color(0.16, 0.02, 0.02)
	_lamp_mat_off.roughness = 0.3
	_lamp_green = StandardMaterial3D.new()
	_lamp_green.albedo_color = Color(0.1, 1.0, 0.3)
	_lamp_green.emission_enabled = true
	_lamp_green.emission = Color(0.05, 1.0, 0.25)
	_lamp_green.emission_energy_multiplier = 14.0

	for i in 5:
		var x := (float(i) - 2.0) * 1.6
		_add_box(Vector3(1.1, 1.9, 0.34), Vector3(x, 6.6, 0.55), dark)
		var pair: Array = []
		for row in 2:
			var sm := SphereMesh.new()
			sm.radius = 0.34
			sm.height = 0.68
			sm.radial_segments = 20
			sm.rings = 10
			var mi := MeshInstance3D.new()
			mi.mesh = sm
			mi.material_override = _lamp_mat_off
			mi.position = Vector3(x, 6.2 + 0.78 * row, 0.78)
			add_child(mi)
			pair.append(mi)
		_lamps.append(pair)
	_built = true
	_apply_lamps()


func _add_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


## Back to the grid (R key, first load).
func reset(skip_to_race: bool = false) -> void:
	lit = 0
	green = false
	reaction_time = -1.0
	_t = 0.0
	engine_temp = TEMP_START
	_set_state(State.RACING if skip_to_race else State.GRID)
	_apply_lamps()
	lights_changed.emit(lit)


## Called when the driver asks for the start sequence.
func begin_sequence() -> void:
	if state == State.GRID:
		_t = 0.0
		_set_state(State.WARMUP)


func is_holding() -> bool:
	return state != State.RACING and state != State.GO


## Throttle the auto warm-up adds on top of the driver's input: three rev blips of
## increasing height, like the pre-start revving on a race grid.
func warmup_throttle() -> float:
	if state != State.WARMUP:
		return 0.0
	var u := _t / WARMUP_TIME
	var base := 0.15
	var v := base
	for b: Array in [[0.04, 0.26, 0.55], [0.30, 0.54, 0.78], [0.58, 0.84, 1.0]]:
		if u >= b[0] and u <= b[1]:
			var k: float = (u - b[0]) / (b[1] - b[0])
			v = maxf(v, base + (float(b[2]) - base) * sin(k * PI))
	return clampf(v, 0.0, 1.0)


func update(dt: float, physics: VehiclePhysics, throttle_in: float) -> void:
	# --- engine temperature
	var rpm_norm := clampf((physics.rpm - physics.spec.idle_rpm) / (physics.spec.redline - physics.spec.idle_rpm), 0.0, 1.2)
	var heat := (rpm_norm - 0.12) * 0.2 if state != State.RACING and state != State.GO else (rpm_norm - 0.3) * 0.05
	engine_temp = clampf(engine_temp + (heat - 0.012) * dt, 0.0, 1.0)
	physics.power_scale = lerpf(0.9, 1.0, clampf((engine_temp - 0.2) / 0.6, 0.0, 1.0))

	if not enabled:
		return
	_t += dt
	match state:
		State.WARMUP:
			message = "ENGINE WARM-UP"
			if _t >= WARMUP_TIME:
				_t = 0.0
				lit = 0
				_set_state(State.LIGHTS)
		State.LIGHTS:
			message = "FORMATION COMPLETE"
			var want := mini(5, int(_t / LIGHT_INTERVAL) + 1)
			if want != lit:
				lit = want
				_apply_lamps()
				lights_changed.emit(lit)
			if _t >= 5.0 * LIGHT_INTERVAL:
				_t = 0.0
				_hold_for = _rng.randf_range(HOLD_MIN, HOLD_MAX)
				_set_state(State.HOLD)
		State.HOLD:
			message = "HOLD"
			if _t >= _hold_for:
				_t = 0.0
				lit = 0
				green = true
				reaction_time = -1.0
				launch_held = throttle_in > 0.5
				launch_rpm = physics.rpm
				_apply_lamps()
				lights_changed.emit(lit)
				_set_state(State.GO)
				lights_out.emit()
		State.GO:
			message = "GO GO GO"
			if reaction_time < 0.0 and throttle_in > 0.5:
				reaction_time = _t
			if _t >= GREEN_TIME:
				green = false
				_apply_lamps()
				_set_state(State.RACING)
		State.GRID:
			message = "REV TO WARM THE ENGINE  -  ENTER FOR START LIGHTS"
		_:
			message = ""


func _set_state(s: State) -> void:
	state = s
	_apply_lamps()
	state_changed.emit(int(s))


func _apply_lamps() -> void:
	if not _built:
		return
	for i in 5:
		for mi: MeshInstance3D in _lamps[i]:
			if green:
				mi.material_override = _lamp_green
			elif i < lit:
				mi.material_override = _lamp_mat_on
			else:
				mi.material_override = _lamp_mat_off
