class_name CarModel
extends Node3D
## PLACEHOLDER car body built from primitives so stage 1 has something to
## drive. The original's lofted-shell coachwork (buildLoftedShell / CarModel)
## is ported in a later stage; the public surface (root transform, body_group
## pitch/roll/heave, wheel pivots, update_visuals) stays the same.

const LF := 1.36  # road-car wheelbase is split evenly, matching the physics model
const TRACK_HALF := 0.84

var spec: CarSpec
## Pitch / roll / heave are applied here so the car body leans on its "suspension".
var body_group: Node3D

var _wheel_pivots: Array[Node3D] = []  # steering pivots (rotation.y)
var _wheel_spins: Array[Node3D] = []   # spinning parts (rotation.x)
var _wheel_is_front: Array[bool] = []
var _wheel_x: Array[float] = []
var _wheel_z: Array[float] = []
var _wheel_y0: Array[float] = []
var _shadow: Decal
var fx: TyreFx
var _flame: CPUParticles3D
var tail_mat: StandardMaterial3D
var brake_disc_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D   # (also set by ImportedCarBuilder)
## Filled in by OpenWheelBuilder (open-wheel cars only).
var steering_wheel: Node3D
var tyre_ring_mat: StandardMaterial3D
var wheel_sag: float = 0.0
var driver: Node3D
var helmet_mat: StandardMaterial3D
## The helmet pivots toward the corner; the helmet camera follows it.
var head: Node3D
var head_yaw: float = 0.0
var head_pitch: float = 0.0
var head_roll: float = 0.0
## Arms from the shoulders to gloves that ride on the steering wheel.
var arms: Array[MeshInstance3D] = []
var arm_shoulders: Array[Vector3] = []
var arm_hands: Array[Vector3] = []   # grip positions in the steering wheel's own space
var rear_flap: Node3D
var front_wing: Node3D
var front_wing_pivot: Vector3 = Vector3.ZERO
var rear_wing: Node3D
var rear_wing_pivot: Vector3 = Vector3.ZERO
var flap_closed_deg: float = -28.0
var flap_open_deg: float = -4.0
var front_flaps: Array = []
var exhaust_marker: Marker3D
## The race number decals (nose and sidepods); see set_number.
var number_labels: Array[Label3D] = []


## Put the driver's race number on the car.
func set_number(n: int) -> void:
	for lab in number_labels:
		lab.text = "%d" % n


## Paint the driver's helmet (the colour chosen on the setup screen).
func set_helmet_color(c: Color) -> void:
	if helmet_mat != null:
		helmet_mat.albedo_color = c


func _init(p_spec: CarSpec) -> void:
	spec = p_spec
	name = "CarModel"
	body_group = Node3D.new()
	body_group.name = "BodyGroup"
	add_child(body_group)
	if spec.open_wheel:
		OpenWheelBuilder.build(self)
	elif spec.model_path != "":
		ImportedCarBuilder.build(self)
	else:
		_build_body()
		_build_wheels()
	_add_contact_shadow()
	_add_tyre_smoke()
	_add_fill_light()


var _blur_faces: Array[Node3D] = []            # open-wheel cars: spoke group per wheel (same order)
var _blur_mats: Array[StandardMaterial3D] = []


## Register the spoke group and blur-disc material of the wheel added last.
func add_wheel_blur(face: Node3D, blur_mat: StandardMaterial3D) -> void:
	_blur_faces.append(face)
	_blur_mats.append(blur_mat)


func add_wheel(pivot: Node3D, spin: Node3D, front: bool, x: float = 0.0, z: float = 0.0) -> void:
	_wheel_pivots.append(pivot)
	_wheel_spins.append(spin)
	_wheel_is_front.append(front)
	_wheel_x.append(x)
	_wheel_z.append(z)
	_wheel_y0.append(pivot.position.y)


func _paint(color: Color, metallic := 0.55, rough := 0.28) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	return m


func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	(parent if parent else body_group).add_child(mi)
	return mi


