class_name CameraController
extends RefCounted
## Port of CameraController: Chase / Cockpit / Hood / Bumper / Orbit.

const MODES: Array[String] = ["Chase", "Cockpit", "Hood", "Bumper", "Orbit"]

var camera: Camera3D
var mode_idx: int = 0
var orbit_angle: float = 0.72
var smooth_pos: Vector3 = Vector3(0, 3, 8)
var smooth_look: Vector3 = Vector3(0, 1, -10)
var smooth_fov: float = 60.0
var head_sway_x: float = 0.0
var head_sway_z: float = 0.0
var shake_amt: float = 0.0
var initialized: bool = false


func _init(p_camera: Camera3D) -> void:
	camera = p_camera


func mode_name() -> String:
	return MODES[mode_idx]


func cycle() -> String:
	mode_idx = (mode_idx + 1) % MODES.size()
	return mode_name()


func add_shake(amount: float) -> void:
	shake_amt = minf(0.32, shake_amt + amount)


func update(dt: float, car: CarModel, physics: VehiclePhysics, time: float) -> void:
	var mode := mode_name()
	var speed_kmh := absf(physics.speed) * 3.6
	var speed_norm := clampf(speed_kmh / 270.0, 0.0, 1.0)
	shake_amt = maxf(0.0, shake_amt - dt * 1.4)

	var up := Vector3.UP

	if mode == "Orbit":
		orbit_angle += dt * 0.34
		var radius := 6.4
		var height := 2.1
		var car_pos := physics.pos
		var desired_pos := Vector3(
			car_pos.x + sin(orbit_angle + physics.yaw) * radius,
			car_pos.y + height + sin(time * 0.5) * 0.14,
			car_pos.z + cos(orbit_angle + physics.yaw) * radius)
		var desired_look := Vector3(car_pos.x, car_pos.y + 0.72, car_pos.z)
		_follow(dt, desired_pos, desired_look, 4.5, 6.5)
		camera.global_position = smooth_pos
		camera.look_at(smooth_look, up)
		smooth_fov = lerpf(smooth_fov, 48.0, clampf(dt * 5.0, 0.0, 1.0))

	elif mode == "Chase":
		var fwd := Vector3(-sin(physics.yaw), 0, -cos(physics.yaw))
		var right := Vector3(cos(physics.yaw), 0, -sin(physics.yaw))
		var pullback := 5.55 + speed_norm * 1.15 + clampf(physics.g_long, -0.5, 1.2) * 0.42
		var height := 2.02 + speed_norm * 0.14
		var drift_shift := clampf(-physics.lat_speed * 0.08, -1.2, 1.2)

		var desired_pos := physics.pos - fwd * pullback + right * drift_shift + Vector3(0, height, 0)
		var desired_look := physics.pos + fwd * 10.5 + right * drift_shift * 0.32 + Vector3(0, 0.9, 0)
		_follow(dt, desired_pos, desired_look, 8.5, 12.5)

		var vib := speed_norm * speed_norm * 0.012 + shake_amt
		camera.global_position = Vector3(
			smooth_pos.x + (randf() - 0.5) * vib,
			smooth_pos.y + (randf() - 0.5) * vib,
			smooth_pos.z)
		camera.look_at(smooth_look, up)
		smooth_fov = lerpf(smooth_fov, 58.0 + speed_norm * 23.0 + clampf(physics.g_long, 0.0, 1.0) * 4.0, clampf(dt * 6.0, 0.0, 1.0))

	else:
		head_sway_x = lerpf(head_sway_x, clampf(-physics.g_lat * 0.048, -0.08, 0.08), clampf(dt * 10.0, 0.0, 1.0))
		head_sway_z = lerpf(head_sway_z, clampf(physics.g_long * 0.045, -0.07, 0.08), clampf(dt * 10.0, 0.0, 1.0))

		var local_eye: Vector3
		var local_target: Vector3
		var target_fov: float
		if mode == "Cockpit":
			local_eye = Vector3(-0.34 + head_sway_x, 1.07, 0.14 + head_sway_z)
			local_target = Vector3(-0.34 + physics.steer_angle * 0.55, 0.99, -18.0)
			target_fov = 68.0 + speed_norm * 12.0
		elif mode == "Hood":
			local_eye = Vector3(0, 1.15, -0.52)
			local_target = Vector3(0, 0.94, -22.0)
			target_fov = 64.0 + speed_norm * 18.0
		else:  # Bumper
			local_eye = Vector3(0, 0.45, -2.28)
			local_target = Vector3(0, 0.42, -24.0)
			target_fov = 70.0 + speed_norm * 20.0

		var xf := car.body_group.global_transform
		var world_eye := xf * local_eye
		var world_target := xf * local_target
		camera.global_position = world_eye
		camera.look_at(world_target, physics.road_normal)
		smooth_pos = world_eye
		smooth_look = world_target
		smooth_fov = lerpf(smooth_fov, target_fov, clampf(dt * 8.0, 0.0, 1.0))

	camera.fov = smooth_fov


func _follow(dt: float, desired_pos: Vector3, desired_look: Vector3, pos_rate: float, look_rate: float) -> void:
	if not initialized:
		smooth_pos = desired_pos
		smooth_look = desired_look
		initialized = true
	else:
		smooth_pos = smooth_pos.lerp(desired_pos, clampf(dt * pos_rate, 0.0, 1.0))
		smooth_look = smooth_look.lerp(desired_look, clampf(dt * look_rate, 0.0, 1.0))
