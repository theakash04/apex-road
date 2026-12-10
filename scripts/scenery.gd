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

func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2, n: Vector3, srgb: Color) -> void:
	var col := srgb.srgb_to_linear()
	var cw := (b - a).cross(c - a).dot(n) < 0.0
	var pts: Array[Vector3]
	var uvs: Array[Vector2]
	if cw:
		pts = [a, b, c, a, c, d]
		uvs = [uva, uvb, uvc, uva, uvc, uvd]
	else:
		pts = [a, c, b, a, d, c]
		uvs = [uva, uvc, uvb, uva, uvd, uvc]
	for i in 6:
		st.set_color(col)
		st.set_normal(n)
		st.set_uv(uvs[i])
		st.add_vertex(pts[i])


## Garages and paddock building on the far side of the pit lane (left of the main straight), with
## ribbed roller doors, reflective curtain-wall glass, a race-control tower and slim timing stands.
func _add_pit_complex() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glass_st := SurfaceTool.new()
	glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre_s := _start_s + 30.0
	var length := 420.0
	var lat := -(PitLane.GARAGE_LAT + 0.4 + 4.82)
	var base := _frame(centre_s, lat)
	var wall_col := Color(0.76, 0.75, 0.72)
	var trim_col := Color(0.16, 0.17, 0.19)
	var roof_col := Color(0.42, 0.44, 0.47)
	var shutter_col := Color(0.60, 0.62, 0.65)
	var shutter_rib := Color(0.38, 0.40, 0.43)
	var dark_recess := Color(0.06, 0.07, 0.09)

	# Main 3-storey paddock block and lower pit-garage strip in front.
	_box(st, base, Vector3(-9.0, 6.2, 0.0), Vector3(14.0, 12.4, length), wall_col, roof_col)
	_box(st, base, Vector3(1.8, 2.2, 0.0), Vector3(6.0, 4.4, length), Color(0.70, 0.70, 0.68), Color(0.48, 0.50, 0.52))
	# Structural dark fascia bands & canopy overhang with steel support posts.
	_box(st, base, Vector3(5.2, 4.65, 0.0), Vector3(7.2, 0.28, length), trim_col, Color(0.32, 0.34, 0.37))
	_box(st, base, Vector3(-1.95, 12.2, 0.0), Vector3(0.4, 0.6, length), trim_col)
	_box(st, base, Vector3(-1.95, 6.7, 0.0), Vector3(0.3, 0.45, length), trim_col)
	for i in int(length / 24.0) + 1:
		var zp := -length * 0.5 + i * 24.0
		_box(st, base, Vector3(8.2, 2.3, zp), Vector3(0.18, 4.6, 0.18), trim_col)

	# Ribbed roller garage doors: one per 12 m with subtle muted header strips.
	var n_doors := int(length / 12.0)
	var accents: Array[Color] = [
		Color(0.56, 0.13, 0.12), Color(0.13, 0.28, 0.56), Color(0.62, 0.38, 0.10),
		Color(0.14, 0.42, 0.34), Color(0.58, 0.58, 0.60), Color(0.36, 0.18, 0.46),
	]
	for i in n_doors:
		var z := -length * 0.5 + 6.0 + i * 12.0
		_box(st, base, Vector3(4.81, 1.9, z), Vector3(0.24, 3.4, 9.0), dark_recess)
		_box(st, base, Vector3(4.86, 2.15, z), Vector3(0.20, 2.8, 8.6), shutter_col)
		for rib in 4:
			_box(st, base, Vector3(4.92, 1.15 + rib * 0.65, z), Vector3(0.12, 0.12, 8.55), shutter_rib)
		_box(st, base, Vector3(4.88, 3.85, z), Vector3(0.26, 0.34, 9.0), accents[i % accents.size()])

	# Reflective curtain-wall glass bands on 2nd & 3rd floor paddock suites + vertical mullions.
	_box(glass_st, base, Vector3(-1.92, 8.4, 0.0), Vector3(0.14, 2.3, length - 4.0), Color(0.1, 0.14, 0.18))
	_box(glass_st, base, Vector3(-1.92, 5.4, 0.0), Vector3(0.14, 1.8, length - 4.0), Color(0.1, 0.14, 0.18))
	for i in int(length / 6.0):
		var z2 := -length * 0.5 + 3.0 + i * 6.0
		_box(st, base, Vector3(-1.82, 8.4, z2), Vector3(0.12, 2.35, 0.16), trim_col)
		_box(st, base, Vector3(-1.82, 5.4, z2), Vector3(0.12, 1.85, 0.16), trim_col)

	# Race-control tower near the finish line with reflective glass decks.
	var tower := _frame(_start_s + 10.0, lat)
	_box(st, tower, Vector3(-9.0, 15.0, 0.0), Vector3(12.0, 30.0, 16.0), Color(0.72, 0.72, 0.70), roof_col)
	_box(glass_st, tower, Vector3(-6.0, 24.0, 0.0), Vector3(7.0, 4.2, 16.4), Color(0.1, 0.14, 0.18))
	_box(glass_st, tower, Vector3(-6.0, 18.8, 0.0), Vector3(6.6, 2.2, 16.2), Color(0.1, 0.14, 0.18))
	_box(st, tower, Vector3(-6.0, 26.6, 0.0), Vector3(18.0, 0.6, 20.0), trim_col, roof_col)
	_box(st, tower, Vector3(-6.0, 31.2, 0.0), Vector3(19.0, 0.5, 21.0), trim_col, roof_col)

	# Compact pit-wall timing stands along the wall.
	for i in n_doors:
		var z3 := -length * 0.5 + 6.0 + i * 12.0
		var stand_s := centre_s - z3
		var stand_r := PitLane.rel(stand_s, _start_s, _d.length)
		if stand_r < PitLane.ENTRY_END + 4.0 or stand_r > PitLane.EXIT_START - 4.0:
			continue
		var stand := _frame(stand_s, -PitLane.WALL_MID)
		_box(st, stand, Vector3(0, 1.32, 0), Vector3(0.65, 0.65, 2.2), trim_col)
		_box(st, stand, Vector3(0, 2.15, 0), Vector3(0.85, 0.08, 2.4), trim_col)
		_box(st, stand, Vector3(0.3, 1.72, 0), Vector3(0.08, 0.25, 2.0), accents[i % accents.size()])

	_mesh_instance("PitComplex", _commit(st), _vertex_color_material(0.82))
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.05, 0.08, 0.11)
	glass_mat.metallic = 0.88
	glass_mat.roughness = 0.08
	glass_mat.clearcoat_enabled = true
	glass_mat.clearcoat = 0.7
	_mesh_instance("PitGlass", _commit(glass_st), glass_mat, false)

	_blocked.append(Vector3(base.origin.x, base.origin.z, 250.0))
	for ds in range(-200, 201, 25):
		for lat_p in [-(PitLane.WALL_MID), lat - 12.0]:
			var q := _frame(centre_s + ds, lat_p).origin
			pit_points.append(Vector3(q.x, q.z, absf(lat_p)))


