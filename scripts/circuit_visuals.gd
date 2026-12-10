class_name CircuitVisuals
extends Node3D
## Meshes for a TrackData circuit: asphalt ribbon, kerbs on the corners, gravel
## run-off, barrier walls, a start gantry and a ground plane that follows the car.
##
## Every ribbon is built from the road nodes with UV = (lateral offset in
## metres, arc length in metres); shaders/circuit_road.gdshader paints from that.
## Triangles are wound clockwise-front, as Godot expects.

const GRAVEL_OUT := CircuitWorld.ROAD_HALF + 2.4   # physics: off_road starts at ROAD_HALF + 2.4
const KERB_WIDTH := 1.3
const KERB_CURVATURE := 1.0 / 260.0  # kerbs where the corner is tighter than this radius
const KERB_PAD := 3              # extend kerbs this many nodes either side of a corner
## Physics stops the car's centre at ROAD_HALF + 3.4 (no rail); the wall sits just beyond its body.
const WALL_LAT := CircuitWorld.WALL_LAT
const WALL_HEIGHT := 1.1
const WALL_DEPTH := 0.5
const WALL_TILE := 4.0           # metres of wall per texture tile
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
## An open road: no walls, start gantry or pit lane.
var open_road: bool = false


func build(data: TrackData, start_s: float) -> void:
	_d = data
	_start_s = start_s
	_add_ground()
	var half := CircuitWorld.ROAD_HALF
	_add_mesh("Asphalt", _ribbon(-half, half, 0.0), _road_material(0))
	var gravel := _road_material(2)
	var off_pit := _pit_mask(false)       # the pit lane replaces the left run-off beside the main straight
	_add_mesh("GravelLeft", _ribbon(-GRAVEL_OUT, -half, 0.0, off_pit), gravel)
	_add_mesh("GravelRight", _ribbon(half, GRAVEL_OUT, 0.0), gravel)
	var kerb := _road_material(1)
	var mask := _kerb_mask()
	var left_mask := PackedByteArray()
	left_mask.resize(mask.size())
	for i in mask.size():
		left_mask[i] = mask[i] & off_pit[i]
	_add_mesh("KerbLeft", _ribbon(-half - KERB_WIDTH, -half, 0.012, left_mask), kerb)
	_add_mesh("KerbRight", _ribbon(half, half + KERB_WIDTH, 0.012, mask), kerb)
	if open_road:
		_add_lane_markings()
		return
	_add_walls()
	_add_pit_lane()
	_add_pit_apron()
	_add_grid_boxes()
	_add_gantry()
	_add_braking_boards()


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
	var mesh := ArrayMesh.new()
	if idx.is_empty():
		return mesh      # nothing to draw (for example, no kerbs on a road with only gentle bends)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = idx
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
	var uvs := PackedVector2Array()
	var concrete_a := Color(0.56, 0.57, 0.56)
	var concrete_b := Color(0.50, 0.51, 0.51)
	var white := Color(0.70, 0.70, 0.68)
	var red := Color(0.44, 0.07, 0.07)
	for side: float in [-1.0, 1.0]:
		for i in n:
			if side < 0.0 and (PitLane.has_wall(_rel(i)) or PitLane.has_wall(_rel(i + 1))):
				continue      # the garages stand there
			var in_corner := absf(_d.curvature[i]) > KERB_CURVATURE
			var block := floori(float(i) / WALL_BLOCK) % 2 == 0
			var col: Color
			if in_corner:
				col = red if block else white
			else:
				col = concrete_a if block else concrete_b
			var base := verts.size()
			var inner_n := Vector3.ZERO
			for e in 2:
				var k := (i + e) % n
				var yw := _d.yaw[k]
				var r := Vector2(cos(yw), -sin(yw))
				var c := Vector2(_d.px[k], _d.pz[k])
				var wl := WALL_LAT
				if side < 0.0:
					wl = maxf(WALL_LAT, PitLane.tarmac_left(_rel(k)))
				var face := c + r * (side * wl)
				var back := c + r * (side * (wl + WALL_DEPTH))
				inner_n = Vector3(-r.x * side, 0.0, -r.y * side)
				# inner face: bottom, top; then the top cap: front edge, back edge
				verts.append(Vector3(face.x, 0.0, face.y))
				verts.append(Vector3(face.x, WALL_HEIGHT, face.y))
				verts.append(Vector3(face.x, WALL_HEIGHT, face.y))
				verts.append(Vector3(back.x, WALL_HEIGHT, back.y))
				var u := float(i + e) * _d.ds / WALL_TILE
				uvs.append(Vector2(u, 1.0))
				uvs.append(Vector2(u, 0.0))
				uvs.append(Vector2(u, 0.0))
				uvs.append(Vector2(u, 0.0))
				for v in 4:
					normals.append(inner_n if v < 2 else Vector3.UP)
					colors.append(col)
			# vertex layout per segment: e0 (0..3), e1 (4..7)
			idx.append_array([base, base + 4, base + 1, base + 1, base + 4, base + 5])        # face
			idx.append_array([base + 2, base + 6, base + 3, base + 3, base + 6, base + 7])    # cap
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _wall_texture()
	mat.roughness = 0.82
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh("Walls", _to_mesh(verts, normals, uvs, colors, idx), mat, true)


