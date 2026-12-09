class_name Scenery
extends Node3D
## Everything around the track that is not asphalt: trees, a catch fence, grandstands full of
## spectators, the pit/paddock building with its control tower, and a ring of hazy hills on the
## horizon. All of it is generated from the circuit centre line (nothing here affects physics).
##
## Meshes are batched: one vertex-coloured mesh per building group, and MultiMeshes for the
## trees and fence posts, so the whole lot costs a handful of draw calls.

const WALL := CircuitWorld.WALL_LAT
const TREE_MIN_GAP := 30.0         # tree trunks stay this far from the centre line of any track section
const HILL_RADIUS := 1500.0
const HILL_SNAP := 60.0

var _d: TrackData
var _start_s: float = 0.0
var _rng := RandomNumberGenerator.new()
var _hills: MeshInstance3D
var _grid: Dictionary = {}          # spatial hash of track nodes
var _blocked: Array[Vector3] = []   # (x, z, radius): areas taken by buildings
var tree_positions: PackedVector3Array = PackedVector3Array()   # for the placement test
var stand_points: Array[Vector3] = []   # (x, z, home lateral offset) samples of every stand footprint
var pit_points: Array[Vector3] = []     # (x, z, home lateral offset) samples of the pit building
var stand_chunks: int = 0           # how many grandstand pieces were built (for the placement test)
var _tree_nodes: Array[MultiMeshInstance3D] = []
var _stand_nodes: Array[MeshInstance3D] = []
var _post_node: MultiMeshInstance3D
const CELL := 260.0                 # trees are batched per map cell so off-screen cells are culled


## An open road: no pit complex, stands or catch fence, and a forest close to the road on both sides.
var open_road: bool = false


func build(data: TrackData, start_s: float) -> void:
	_d = data
	_start_s = start_s
	_rng.seed = 20260518
	if open_road:
		_add_trees()
		_add_hills()
		return
	_index_track()
	_add_pit_complex()
	_add_grandstands()
	_add_fence()
	_add_trees()
	_add_hills()


## Draw distances and spectator shadows for a graphics preset (GraphicsQuality).
func set_quality(p: Dictionary) -> void:
	for n in _tree_nodes:
		n.visibility_range_end = float(p.tree_range) + CELL
	for n in _stand_nodes:
		n.visibility_range_end = float(p.stand_range)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if p.stand_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _post_node != null:
		_post_node.visibility_range_end = minf(float(p.tree_range), 380.0)


## Keep the horizon hills centred on the car so they behave like a distant backdrop.
func follow(car_pos: Vector3) -> void:
	if _hills != null:
		_hills.position = Vector3(snappedf(car_pos.x, HILL_SNAP), -2.0, snappedf(car_pos.z, HILL_SNAP))


# ---------------------------------------------------------------- helpers

func _index_track() -> void:
	for i in _d.count:
		var key := Vector2i(floori(_d.px[i] / 40.0), floori(_d.pz[i] / 40.0))
		var cell: PackedInt32Array = _grid.get(key, PackedInt32Array())
		cell.append(i)
		_grid[key] = cell      # packed arrays are copied on read, so write the cell back


## Distance from (x, z) to the nearest centre-line node.
func _dist_to_track(x: float, z: float) -> float:
	var cx := floori(x / 40.0)
	var cz := floori(z / 40.0)
	var best := INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not _grid.has(key):
				continue
			for i: int in _grid[key]:
				best = minf(best, Vector2(_d.px[i] - x, _d.pz[i] - z).distance_to(Vector2.ZERO))
	return best


func _is_blocked(x: float, z: float) -> bool:
	for b in _blocked:
		if Vector2(x - b.x, z - b.y).length() < b.z:
			return true
	return false


## World transform of the point `lat` metres to the right of the centre line at distance `s`,
## facing along the track (local -Z = direction of travel, local +X = right).
func _frame(s: float, lat: float) -> Transform3D:
	var smp := _d.sample(s)
	var p: Vector2 = smp.pos
	var yw: float = smp.yaw
	var r := Vector2(cos(yw), -sin(yw))
	var q := p + r * lat
	return Transform3D(Basis(Vector3.UP, yw), Vector3(q.x, 0.0, q.y))