func _build_body() -> void:
	var paint := _paint(spec.body_color)
	var dark := _paint(spec.accent_color, 0.2, 0.5)
	var glass := _paint(Color(0.04, 0.05, 0.07), 0.9, 0.08)

	# Lower body, cabin, nose and tail
	_box(Vector3(1.88, 0.46, 4.5), Vector3(0, 0.56, 0), paint)
	_box(Vector3(1.5, 0.42, 1.95), Vector3(0, 0.97, 0.35), glass)
	_box(Vector3(1.42, 0.06, 1.7), Vector3(0, 1.2, 0.4), paint)  # roof
	_box(Vector3(1.8, 0.22, 1.2), Vector3(0, 0.74, -1.5), paint)  # bonnet
	_box(Vector3(1.9, 0.12, 0.35), Vector3(0, 0.28, -2.2), dark)   # splitter
	# Rear wing
	_box(Vector3(1.75, 0.05, 0.4), Vector3(0, 1.22, 2.1), dark)
	_box(Vector3(0.06, 0.32, 0.3), Vector3(-0.6, 1.05, 2.1), dark)
	_box(Vector3(0.06, 0.32, 0.3), Vector3(0.6, 1.05, 2.1), dark)

	# Lights
	_head_mat = StandardMaterial3D.new()
	_head_mat.albedo_color = Color(1, 1, 0.92)
	_head_mat.emission_enabled = true
	_head_mat.emission = Color(1, 0.97, 0.85)
	_head_mat.emission_energy_multiplier = 1.0
	tail_mat = StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.5, 0.02, 0.02)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1, 0.05, 0.03)
	tail_mat.emission_energy_multiplier = 1.5
	for sx in [-0.68, 0.68]:
		_box(Vector3(0.38, 0.1, 0.06), Vector3(sx, 0.7, -2.26), _head_mat)
		_box(Vector3(0.42, 0.08, 0.06), Vector3(sx, 0.78, 2.26), tail_mat)


func _build_wheels() -> void:
	var tire_mat := _paint(Color(0.03, 0.03, 0.03), 0.0, 0.85)
	var rim_mat := _paint(Color(0.55, 0.57, 0.6), 0.9, 0.3)
	var r := spec.wheel_radius

	for front in [true, false]:
		for side in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(side * TRACK_HALF, r, (-LF if front else LF))
			body_group.add_child(pivot)

			var spin := Node3D.new()
			pivot.add_child(spin)

			var tire_mesh := CylinderMesh.new()
			tire_mesh.top_radius = r
			tire_mesh.bottom_radius = r
			tire_mesh.height = 0.3
			var tire := MeshInstance3D.new()
			tire.mesh = tire_mesh
			tire.material_override = tire_mat
			tire.rotation.z = PI * 0.5  # cylinder axis Y -> X
			spin.add_child(tire)

			var rim_mesh := CylinderMesh.new()
			rim_mesh.top_radius = r * 0.62
			rim_mesh.bottom_radius = r * 0.62
			rim_mesh.height = 0.32
			var rim := MeshInstance3D.new()
			rim.mesh = rim_mesh
			rim.material_override = rim_mat
			rim.rotation.z = PI * 0.5
			spin.add_child(rim)

			# A spoke so you can actually see the wheel turning
			var spoke := BoxMesh.new()
			spoke.size = Vector3(0.34, r * 1.2, 0.07)
			var sp := MeshInstance3D.new()
			sp.mesh = spoke
			sp.material_override = tire_mat
			spin.add_child(sp)

			_wheel_pivots.append(pivot)
			_wheel_spins.append(spin)
			_wheel_is_front.append(front)


## Place the car on the road surface, aligned to the road normal and heading.
func sync_transform(physics: VehiclePhysics) -> void:
	var up := physics.road_normal
	var raw_fwd := Vector3(-sin(physics.yaw), 0, -cos(physics.yaw))
	var right := raw_fwd.cross(up).normalized()
	var fwd := up.cross(right).normalized()
	# Godot nodes face -Z, so the basis' Z column is -forward.
	global_transform = Transform3D(Basis(right, up, -fwd), physics.pos)