## Greyscale concrete-barrier detail multiplied into the wall colour: a panel seam each WALL_TILE metres,
## a dirty band at the foot, a bright top edge, and fine grain, so a lit wall is not one flat colour.
func _wall_texture() -> ImageTexture:
	var w := 64
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for y in h:
		var v := float(y) / float(h - 1)          # 0 top .. 1 bottom
		var base := 0.95
		if v < 0.09:
			base = 1.0                             # sun-bleached top edge
		elif v > 0.82:
			base = lerpf(0.86, 0.58, (v - 0.82) / 0.18)   # dirt and tyre rub at the foot
		elif absf(v - 0.5) < 0.03:
			base = 0.8                             # horizontal joint
		for x in w:
			var g := base * (0.93 + 0.07 * rng.randf())
			if x < 2 or x > w - 3:
				g *= 0.62                          # panel seam
			img.set_pixel(x, y, Color(g, g, g))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Braking-distance boards (150 / 100 / 50 m) before every tight corner that follows a fast stretch.
## Besides telling you where to brake they give the eye something near the track to measure speed by.
func _add_braking_boards() -> void:
	var n := _d.count
	var last_corner := -1.0e9
	var red := Color(0.78, 0.1, 0.1)
	for i in n:
		var k := absf(_d.curvature[i])
		if k < 1.0 / 130.0:
			continue
		var s := float(i) * _d.ds
		if s - last_corner < 250.0:
			last_corner = s
			continue
		# Only after a fast, open stretch.
		var open_before := true
		for back in range(2, int(160.0 / _d.ds) + 2):
			if absf(_d.curvature[(i - back + n) % n]) > 1.0 / 400.0 * 2.0:
				open_before = false
				break
		last_corner = s
		if not open_before:
			continue
		for dist in [150.0, 100.0, 50.0]:
			var r := PitLane.rel(s - dist, _start_s, _d.length)
			if PitLane.in_zone(r):
				continue
			_add_board(r, WALL_LAT + 1.2, str(int(dist)), "", red, 0.0)


func _add_gantry() -> void:
	# Distant pedestrian / timing bridge down the main straight (separate from the start-lights rig).
	var smp := _d.sample(fposmod(_start_s + 130.0, _d.length))
	var p: Vector2 = smp.pos
	var root := Node3D.new()
	root.name = "BridgeGantry"
	root.position = Vector3(p.x, 0.0, p.y)
	root.rotation.y = smp.yaw
	add_child(root)

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.22, 0.24, 0.28)
	steel.metallic = 0.7
	steel.roughness = 0.38
	var board := StandardMaterial3D.new()
	board.albedo_color = Color(0.08, 0.09, 0.12)
	board.roughness = 0.45
	var accent := StandardMaterial3D.new()
	accent.albedo_color = Color(0.10, 0.32, 0.62)
	accent.roughness = 0.4

	var right_x := WALL_LAT + 1.4
	var left_x := -(PitLane.GARAGE_LAT + 0.8)
	var centre_x := (right_x + left_x) * 0.5
	var span := right_x - left_x
	for px in [left_x, right_x]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.45, 7.6, 0.45)
		pillar.mesh = pm
		pillar.material_override = steel
		pillar.position = Vector3(px, 3.8, 0.0)
		root.add_child(pillar)
	var beam := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(span + 0.6, 1.5, 1.2)
	beam.mesh = bm
	beam.material_override = board
	beam.position = Vector3(centre_x, 7.0, 0.0)
	root.add_child(beam)
	var trim := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(span + 0.65, 0.16, 1.26)
	trim.mesh = tm
	trim.material_override = accent
	trim.position = Vector3(centre_x, 6.28, 0.0)
	root.add_child(trim)


