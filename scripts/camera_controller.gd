class_name CameraController
extends RefCounted
## Cameras: Chase, the racing on-board set (T-Cam, T-Cam Rear, Helmet, Halo, Nose, Shoulder) and Orbit.
##
## * T-Cam: the pod on top of the roll hoop, an elevated view forward over the car. T-Cam Rear
##   looks back from the same pod to watch the cars behind. The pod is yellow or black so you can
##   tell the two cars of a team apart (see CarSpec.tcam_color).
## * Helmet: first person from inside the helmet; the head turns into corners and the visor frame
##   is drawn by the HUD.
## * Halo: mounted on the front of the halo, looking back to frame the driver's face and hands on
##   the wheel with the track beyond.
## * Nose: low on the front of the nose cone, a ground-hugging view of the track and the cars ahead.
## * Shoulder: beside the cockpit looking across at the driver, so you see the driver's movement.
##
## The chase and orbit cameras keep their offset in a smoothed *heading frame* instead of
## smoothing the world position. The original lerped the position, which makes the camera
## trail 8+ m behind at 300 km/h; this keeps the car locked in frame at any speed while the
## heading, height and FOV still ease in for a cinematic feel.
##
## Anchors for the on-board cameras come from the car spec, so every car gets sensible views.

const MODES: Array[String] = ["Chase", "T-Cam", "T-Cam Rear", "Helmet", "Halo", "Nose", "Shoulder", "Orbit"]

var camera: Camera3D
var mode_idx: int = 0
## Cars with no driver model (the GT cars) have no halo, shoulder or rear roll-hoop view.
var no_driver_views: bool = false
const DRIVER_VIEWS: Array[String] = ["Halo", "Shoulder", "T-Cam Rear"]
var orbit_angle: float = 0.72
var orbit_speed: float = 0.3
var orbit_height: float = 1.5
var orbit_radius: float = -1.0
## World direction (radians, as atan2(x, z)) the orbit camera should favour: it then sways about it instead of
## circling the car. Used by the retired-car view so the camera stays on the track side of a barrier.
var orbit_center: float = INF
var smooth_fov: float = 60.0
var head_sway_x: float = 0.0
var head_sway_z: float = 0.0
var shake_amt: float = 0.0
var cam_roll: float = 0.0
var brake_nod: float = 0.0
var _cam_ground_y: float = INF
var _cam_slope: float = 0.0
var _impact_amp: float = 0.0
var _impact_time: float = 0.0
## Sideways shift of the picture (frustum offset) so the car can sit beside the setup panel.
var view_shift: float = 0.0
var initialized: bool = false

var _cam_yaw: float = 0.0           # smoothed heading used by the chase camera
var _chase_back: float = 6.0
var _chase_up: float = 2.0
var _chase_side: float = 0.0
var _look_ahead: float = 20.0
var _rng := RandomNumberGenerator.new()


func _init(p_camera: Camera3D) -> void:
	camera = p_camera


func mode_name() -> String:
	return MODES[mode_idx]


func is_onboard() -> bool:
	var m := mode_name()
	return m != "Chase" and m != "Orbit"


## Hide the driver's helmet and torso when the eye is inside the helmet.
func hides_driver() -> bool:
	return mode_name() == "Helmet"


## Engine sound is the close, muffled cabin mix on the cameras that sit next to the driver.
func cabin_audio() -> bool:
	var m := mode_name()
	return m == "Helmet" or m == "Halo" or m == "Shoulder"


## Draw the visor frame (helmet camera only, and only for a car with a driver).
func shows_visor() -> bool:
	return mode_name() == "Helmet" and not no_driver_views


## Colour of the roll-hoop pod while a T-Cam is selected, for the HUD tag.
func tag_color(spec: CarSpec) -> Color:
	var m := mode_name()
	if m == "T-Cam" or m == "T-Cam Rear":
		return spec.tcam_color if spec.tcam_color.get_luminance() > 0.15 else Color(0.75, 0.78, 0.85)
	return Color(1, 1, 1, 0.65)


func cycle() -> String:
	orbit_center = INF
	mode_idx = (mode_idx + 1) % MODES.size()
	while no_driver_views and DRIVER_VIEWS.has(MODES[mode_idx]):
		mode_idx = (mode_idx + 1) % MODES.size()
	initialized = false
	return mode_name()


## Tell the camera which kind of car it follows; a view the car does not have is swapped for the chase view.
func set_car_kind(has_driver_model: bool) -> void:
	no_driver_views = not has_driver_model
	if no_driver_views and DRIVER_VIEWS.has(mode_name()):
		mode_idx = 0
		initialized = false


func add_shake(amount: float) -> void:
	shake_amt = minf(0.12, shake_amt + amount * 0.35)
	_impact_amp = minf(0.09, maxf(_impact_amp, amount * 0.45))
	_impact_time = 0.0