func update_visuals(physics: VehiclePhysics, dt: float) -> void:
	# Open-wheelers are stiff and sit on an aero platform, so they pitch and roll less,
	# while still showing crisp weight transfer under heavy braking and cornering.
	var k := 0.85 if spec.open_wheel else 1.0
	body_group.rotation.x = physics.pitch * k
	body_group.rotation.z = physics.roll * k
	body_group.position.y = physics.heave * k

	# The wheels stay on the road while the body leans on its suspension. The wheel hub is
	# moved along the body's up axis so that the tyre's lowest point stays at road height.
	var basis := body_group.basis
	var spin_rear := (physics.wheel_speed / spec.wheel_radius) * dt
	var spin_front := (physics.wheel_speed_front / spec.wheel_radius) * dt
	for i in _wheel_pivots.size():
		var piv := _wheel_pivots[i]
		if i < _wheel_y0.size():
			var y0 := _wheel_y0[i]
			var w := Vector3(_wheel_x[i], y0, _wheel_z[i])
			var d := (y0 - body_group.position.y - (basis * w).y) / maxf(basis.y.y, 0.5)
			piv.position.y = y0 + d
		var toe := 0.0
		if physics.damage_left > 0.0 or physics.damage_right > 0.0:
			# A knocked corner leaves its wheel pointing the wrong way.
			toe = (physics.damage_right if _wheel_x[i] > 0.0 else physics.damage_left) * 0.3 * signf(_wheel_x[i])
		if _wheel_is_front[i]:
			# Real open-wheel steering lock is far smaller than a road car's, so scale it for the eye.
			piv.rotation.y = physics.steer_angle * (0.5 if spec.open_wheel else 1.0) + toe
		else:
			piv.rotation.y = toe * 0.5
		_wheel_spins[i].rotation.x -= spin_front if _wheel_is_front[i] else spin_rear
		if i < _blur_faces.size():
			# Wheel spin rate in rad/s: above ~12 rad/s the spokes would strobe, so fade to a blur.
			var omega := absf((physics.wheel_speed_front if _wheel_is_front[i] else physics.wheel_speed) / spec.wheel_radius)
			var blur := smoothstep(10.0, 34.0, omega)
			for ch in _blur_faces[i].get_children():
				if ch is MeshInstance3D and ch.material_override != _blur_mats[i]:
					ch.visible = blur < 0.6
			_blur_mats[i].albedo_color.a = blur * 0.92

	_apply_damage(physics)

	var braking := physics.brake > 0.08
	tail_mat.emission_energy_multiplier = 8.5 if braking else (1.8 if spec.open_wheel else 1.5)
	if brake_disc_mat != null:
		var glow := clampf((physics.brake_temp - 0.14) / 0.85, 0.0, 1.0)
		if braking and absf(physics.speed) > 12.0:
			glow = maxf(glow, physics.brake * 0.35)
		brake_disc_mat.emission_energy_multiplier = glow * 5.0
		brake_disc_mat.emission = Color(0.92, 0.16, 0.02).lerp(Color(1.0, 0.58, 0.12), glow)

	if steering_wheel != null:
		steering_wheel.rotation.z = -physics.steer_angle * 2.2
		for i in arms.size():
			_place_limb(arms[i], arm_shoulders[i], steering_wheel.transform * arm_hands[i])
	if head != null:
		# The driver looks into the corner, leans a little with the g-force and nods under braking.
		var k_head := clampf(dt * 7.0, 0.0, 1.0)
		var look := clampf(physics.steer_angle * 1.6 + clampf(physics.g_lat, -4.0, 4.0) * 0.03, -0.6, 0.6)
		head_yaw = lerpf(head_yaw, look, k_head)
		head_roll = lerpf(head_roll, clampf(physics.g_lat * 0.02, -0.12, 0.12), k_head)
		head_pitch = lerpf(head_pitch, clampf(physics.g_long * 0.02, -0.12, 0.08), k_head)
		head.rotation = Vector3(head_pitch, head_yaw, head_roll)
	if rear_flap != null:
		# Z mode (flap up) -> X mode (flat, low drag)
		rear_flap.rotation_degrees.x = lerpf(flap_closed_deg, flap_open_deg, physics.aero_x)
	for f: Node3D in front_flaps:
		f.rotation_degrees.x = lerpf(0.0, 5.0, physics.aero_x)

	if tyre_ring_mat != null and physics.tyres != null:
		var c := physics.tyres.compound_color()
		tyre_ring_mat.albedo_color = c
		tyre_ring_mat.emission = c

	# Tyre smoke, dust and rubber marks.
	if fx != null:
		fx.update(physics, global_transform, dt)


## Stretch a unit-height cylinder between two points (arms).
func _place_limb(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.001:
		return
	var y := d / len
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP).normalized()
	var z := x.cross(y)
	mi.transform = Transform3D(Basis(x, y * len, z), (a + b) * 0.5)