## Painted FIA-style blue track-edge run-off apron beside the main straight on the right.
func _add_pit_apron() -> void:
	var n := _d.count
	var apron_mask := PackedByteArray()
	apron_mask.resize(n)
	for i in n:
		var r := _rel(i)
		if r >= -220.0 and r <= 240.0 and absf(_d.curvature[i]) <= KERB_CURVATURE:
			apron_mask[i] = 1
	var blue_mat := StandardMaterial3D.new()
	blue_mat.albedo_color = Color(0.07, 0.24, 0.48)
	blue_mat.roughness = 0.78
	blue_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh("PitApron", _ribbon(CircuitWorld.ROAD_HALF - 0.3, CircuitWorld.ROAD_HALF + 2.35, 0.008, apron_mask), blue_mat)


## Staggered painted starting grid boxes behind the start/finish line.
func _add_grid_boxes() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col := Color(0.76, 0.76, 0.73).srgb_to_linear()
	for slot in 10:
		var s := fposmod(_start_s - 12.0 - float(slot) * 8.0, _d.length)
		var lat := -2.3 if slot % 2 == 0 else 2.3
		var smp := _d.sample(s)
		var p: Vector2 = smp.pos
		var yw: float = smp.yaw
		var r := Vector2(cos(yw), -sin(yw))
		var f := Vector2(-sin(yw), -cos(yw))
		var c := p + r * lat
		var w := 1.05
		var t := 0.10
		var leg := 1.35
		# Front bar + two side bars forming an open-back U-bracket (car nose sits inside).
		_grid_bar(st, c + f * 0.5, f, r, t, w * 2.0, col)
		_grid_bar(st, c + f * (0.5 - leg * 0.5) - r * (w - t * 0.5), f, r, leg, t, col)
		_grid_bar(st, c + f * (0.5 - leg * 0.5) + r * (w - t * 0.5), f, r, leg, t, col)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.78
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh("GridBoxes", st.commit(), mat)


func _grid_bar(st: SurfaceTool, c: Vector2, f: Vector2, r: Vector2, len_f: float, wid_r: float, col: Color) -> void:
	var hf := f * (len_f * 0.5)
	var hr := r * (wid_r * 0.5)
	var y := 0.015
	var p0 := Vector3((c - hf - hr).x, y, (c - hf - hr).y)
	var p1 := Vector3((c - hf + hr).x, y, (c - hf + hr).y)
	var p2 := Vector3((c + hf + hr).x, y, (c + hf + hr).y)
	var p3 := Vector3((c + hf - hr).x, y, (c + hf - hr).y)
	for v: Vector3 in [p0, p2, p1, p0, p3, p2]:
		st.set_color(col)
		st.set_normal(Vector3.UP)
		st.add_vertex(v)


# ---------------------------------------------------------------- pit lane

func _rel(i: int) -> float:
	return PitLane.rel(float(i) * _d.ds, _start_s, _d.length)


## 1 for segments inside (or outside) the pit-lane zone.
func _pit_mask(inside: bool) -> PackedByteArray:
	if open_road:
		var all := PackedByteArray()
		all.resize(_d.count)
		all.fill(0 if inside else 1)
		return all
	var n := _d.count
	var m := PackedByteArray()
	m.resize(n)
	for i in n:
		var a := PitLane.in_zone(_rel(i)) or PitLane.in_zone(_rel(i + 1))
		m[i] = 1 if a == inside else 0
	return m


## Segments between the two ramps, where the pit wall stands.
func _wall_mask() -> PackedByteArray:
	var n := _d.count
	var m := PackedByteArray()
	m.resize(n)
	for i in n:
		m[i] = 1 if PitLane.has_wall(_rel(i)) and PitLane.has_wall(_rel(i + 1)) else 0
	return m


## The open road's dashed centre line: a short dash every third node.
func _add_lane_markings() -> void:
	var mask := PackedByteArray()
	mask.resize(_d.count)
	for i in _d.count:
		mask[i] = 1 if i % 3 == 0 else 0
	_add_mesh("CentreDashes", _ribbon(-0.12, 0.12, 0.02, mask), _flat_material(Color(0.92, 0.92, 0.86)))