func update(dt: float, car: CarModel, physics: VehiclePhysics, time: float) -> void:
	var spec: CarSpec = physics.spec
	var mode := mode_name()
	var speed_kmh := absf(physics.speed) * 3.6
	var speed_norm := clampf(speed_kmh / 300.0, 0.0, 1.0)
	shake_amt = maxf(0.0, shake_amt - dt * 0.9)
	_impact_time += dt
	_impact_amp = maxf(0.0, _impact_amp - dt * 0.14)
	var jolt_env := _impact_amp * exp(-_impact_time * 7.0)
	var jolt_x := cos(_impact_time * 19.0) * jolt_env * 0.45
	var jolt_y := sin(_impact_time * 26.0) * jolt_env
	var up := Vector3.UP
	var k := clampf(dt * 8.0, 0.0, 1.0)

	if mode == "Chase" or mode == "Orbit":
		# Heading: open-wheelers track tightly behind the car's nose so corners feel planted rather than drifty.
		var travel_yaw := physics.yaw
		if speed_kmh > 25.0:
			var vel_yaw := atan2(-physics.vel.x, -physics.vel.z)
			var vel_blend := 0.10 if spec.open_wheel else 0.5
			travel_yaw = physics.yaw + clampf(wrapf(vel_yaw - physics.yaw, -PI, PI), -0.6, 0.6) * vel_blend
		if not initialized:
			_cam_yaw = travel_yaw
			_chase_back = spec.cam_chase_back
			_chase_up = spec.cam_chase_height
			_chase_side = 0.0
			_cam_ground_y = INF
			_cam_slope = 0.0
			initialized = true
		# Turn with the car (its yaw rate) first, then ease the small remaining error.
		if mode == "Chase":
			_cam_yaw += physics.yaw_rate * dt
		var yaw_rate_track := (18.0 if spec.open_wheel else 9.0) if mode == "Chase" else 5.5
		_cam_yaw = _cam_yaw + wrapf(travel_yaw - _cam_yaw, -PI, PI) * clampf(dt * yaw_rate_track, 0.0, 1.0)

		var fwd := Vector3(-sin(_cam_yaw), 0, -cos(_cam_yaw))
		var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
		var car_pos := physics.pos

		if mode == "Chase":
			# Open-wheelers: close behind the car so it fills the picture, but high enough to see the
			# road ahead, also under braking and over crests.
			var near_k := 0.88 if spec.open_wheel else 1.0
			var gl := clampf(physics.g_long, -4.5, 3.0)
			var want_back := spec.cam_chase_back * near_k + speed_norm * (0.9 if spec.open_wheel else 1.4) + gl * 0.2
			var want_up := spec.cam_chase_height + speed_norm * 0.12 + clampf(-gl, 0.0, 4.5) * 0.04
			# G-force: the camera body is thrown to the outside of a corner and back under braking.
			var want_side := clampf(physics.g_lat * 0.075, -0.4, 0.4)
			_chase_back = lerpf(_chase_back, want_back, k)
			_chase_up = lerpf(_chase_up, want_up, k)
			_chase_side = lerpf(_chase_side, want_side, k)
			# The camera height follows the road smoothly instead of snapping with every road node.
			if _cam_ground_y == INF:
				_cam_ground_y = car_pos.y
			_cam_ground_y = lerpf(_cam_ground_y, car_pos.y, clampf(dt * 10.0, 0.0, 1.0))
			# Slope of the road ahead, so a climb or a crest keeps the road in the picture.
			var rn := physics.road_normal
			var slope := clampf(-(rn.x * fwd.x + rn.z * fwd.z) / maxf(rn.y, 0.3), -0.35, 0.35)
			_cam_slope = lerpf(_cam_slope, slope, clampf(dt * 3.0, 0.0, 1.0))
			# Air buffeting and kerb / rough-ground rumble: smooth sine mixes, so nothing flickers.
			var buffet := speed_norm * speed_norm * 0.012 + clampf(-physics.g_long, 0.0, 4.5) * 0.0025 * speed_norm
			var rough := 0.0
			if physics.off_road:
				rough = 0.05
			elif physics.on_shoulder:
				rough = 0.02
			rough *= clampf(speed_kmh / 120.0, 0.0, 1.0)
			var shake_x := (sin(time * 37.0) * 0.6 + sin(time * 23.0 + 1.3) * 0.4) * (buffet * 0.6 + rough * 0.7)
			var shake_y := (sin(time * 41.0 + 0.7) * 0.5 + sin(time * 27.0) * 0.5) * (buffet + rough)
			var pos := Vector3(car_pos.x, _cam_ground_y, car_pos.z) - fwd * _chase_back \
				+ right * (_chase_side + jolt_x + shake_x) + Vector3(0, _chase_up + jolt_y + shake_y, 0)
			brake_nod = lerpf(brake_nod, clampf(-gl, 0.0, 4.5), clampf(dt * 8.0, 0.0, 1.0))
			var look_y := _cam_ground_y + 1.1 - brake_nod * 0.10 + _cam_slope * _look_ahead * 0.8
			var look := Vector3(car_pos.x, look_y, car_pos.z) + fwd * _look_ahead + right * _chase_side * 0.4
			camera.global_position = pos
			camera.look_at(look, up)
			# Lean into the corner a little with the lateral g, like a head tilting under load.
			cam_roll = lerpf(cam_roll, clampf(-physics.g_lat * 0.004, -0.025, 0.025), clampf(dt * 5.0, 0.0, 1.0))
			camera.rotate_object_local(Vector3.FORWARD, cam_roll)
			var base_fov := 56.0 if spec.open_wheel else 62.0
			smooth_fov = lerpf(smooth_fov, base_fov + speed_norm * 14.0 + clampf(physics.g_long, -2.5, 2.0) * 1.2, clampf(dt * 6.0, 0.0, 1.0))
		else:
			if orbit_center != INF:
				orbit_angle = wrapf(orbit_center - _cam_yaw + sin(time * 0.35) * 0.95, -PI, PI)
			else:
				orbit_angle += dt * orbit_speed
			var radius := orbit_radius if orbit_radius > 0.0 else spec.cam_chase_back + 1.4
			var pos := car_pos + Vector3(
				sin(orbit_angle + _cam_yaw) * radius,
				orbit_height + sin(time * 0.5) * 0.12,
				cos(orbit_angle + _cam_yaw) * radius)
			camera.global_position = pos
			camera.look_at(car_pos + Vector3(0, 0.45, 0), up)
			smooth_fov = lerpf(smooth_fov, 46.0, clampf(dt * 5.0, 0.0, 1.0))
	else:
		head_sway_x = lerpf(head_sway_x, clampf(-physics.g_lat * 0.012, -0.06, 0.06), clampf(dt * 8.0, 0.0, 1.0))
		head_sway_z = lerpf(head_sway_z, clampf(physics.g_long * 0.012, -0.05, 0.06), clampf(dt * 8.0, 0.0, 1.0))
		var local_eye: Vector3
		var local_target: Vector3
		var local_up := Vector3.UP
		var target_fov: float
		var rumble_k := 1.0
		match mode:
			"Helmet":
				# Inside the helmet: the head turns into the corner and leans with the g-force.
				var yaw := car.head_yaw
				local_eye = spec.cam_cockpit + Vector3(head_sway_x, 0, head_sway_z)
				local_target = local_eye + Vector3(-sin(yaw), -0.02 + sin(car.head_pitch) * -1.0, -cos(yaw)) * 22.0
				local_up = Vector3(-sin(car.head_roll), cos(car.head_roll), 0.0)
				target_fov = 78.0 + speed_norm * 10.0
			"Halo":
				# Front of the halo, looking back at the driver: face, hands on the wheel, the cockpit.
				local_eye = spec.cam_halo + Vector3(head_sway_x * 0.3, 0, 0)
				local_target = Vector3(0.0, spec.cam_cockpit.y - 0.2, spec.cam_cockpit.z - 0.02)
				target_fov = 80.0
				rumble_k = 0.6
			"Nose":
				local_eye = spec.cam_bumper
				local_target = Vector3(0, spec.cam_bumper.y - 0.02, -24.0)
				target_fov = 82.0 + speed_norm * 10.0
			"Shoulder":
				# Beside the cockpit looking across at the driver (the side flips with the corner so the
				# driver's head is always seen against the track).
				local_eye = spec.cam_shoulder + Vector3(0, 0, head_sway_z)
				local_target = Vector3(0.0, spec.cam_cockpit.y - 0.1, spec.cam_cockpit.z - 0.25)
				target_fov = 66.0
				rumble_k = 0.7
			"T-Cam Rear":
				local_eye = spec.cam_tcam + Vector3(head_sway_x * 0.5, 0, head_sway_z * 0.5)
				local_target = Vector3(spec.cam_tcam.x, spec.cam_tcam.y - 0.3, 30.0)
				target_fov = 70.0 + speed_norm * 8.0
			_:  # "T-Cam"
				local_eye = spec.cam_tcam + Vector3(head_sway_x * 0.5, 0, head_sway_z * 0.5)
				local_target = Vector3(spec.cam_tcam.x, spec.cam_tcam.y - 0.1, -24.0)
				target_fov = 72.0 + speed_norm * 12.0

		var xf := car.body_group.global_transform
		var rumble := Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, 0) * (speed_norm * speed_norm * 0.003) * rumble_k
		rumble += Vector3(jolt_x, jolt_y, 0) * (0.65 * rumble_k)
		camera.global_position = xf * (local_eye + rumble)
		var up_world := (physics.road_normal if local_up == Vector3.UP else xf.basis * local_up)
		camera.look_at(xf * local_target, up_world)
		smooth_fov = lerpf(smooth_fov, target_fov, clampf(dt * 8.0, 0.0, 1.0))
		initialized = true

	camera.h_offset = lerpf(camera.h_offset, view_shift, clampf(dt * 4.0, 0.0, 1.0))
	camera.fov = smooth_fov