# ---------------------------------------------------------------- grandstands

static func _crowd_texture() -> ImageTexture:
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var palette: Array[Color] = [
		Color(0.24, 0.26, 0.30), Color(0.45, 0.16, 0.15), Color(0.18, 0.28, 0.44),
		Color(0.55, 0.52, 0.48), Color(0.32, 0.34, 0.28), Color(0.60, 0.44, 0.18),
		Color(0.16, 0.17, 0.20), Color(0.36, 0.22, 0.20),
	]
	var skins: Array[Color] = [Color(0.68, 0.54, 0.44), Color(0.54, 0.40, 0.30), Color(0.36, 0.25, 0.18)]
	var rows := 16
	var row_h := h / rows
	for r in rows:
		var y0 := r * row_h
		for y in range(y0, y0 + row_h):
			for x in w:
				var seat := (y - y0) < 2
				var col := Color(0.22, 0.23, 0.25, 1.0) if seat else Color(0.30, 0.31, 0.33, 1.0)
				img.set_pixel(x, y, col)
		var x := 0
		while x < w:
			var step_w := rng.randi_range(3, 5)
			if rng.randf() > 0.14:
				var shirt := palette[rng.randi() % palette.size()]
				var skin := skins[rng.randi() % skins.size()]
				for dx in mini(step_w - 1, w - x):
					for dy in range(2, row_h):
						var c := skin if dy >= row_h - 2 and dx >= 1 and dx <= 2 else shirt
						img.set_pixel(x + dx, y0 + dy, c)
			x += step_w
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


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
	var mat := _vertex_color_material(0.86)
	var crowd_mat := StandardMaterial3D.new()
	crowd_mat.albedo_texture = _crowd_texture()
	crowd_mat.roughness = 0.9
	crowd_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	crowd_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var idx := 0
	for sp: Array in specs:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var crowd_st := SurfaceTool.new()
		crowd_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := _stand(st, crowd_st, fposmod(sp[0] as float, _d.length), sp[1] as float, sp[2] as float, sp[3] as int)
		built += n
		if n > 0:
			var mi := _mesh_instance("Stand%d" % idx, _commit(st), mat, false)
			_stand_nodes.append(mi)
			var cmi := _mesh_instance("StandCrowd%d" % idx, _commit(crowd_st), crowd_mat, false)
			_stand_nodes.append(cmi)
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