func _mesh_instance(node_name: String, mesh: Mesh, mat: Material, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _vertex_color_material(rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A coloured quad given counter-clockwise as seen from outside; `n` is the outward normal.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, srgb: Color) -> void:
	var col := srgb.srgb_to_linear()   # colours below are written as ordinary sRGB values
	var cw := (b - a).cross(c - a).dot(n) < 0.0   # already clockwise from outside?
	var order: Array[Vector3] = []
	if cw:
		order.append_array([a, b, c, a, c, d])
	else:
		order.append_array([a, c, b, a, d, c])
	for v in order:
		st.set_color(col)
		st.set_normal(n)
		st.add_vertex(v)


## An axis-aligned coloured box in `xf` space (so it can sit on any rotated frame).
## `faces` is a bit mask of the sides to build (1 +x, 2 -x, 4 +y, 8 -y, 16 +z, 32 -z): hidden
## sides of the thousands of spectator boxes are left out, which cuts the vertex count a lot.
func _box(st: SurfaceTool, xf: Transform3D, centre: Vector3, size: Vector3, col: Color,
		top_col: Color = Color(-1, 0, 0), faces: int = 63) -> void:
	var h := size * 0.5
	var tc := col if top_col.r < 0.0 else top_col
	var c := centre
	var corners: Array[Vector3] = []
	for i in 8:
		corners.append(xf * (c + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)))
	var nx := xf.basis.x
	var ny := xf.basis.y
	var nz := xf.basis.z
	# index = x | y<<1 | z<<2
	if faces & 1:
		_quad(st, corners[1], corners[5], corners[7], corners[3], nx, col)       # +x
	if faces & 2:
		_quad(st, corners[4], corners[0], corners[2], corners[6], -nx, col)      # -x
	if faces & 4:
		_quad(st, corners[2], corners[3], corners[7], corners[6], ny, tc)        # +y
	if faces & 8:
		_quad(st, corners[0], corners[4], corners[5], corners[1], -ny, col)      # -y
	if faces & 16:
		_quad(st, corners[5], corners[4], corners[6], corners[7], nz, col)       # +z
	if faces & 32:
		_quad(st, corners[0], corners[1], corners[3], corners[2], -nz, col)      # -z


func _commit(st: SurfaceTool) -> ArrayMesh:
	return st.commit()


# ---------------------------------------------------------------- pit complex

## Garages and paddock building on the far side of the pit lane (left of the main straight), with
## garage doors, a glass race-control tower, the roof overhang you see on TV and the pit-wall stands.
func _add_pit_complex() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre_s := _start_s + 30.0
	var length := 420.0
	# The doors face the lane at PitLane.GARAGE_LAT + 0.4 (the front of the garage strip is 4.82 m
	# toward the track from the frame).
	var lat := -(PitLane.GARAGE_LAT + 0.4 + 4.82)
	var base := _frame(centre_s, lat)
	var wall_col := Color(0.82, 0.83, 0.86)
	var dark := Color(0.08, 0.09, 0.11)
	# Main block (3 storeys of paddock) and a lower pit-garage strip in front of it.
	_box(st, base, Vector3(-9.0, 6.0, 0.0), Vector3(14.0, 12.0, length), wall_col, Color(0.6, 0.62, 0.66))
	_box(st, base, Vector3(1.8, 2.2, 0.0), Vector3(6.0, 4.4, length), Color(0.74, 0.75, 0.78), Color(0.55, 0.57, 0.6))
	# Roof overhang above the garages
	_box(st, base, Vector3(5.5, 4.9, 0.0), Vector3(7.5, 0.35, length), Color(0.15, 0.16, 0.2))
	# Garage doors: one per 12 m, dark with a coloured team stripe.
	var n_doors := int(length / 12.0)
	var accents: Array[Color] = [Color(0.8, 0.1, 0.1), Color(0.1, 0.35, 0.8), Color(0.95, 0.55, 0.05),
		Color(0.1, 0.6, 0.45), Color(0.85, 0.85, 0.9), Color(0.55, 0.15, 0.7)]
	for i in n_doors:
		var z := -length * 0.5 + 6.0 + i * 12.0
		_box(st, base, Vector3(4.82, 1.9, z), Vector3(0.3, 3.4, 9.0), dark)
		_box(st, base, Vector3(4.86, 3.85, z), Vector3(0.3, 0.45, 9.0), accents[i % accents.size()])
	# Windows band on the paddock block
	for i in int(length / 6.0):
		var z2 := -length * 0.5 + 3.0 + i * 6.0
		_box(st, base, Vector3(-1.95, 8.2, z2), Vector3(0.2, 1.6, 4.4), Color(0.1, 0.16, 0.24))
		_box(st, base, Vector3(-1.95, 5.0, z2), Vector3(0.2, 1.6, 4.4), Color(0.1, 0.16, 0.24))
	# Race-control tower at the finish line end
	var tower := _frame(_start_s + 10.0, lat)
	_box(st, tower, Vector3(-9.0, 15.0, 0.0), Vector3(12.0, 30.0, 16.0), Color(0.78, 0.79, 0.83), Color(0.5, 0.52, 0.56))
	_box(st, tower, Vector3(-2.7, 24.0, 0.0), Vector3(0.3, 4.0, 15.0), Color(0.12, 0.2, 0.3))
	_box(st, tower, Vector3(-2.7, 19.0, 0.0), Vector3(0.3, 2.0, 15.0), Color(0.12, 0.2, 0.3))
	_box(st, tower, Vector3(-6.0, 31.0, 0.0), Vector3(18.0, 0.8, 20.0), Color(0.15, 0.16, 0.2))
	# Pit-wall stands: one timing stand per garage, sitting on the wall.
	for i in n_doors:
		var z3 := -length * 0.5 + 6.0 + i * 12.0
		var stand_s := centre_s - z3
		var stand_r := PitLane.rel(stand_s, _start_s, _d.length)
		if stand_r < PitLane.ENTRY_END + 4.0 or stand_r > PitLane.EXIT_START - 4.0:
			continue
		# On top of the wall (the car's body never reaches over it), not beside it in the lane.
		var stand := _frame(stand_s, -PitLane.WALL_MID)
		_box(st, stand, Vector3(0, 1.45, 0), Vector3(0.9, 0.9, 2.6), Color(0.1, 0.11, 0.14))
		_box(st, stand, Vector3(0, 2.05, 0), Vector3(0.8, 0.3, 2.4), accents[i % accents.size()])
	_mesh_instance("PitComplex", _commit(st), _vertex_color_material())
	_blocked.append(Vector3(base.origin.x, base.origin.z, 250.0))
	for ds in range(-200, 201, 25):
		for lat_p in [-(PitLane.WALL_MID), lat - 12.0]:
			var q := _frame(centre_s + ds, lat_p).origin
			pit_points.append(Vector3(q.x, q.z, absf(lat_p)))


