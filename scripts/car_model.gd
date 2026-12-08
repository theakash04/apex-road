class_name CarModel
extends Node3D
## PLACEHOLDER car body built from primitives so stage 1 has something to
## drive. The original's lofted-shell coachwork (buildLoftedShell / CarModel)
## is ported in a later stage; the public surface (root transform, body_group
## pitch/roll/heave, wheel pivots, update_visuals) stays the same.

const LF := 1.36  # wheelbase is split evenly, matching the physics model
const TRACK_HALF := 0.84

var spec: CarSpec
## Pitch / roll / heave are applied here so the car body leans on its "suspension".
var body_group: Node3D

var _wheel_pivots: Array[Node3D] = []  # steering pivots (rotation.y)
var _wheel_spins: Array[Node3D] = []   # spinning parts (rotation.x)
var _wheel_is_front: Array[bool] = []
var _tail_mat: StandardMaterial3D
var _head_mat: StandardMaterial3D


func _init(p_spec: CarSpec) -> void:
	spec = p_spec
	name = "CarModel"
	body_group = Node3D.new()
	body_group.name = "BodyGroup"
	add_child(body_group)
	_build_body()
	_build_wheels()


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
	_tail_mat = StandardMaterial3D.new()
	_tail_mat.albedo_color = Color(0.5, 0.02, 0.02)
	_tail_mat.emission_enabled = true
	_tail_mat.emission = Color(1, 0.05, 0.03)
	_tail_mat.emission_energy_multiplier = 1.5
	for sx in [-0.68, 0.68]:
		_box(Vector3(0.38, 0.1, 0.06), Vector3(sx, 0.7, -2.26), _head_mat)
		_box(Vector3(0.42, 0.08, 0.06), Vector3(sx, 0.78, 2.26), _tail_mat)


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
	body_group.rotation.x = physics.pitch
	body_group.rotation.z = physics.roll
	body_group.position.y = physics.heave

	var spin_delta := (physics.wheel_speed / spec.wheel_radius) * dt
	for i in _wheel_pivots.size():
		if _wheel_is_front[i]:
			_wheel_pivots[i].rotation.y = physics.steer_angle
		_wheel_spins[i].rotation.x -= spin_delta

	var braking := physics.brake > 0.08
	_tail_mat.emission_energy_multiplier = 7.5 if braking else 1.5