## Build one stand as a row of chunks along the track. Returns the number of chunks built.
func _stand(st: SurfaceTool, crowd_st: SurfaceTool, s_mid: float, side: float, length: float, rows: int) -> int:
	var n := int(ceil(length / STAND_CHUNK))
	var built := 0
	for c in n:
		var s := s_mid - length * 0.5 + (c + 0.5) * STAND_CHUNK
		if not _stand_chunk_fits(s, side, rows):
			continue
		_stand_chunk(st, crowd_st, s, side, rows, c % 2 == 0)
		built += 1
	return built


func _stand_chunk(st: SurfaceTool, crowd_st: SurfaceTool, s: float, side: float, rows: int, pillar: bool) -> void:
	var xf := _frame(s, side * (WALL + STAND_GAP))
	var foot := rows * 0.95
	for lat in [WALL + 3.0, WALL + STAND_GAP + foot * 0.5, WALL + STAND_GAP + foot + 3.0]:
		for dz in [-STAND_CHUNK * 0.5, STAND_CHUNK * 0.5]:
			var q := _frame(s + dz, side * lat).origin
			stand_points.append(Vector3(q.x, q.z, lat))
	var len_c := STAND_CHUNK + 0.4
	var row_depth := 0.95
	var row_h := 0.55
	var depth := rows * row_depth
	var top := rows * row_h

	# Textured spectator rake (2 triangles per chunk instead of hundreds of voxel boxes).
	var p0 := xf * Vector3(0.0, 0.7, -len_c * 0.5)
	var p1 := xf * Vector3(0.0, 0.7, len_c * 0.5)
	var p2 := xf * Vector3(side * depth, top + 0.7, len_c * 0.5)
	var p3 := xf * Vector3(side * depth, top + 0.7, -len_c * 0.5)
	var rn := (xf.basis * Vector3(-side * top, depth, 0.0)).normalized()
	_quad_uv(crowd_st, p0, p1, p2, p3,
		Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, float(rows) / 16.0), Vector2(0.0, float(rows) / 16.0),
		rn, Color.WHITE)

	# Concrete front wall, rear wall, and pitched steel-truss canopy roof.
	_box(st, xf, Vector3(-side * 0.15, 0.35, 0.0), Vector3(0.3, 0.7, len_c), Color(0.55, 0.56, 0.58))
	_box(st, xf, Vector3(side * (depth + 0.3), top * 0.5 + 0.35, 0.0), Vector3(0.5, top + 1.4, len_c), Color(0.52, 0.53, 0.55), Color(-1, 0, 0), 15)
	var roof_y := top + 3.8
	var roof_xf := xf * Transform3D(Basis(Vector3.BACK, side * 0.12), Vector3(side * (depth * 0.5), roof_y, 0.0))
	_box(st, roof_xf, Vector3.ZERO, Vector3(depth * 1.22, 0.22, len_c), Color(0.72, 0.74, 0.77), Color(0.80, 0.81, 0.84), 15)
	if pillar:
		_box(st, xf, Vector3(side * (depth + 0.2), roof_y * 0.5, 0.0), Vector3(0.35, roof_y, 0.35), Color(0.24, 0.26, 0.29))
		_box(st, roof_xf, Vector3(0.0, -0.25, 0.0), Vector3(depth * 1.18, 0.26, 0.16), Color(0.24, 0.26, 0.29))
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

