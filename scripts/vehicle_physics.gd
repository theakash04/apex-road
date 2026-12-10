class_name VehiclePhysics
extends RefCounted
## Direct port of the VehiclePhysics class in car.html.
##
## Not a rigid-body sim: a planar bicycle model (front/rear axle with a
## Pacejka-style lateral tyre curve), a simple engine/gearbox/turbo model and
## hand-rolled collision against the road edges and prop colliders. It is
## stepped at a fixed 120 Hz from Main._physics_process.
##
## Conventions (identical to the web version, which is why the maths ports 1:1):
##   forward = (-sin yaw, 0, -cos yaw)      right = (cos yaw, 0, -sin yaw)
##   positive steer / yaw rate = turning LEFT (counter-clockwise from above)

# --- Events (audio / particles / camera subscribe to these in later stages) ---
signal shift_bang(throttle: float, rpm_norm: float)
signal exhaust_pop(intensity: float)
signal flame(intensity: float)
signal collision(power: float, metallic: bool)
## World-space impact point, for sparks.
signal impact(position: Vector3, power: float, metallic: bool)

var spec: CarSpec

# Driver aids / toggles
var manual_trans: bool = false
## 0 = OFF, 1 = SPORT, 2 = ON
var tc_mode: int = 1
var parking_brake: bool = false
## Global power/drag multiplier (the "speed preset" buttons in the menu).
var speed_mult: float = 1.0

# Kinematic state
var pos: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var yaw_rate: float = 0.0

var speed: float = 0.0        # signed m/s along the nose
var wheel_speed: float = 0.0  # m/s, includes wheelspin (driven / rear wheels)
var wheel_speed_front: float = 0.0  # m/s, drops toward 0 when the fronts lock under braking
var lat_speed: float = 0.0    # m/s along the right axis
var steer_angle: float = 0.0
var steer_input_smooth: float = 0.0
var throttle: float = 0.0
var brake: float = 0.0
var handbrake: float = 0.0

# Drivetrain
var gear: int = 1  # -1 = reverse, 0 = neutral, 1..n
var rpm: float = 0.0
var boost_psi: float = 0.0
var boost_norm: float = 0.0
var shift_timer: float = 0.0
var is_shifting: bool = false
var pending_gear: int = 1
var limiter_timer: float = 0.0
var limiter_cut: bool = false

# Visual / telemetry state
## Front-wheel lock available at the current speed (radians); a driver aid can scale its steering by it.
var steer_lock: float = 0.5
var pitch: float = 0.0
var roll: float = 0.0
var heave: float = 0.0
var impact_heave: float = 0.0
var g_lat: float = 0.0
var g_long: float = 0.0
var tire_slip: float = 0.0
var drift_angle_deg: float = 0.0
var brake_temp: float = 0.0

var current_node_idx: int = 0
var distance_meters: float = 0.0
var peak_kmh: float = 0.0
var off_road: bool = false
var on_shoulder: bool = false
var road_normal: Vector3 = Vector3.UP
## 0..1, how far the active aero is in low-drag X mode (open-wheel cars only).
var aero_x: float = 0.0
## Engine output scale (a cold engine makes less power; see RaceStart). 1.0 = full power.
var power_scale: float = 1.0
## Launch clutch: the car cannot move but the engine can rev (grid start procedure).
var launch_hold: bool = false
## Free practice can switch crash damage off.
var damage_enabled: bool = true
## Tyre temperature, wear and compound (null for cars without the tyre model).
var tyres: TyreModel
## Front lock-up under braking, 0..1.
var lock_front: float = 0.0
## Crash damage per area, 0..1 (open-wheel cars only). Front/rear wings, left/right corners.
var damage_front: float = 0.0
var damage_rear: float = 0.0
var damage_left: float = 0.0
var damage_right: float = 0.0
## True while the car is in contact with a wall (for scrape sounds and sparks).
var wall_contact: bool = false
var _scrape_t: float = 0.0
var _hit_cd: float = 0.0


## Extra yaw damping on top of the tyres' own, for the open-wheel dynamic model.
const OPEN_YAW_DAMP := 0.35
const OPEN_LOCK_SLIP := 0.105
## Mechanical grip of the open-wheel tyres relative to the car spec (the specs were tuned for the old model).
const OPEN_GRIP_SCALE_F := 1.42
const OPEN_GRIP_SCALE_R := 1.6


func _init(p_spec: CarSpec) -> void:
	spec = p_spec
	_make_tyres()
	reset(Vector3.ZERO, 0.0)


## Overall damage, 0 (pristine) .. 1 (destroyed: the car cannot continue and retires).
## The wings are not structural (a car runs without them, just slower), the two sides carry the
## suspension: losing a corner is what ends a race. 1.0 is a destroyed corner or a car that has lost
## both wings and a good part of both sides.
func damage_total() -> float:
	var side_worst := maxf(damage_left, damage_right)
	var side_best := minf(damage_left, damage_right)
	var wings := (damage_front + damage_rear) * 0.5
	return clampf(side_worst * 0.86 + side_best * 0.2 + wings * 0.22, 0.0, 1.0)


func repair() -> void:
	damage_front = 0.0
	damage_rear = 0.0
	damage_left = 0.0
	damage_right = 0.0


func _make_tyres() -> void:
	if spec.tyre_model:
		var keep := tyres.compound if tyres != null else 1
		tyres = TyreModel.new()
		tyres.fit(keep)
	else:
		tyres = null


func set_car(p_spec: CarSpec) -> void:
	spec = p_spec
	_make_tyres()
	rpm = spec.idle_rpm
	boost_psi = 0.0
	boost_norm = 0.0
	gear = 1
	shift_timer = 0.0
	brake_temp = 0.0