# ---------------------------------------------------------------- grandstands

func _add_grandstands() -> void:
	# [distance along the lap, side (+1 right / -1 left), length, rows]
	var specs: Array = [
		[_start_s - 60.0, 1.0, 240.0, 14],
		[_start_s - 330.0, 1.0, 140.0, 10],
		[_start_s - 330.0, -1.0, 90.0, 8],
		[_start_s + 90.0, 1.0, 110.0, 10],
		[0.25 * _d.length, 1.0, 120.0, 9],
		[0.5 * _d.length, -1.0, 140.0, 9],
		[0.72 * _d.length, 1.0, 120.0, 9],
		[0.85 * _d.length, -1.0, 100.0, 8],
	]
	var built := 0
	var mat := _vertex_color_material(0.9)
	var idx := 0
	for sp: Array in specs:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := _stand(st, fposmod(sp[0] as float, _d.length), sp[1] as float, sp[2] as float, sp[3] as int)
		built += n
		if n > 0:
			_stand_nodes.append(_mesh_instance("Stand%d" % idx, _commit(st), mat, false))
		idx += 1
	stand_chunks = built


const STAND_GAP := 9.0          # barrier to the first row
const STAND_CHUNK := 8.0        # stands are built in short pieces that follow the curve of the track


## Does a stand chunk at distance `s` fit? Every point of its footprint (front row, middle, roof
## edge) must be nearer to its own piece of track than to any other piece of track.
func _stand_chunk_fits(s: float, side: float, rows: int) -> bool:
	var depth := rows * 0.95
	var lats: Array[float] = [WALL + 4.0, WALL + STAND_GAP + depth * 0.5, WALL + STAND_GAP + depth + 4.0]
	for lat in lats:
		for dz in [-STAND_CHUNK * 0.5 - 2.0, 0.0, STAND_CHUNK * 0.5 + 2.0]:
			var q := _frame(s + dz, side * lat).origin
			if _dist_to_track(q.x, q.z) < lat - 2.5:
				return false
	return true