static func _leaf_texture(conifer: bool) -> ImageTexture:
	var n := 192
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4421 if conifer else 3317
	for y in n:
		for x in n:
			var u := (float(x) + 0.5) / float(n) * 2.0 - 1.0
			var v := (float(y) + 0.5) / float(n) * 2.0 - 1.0
			var inside := false
			if conifer:
				var y_norm := (v + 1.0) * 0.5
				var half_w := y_norm * 0.88 + 0.08 * sin(y_norm * 18.0)
				inside = absf(u) < half_w and v > -0.92 and v < 0.92
			else:
				var r := Vector2(u, v * 1.05).length()
				inside = r < 0.84
			if not inside:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	var puffs := 300 if conifer else 340
	for i in puffs:
		var cx := rng.randf_range(0.18, 0.82)
		var cy := rng.randf_range(0.14, 0.88)
		if conifer:
			var w_at := cy * 0.42 + 0.06
			cx = rng.randf_range(0.5 - w_at, 0.5 + w_at)
		elif Vector2(cx - 0.5, cy - 0.5).length() > 0.38:
			continue
		var rad := rng.randf_range(3.5, 8.0)
		# Light from above and the left: upper clusters are brighter, the underside sits in shade.
		var shade := lerpf(0.55, 1.18, 1.0 - cy * 0.8) * (1.0 + (0.5 - cx) * 0.22) * rng.randf_range(0.85, 1.12)
		var base_c := Color(0.17, 0.31, 0.17) if conifer else Color(0.26, 0.38, 0.15)
		if not conifer and rng.randf() < 0.18:
			base_c = Color(0.36, 0.40, 0.14)      # a few sun-dried olive clusters break up the green
		var px0 := maxi(0, int(cx * n - rad))
		var px1 := mini(n - 1, int(cx * n + rad))
		var py0 := maxi(0, int(cy * n - rad))
		var py1 := mini(n - 1, int(cy * n + rad))
		for py in range(py0, py1 + 1):
			for px in range(px0, px1 + 1):
				var d := Vector2(float(px) - cx * n, float(py) - cy * n).length()
				if d < rad * rng.randf_range(0.82, 1.04):
					# Rounded cluster: bright core, darker rim.
					var round_k := 1.12 - 0.42 * (d / rad)
					var sh := shade * round_k
					img.set_pixel(px, py, Color(base_c.r * sh, base_c.g * sh, base_c.b * sh, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _add_trees() -> void:
	var round_tree := _tree_mesh(false)
	var tall_tree := _tree_mesh(true)
	var bark_mat := _vertex_color_material(0.95)
	var foliage_mats: Array[StandardMaterial3D] = []
	for conifer in [false, true]:
		var fm := StandardMaterial3D.new()
		fm.albedo_texture = _leaf_texture(conifer)
		fm.vertex_color_use_as_albedo = true
		fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		fm.alpha_scissor_threshold = 0.45
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		fm.roughness = 0.9
		fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		foliage_mats.append(fm)
	var xfs: Array[Array] = [[], []]
	var cols: Array[Array] = [[], []]
	var s := 0.0
	var station := 18.0 if open_road else 11.0
	while s < _d.length:
		for side: float in [-1.0, 1.0]:
			for k in 4:
				var lat := side * (WALL + 17.0 + _rng.randf() * _rng.randf() * 85.0)
				if open_road:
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
				var sc := _rng.randf_range(0.75, 1.35)
				var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(sc, sc * _rng.randf_range(0.9, 1.25), sc))
				xfs[kind].append(Transform3D(basis, p))
				tree_positions.append(p)
				var tint := _rng.randf_range(0.78, 1.15)
				cols[kind].append(Color(tint * _rng.randf_range(0.92, 1.06), tint, tint * _rng.randf_range(0.86, 1.0)))
		s += station
	var meshes: Array[Mesh] = [round_tree, tall_tree]
	for kind in 2:
		(meshes[kind] as ArrayMesh).surface_set_material(0, bark_mat)
		(meshes[kind] as ArrayMesh).surface_set_material(1, foliage_mats[kind])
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
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 900.0
		_tree_nodes.append(mmi)
		add_child(mmi)


## Realistic crossed-card tree mesh: surface 0 is bark, surface 1 is alpha-tested leaf clusters.
func _tree_mesh(conifer: bool) -> ArrayMesh:
	var trunk_st := SurfaceTool.new()
	trunk_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color(0.26, 0.19, 0.14)
	_cone(trunk_st, Vector3(0, 0, 0), 0.28, 0.12, 3.6 if not conifer else 2.8, bark, 6)
	var mesh := trunk_st.commit()

	var leaf_st := SurfaceTool.new()
	leaf_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y0 := 1.4 if conifer else 2.2
	var h := 6.6 if conifer else 5.0
	var hw := 2.3 if conifer else 2.8
	# Three vertical crossed cards for 3D canopy volume without an edge-on horizontal seam.
	for k in 4:
		var a := float(k) * (PI / 4.0)
		var dir := Vector3(cos(a), 0.0, sin(a)) * hw
		var n := Vector3(-sin(a), 0.25, cos(a)).normalized()
		_quad_uv(leaf_st,
			-dir + Vector3(0, y0, 0), dir + Vector3(0, y0, 0),
			dir + Vector3(0, y0 + h, 0), -dir + Vector3(0, y0 + h, 0),
			Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), n, Color.WHITE)
	var leaf_arr := leaf_st.commit_to_arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaf_arr)
	return mesh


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
			var c := Color(0.18, 0.24, 0.16).lerp(Color(0.28, 0.34, 0.24), clampf(h / 140.0, 0.0, 1.0))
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