func _flat_material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## The pit lane: tarmac that widens out of the left edge of the track along the entry ramp and
## narrows back at the exit, a concrete pit wall between the ramps, painted lines and boards.
func _add_pit_lane() -> void:
	# Tarmac (the shader would draw track edge lines and the chequered line, so push them away).
	var mat := _road_material(0)
	mat.set_shader_parameter("road_half", 99.0)
	mat.set_shader_parameter("start_s", -1000.0)
	mat.set_shader_parameter("asphalt_color", Color(0.1, 0.105, 0.115))
	var zone := _pit_mask(true)
	_add_mesh("PitTarmac", _ribbon_fn(func(r: float) -> float: return -PitLane.tarmac_left(r),
			func(_r: float) -> float: return -CircuitWorld.ROAD_HALF + 0.02, 0.004, zone), mat)
	# Painted lines
	var walls := _wall_mask()
	var white := _flat_material(Color(0.92, 0.92, 0.88))
	var yellow := _flat_material(Color(0.95, 0.74, 0.08))
	_add_mesh("PitLaneDivider", _ribbon(-PitLane.FAST_LANE_LAT - 0.1, -PitLane.FAST_LANE_LAT + 0.1, 0.02, walls), white)
	_add_mesh("PitWallLine", _ribbon(-PitLane.WALL_OUT - 0.4, -PitLane.WALL_OUT - 0.22, 0.02, walls), white)
	_add_mesh("PitGarageLine", _ribbon(-PitLane.GARAGE_LAT + 0.45, -PitLane.GARAGE_LAT + 0.25, 0.02, walls), yellow)
	# Entry and exit: a white line along the track edge, so the lane reads as a separate road.
	var ramp := PackedByteArray()
	ramp.resize(_d.count)
	for i in _d.count:
		ramp[i] = 1 if zone[i] == 1 and walls[i] == 0 else 0
	_add_mesh("PitRampLine", _ribbon(-CircuitWorld.ROAD_HALF - 0.55, -CircuitWorld.ROAD_HALF - 0.4, 0.02, ramp), white)
	_add_pit_wall(walls)
	_add_pit_markings()


## A ribbon whose edges are given as functions of the distance from the start line.
func _ribbon_fn(lat_a: Callable, lat_b: Callable, y: float, mask: PackedByteArray) -> ArrayMesh:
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
		var rel := _rel(i)
		var la: float = lat_a.call(rel)
		var lb: float = lat_b.call(rel)
		var a := c + r * la
		var b := c + r * lb
		var s := float(i) * _d.ds
		verts.append(Vector3(a.x, y, a.y))
		verts.append(Vector3(b.x, y, b.y))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
		uvs.append(Vector2(la, s))
		uvs.append(Vector2(lb, s))
	for i in n:
		if mask[i] == 0:
			continue
		var a0 := 2 * i
		idx.append_array([a0, a0 + 2, a0 + 1, a0 + 1, a0 + 2, a0 + 3])
	return _to_mesh(verts, normals, uvs, PackedColorArray(), idx)


## The pit wall: a low concrete barrier with the track on one side and the lane on the other.
func _add_pit_wall(mask: PackedByteArray) -> void:
	var n := _d.count
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var h := 1.0
	var a := Color(0.78, 0.79, 0.8)
	var b := Color(0.62, 0.63, 0.66)
	for i in n:
		if mask[i] == 0:
			continue
		var col := a if floori(float(i) / 3.0) % 2 == 0 else b
		var base := verts.size()
		for e in 2:
			var k := (i + e) % n
			var yw := _d.yaw[k]
			var r := Vector2(cos(yw), -sin(yw))
			var c := Vector2(_d.px[k], _d.pz[k])
			var fi := c - r * PitLane.WALL_IN
			var fo := c - r * PitLane.WALL_OUT
			var rv := Vector3(r.x, 0.0, r.y)
			# track face (bottom, top), cap (inner, outer), pit face (top, bottom)
			var pts: Array[Vector3] = [Vector3(fi.x, 0.0, fi.y), Vector3(fi.x, h, fi.y), Vector3(fi.x, h, fi.y),
				Vector3(fo.x, h, fo.y), Vector3(fo.x, h, fo.y), Vector3(fo.x, 0.0, fo.y)]
			var nrm: Array[Vector3] = [rv, rv, Vector3.UP, Vector3.UP, -rv, -rv]
			for v in 6:
				verts.append(pts[v])
				normals.append(nrm[v])
				colors.append(col)
		for q in 3:
			var q0 := base + 2 * q
			idx.append_array([q0, q0 + 6, q0 + 1, q0 + 1, q0 + 6, q0 + 7])
		# End faces, so the wall does not look hollow where the entry and exit roads open up.
		for e in 2:
			if (e == 0 and mask[(i - 1 + n) % n] == 0) or (e == 1 and mask[(i + 1) % n] == 0):
				var k2 := (i + e) % n
				var yw2 := _d.yaw[k2]
				var r2 := Vector2(cos(yw2), -sin(yw2))
				var c2 := Vector2(_d.px[k2], _d.pz[k2])
				var a2 := c2 - r2 * PitLane.WALL_IN
				var b2 := c2 - r2 * PitLane.WALL_OUT
				var nrm2 := Vector3(-r2.y, 0.0, r2.x) * (-1.0 if e == 0 else 1.0)
				var cb := verts.size()
				verts.append_array([Vector3(a2.x, 0.0, a2.y), Vector3(a2.x, h, a2.y), Vector3(b2.x, h, b2.y), Vector3(b2.x, 0.0, b2.y)])
				for v in 4:
					normals.append(nrm2)
					colors.append(col)
				idx.append_array([cb, cb + 1, cb + 2, cb, cb + 2, cb + 3])
	var wm := StandardMaterial3D.new()
	wm.vertex_color_use_as_albedo = true
	wm.roughness = 0.8
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh("PitWall", _to_mesh(verts, normals, PackedVector2Array(), colors, idx), wm, true)