## Build one stand as a row of chunks along the track. Chunks that would touch another piece of
## track are skipped. Returns the number of chunks built.
func _stand(st: SurfaceTool, s_mid: float, side: float, length: float, rows: int) -> int:
	var n := int(ceil(length / STAND_CHUNK))
	var built := 0
	for c in n:
		var s := s_mid - length * 0.5 + (c + 0.5) * STAND_CHUNK
		if not _stand_chunk_fits(s, side, rows):
			continue
		_stand_chunk(st, s, side, rows, c % 3 == 0)
		built += 1
	return built


func _stand_chunk(st: SurfaceTool, s: float, side: float, rows: int, pillar: bool) -> void:
	var xf := _frame(s, side * (WALL + STAND_GAP))
	var foot := rows * 0.95
	for lat in [WALL + 3.0, WALL + STAND_GAP + foot * 0.5, WALL + STAND_GAP + foot + 3.0]:
		for dz in [-STAND_CHUNK * 0.5, STAND_CHUNK * 0.5]:
			var q := _frame(s + dz, side * lat).origin
			stand_points.append(Vector3(q.x, q.z, lat))
	var len_c := STAND_CHUNK + 0.4        # a little overlap so curved stands have no gaps
	var row_depth := 0.95
	var row_h := 0.55
	var colors: Array[Color] = [
		Color(0.75, 0.15, 0.12), Color(0.15, 0.3, 0.7), Color(0.9, 0.8, 0.25), Color(0.9, 0.9, 0.92),
		Color(0.2, 0.2, 0.25), Color(0.85, 0.5, 0.15), Color(0.2, 0.55, 0.35), Color(0.6, 0.3, 0.6)]
	var spectators := int(len_c / 1.1)
	var front := 2 if side > 0.0 else 1     # the x face that looks at the track
	var depth := rows * row_depth
	var top := rows * row_h
	# The rake: one sloped concrete slab (not stacked steps, which hid the crowd behind a wall).
	var slope := atan2(top, side * depth)
	var slab_xf := xf * Transform3D(Basis(Vector3.BACK, slope), Vector3(side * depth * 0.5, top * 0.5 + 0.1, 0.0))
	_box(st, slab_xf, Vector3.ZERO, Vector3(sqrt(depth * depth + top * top), 0.3, len_c), Color(0.62, 0.62, 0.64), Color(0.7, 0.7, 0.72), 4)
	var skins: Array[Color] = [Color(0.9, 0.72, 0.58), Color(0.7, 0.5, 0.36), Color(0.45, 0.3, 0.2), Color(0.95, 0.8, 0.68)]
	for r in rows:
		var x := side * (r * row_depth + 0.5 * row_depth)
		var y := (r + 0.5) * row_h + 0.25            # the slab surface under this row
		for k in spectators:
			var z := -len_c * 0.5 + (k + 0.5) * (len_c / spectators)
			var col: Color
			if _rng.randf() < 0.18:
				col = Color(0.78, 0.78, 0.8)      # empty seat
			else:
				col = colors[_rng.randi() % colors.size()].lerp(Color(0.6, 0.55, 0.5), _rng.randf() * 0.3)
			var w := len_c / spectators * 0.78
			_box(st, xf, Vector3(x, y + 0.4, z), Vector3(0.5, 0.8, w), col, Color(-1, 0, 0), 4 | front)
			if col != Color(0.78, 0.78, 0.8):
				_box(st, xf, Vector3(x, y + 0.93, z), Vector3(0.26, 0.26, 0.26), skins[_rng.randi() % skins.size()], Color(-1, 0, 0), 4 | front)
	_box(st, xf, Vector3(side * (depth + 0.3), top * 0.5, 0.0), Vector3(0.6, top + 1.5, len_c), Color(0.7, 0.7, 0.72), Color(-1, 0, 0), 15)
	var roof_y := top + 3.6
	_box(st, xf, Vector3(side * (depth * 0.55), roof_y, 0.0), Vector3(depth * 1.15, 0.35, len_c), Color(0.86, 0.87, 0.9), Color(0.92, 0.93, 0.95), 15)
	if pillar:
		_box(st, xf, Vector3(side * (depth + 0.2), roof_y * 0.5, 0.0), Vector3(0.4, roof_y, 0.4), Color(0.3, 0.31, 0.35))
	if pillar:
		_blocked.append(Vector3(xf.origin.x, xf.origin.z, STAND_CHUNK * 1.5 + depth * 0.6 + 12.0))


# ---------------------------------------------------------------- catch fence

