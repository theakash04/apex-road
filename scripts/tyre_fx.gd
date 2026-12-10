class_name TyreFx
extends Node3D
## Tyre smoke, dust and rubber marks for a car. One emitter per wheel.
##
## * Smoke: white, from locked front tyres, a spinning or sliding rear tyre.
## * Dust: tan, from every wheel while the car is on the grass or gravel.
## * Marks: dark streaks left on the tarmac while a tyre smokes (see SkidMarks).
## The puff sprite is generated once (a soft round blob with a noisy edge) and shared.

static var _puff: ImageTexture

var skid: SkidMarks
var _smoke: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _wx: Array[float] = []
var _wz: Array[float] = []
var _wheel_w: Array[float] = []
var _front: Array[bool] = []
var _mark_carry: Array[float] = []


static func puff_texture() -> ImageTexture:
	if _puff != null:
		return _puff
	var n := 96
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.06
	noise.fractal_octaves = 3
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (float(x) + 0.5) / n * 2.0 - 1.0
			var dy := (float(y) + 0.5) / n * 2.0 - 1.0
			var d := sqrt(dx * dx + dy * dy)
			var base := clampf(1.0 - d, 0.0, 1.0)
			var nz := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf(base * (0.55 + 0.9 * nz), 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_puff = ImageTexture.create_from_image(img)
	return _puff


func build(xs: Array[float], zs: Array[float], widths: Array[float], fronts: Array[bool]) -> void:
	name = "TyreFx"
	_wx = xs
	_wz = zs
	_wheel_w = widths
	_front = fronts
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.particles_anim_h_frames = 1
	mat.particles_anim_v_frames = 1
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = puff_texture()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	quad.material = mat
	for i in _wx.size():
		_smoke.append(_make_emitter("Smoke%d" % i, quad, i, false))
		_dust.append(_make_emitter("Dust%d" % i, quad, i, true))
		_mark_carry.append(0.0)


func _make_emitter(node_name: String, mesh: Mesh, i: int, dust: bool) -> CPUParticles3D:
	var ps := CPUParticles3D.new()
	ps.name = node_name
	ps.mesh = mesh
	ps.amount = 30 if dust else 40
	ps.lifetime = 1.5 if dust else 2.1
	ps.local_coords = false
	ps.emitting = false
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ps.emission_sphere_radius = 0.1 + _wheel_w[i] * 0.4
	ps.direction = Vector3(0, 0.5, 0.7)       # up and backward, relative to the car
	ps.spread = 38.0 if not dust else 60.0
	ps.initial_velocity_min = 0.3
	ps.initial_velocity_max = 1.8 if not dust else 3.0
	ps.gravity = Vector3(0, 0.3 if not dust else -0.25, 0)
	ps.damping_min = 0.7
	ps.damping_max = 1.4
	ps.angle_min = -180.0
	ps.angle_max = 180.0
	ps.angular_velocity_min = -45.0
	ps.angular_velocity_max = 45.0
	ps.scale_amount_min = 0.7
	ps.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.3))
	curve.add_point(Vector2(0.35, 1.0))
	curve.add_point(Vector2(1.0, 2.6))
	ps.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.1, 0.55, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.0)])
	ps.color_ramp = grad
	ps.color = Color(0.62, 0.52, 0.38, 0.0) if dust else Color(0.93, 0.93, 0.96, 0.0)
	ps.position = Vector3(_wx[i], 0.05, _wz[i])
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ps)
	return ps


## Per frame. `xf` is the car's world transform; `smoke_amount` per wheel is 0..1.
func update(physics: VehiclePhysics, xf: Transform3D, dt: float) -> void:
	var speed := absf(physics.speed)
	var moving := speed > 3.0
	var fwd := Vector3(-sin(physics.yaw), 0.0, -cos(physics.yaw))
	var vel_yaw := atan2(-physics.vel.x, -physics.vel.z) if Vector2(physics.vel.x, physics.vel.z).length() > 1.0 else physics.yaw
	var demo := OS.get_environment("APEX_FX_DEMO") != ""      # dev: force smoke on every wheel
	var dust_amount := 0.0
	if physics.off_road or physics.on_shoulder:
		dust_amount = clampf((speed - 6.0) / 30.0, 0.0, 1.0) * (1.0 if physics.off_road else 0.35)
	for i in _smoke.size():
		var amount := 0.0
		if moving:
			if _front[i]:
				amount = clampf((physics.lock_front - 0.12) * 2.2, 0.0, 1.0)
			else:
				var slip_thresh := 0.88 if physics.spec.open_wheel else 0.6
				amount = clampf((physics.tire_slip - slip_thresh) * 2.5, 0.0, 1.0)
		if demo:
			amount = 0.9
			moving = true
		var s := _smoke[i]
		s.emitting = amount > 0.02
		s.color.a = amount
		s.initial_velocity_max = 1.0 + amount * 1.6
		s.emission_sphere_radius = 0.1 + _wheel_w[i] * 0.4 + amount * 0.1
		var d := _dust[i]
		d.emitting = dust_amount > 0.02 and moving
		d.color.a = dust_amount * 0.8
		# Rubber on the tarmac.
		if skid != null and amount > 0.25 and not physics.off_road:
			_mark_carry[i] += speed * dt
			if _mark_carry[i] >= 0.35:
				var world := xf * Vector3(_wx[i], 0.0, _wz[i])
				world.y = physics.pos.y + 0.016
				skid.add(world - Vector3(fwd.x, 0, fwd.z) * 0.0, vel_yaw, maxf(_wheel_w[i] * 0.8, 0.1), _mark_carry[i] * 1.25, 0.2 + amount * 0.35)
				_mark_carry[i] = 0.0
		else:
			_mark_carry[i] = 0.0
