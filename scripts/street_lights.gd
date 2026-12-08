class_name StreetLights
extends Node3D
## Floodlight poles around the circuit for dusk and night. All poles and lamp
## heads are MultiMesh instances (cheap); only a small pool of real SpotLight3D
## nodes is moved along to the lamps nearest the car, because every real light
## costs fill rate.

const SPACING := 42.0           # along the lap; poles alternate sides
const POLE_LAT := 13.6          # behind the barrier wall (wall is at 11 m)
const POLE_HEIGHT := 9.5
const ARM_LENGTH := 2.6
const POOL_SIZE := 10
const LAMPS_BEHIND := 3

var _data: TrackData
var _count: int = 0
var _heads: PackedVector3Array = PackedVector3Array()
var _head_mat: StandardMaterial3D
var _pool: Array[SpotLight3D] = []
var _pool_first: int = -9999
var on: bool = false
var active_lamps: int = POOL_SIZE   # how many real lights are used (graphics preset)


func build(data: TrackData) -> void:
	_data = data
	_count = int(floorf(data.length / SPACING))
	var step := data.length / float(_count)

	var pole_xf: Array[Transform3D] = []
	var arm_xf: Array[Transform3D] = []
	var head_xf: Array[Transform3D] = []
	for i in _count:
		var smp := data.sample(float(i) * step)
		var c: Vector2 = smp.pos
		var yw: float = smp.yaw
		var side := 1.0 if i % 2 == 0 else -1.0
		var right := Vector2(cos(yw), -sin(yw))
		var base := c + right * (side * POLE_LAT)
		var tip := c + right * (side * (POLE_LAT - ARM_LENGTH))
		var basis := Basis(Vector3.UP, yw)
		pole_xf.append(Transform3D(basis, Vector3(base.x, POLE_HEIGHT * 0.5, base.y)))
		var mid := (base + tip) * 0.5
		var arm_basis := basis * Basis(Vector3.UP, 0.0)
		arm_xf.append(Transform3D(arm_basis, Vector3(mid.x, POLE_HEIGHT, mid.y)))
		head_xf.append(Transform3D(basis, Vector3(tip.x, POLE_HEIGHT - 0.1, tip.y)))
		_heads.append(Vector3(tip.x, POLE_HEIGHT - 0.3, tip.y))

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.32, 0.33, 0.36)
	pole_mat.metallic = 0.6
	pole_mat.roughness = 0.5
	var pole := CylinderMesh.new()
	pole.top_radius = 0.1
	pole.bottom_radius = 0.16
	pole.height = POLE_HEIGHT
	_add_multimesh("Poles", pole, pole_mat, pole_xf)

	var arm := BoxMesh.new()
	arm.size = Vector3(ARM_LENGTH, 0.14, 0.14)
	# the arm runs sideways in the car frame, so give it a quarter turn
	var arm_turned: Array[Transform3D] = []
	for xf in arm_xf:
		arm_turned.append(Transform3D(xf.basis, xf.origin))
	_add_multimesh("Arms", arm, pole_mat, arm_turned)

	_head_mat = StandardMaterial3D.new()
	_head_mat.albedo_color = Color(0.9, 0.9, 0.85)
	_head_mat.emission_enabled = true
	_head_mat.emission = Color(1.0, 0.93, 0.78)
	_head_mat.emission_energy_multiplier = 0.0
	var head := BoxMesh.new()
	head.size = Vector3(0.9, 0.16, 0.45)
	_add_multimesh("Heads", head, _head_mat, head_xf)

	for i in POOL_SIZE:
		var l := SpotLight3D.new()
		l.name = "Lamp%d" % i
		l.light_color = Color(1.0, 0.9, 0.72)
		l.light_energy = 40.0
		l.spot_range = 40.0
		l.spot_angle = 62.0
		l.spot_attenuation = 0.8
		l.shadow_enabled = false
		l.rotation.x = -PI * 0.5   # point straight down
		l.visible = false
		add_child(l)
		_pool.append(l)
	set_on(false)


func _add_multimesh(node_name: String, mesh: Mesh, mat: Material, xfs: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func set_on(p_on: bool) -> void:
	on = p_on
	_head_mat.emission_energy_multiplier = 12.0 if on else 0.0
	for j in _pool.size():
		_pool[j].visible = on and j < active_lamps
	_pool_first = -9999


## Real lights are expensive on weak GPUs: use fewer of them (the lamp heads still glow).
func set_active_lamps(n: int) -> void:
	active_lamps = clampi(n, 0, POOL_SIZE)
	set_on(on)


## Move the real lights to the lamps around arc length `s`. Call every frame.
func update(s: float) -> void:
	if not on or _count == 0:
		return
	var step := _data.length / float(_count)
	var k := int(roundf(s / step)) - LAMPS_BEHIND
	if k == _pool_first:
		return
	_pool_first = k
	for j in active_lamps:
		var idx := posmod(k + j, _count)
		var h := _heads[idx]
		_pool[j].global_position = h