## "80" painted in the fast lane and the boards at the entry and exit.
func _add_pit_markings() -> void:
	var lane_mid := -(PitLane.WALL_OUT + PitLane.FAST_LANE_LAT) * 0.5
	for r in [PitLane.ENTRY_END + 8.0, -60.0, 70.0, 150.0, PitLane.EXIT_START - 12.0]:
		var root := _marker_root(r, lane_mid)
		var t := Label3D.new()
		t.text = "80"
		t.font = UiStyle.title()
		t.font_size = 200
		t.pixel_size = 0.014
		t.modulate = Color(0.95, 0.95, 0.92)
		t.outline_size = 0
		t.shaded = false
		t.double_sided = false
		t.rotation_degrees = Vector3(-90, 0, 0)
		t.position = Vector3(0, 0.03, 0)
		root.add_child(t)
	# Boards standing on the pit wall (never on the open ramps, where cars drive).
	var wall_top := 1.0
	_add_board(PitLane.ENTRY_START + 4.0, -(CircuitWorld.ROAD_HALF + 0.7) - 7.0, "PIT ENTRY", "", Color(0.1, 0.34, 0.95), 0.0)
	_add_board(PitLane.ENTRY_END + 6.0, -PitLane.WALL_MID, "PIT LANE", "MAX 80 km/h", Color(0.85, 0.12, 0.1), wall_top)
	_add_board(PitLane.EXIT_START - 6.0, -PitLane.WALL_MID, "PIT EXIT", "", Color(0.1, 0.34, 0.95), wall_top)
	_add_board(PitLane.EXIT_START - 90.0, -PitLane.WALL_MID, "PIT LANE", "MAX 80 km/h", Color(0.85, 0.12, 0.1), wall_top)


func _marker_root(r: float, lat: float) -> Node3D:
	var smp := _d.sample(fposmod(_start_s + r, _d.length))
	var p: Vector2 = smp.pos
	var yw: float = smp.yaw
	var rt := Vector2(cos(yw), -sin(yw))
	var q := p + rt * lat
	var root := Node3D.new()
	root.position = Vector3(q.x, 0.0, q.y)
	root.rotation.y = yw
	add_child(root)
	return root


## A board on a post, facing oncoming traffic, with one or two lines of text. `y0` is the height
## of the ground under the post (the pit wall is 1 m).
func _add_board(r: float, lat: float, top: String, bottom: String, colour: Color, y0: float) -> void:
	var root := _marker_root(r, lat)
	root.position.y = y0
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.25, 0.26, 0.3)
	steel.metallic = 0.5
	var chars := maxi(top.length(), bottom.length())
	var w := maxf(3.0, chars * 0.5 + 0.8)
	var post := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.18, 3.0, 0.18)
	post.mesh = pm
	post.material_override = steel
	post.position = Vector3(-w * 0.5 + 0.35, 1.5, 0)     # at the end of the board, out of the text
	root.add_child(post)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, 1.9 if bottom != "" else 1.1, 0.12)
	board.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = colour
	m.emission_enabled = true
	m.emission = colour
	m.emission_energy_multiplier = 0.5
	board.material_override = m
	board.position = Vector3(0, 3.4, 0)
	root.add_child(board)
	var lines: Array[String] = [top]
	if bottom != "":
		lines.append(bottom)
	for li in lines.size():
		var t := Label3D.new()
		t.text = lines[li]
		t.font = UiStyle.title()
		t.font_size = 80
		t.pixel_size = 0.0095 if li == 0 else 0.0065
		t.shaded = false
		t.outline_size = 0
		t.position = Vector3(0, 3.4 + (0.4 if bottom != "" else 0.0) - li * 0.72, 0.075)
		root.add_child(t)