func reset(p_pos: Vector3, p_yaw: float) -> void:
	parking_brake = false
	pos = p_pos
	vel = Vector3.ZERO
	yaw = p_yaw
	yaw_rate = 0.0

	speed = 0.0
	wheel_speed = 0.0
	lat_speed = 0.0
	steer_angle = 0.0
	steer_input_smooth = 0.0
	throttle = 0.0
	brake = 0.0
	handbrake = 0.0

	gear = 1
	rpm = spec.idle_rpm
	boost_psi = 0.0
	boost_norm = 0.0
	shift_timer = 0.0
	is_shifting = false
	pending_gear = 1
	limiter_timer = 0.0
	limiter_cut = false

	pitch = 0.0
	roll = 0.0
	heave = 0.0
	impact_heave = 0.0
	g_lat = 0.0
	g_long = 0.0
	tire_slip = 0.0
	drift_angle_deg = 0.0
	brake_temp = 0.0
	aero_x = 0.0
	launch_hold = false
	lock_front = 0.0
	wheel_speed_front = 0.0
	repair()
	wall_contact = false
	if tyres != null:
		tyres.fit(tyres.compound)

	current_node_idx = 0
	distance_meters = 0.0
	peak_kmh = 0.0
	off_road = false
	on_shoulder = false
	road_normal = Vector3.UP


func sample_torque_normalized(p_rpm: float) -> float:
	var curve: Array = spec.torque_curve
	if p_rpm <= curve[0][0]:
		return curve[0][1]
	for i in range(curve.size() - 1):
		var r0: float = curve[i][0]
		var t0: float = curve[i][1]
		var r1: float = curve[i + 1][0]
		var t1: float = curve[i + 1][1]
		if p_rpm <= r1:
			return lerpf(t0, t1, (p_rpm - r0) / (r1 - r0))
	return curve[curve.size() - 1][1] * 0.85


func request_shift(delta: int) -> void:
	if is_shifting:
		return
	var max_g: int = spec.gears.size()
	var next_g: int = clampi(gear + delta, -1, max_g)
	if next_g == gear:
		return
	if next_g == -1 and speed > 4.0:
		return

	pending_gear = next_g
	is_shifting = true
	var shift_scale := 1.0
	if delta < 0 or gear <= 2:
		shift_scale = 0.45
	shift_timer = spec.shift_time * shift_scale

	var rpm_norm := clampf((rpm - spec.idle_rpm) / (spec.redline - spec.idle_rpm), 0.0, 1.0)
	if delta > 0 and next_g > 1:
		shift_bang.emit(throttle, rpm_norm)
		if rpm_norm > 0.68 and throttle > 0.45:
			flame.emit(0.95)
	elif delta < 0 and next_g >= 1:
		rpm = minf(spec.redline * 0.96, rpm + 1450.0)
		exhaust_pop.emit(0.55)


