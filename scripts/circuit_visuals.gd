class_name CircuitVisuals
extends Node3D
## Meshes for a TrackData circuit: asphalt ribbon, kerbs on the corners, gravel
## run-off, barrier walls, a start gantry and a ground plane that follows the car.
##
## Every ribbon is built from the road nodes with UV = (lateral offset in
## metres, arc length in metres); shaders/circuit_road.gdshader paints from that.
## Triangles are wound clockwise-front, as Godot expects.

const GRAVEL_OUT := 9.0          # physics: off_road starts at ROAD_HALF + 2.4
const KERB_WIDTH := 1.3
const KERB_CURVATURE := 1.0 / 260.0  # kerbs where the corner is tighter than this radius
const KERB_PAD := 3              # extend kerbs this many nodes either side of a corner
## Physics stops the car's centre at ROAD_HALF + 3.4 (no rail); the wall sits just beyond its body.
const WALL_LAT := CircuitWorld.WALL_LAT
const WALL_HEIGHT := 1.1
const WALL_DEPTH := 0.5
const WALL_BLOCK := 2            # segments per red/white block
const GROUND_SIZE := 3200.0
const GROUND_SNAP := 24.0

const ROAD_SHADER := preload("res://shaders/circuit_road.gdshader")
const GROUND_SHADER := preload("res://shaders/circuit_ground.gdshader")
## CC0 photo textures from Poly Haven (see assets/textures/LICENSE.md).
const TEX_ASPHALT := preload("res://assets/textures/asphalt_02_diff_1k.jpg")
const TEX_ASPHALT_N := preload("res://assets/textures/asphalt_02_nor_1k.jpg")
const TEX_GRAVEL := preload("res://assets/textures/gravel_floor_02_diff_1k.jpg")
const TEX_GRAVEL_N := preload("res://assets/textures/gravel_floor_02_nor_1k.jpg")
const TEX_GRASS := preload("res://assets/textures/leafy_grass_diff_1k.jpg")
const TEX_GRASS_N := preload("res://assets/textures/leafy_grass_nor_1k.jpg")

var _d: TrackData
var _start_s: float = 0.0
var _ground: MeshInstance3D


func build(data: TrackData, start_s: float) -> void:
	_d = data
	_start_s = start_s
	_add_ground()
	var half := CircuitWorld.ROAD_HALF
	_add_mesh("Asphalt", _ribbon(-half, half, 0.0), _road_material(0))
	var gravel := _road_material(2)
	_add_mesh("GravelLeft", _ribbon(-GRAVEL_OUT, -half, 0.0), gravel)
	_add_mesh("GravelRight", _ribbon(half, GRAVEL_OUT, 0.0), gravel)
	var kerb := _road_material(1)
	var mask := _kerb_mask()
	_add_mesh("KerbLeft", _ribbon(-half - KERB_WIDTH, -half, 0.012, mask), kerb)
	_add_mesh("KerbRight", _ribbon(half, half + KERB_WIDTH, 0.012, mask), kerb)
	_add_walls()
	_add_gantry()


## Keep the ground plane centred under the car. Call every frame.
func follow(car_pos: Vector3) -> void:
	_ground.position = Vector3(snappedf(car_pos.x, GROUND_SNAP), -0.05, snappedf(car_pos.z, GROUND_SNAP))


# ---------------------------------------------------------------- materials