## Posts every few metres on top of the barrier, and a wire-mesh ribbon between them.
func _add_fence() -> void:
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.12, 4.2, 0.12)
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_color = Color(0.32, 0.34, 0.38)
	post_mat.metallic = 0.6
	post_mat.roughness = 0.5

	var n := _d.count
	var posts: Array[Transform3D] = []
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var h0 := 1.1
	var h1 := 4.0
	var step := 2           # a post every 2 nodes
	for side: float in [-1.0, 1.0]:
		var skip: Array[bool] = []   # fence nodes inside the pit-lane zone
		var first := verts.size()
		for i in range(0, n + 1, step):
			var k := i % n
			var yw := _d.yaw[k]
			var r := Vector2(cos(yw), -sin(yw))
			var c := Vector2(_d.px[k], _d.pz[k]) + r * (side * (WALL + 0.25))
			var in_pit := side < 0.0 and PitLane.in_zone(PitLane.rel(float(i) * _d.ds, _start_s, _d.length))
			skip.append(in_pit)
			verts.append(Vector3(c.x, h0, c.y))
			verts.append(Vector3(c.x, h1, c.y))
			var s := float(i) * _d.ds
			uvs.append(Vector2(s, h0))
			uvs.append(Vector2(s, h1))
			if i < n and not in_pit:
				posts.append(Transform3D(Basis(), Vector3(c.x, 2.1, c.y)))
		var segs := (verts.size() - first) / 2 - 1
		for j in segs:
			if skip[j] or skip[j + 1]:
				continue
			var a := first + 2 * j
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var fence_mesh := ArrayMesh.new()
	fence_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://shaders/catch_fence.gdshader")
	_mesh_instance("FenceMesh", fence_mesh, fm, false)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = post_mesh
	mm.instance_count = posts.size()
	for i in posts.size():
		mm.set_instance_transform(i, posts[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FencePosts"
	mmi.multimesh = mm
	mmi.material_override = post_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 380.0
	_post_node = mmi
	add_child(mmi)


# ---------------------------------------------------------------- trees

func _add_trees() -> void:
	var round_tree := _tree_mesh(false)
	var tall_tree := _tree_mesh(true)
	var mat := _vertex_color_material(0.95)
	var xfs: Array[Array] = [[], []]
	var cols: Array[Array] = [[], []]
	var s := 0.0
	var station := 18.0 if open_road else 11.0
	while s < _d.length:
		for side: float in [-1.0, 1.0]:
			for k in 4:
				var lat := side * (WALL + 17.0 + _rng.randf() * _rng.randf() * 85.0)
				if open_road:
					# Close to the road at first, thinning out; a dense band at the invisible limit keeps the eye in.
					lat = side * (CircuitWorld.ROAD_HALF + 8.0 + _rng.randf() * _rng.randf() * 52.0) if k < 3 \
						else side * (CircuitWorld.OPEN_ROAD_WALL_LAT - 6.0 + _rng.randf() * 14.0)
				var xf := _frame(s + _rng.randf_range(-9.0, 9.0), lat)
				var p := xf.origin
				if not open_road:
					if _is_blocked(p.x, p.z):
						continue
					if _dist_to_track(p.x, p.z) < TREE_MIN_GAP:
						continue
				var kind := 1 if _rng.randf() < 0.3 else 0
				var sc := _rng.randf_range(0.7, 1.35)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(sc, sc * _rng.randf_range(0.9, 1.25), sc))
				xfs[kind].append(Transform3D(basis, p))
				tree_positions.append(p)
				var tint := _rng.randf_range(0.75, 1.2)
				cols[kind].append(Color(tint * _rng.randf_range(0.9, 1.1), tint, tint * _rng.randf_range(0.8, 1.0)))
		s += station
	var meshes: Array[Mesh] = [round_tree, tall_tree]
	# One MultiMesh per map cell and tree kind: the renderer culls whole cells that are behind the
	# camera or beyond the draw distance (a single MultiMesh would always draw all 2500 trees).
	var buckets: Dictionary = {}
	for kind in 2:
		for i in xfs[kind].size():
			var o: Vector3 = (xfs[kind][i] as Transform3D).origin
			var key := Vector3i(int(floorf(o.x / CELL)), int(floorf(o.z / CELL)), kind)
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append(i)
	for key: Vector3i in buckets:
		var ids: Array = buckets[key]
		var kind: int = key.z
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[kind]
		mm.instance_count = ids.size()
		for j in ids.size():
			mm.set_instance_transform(j, xfs[kind][ids[j]])
			mm.set_instance_color(j, cols[kind][ids[j]])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Trees_%d_%d_%d" % [key.x, key.y, kind]
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 900.0
		_tree_nodes.append(mmi)
		add_child(mmi)


## Low-poly tree: a tapered trunk and either a lumpy round crown or a stack of cones.
func _tree_mesh(conifer: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.28, 0.2, 0.13)
	_cone(st, Vector3(0, 0, 0), 0.32, 0.16, 3.2, bark, 7)
	if conifer:
		var g := Color(0.1, 0.3, 0.14)
		_cone(st, Vector3(0, 1.8, 0), 2.0, 0.0, 3.4, g, 9)
		_cone(st, Vector3(0, 3.6, 0), 1.6, 0.0, 3.0, g.lightened(0.06), 9)
		_cone(st, Vector3(0, 5.2, 0), 1.1, 0.0, 2.6, g.lightened(0.12), 9)
	else:
		var g := Color(0.2, 0.42, 0.16)
		_blob(st, Vector3(0, 4.6, 0), 2.6, 2.1, g)
		_blob(st, Vector3(1.3, 3.9, 0.5), 1.7, 1.4, g.lightened(0.1))
		_blob(st, Vector3(-1.1, 4.2, -0.6), 1.8, 1.5, g.darkened(0.08))
	return st.commit()


## A cone/frustum standing on `base`, pointing up.
func _cone(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, col: Color, sides: int) -> void:
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var b0 := base + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := base + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := base + Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := base + Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var n := Vector3(cos((a0 + a1) * 0.5), 0.35, sin((a0 + a1) * 0.5)).normalized()
		_quad(st, b0, t0, t1, b1, n, col)


## A squashed low-poly sphere (UV sphere with few rings) with slightly darker underside.
func _blob(st: SurfaceTool, centre: Vector3, rx: float, ry: float, col: Color) -> void:
	var rings := 4
	var segs := 8
	for i in rings:
		var p0 := PI * float(i) / float(rings)
		var p1 := PI * float(i + 1) / float(rings)
		for j in segs:
			var a0 := TAU * float(j) / float(segs)
			var a1 := TAU * float(j + 1) / float(segs)
			var v00 := centre + Vector3(sin(p0) * cos(a0) * rx, cos(p0) * ry, sin(p0) * sin(a0) * rx)
			var v01 := centre + Vector3(sin(p0) * cos(a1) * rx, cos(p0) * ry, sin(p0) * sin(a1) * rx)
			var v10 := centre + Vector3(sin(p1) * cos(a0) * rx, cos(p1) * ry, sin(p1) * sin(a0) * rx)
			var v11 := centre + Vector3(sin(p1) * cos(a1) * rx, cos(p1) * ry, sin(p1) * sin(a1) * rx)
			var mid := (v00 + v01 + v10 + v11) * 0.25 - centre
			var n := Vector3(mid.x / rx, mid.y / ry, mid.z / rx).normalized()
			var shade := col.lerp(col.darkened(0.35), clampf(0.5 - n.y * 0.5, 0.0, 1.0))
			_quad(st, v00, v10, v11, v01, n, shade)


# ---------------------------------------------------------------- horizon hills

func _add_hills() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	noise.seed = 7
	var segs := 180
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var rows := 5
	for r in rows + 1:
		var t := float(r) / float(rows)
		for j in segs + 1:
			var a := TAU * float(j) / float(segs)
			# Height profile along the ring (periodic noise: sample on a circle).
			var h_ring := 50.0 + 90.0 * (noise.get_noise_2d(cos(a) * 1.4, sin(a) * 1.4) * 0.5 + 0.5)
			var rad := HILL_RADIUS + t * 230.0
			var h := h_ring * (1.0 - t * t) if t > 0.0 else 0.0
			verts.append(Vector3(cos(a) * rad, h, sin(a) * rad))
			var c := Color(0.2, 0.32, 0.22).lerp(Color(0.36, 0.46, 0.32), clampf(h / 140.0, 0.0, 1.0))
			cols.append(c.srgb_to_linear())
			norms.append(Vector3(-cos(a) * 0.45, 1.0, -sin(a) * 0.45).normalized())
	for r in rows:
		for j in segs:
			var a0 := r * (segs + 1) + j
			var b0 := (r + 1) * (segs + 1) + j
			idx.append_array([a0, a0 + 1, b0, b0, a0 + 1, b0 + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	_hills = _mesh_instance("Hills", mesh, mat, false)