## Advance the simulation by `dt` seconds.
## `input` keys: throttle, brake, steer, handbrake (floats), neutral_rev, boost (bool).
## `world` must provide: ROAD_HALF, project_onto_road(x, z, idx), get_nearby_colliders(idx).
func step(dt: float, input: Dictionary, world) -> RoadProjection:
	var proj: RoadProjection = world.project_onto_road(pos.x, pos.z, current_node_idx)
	current_node_idx = proj.node_idx

	road_normal = road_normal.lerp(proj.up, clampf(dt * 12.0, 0.0, 1.0)).normalized()

	var fwd_x := -sin(yaw)
	var fwd_z := -cos(yaw)
	var right_x := cos(yaw)
	var right_z := -sin(yaw)

	var v_long := vel.x * fwd_x + vel.z * fwd_z
	var v_lat := vel.x * right_x + vel.z * right_z
	var abs_speed := Vector2(v_long, v_lat).length()

	var throttle_in: float = input.throttle
	var brake_in: float = input.brake
	var steer_in: float = input.steer
	var handbrake_in: float = input.handbrake
	var neutral_rev: bool = input.neutral_rev

	# (The "Zen Cruise" autopilot needs the road's node list; it returns in stage 2.)

	throttle = lerpf(throttle, throttle_in, clampf(dt * 18.0, 0.0, 1.0))
	brake = lerpf(brake, brake_in, clampf(dt * 20.0, 0.0, 1.0))
	handbrake = handbrake_in

	# ================= SPEED-SENSITIVE STEERING =================
	# Snappy at low speed, silky at 250 km/h; open-wheelers respond directly without double-lag.
	var high_speed_norm := clampf((abs_speed - 15.0) / 60.0, 0.0, 1.0)
	var turn_in_rate: float
	if spec.open_wheel:
		turn_in_rate = lerpf(19.0, 10.5, high_speed_norm) if absf(steer_in) > 0.05 else lerpf(24.0, 16.0, high_speed_norm)
	elif absf(steer_in) > 0.05:
		turn_in_rate = lerpf(11.5, 4.4, high_speed_norm)
	else:
		turn_in_rate = lerpf(15.0, 10.5, high_speed_norm)
	steer_input_smooth = lerpf(steer_input_smooth, steer_in, clampf(dt * turn_in_rate, 0.0, 1.0))

	# 0 km/h -> ~27-29 deg; open-wheelers stay crisp at medium speed and planted at 250+ km/h.
	var max_steer: float
	if spec.open_wheel:
		# Lock that just reaches the tyres' peak slip angle: the slip needed (OPEN_LOCK_SLIP) plus the
		# kinematic angle for a ~4.5 g turn at this speed. More than that only makes the nose push.
		var g_est := 2.8 + 0.04 * abs_speed
		max_steer = clampf(OPEN_LOCK_SLIP + spec.wheelbase * g_est * 9.81 / maxf(abs_speed * abs_speed, 36.0), 0.05, 0.42)
	else:
		max_steer = clampf(0.51 / (1.0 + pow(abs_speed / 20.5, 1.48)), 0.044, 0.51)

	steer_lock = max_steer
	# Counter-steer stability assist in SPORT / ON.
	var slip_angle_body := 0.0
	if abs_speed > 8.0:
		slip_angle_body = atan2(v_lat, absf(v_long) + 0.1)
	var counter_assist_gain := 0.0
	if tc_mode == 2:
		counter_assist_gain = 0.52 if spec.open_wheel else 0.42
	elif tc_mode == 1:
		counter_assist_gain = 0.30 if spec.open_wheel else 0.24
	var counter_steer := clampf(slip_angle_body * counter_assist_gain * (-1.0 if spec.open_wheel else 1.0), -0.18, 0.18)

	# A knocked corner drags the car toward the damaged side.
	var pull := (damage_left - damage_right) * 0.05 * clampf(abs_speed / 30.0, 0.0, 1.0)
	steer_angle = clampf(steer_input_smooth * max_steer + counter_steer + pull, -0.54, 0.54)

	# ================= GEARBOX & SHIFTING =================
	if is_shifting:
		shift_timer -= dt
		if shift_timer <= 0.0:
			is_shifting = false
			gear = pending_gear
	elif not manual_trans and not neutral_rev:
		if gear == -1 and throttle > 0.1:
			gear = 1
		elif gear >= 1 and brake > 0.1 and v_long <= 0.45 and throttle < 0.05:
			gear = -1
		elif gear == 0 and throttle > 0.1:
			gear = 1
		elif gear >= 1:
			var up_rpm: float = spec.redline * lerpf(0.72, 0.94, throttle)
			var down_frac: float
			if brake > 0.15:
				down_frac = 0.46
			else:
				down_frac = lerpf(0.22, 0.44, throttle)
			var down_rpm: float = spec.idle_rpm + (spec.redline - spec.idle_rpm) * down_frac
			var coupled_wheel_rpm: float = absf(v_long) / spec.wheel_radius * (60.0 / TAU) * float(spec.gears[gear - 1]) * spec.final_drive
			if rpm > up_rpm and gear < spec.gears.size() and absf(v_long) > 7.5 and coupled_wheel_rpm > up_rpm * 0.9:
				request_shift(1)
			elif rpm < down_rpm and gear > 1:
				request_shift(-1)

	var eff_throttle := throttle
	var eff_brake := brake
	if gear == -1 and not manual_trans and brake > 0.1 and throttle < 0.05:
		eff_throttle = brake * 0.7
		eff_brake = 0.0

	# ================= ENGINE RPM, TURBO & REV LIMITER =================
	var active_gear := 0 if neutral_rev else gear
	var gear_ratio := 0.0
	if active_gear == -1:
		gear_ratio = -3.4
	elif active_gear > 0:
		gear_ratio = spec.gears[active_gear - 1]
	var total_ratio := absf(gear_ratio) * spec.final_drive

	if not spec.turbo.is_empty():
		var rpm_flow := clampf((rpm - 2100.0) / (spec.redline * 0.52), 0.0, 1.15)
		var target_boost := clampf(eff_throttle * rpm_flow * (0.2 if limiter_cut else 1.0), 0.0, 1.0)
		var rate: float = spec.turbo.spool_rate if target_boost > boost_norm else 4.2
		boost_norm = lerpf(boost_norm, target_boost, clampf(dt * rate, 0.0, 1.0))
		boost_psi = boost_norm * spec.turbo.max_psi
	else:
		boost_norm = 0.0
		boost_psi = 0.0

	if rpm >= spec.redline and (gear <= 1 or (gear == spec.gears.size() and rpm >= spec.max_rpm * 0.985)):
		limiter_timer += dt * spec.limiter_hz
		limiter_cut = int(floorf(limiter_timer)) % 2 == 0
	else:
		limiter_cut = false
		limiter_timer = 0.0

	var base_torque: float = spec.peak_torque * sample_torque_normalized(rpm) * power_scale
	var turbo_mult := 1.0
	if not spec.turbo.is_empty():
		turbo_mult = 1.0 + boost_norm * spec.turbo.boost_torque_mult
	var engine_brake_torque: float = -spec.peak_torque * 0.2 * clampf((rpm - spec.idle_rpm) / spec.redline, 0.0, 1.0)
	var combustion_torque: float
	if limiter_cut or is_shifting:
		combustion_torque = engine_brake_torque * 0.6
	else:
		combustion_torque = base_torque * turbo_mult * eff_throttle + engine_brake_torque * (1.0 - eff_throttle)

	var wheel_rpm := absf(v_long / spec.wheel_radius) * (60.0 / TAU) * total_ratio
	var clutch_slip := (
		active_gear == 0
		or is_shifting
		or (absf(v_long) < 7.5 and eff_throttle > 0.25)
		or (handbrake > 0.5 and spec.drive_type == "RWD")
	)

	if active_gear == 0 or is_shifting:
		var free_accel: float = (combustion_torque * 14.5 - (rpm - spec.idle_rpm) * 0.85) / spec.flywheel_inertia
		rpm += free_accel * dt
	elif clutch_slip:
		var target_rpm := maxf(wheel_rpm, spec.idle_rpm + eff_throttle * (spec.redline * 0.62))
		rpm = lerpf(rpm, target_rpm, clampf(dt * 11.0, 0.0, 1.0))
		if eff_throttle > 0.5 and rpm < spec.redline:
			rpm += (combustion_torque * 5.2 / spec.flywheel_inertia) * dt
	else:
		var coupled_rpm := maxf(spec.idle_rpm * 0.92, wheel_rpm)
		rpm = lerpf(rpm, coupled_rpm, clampf(dt * 28.0, 0.0, 1.0))
	rpm = clampf(rpm, spec.idle_rpm * 0.86, spec.max_rpm)

	# ================= SURFACE & AERO BALANCE =================
	var abs_lat := absf(proj.lat_offset)
	on_shoulder = abs_lat > world.ROAD_HALF - 0.4 and abs_lat <= world.ROAD_HALF + 2.4
	off_road = abs_lat > world.ROAD_HALF + 2.4
	if off_road and world.has_method("is_pit_paved") and world.is_pit_paved(proj.s, proj.lat_offset):
		on_shoulder = false      # the pit lane is tarmac, not run-off
		off_road = false

	var surface_grip := 1.0
	if off_road:
		surface_grip = 0.64
	elif on_shoulder:
		surface_grip = 0.88

	# Downforce is split 38% front / 62% rear.
	# Tyre grip: compound x temperature x wear (1.0 for cars without the tyre model).
	var gf: float = spec.grip_front
	var gr: float = spec.grip_rear
	if tyres != null:
		gf *= tyres.grip_front()
		gr *= tyres.grip_rear()
	if spec.open_wheel:
		gf *= OPEN_GRIP_SCALE_F
		gr *= OPEN_GRIP_SCALE_R

	# Active aero (2026-style rules): X mode on a flat-out straight, Z mode everywhere else.
	var want_x := 0.0
	if spec.active_aero and eff_throttle > 0.85 and eff_brake < 0.05 and absf(steer_in) < 0.12 \
			and absf(g_lat) < 0.45 and abs_speed > 42.0 and gear >= 3:
		want_x = 1.0
	elif spec.flap and input.boost and eff_throttle > 0.85 and eff_brake < 0.05 and absf(steer_in) < 0.25 \
			and abs_speed > 40.0 and gear >= 3:
		want_x = 1.0   # Flap: the driver opens the flap on a straight
	aero_x = lerpf(aero_x, want_x, clampf(dt * (7.0 if want_x > aero_x else 12.0), 0.0, 1.0))
	var downforce_n: float = spec.downforce * (1.0 - spec.x_mode_downforce * aero_x) * 0.5 * 1.225 * abs_speed * abs_speed * 2.25
	downforce_n *= 1.0 - 0.4 * damage_front - 0.2 * damage_rear   # broken wings = less downforce
	var static_n: float = spec.mass * 9.81

	var weight_shift_long := clampf(g_long * 0.13, -0.2, 0.2)
	var front_static_frac := clampf(spec.front_weight - weight_shift_long, 0.3, 0.66)
	var front_normal_n := static_n * front_static_frac + downforce_n * spec.aero_front_share
	var rear_normal_n := static_n * (1.0 - front_static_frac) + downforce_n * (1.0 - spec.aero_front_share)
	var total_normal_n := front_normal_n + rear_normal_n

	# Longitudinal drive force
	var drive_force := 0.0
	if active_gear != 0 and not is_shifting:
		var wheel_torque: float = combustion_torque * gear_ratio * spec.final_drive * 0.89 * speed_mult
		drive_force = wheel_torque / spec.wheel_radius
		if input.boost and eff_throttle > 0.1:
			drive_force *= spec.boost_mult
			if spec.boost_mult > 1.0 and randf() < 0.35:
				flame.emit(0.85)

	if damage_enabled:
		# A hurt car is slower: broken floor and wings, a bent corner dragging, a damaged power unit.
		drive_force *= 1.0 - 0.45 * smoothstep(0.45, 1.0, damage_total())

	# Traction control (OFF / SPORT / ON)
	var drive_grip_limit: float
	if spec.drive_type == "AWD":
		drive_grip_limit = total_normal_n * gr * surface_grip
	else:
		drive_grip_limit = rear_normal_n * gr * surface_grip
	if spec.open_wheel and tc_mode > 0:
		# The driver aid leaves the rear tyres some grip for cornering: the more lateral g the car is
		# carrying, the less drive force it lets through (the friction circle), so exiting a corner on
		# full throttle does not snap the tail round.
		# The rear axle carries (lf/L) of the cornering force; whatever grip that leaves is all the drive can use.
		var rear_lat_n: float = absf(g_lat) * 9.81 * spec.mass * (0.5 + 0.48 - spec.front_weight)
		var rear_cap_n := maxf(rear_normal_n * gr * surface_grip, 1.0)
		var rear_lat_util := clampf(rear_lat_n / rear_cap_n * 1.15, 0.0, 0.97)
		drive_grip_limit *= sqrt(1.0 - rear_lat_util * rear_lat_util) * (1.0 - 0.1 * rear_lat_util)
	if spec.open_wheel and tc_mode > 0 and drive_force < 0.0:
		# Engine-braking map / slipper clutch: lifting off must not lock the driven rear axle and swing the tail.
		drive_force = maxf(drive_force, -0.25 * drive_grip_limit)
	var wheel_spin_slip := 0.0
	if absf(drive_force) > drive_grip_limit:
		var excess := (absf(drive_force) - drive_grip_limit) / drive_grip_limit
		if tc_mode == 2:
			drive_force = signf(drive_force) * drive_grip_limit * 0.98
		elif tc_mode == 1:
			if spec.open_wheel:
				# SPORT: the aid still cuts the power to the grip limit, just a touch more loosely than ON.
				drive_force = signf(drive_force) * drive_grip_limit * 1.03
				wheel_spin_slip = excess * 0.12
			else:
				drive_force = signf(drive_force) * drive_grip_limit * (1.0 + minf(excess, 0.25) * 0.32)
				wheel_spin_slip = excess * 0.42
		else:
			drive_force = signf(drive_force) * drive_grip_limit * 0.95
			wheel_spin_slip = excess * 0.92

	# Braking & rotor heat
	var brake_sign := -signf(v_long) if absf(v_long) > 0.2 else 0.0
	var brake_force_n: float = eff_brake * spec.brake_force * brake_sign

	# Braking is limited by what the tyres can hold. Over the limit the front wheels lock up and
	# the car brakes worse. With the driver aid on (TC SPORT or ON) a brake assist, like ABS,
	# keeps the brakes right at the limit; when turning in under braking it eases longitudinal
	# demand slightly so the front tyres keep crisp corner-entry bite. With TC OFF you modulate it yourself.
	var lock_f := 0.0
	# Brake-by-wire: with the driver aid on, the bias slides forward while the car is steering, so the rear
	# axle keeps its grip for cornering instead of snapping the tail round under trail braking.
	var brake_bias: float = spec.brake_bias
	if spec.open_wheel and tc_mode > 0:
		brake_bias = lerpf(brake_bias, 0.86, clampf(maxf(absf(steer_in) * 1.6, absf(g_lat) * 0.5), 0.0, 1.0))
	if tyres != null and brake_force_n != 0.0:
		var f_lim: float = front_normal_n * gf * surface_grip
		var r_lim: float = rear_normal_n * gr * surface_grip
		var usable := minf(f_lim / brake_bias, r_lim / (1.0 - brake_bias))
		if tc_mode > 0 and absf(steer_in) > 0.05 and abs_speed > 8.0:
			usable *= lerpf(1.0, 0.80, clampf(absf(steer_in), 0.0, 1.0))
		var demand := absf(brake_force_n)
		if demand > usable:
			var applied := usable
			if tc_mode == 0:
				lock_f = clampf((demand / usable - 1.0) * 1.5, 0.0, 1.0)
				applied = usable * (1.0 - 0.12 * lock_f)
			brake_force_n = signf(brake_force_n) * applied
	lock_front = lock_f
	var handbrake_force_n: float = handbrake * spec.brake_force * 0.48 * brake_sign

	var brake_heat_gain := eff_brake * clampf(abs_speed / 30.0, 0.0, 1.6) * 0.72
	brake_temp = clampf(brake_temp + (brake_heat_gain - brake_temp * 0.32) * dt, 0.0, 1.3)

	# Aero drag + rolling resistance + road-grade gravity
	var drag_force: float = (-0.5 * 1.225 * spec.drag_coeff * (1.0 - spec.x_mode_drag * aero_x) * 2.12 * 0.62 * v_long * absf(v_long)) / pow(speed_mult, 2.2)
	var rolling_res := -v_long * (82.0 if off_road else 14.0)
	var slope_gravity: float = -spec.mass * 9.81 * (fwd_x * proj.tangent.x + fwd_z * proj.tangent.z) * proj.tangent.y
	var total_long_force := drive_force + brake_force_n + handbrake_force_n + drag_force + rolling_res + slope_gravity

	# ================= BICYCLE MODEL: TYRE SLIP ANGLES =================
	var lf: float = spec.wheelbase * (0.5 + 0.48 - spec.front_weight)
	var lr: float = spec.wheelbase - lf
	var min_v := maxf(absf(v_long), 3.0)

	# The open-wheelers use a proper dynamic bicycle model (see the integration below), which works in the
	# SAE frame (y to the left, yaw to the left). The road cars keep the original port's conventions.
	var vy := -v_lat if spec.open_wheel else v_lat
	var alpha_f := atan2(vy + yaw_rate * lf, min_v) - steer_angle * (1.0 if v_long >= -0.2 else -1.0)
	var alpha_r := atan2(vy - yaw_rate * lr, min_v)

	var ref_axle_n := static_n * 0.5

	# Combined-slip utilisation per axle (trail braking, power oversteer)
	var front_long_force := brake_force_n * brake_bias + (drive_force * 0.4 if spec.drive_type == "AWD" else 0.0)
	var rear_long_force := brake_force_n * (1.0 - brake_bias) + handbrake_force_n + (drive_force * 0.6 if spec.drive_type == "AWD" else drive_force)
	var front_long_util := absf(front_long_force) / maxf(front_normal_n * gf * surface_grip, 1.0)
	var rear_long_util := absf(rear_long_force) / maxf(rear_normal_n * gr * surface_grip, 1.0)
	if spec.open_wheel and tc_mode > 0 and brake_force_n != 0.0 and absf(steer_in) > 0.05 and abs_speed > 8.0:
		# Assisted trail-braking keeps front turn-in bite alive while braking into corners.
		front_long_util *= lerpf(1.0, 0.52, clampf(absf(steer_in), 0.0, 1.0))

	var rear_grip_eff := gr
	if handbrake > 0.2:
		rear_grip_eff *= 0.34
	elif spec.drive_type == "RWD" and wheel_spin_slip > 0.18 and not (spec.open_wheel and tc_mode > 0):
		rear_grip_eff *= clampf(1.0 - wheel_spin_slip * 0.34, 0.58, 1.0)

	var stiff_f := 13.0 if spec.open_wheel else 6.8
	var stiff_r := 14.5 if spec.open_wheel else 7.2
	var shape := 1.45 if spec.open_wheel else 1.36
	var lat_force_f := _pacejka(alpha_f, gf, front_normal_n, stiff_f, front_long_util, surface_grip, ref_axle_n, shape)
	var lat_force_r := _pacejka(alpha_r, rear_grip_eff, rear_normal_n, stiff_r, rear_long_util, surface_grip, ref_axle_n, shape)

	# Banked-road gravity assist
	var right_dot_road_right := right_x * proj.right.x + right_z * proj.right.z
	var bank_gravity_lat: float = -spec.mass * 9.81 * proj.right.y * right_dot_road_right

	# Speed-proportional yaw damping (stops high-speed fish-tailing)
	var stab_gain := 0.08
	if tc_mode == 2:
		stab_gain = 0.85 if spec.open_wheel else 0.72
	elif tc_mode == 1:
		stab_gain = 0.42 if spec.open_wheel else 0.36
	var speed_yaw_stabilizer := 1.0 + high_speed_norm * 1.45
	var yaw_damp: float = -yaw_rate * spec.mass * 3.1 * (0.45 + stab_gain) * speed_yaw_stabilizer
	if spec.open_wheel:
		yaw_damp *= OPEN_YAW_DAMP     # the tyres already damp the rotation through their slip angles

	var accel_long: float = total_long_force / spec.mass
	var accel_lat: float = (lat_force_f * cos(steer_angle) + lat_force_r + bank_gravity_lat) / spec.mass
	if spec.open_wheel:
		accel_lat = (lat_force_f * cos(steer_angle) + lat_force_r - bank_gravity_lat) / spec.mass   # left-positive
	var iz: float = spec.mass * 1.56 * pow(spec.wheelbase / 2.72, 2.0)
	var yaw_accel: float = (lat_force_f * lf * cos(steer_angle) - lat_force_r * lr + yaw_damp) / iz
	if spec.open_wheel and tc_mode > 0 and abs_speed > 4.0:
		# Stability control: the tyres can only turn the path at (grip / speed) rad/s. If the nose swings faster than
		# that the tail is stepping out, so the aid brakes the rotation (the brake-based ESC of a real car).
		var cap_a: float = (front_normal_n * gf + rear_normal_n * gr) * surface_grip / spec.mass * 0.85
		var yaw_lim := cap_a / maxf(abs_speed, 6.0)
		var yaw_over := absf(yaw_rate) - yaw_lim
		if yaw_over > 0.0:
			yaw_accel -= signf(yaw_rate) * yaw_over * (22.0 if tc_mode == 2 else 14.0)

	if spec.open_wheel:
		# Body-frame equations of motion: the velocity does not turn with the nose for free. Only the
		# tyres' side force bends the path (du/dt = Fx/m + r*vy, dvy/dt = Fy/m - r*u), so grip is
		# what limits cornering: push (understeer) when the front lets go, snap when the rear does.
		var u0 := v_long
		var vy0 := -v_lat
		v_long += (accel_long + yaw_rate * vy0) * dt
		vy0 += (accel_lat - yaw_rate * u0) * dt
		if abs_speed < 9.0:
			vy0 *= exp(-(1.0 - abs_speed / 9.0) * 7.0 * dt)       # the slip-angle model is not valid near standstill
		v_lat = -vy0
		yaw_rate += yaw_accel * dt
	else:
		v_long += accel_long * dt
		v_lat += accel_lat * dt
		yaw_rate += yaw_accel * dt

	# Subtle lateral damping at speed when steering is straight and not handbraking
	if tc_mode > 0 and absf(steer_in) < 0.05 and handbrake < 0.1 and abs_speed > 25.0:
		v_lat *= pow(0.18 if tc_mode == 2 else 0.42, dt)

	if parking_brake or (
		abs_speed < 1.1
		and eff_throttle < 0.05
		and (eff_brake > 0.08 or handbrake > 0.1 or absf(v_long) < 0.2)
	):
		v_long *= pow(0.005, dt)
		v_lat *= pow(0.005, dt)
		yaw_rate *= pow(0.005, dt)
		if absf(v_long) < 0.08:
			v_long = 0.0
		if absf(v_lat) < 0.08:
			v_lat = 0.0

	if launch_hold:
		v_long = 0.0
		v_lat = 0.0
		yaw_rate = 0.0
		accel_long = 0.0
		accel_lat = 0.0

	yaw += yaw_rate * dt
	var new_fwd_x := -sin(yaw)
	var new_fwd_z := -cos(yaw)
	var new_right_x := cos(yaw)
	var new_right_z := -sin(yaw)
	vel.x = new_fwd_x * v_long + new_right_x * v_lat
	vel.z = new_fwd_z * v_long + new_right_z * v_lat

	# Advance position
	var prev_x := pos.x
	var prev_z := pos.z
	pos.x += vel.x * dt
	pos.z += vel.z * dt

	# ================= COLLISIONS =================
	const CAR_RADIUS := 1.18

	# 1. Circle-vs-circle against boulders / tree trunks / props. Each collider is Vector3(x, z, radius).
	var colliders: Array = world.get_nearby_colliders(current_node_idx)
	for col: Vector3 in colliders:
		var dx := pos.x - col.x
		var dz := pos.z - col.y
		var min_dist := CAR_RADIUS + col.z
		var d2 := dx * dx + dz * dz
		if d2 < min_dist * min_dist and d2 > 0.0001:
			var dist := sqrt(d2)
			var nx := dx / dist
			var nz := dz / dist
			# Hard push-out so the car can never enter a rock or tree.
			var overlap := min_dist - dist
			pos.x += nx * (overlap + 0.04)
			pos.z += nz * (overlap + 0.04)

			var vn := vel.x * nx + vel.z * nz
			if vn < 0.0:
				# Elastic glancing bounce + energy scrub
				var bounce := 1.32
				vel.x -= nx * vn * bounce
				vel.z -= nz * vn * bounce
				vel *= 0.76
				yaw_rate += (randf() - 0.5) * 0.4
				var impact_power := clampf(absf(vn) / 18.0, 0.2, 1.0)
				collision.emit(impact_power, false)
				impact.emit(Vector3(pos.x - nx * CAR_RADIUS, pos.y + 0.55, pos.z - nz * CAR_RADIUS), impact_power, false)

	# 2. Guardrail & cliff-embankment collision
	if spec.open_wheel or spec.circuit_car:
		_wall_collision(dt, world, lf, lr, iz)
	else:
		var post_proj: RoadProjection = world.project_onto_road(pos.x, pos.z, current_node_idx)
		var sign_lat := signf(post_proj.lat_offset) if post_proj.lat_offset != 0.0 else 1.0
		var has_rail_on_side := post_proj.has_left_rail if sign_lat < 0.0 else post_proj.has_right_rail

		# Rail sits at ROAD_HALF + 0.65 m, so with a ~1 m half-width the car touches at ROAD_HALF - 0.35.
		# Open embankments stop at ROAD_HALF + 3.4 or wherever the slope exceeds 0.38.
		var max_allowed_lat: float = world.ROAD_HALF - 0.3 if has_rail_on_side else world.ROAD_HALF + 3.4
		var hit_steep_mountain: bool = (
			not has_rail_on_side
			and absf(post_proj.lat_offset) > world.ROAD_HALF + 1.8
			and post_proj.lat_slope > 0.38
		)

		if absf(post_proj.lat_offset) > max_allowed_lat or hit_steep_mountain:
			var limit := max_allowed_lat
			if hit_steep_mountain:
				limit = minf(absf(post_proj.lat_offset) - 0.12, max_allowed_lat)
			var excess := absf(post_proj.lat_offset) - limit
			if excess > 0.0:
				pos.x -= post_proj.right.x * sign_lat * (excess + 0.08)
				pos.z -= post_proj.right.z * sign_lat * (excess + 0.08)
			var v_dot_right := vel.x * post_proj.right.x + vel.z * post_proj.right.z
			if v_dot_right * sign_lat > 0.0:
				var impact_spd := absf(v_dot_right)
				if impact_spd > 1.5:
					# Glancing rail deflection on a real hit
					vel.x -= post_proj.right.x * v_dot_right * 1.28
					vel.z -= post_proj.right.z * v_dot_right * 1.28
					vel *= 0.98 if has_rail_on_side else 0.92
					yaw_rate *= 0.6
				else:
					# Smooth wall-slide + gentle separation so the car never feels glued
					var sep := maxf(0.6, impact_spd * 0.35)
					vel.x -= post_proj.right.x * (v_dot_right + sign_lat * sep)
					vel.z -= post_proj.right.z * (v_dot_right + sign_lat * sep)
					vel *= 1.0 - minf(0.12 * dt, 0.015)

				# Gently align the nose with the road unless the player steers away from the rail
				if steer_angle * sign_lat >= -0.02:
					var tang_yaw := atan2(-post_proj.tangent.x, -post_proj.tangent.z)
					var yaw_err := wrapf(tang_yaw - yaw, -PI, PI)
					if absf(yaw_err) > PI * 0.5:
						yaw_err = yaw_err - PI if yaw_err > 0.0 else yaw_err + PI
					yaw += yaw_err * clampf(dt * 2.2, 0.0, 0.14)

				if impact_spd > 2.2:
					var pwr := clampf(impact_spd / 16.0, 0.2, 1.0)
					collision.emit(pwr, has_rail_on_side)
					impact.emit(Vector3(
						pos.x + post_proj.right.x * sign_lat * 0.95,
						post_proj.ground_y + 0.55,
						pos.z + post_proj.right.z * sign_lat * 0.95), pwr, has_rail_on_side)

	# Final ground snap after collision resolution
	var final_proj: RoadProjection = world.project_onto_road(pos.x, pos.z, current_node_idx)
	pos.y = final_proj.ground_y

	# ================= TELEMETRY, G-FORCES, SUSPENSION MOTION =================
	var moved := Vector2(pos.x - prev_x, pos.z - prev_z).length()
	distance_meters += moved
	speed = vel.x * new_fwd_x + vel.z * new_fwd_z
	wheel_speed = speed + wheel_spin_slip * 12.0
	wheel_speed_front = wheel_speed if tyres == null else speed * (1.0 - 0.92 * lock_f)
	lat_speed = vel.x * new_right_x + vel.z * new_right_z
	peak_kmh = maxf(peak_kmh, absf(speed) * 3.6)

	g_long = lerpf(g_long, clampf(accel_long / 9.81, -6.0, 6.0), clampf(dt * 12.0, 0.0, 1.0))
	var raw_g_lat := (accel_lat + speed * yaw_rate) / 9.81
	if spec.open_wheel:
		raw_g_lat = accel_lat / 9.81      # the tyres' side force is the lateral acceleration
	if wall_contact:
		raw_g_lat *= 0.45
	g_lat = lerpf(g_lat, clampf(raw_g_lat, -6.0, 6.0), clampf(dt * 12.0, 0.0, 1.0))

	var target_pitch := clampf(g_long * 0.034, -0.09, 0.06)   # nose dives harder than the tail squats
	var target_roll := clampf(-g_lat * 0.044, -0.07, 0.07)
	var ripple_amp := 0.0018
	if off_road:
		ripple_amp = 0.010
	elif on_shoulder:
		ripple_amp = 0.005
	var road_ripple := ripple_amp * (0.65 * sin(distance_meters * 0.45) + 0.35 * sin(distance_meters * 0.95)) * clampf(abs_speed / 25.0, 0.0, 1.0)
	# Kerbs and rough ground buzz the car at a rate that follows its speed (a higher note when faster).
	if on_shoulder or off_road:
		road_ripple += (0.007 if on_shoulder else 0.016) * sin(distance_meters * 1.9) * clampf(abs_speed / 40.0, 0.0, 1.0)

	pitch = lerpf(pitch, target_pitch, clampf(dt * 14.0, 0.0, 1.0))
	roll = lerpf(roll, target_roll, clampf(dt * 10.0, 0.0, 1.0))
	impact_heave = lerpf(impact_heave, 0.0, clampf(dt * 8.0, 0.0, 1.0))
	heave = lerpf(heave, road_ripple + impact_heave - absf(g_long) * 0.009, clampf(dt * 12.0, 0.0, 1.0))

	if tyres != null and not launch_hold:
		var u_lat_f := absf(lat_force_f) / maxf(front_normal_n * gf * surface_grip, 1.0)
		var u_lat_r := absf(lat_force_r) / maxf(rear_normal_n * gr * surface_grip, 1.0)
		tyres.update(dt, speed, g_lat, minf(u_lat_f, 1.3), minf(u_lat_r, 1.3),
			minf(front_long_util, 1.3), minf(rear_long_util, 1.3), wheel_spin_slip, lock_f)

	var slip_ang := maxf(absf(alpha_f), absf(alpha_r))
	tire_slip = clampf(
		slip_ang * 2.5 + wheel_spin_slip * 0.9 + (0.72 if handbrake > 0.5 and abs_speed > 6.0 else 0.0),
		0.0, 1.5)
	tire_slip = maxf(tire_slip, lock_f * 1.2)
	drift_angle_deg = rad_to_deg(atan2(lat_speed, absf(speed) + 0.1)) if abs_speed > 7.0 else 0.0
	drift_angle_deg = absf(drift_angle_deg)

	return final_proj