func _road_material(kind: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = ROAD_SHADER
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("road_half", CircuitWorld.ROAD_HALF)
	m.set_shader_parameter("start_s", _start_s)
	m.set_shader_parameter("asphalt_tex", TEX_ASPHALT)
	m.set_shader_parameter("asphalt_nor", TEX_ASPHALT_N)
	m.set_shader_parameter("gravel_tex", TEX_GRAVEL)
	m.set_shader_parameter("gravel_nor", TEX_GRAVEL_N)
	return m


func _add_mesh(node_name: String, mesh: Mesh, mat: Material, shadows := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _add_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	var m := ShaderMaterial.new()
	m.shader = GROUND_SHADER
	m.set_shader_parameter("grass_tex", TEX_GRASS)
	m.set_shader_parameter("grass_nor", TEX_GRASS_N)
	_ground = _add_mesh("Ground", plane, m)


# ---------------------------------------------------------------- ribbons

## A strip between two lateral offsets (negative = left of travel). When `mask`
## is given, only segments flagged in it are drawn.
func _ribbon(lat_a: float, lat_b: float, y: float, mask: PackedByteArray = PackedByteArray()) -> ArrayMesh:
	var n := _d.count
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in n + 1:
		var k := i % n
		var yw := _d.yaw[k]
		var r := Vector2(cos(yw), -sin(yw))
		var c := Vector2(_d.px[k], _d.pz[k])
		var a := c + r * lat_a
		var b := c + r * lat_b
		var s := float(i) * _d.ds
		verts.append(Vector3(a.x, y, a.y))
		verts.append(Vector3(b.x, y, b.y))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(lat_a, s))
		uvs.append(Vector2(lat_b, s))
	for i in n:
		if not mask.is_empty() and mask[i] == 0:
			continue
		var a0 := 2 * i
		var b0 := a0 + 1
		var a1 := a0 + 2
		var b1 := a0 + 3
		idx.append_array([a0, a1, b0, b0, a1, b1])
	return _to_mesh(verts, normals, uvs, PackedColorArray(), idx)


func _to_mesh(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array,
		colors: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Segments next to a tight corner get kerbs.
func _kerb_mask() -> PackedByteArray:
	var n := _d.count
	var tight := PackedByteArray()
	tight.resize(n)
	for i in n:
		if absf(_d.curvature[i]) > KERB_CURVATURE:
			for k in range(-KERB_PAD, KERB_PAD + 1):
				tight[posmod(i + k, n)] = 1
	return tight


# ---------------------------------------------------------------- walls and gantry

func _add_walls() -> void:
	var n := _d.count
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var white := Color(0.86, 0.86, 0.84)
	var red := Color(0.72, 0.08, 0.07)
	for side: float in [-1.0, 1.0]:
		for i in n:
			var col := red if floori(float(i) / WALL_BLOCK) % 2 == 0 else white
			var base := verts.size()
			var inner_n := Vector3.ZERO
			for e in 2:
				var k := (i + e) % n
				var yw := _d.yaw[k]
				var r := Vector2(cos(yw), -sin(yw))
				var c := Vector2(_d.px[k], _d.pz[k])
				var face := c + r * (side * WALL_LAT)
				var back := c + r * (side * (WALL_LAT + WALL_DEPTH))
				inner_n = Vector3(-r.x * side, 0.0, -r.y * side)
				# inner face: bottom, top; then the top cap: front edge, back edge
				verts.append(Vector3(face.x, 0.0, face.y))
				verts.append(Vector3(face.x, WALL_HEIGHT, face.y))
				verts.append(Vector3(face.x, WALL_HEIGHT, face.y))
				verts.append(Vector3(back.x, WALL_HEIGHT, back.y))
				for v in 4:
					normals.append(inner_n if v < 2 else Vector3.UP)
					colors.append(col)
			# vertex layout per segment: e0 (0..3), e1 (4..7)
			idx.append_array([base, base + 4, base + 1, base + 1, base + 4, base + 5])        # face
			idx.append_array([base + 2, base + 6, base + 3, base + 3, base + 6, base + 7])    # cap
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh("Walls", _to_mesh(verts, normals, PackedVector2Array(), colors, idx), mat, true)


func _add_gantry() -> void:
	var smp := _d.sample(_start_s)
	var p: Vector2 = smp.pos
	var root := Node3D.new()
	root.name = "StartGantry"
	root.position = Vector3(p.x, 0.0, p.y)
	root.rotation.y = smp.yaw
	add_child(root)

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.2, 0.21, 0.24)
	steel.metallic = 0.6
	steel.roughness = 0.4
	var screen := StandardMaterial3D.new()
	screen.albedo_color = Color(0.05, 0.05, 0.06)
	screen.emission_enabled = true
	screen.emission = Color(1.0, 0.18, 0.12)
	screen.emission_energy_multiplier = 1.6

	var reach := WALL_LAT + 1.4
	for side: float in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.6, 7.0, 0.6)
		pillar.mesh = pm
		pillar.material_override = steel
		pillar.position = Vector3(side * reach, 3.5, 0.0)
		root.add_child(pillar)
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(reach * 2.0 + 0.6, 1.3, 0.8)
	beam.mesh = bm
	beam.material_override = steel
	beam.position = Vector3(0.0, 6.6, 0.0)
	root.add_child(beam)
	var strip := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(reach * 1.6, 0.35, 0.1)
	strip.mesh = sm
	strip.material_override = screen
	strip.position = Vector3(0.0, 6.6, 0.45)
	strip.rotation.y = PI  # emissive face looks back at oncoming cars
	root.add_child(strip)
