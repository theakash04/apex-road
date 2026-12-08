class_name FlatRoad
extends Node3D
## Stage-1 test track: a perfectly straight, flat road running down -Z with
## guardrails on both sides and a slalom of barrels to bump into.
##
## It implements the same "world" interface the physics expects from the
## endless road that replaces it in stage 2:
##   ROAD_HALF, project_onto_road(x, z, idx), get_nearby_colliders(idx)

const ROAD_HALF := 6.6
const RAIL_OFFSET := ROAD_HALF + 0.65
const SPAN := 1400.0          # length of the visible strip that follows the car
const SNAP := 12.0            # strip snaps in multiples of this (keeps posts seamless)
const POST_SPACING := 4.0
const BUCKET_LEN := 20.0      # props are bucketed by distance for cheap lookup
const NODE_LEN := 5.0         # one "road node" every 5 m, like the original
## The open-wheel cars use rigid barrier contact at `wall_lat`; the test road is an open field for
## them (so grip tests are not cut short), the road cars keep the original soft guardrails.
var wall_lat: float = 10000.0

var _strip: Node3D
var _buckets: Dictionary = {}  # int bucket -> Array[Vector3(x, z, r)]


func _ready() -> void:
	_strip = Node3D.new()
	_strip.name = "Strip"
	add_child(_strip)
	_build_ground()
	_build_rails()
	_build_slalom()


## Keep the strip centred under the car. Call every frame.
func follow(car_pos: Vector3) -> void:
	_strip.position = Vector3(0, 0, snappedf(car_pos.z, SNAP))


# ---------------- world interface used by VehiclePhysics ----------------

func project_onto_road(x: float, z: float, _hint_idx: int) -> RoadProjection:
	var p := RoadProjection.new()
	p.node_idx = maxi(0, int(floorf(-z / NODE_LEN)))
	p.lat_offset = x
	p.ground_y = 0.0
	p.up = Vector3.UP
	p.right = Vector3.RIGHT
	p.tangent = Vector3(0, 0, -1)
	p.curvature = 0.0
	p.lat_slope = 0.0
	p.has_left_rail = true
	p.has_right_rail = true
	return p


func get_nearby_colliders(node_idx: int) -> Array:
	var b := int(floorf(float(node_idx) * NODE_LEN / BUCKET_LEN))
	var out: Array = []
	for k in [b - 1, b, b + 1]:
		if _buckets.has(k):
			out.append_array(_buckets[k])
	return out


# ---------------- visuals ----------------

func _build_ground() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(SPAN, SPAN)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/road_ground.gdshader")
	mat.set_shader_parameter("road_half", ROAD_HALF)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_strip.add_child(mi)


func _build_rails() -> void:
	var rail_mat := StandardMaterial3D.new()
	rail_mat.albedo_color = Color(0.66, 0.68, 0.72)
	rail_mat.metallic = 0.85
	rail_mat.roughness = 0.38

	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.42, 0.40, 0.38)
	post_mat.roughness = 0.8

	var beam := BoxMesh.new()
	beam.size = Vector3(0.08, 0.34, SPAN)
	var post := BoxMesh.new()
	post.size = Vector3(0.14, 0.95, 0.14)

	var count := int(SPAN / POST_SPACING)
	for side in [-1.0, 1.0]:
		var x: float = side * RAIL_OFFSET
		var b := MeshInstance3D.new()
		b.mesh = beam
		b.material_override = rail_mat
		b.position = Vector3(x, 0.68, 0)
		_strip.add_child(b)

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = post
		mm.instance_count = count
		var first_z := -SPAN * 0.5
		for i in count:
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x + side * 0.1, 0.475, first_z + i * POST_SPACING)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = post_mat
		_strip.add_child(mmi)


## A slalom of barrels on the shoulders, one every 90 m, alternating sides,
## so there is something to dodge (and hit) while testing the physics.
func _build_slalom() -> void:
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.42
	barrel.bottom_radius = 0.42
	barrel.height = 0.95
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.16, 0.1)
	red.roughness = 0.55

	var props := Node3D.new()
	props.name = "Props"
	add_child(props)

	var side := 1.0
	for i in range(1, 60):
		var z := -90.0 * i
		var x := side * 3.2
		side = -side
		var mi := MeshInstance3D.new()
		mi.mesh = barrel
		mi.material_override = red
		mi.position = Vector3(x, 0.475, z)
		props.add_child(mi)
		var key := int(floorf(-z / BUCKET_LEN))
		if not _buckets.has(key):
			_buckets[key] = []
		_buckets[key].append(Vector3(x, z, 0.45))