## Wall contact for the open-wheel cars: the body is a rectangle (wing tips to rear wing, wheel
## to wheel) tested against the barrier on each side of the road. Each touching point gets a proper
## rigid-body impulse, so a front-corner hit spins the car, a glancing rear hit swings the tail,
## and a scrape throws sparks and slows you down by friction. Impacts cost damage (see
## `damage_total`), which bends the wings and pulls the car sideways.
func _wall_collision(dt: float, world, lf: float, lr: float, iz: float) -> void:
	_hit_cd = maxf(0.0, _hit_cd - dt)
	_scrape_t = maxf(0.0, _scrape_t - dt)
	wall_contact = false
	var proj: RoadProjection = world.project_onto_road(pos.x, pos.z, current_node_idx)
	var wall: float = world.wall_lat if "wall_lat" in world else world.ROAD_HALF + 4.4
	# Barrier faces as lateral positions: x = the left one (negative), y = the right one. The circuit
	# changes them around the pit lane (pit wall, widened run at the entry and exit).
	var lim := Vector2(-wall, wall)
	if world.has_method("wall_limits"):
		lim = world.wall_limits(proj.s, proj.lat_offset)
	if proj.lat_offset > lim.x + 3.8 and proj.lat_offset < lim.y - 3.8:
		return   # nowhere near a wall

	var hw := spec.track_half + spec.tyre_width_front * 0.5
	var hw_rear := spec.track_half + spec.tyre_width_rear * 0.5      # the rear tyres are wider
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	# Contact points in the car frame (side, along the nose): the CG is the origin.
	var pts: Array[Vector3] = []
	var spots: Array[Vector2] = [
		Vector2(-hw * 0.92, lf + 1.0), Vector2(hw * 0.92, lf + 1.0),    # front wing tips
		Vector2(-hw, lf), Vector2(hw, lf),                              # front tyres
		Vector2(-hw_rear, -lr), Vector2(hw_rear, -lr),                  # rear tyres
		Vector2(-hw * 0.5, -lr - 1.0), Vector2(hw * 0.5, -lr - 1.0),    # rear wing
	]
	for sp in spots:
		pts.append(right * sp.x + fwd * sp.y)

	var center_lat := proj.lat_offset
	var mass := spec.mass
	for iter in 4:
		var worst := -1
		var worst_pen := 0.0
		var sgn := 1.0
		for i in pts.size():
			var lat := center_lat + pts[i].dot(proj.right)
			var pen_r := lat - lim.y
			var pen_l := lim.x - lat
			var pen := maxf(pen_r, pen_l)
			if pen > worst_pen:
				worst_pen = pen
				worst = i
				sgn = 1.0 if pen_r >= pen_l else -1.0
		if worst < 0:
			break
		var o := pts[worst]
		var n := -proj.right * sgn          # points from the wall back onto the track
		n.y = 0.0
		var push := worst_pen + 0.004
		pos += n * push
		center_lat -= sgn * push
		wall_contact = true

		var v_pt := Vector3(vel.x + yaw_rate * o.z, 0.0, vel.z - yaw_rate * o.x)
		var vn := v_pt.dot(n)
		if vn >= 0.0:
			continue
		var rn := o.z * n.x - o.x * n.z
		var inv_n := 1.0 / mass + rn * rn / iz
		var e := 0.05 * clampf(absf(vn) / 18.0, 0.0, 1.0)     # barrier absorbs energy: smooth deflection, no big rebound
		var j := -(1.0 + e) * vn / inv_n
		vel += n * (j / mass)
		yaw_rate += (rn * j / iz) * 0.28

		# Friction along the wall: scrubs speed smoothly without violent snap-spinning.
		var t := Vector3(n.z, 0.0, -n.x)
		v_pt = Vector3(vel.x + yaw_rate * o.z, 0.0, vel.z - yaw_rate * o.x)
		var vt := v_pt.dot(t)
		var rt := o.z * t.x - o.x * t.z
		var inv_t := 1.0 / mass + rt * rt / iz
		var mu := 0.16
		var jt := clampf(-vt / inv_t, -mu * j, mu * j)
		vel += t * (jt / mass)
		yaw_rate += (rt * jt / iz) * 0.35
		yaw_rate = clampf(yaw_rate, -2.2, 2.2)

		# Damage by where it hit: wing tips and rear wing take it directly, the rest the corner.
		var closing := absf(vn)
		var hit := pow(clampf(closing / 38.0, 0.0, 1.0), 1.25) * 0.5
		hit += clampf(absf(vt) / 80.0, 0.0, 0.25) * dt * 0.4       # grinding along it wears things away
		var along := spots[worst].y
		if not damage_enabled:
			hit = 0.0
		var cut := 0.5
		if along > lf + cut:
			damage_front = minf(1.0, damage_front + hit)
		elif along < -lr - cut:
			damage_rear = minf(1.0, damage_rear + hit)
		if sgn < 0.0:
			damage_left = minf(1.0, damage_left + hit * (0.5 if absf(along) > lf * 0.8 else 1.0))
		else:
			damage_right = minf(1.0, damage_right + hit * (0.5 if absf(along) > lf * 0.8 else 1.0))

		var world_pt := Vector3(pos.x + o.x, proj.ground_y + 0.3, pos.z + o.z)
		if closing > 1.5 and _hit_cd <= 0.0:
			var pwr := clampf(closing / 16.0, 0.2, 1.0)
			impact_heave = clampf(-closing / 55.0, -0.04, -0.008)
			collision.emit(pwr, true)
			impact.emit(world_pt, pwr, true)
			_hit_cd = 0.16
		elif absf(vt) > 6.0 and _scrape_t <= 0.0:
			impact.emit(world_pt, clampf(absf(vt) / 60.0, 0.1, 0.5), true)
			_scrape_t = 0.045


## Smooth progressive Pacejka-style lateral grip curve with tyre load sensitivity.
func _pacejka(alpha: float, grip: float, normal_n: float, stiffness: float, long_util: float, surface_grip: float, ref_axle_n: float, shape: float = 1.36) -> float:
	var load_sens := clampf(pow(maxf(normal_n, 100.0) / ref_axle_n, -0.12), 0.78, 1.15)
	var friction_circle := sqrt(maxf(0.18, 1.0 - minf(0.82, long_util * long_util)))
	var peak := normal_n * grip * surface_grip * load_sens * friction_circle
	return -peak * sin(shape * atan(stiffness * alpha))