## Soft contact shadow under the car (ambient occlusion between the floor and the road). The
## real-time sun shadow alone leaves the car looking like it floats; this grounds it.
func _add_contact_shadow() -> void:
	var length := spec.wheelbase + 2.3
	var width := spec.track_half * 2.0 + 0.9
	var img := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 64:
			# distance to a rounded rectangle, soft edge
			var px := (float(x) + 0.5) / 64.0 * 2.0 - 1.0
			var py := (float(y) + 0.5) / 128.0 * 2.0 - 1.0
			var qx := maxf(absf(px) - 0.45, 0.0)
			var qy := maxf(absf(py) - 0.7, 0.0)
			var d := sqrt(qx * qx + qy * qy)
			var a := clampf(1.0 - d / 0.3, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(0, 0, 0, a * 0.78))
	_shadow = Decal.new()
	_shadow.name = "ContactShadow"
	_shadow.texture_albedo = ImageTexture.create_from_image(img)
	_shadow.size = Vector3(width, 0.8, length)
	_shadow.position = Vector3(0, 0.35, 0.3 if spec.open_wheel else 0.0)
	_shadow.upper_fade = 0.2
	_shadow.lower_fade = 0.2
	add_child(_shadow)


## A soft, shadowless light that travels with the car: it lifts the bodywork and tyres out of the
## shade of the walls and the car's own shadow, like the bounce light a real car gets off the track.
func _add_fill_light() -> void:
	var l := OmniLight3D.new()
	l.name = "FillLight"
	l.position = Vector3(0.0, 2.6, spec.wheelbase * 0.5 + 1.2)
	l.omni_range = 7.5
	l.omni_attenuation = 1.3
	l.light_energy = 0.9
	l.light_color = Color(1.0, 0.96, 0.9)
	l.light_specular = 0.6
	l.shadow_enabled = false
	add_child(l)


func _add_tyre_smoke() -> void:
	if _wheel_x.is_empty():
		return
	var widths: Array[float] = []
	for i in _wheel_x.size():
		widths.append(spec.tyre_width_front if _wheel_is_front[i] else spec.tyre_width_rear)
	fx = TyreFx.new()
	add_child(fx)
	fx.build(_wheel_x, _wheel_z, widths, _wheel_is_front)


## A short flame from the exhaust (overrun pop, gearshift bang, engine catching).
func flame_burst(intensity: float) -> void:
	if exhaust_marker == null:
		return
	if _flame == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.albedo_texture = TyreFx.puff_texture()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.3, 0.3)
		quad.material = mat
		_flame = CPUParticles3D.new()
		_flame.name = "Flame"
		_flame.mesh = quad
		_flame.one_shot = true
		_flame.explosiveness = 0.85
		_flame.local_coords = false
		_flame.lifetime = 0.2
		_flame.direction = Vector3(0, 0.12, 1.0)
		_flame.spread = 10.0
		_flame.initial_velocity_min = 5.0
		_flame.initial_velocity_max = 11.0
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.9))
		curve.add_point(Vector2(1.0, 0.2))
		_flame.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
		grad.colors = PackedColorArray([Color(1.0, 0.95, 0.7, 1.0), Color(1.0, 0.5, 0.1, 0.8), Color(0.8, 0.1, 0.0, 0.0)])
		_flame.color_ramp = grad
		_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		exhaust_marker.add_child(_flame)
	_flame.amount = int(6.0 + clampf(intensity, 0.0, 1.0) * 14.0)
	_flame.restart()
	_flame.emitting = true


## Bent bodywork: the front wing droops and tilts toward the side that took the hit, and is gone
## entirely after a big one; the rear wing sags the same way.
func _apply_damage(physics: VehiclePhysics) -> void:
	_set_wing_damage(front_wing, front_wing_pivot, physics.damage_front, physics.damage_left - physics.damage_right)
	_set_wing_damage(rear_wing, rear_wing_pivot, physics.damage_rear, physics.damage_left - physics.damage_right)


func _set_wing_damage(wing: Node3D, pivot: Vector3, dmg: float, lean: float) -> void:
	if wing == null:
		return
	wing.visible = dmg < 0.97
	var tilt := dmg * 0.32 * (signf(lean) if absf(lean) > 0.02 else 1.0)
	var b := Basis.from_euler(Vector3(dmg * 0.12, 0.0, tilt))
	wing.transform = Transform3D(b, pivot - b * pivot + Vector3(0.0, -dmg * 0.07, 0.0))
