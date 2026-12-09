class_name CircuitWorld
extends Node3D
## Stage 2: a closed real-world circuit (see CircuitCatalog) behind the
## same "world interface" the flat test road had, so VehiclePhysics, the camera
## and the HUD are unchanged:
##   ROAD_HALF, project_onto_road(x, z, idx), get_nearby_colliders(idx)
##
## There are no guardrails: the run-off is gravel/grass, and VehiclePhysics
## already stops the car at ROAD_HALF + 3.4 m where `has_*_rail` is false. A
## visible barrier wall is built at that line (see CircuitVisuals).

const ROAD_HALF := 6.6
## Lateral distance of the barrier face from the centre line (the wall the cars hit).
const WALL_LAT := 11.0
var wall_lat: float = WALL_LAT
## The start/finish line sits this far before Turn 1 (the end of the main straight); set per circuit.
var line_before_turn1: float = 400.0
var circuit_id: String = CircuitCatalog.DEFAULT_ID
## An open road (CircuitCatalog `open_road`): no barriers, stands or pit lane, and the invisible limit is far away.
var open_road: bool = false
const OPEN_ROAD_WALL_LAT := 70.0
## The car starts this far behind the line, so lap 1 begins at the first crossing.
const GRID_BEHIND_LINE := 12.0
const WINDOW := 16               # nodes searched either side of the hint
const LOST_DIST := 40.0          # farther than this from the hint window: search every node

var data: TrackData
var start_s: float = 0.0
var _visuals: CircuitVisuals
var _scenery: Scenery


func _init(p_circuit_id: String = CircuitCatalog.DEFAULT_ID) -> void:
	var info := CircuitCatalog.by_id(p_circuit_id)
	circuit_id = info.id
	line_before_turn1 = info.line_before_turn1
	open_road = bool(info.get("open_road", false))
	if open_road:
		wall_lat = OPEN_ROAD_WALL_LAT
	data = TrackData.load_json(info.path)
	start_s = data.length - line_before_turn1


func _ready() -> void:
	_visuals = CircuitVisuals.new()
	_visuals.name = "Visuals"
	_visuals.open_road = open_road
	add_child(_visuals)
	_visuals.build(data, start_s)
	_scenery = Scenery.new()
	_scenery.name = "Scenery"
	_scenery.open_road = open_road
	add_child(_scenery)
	_scenery.build(data, start_s)


## Keep the ground plane centred under the car. Call every frame.
## Draw distances for a graphics preset.
func set_quality(p: Dictionary) -> void:
	_scenery.set_quality(p)


func follow(car_pos: Vector3) -> void:
	_visuals.follow(car_pos)
	_scenery.follow(car_pos)


## Barrier faces for a car at arc length `s` and lateral offset `lat`: x = left face (negative),
## y = right face. The pit lane changes the left one: widened at the entry and exit ramps, and the
## pit wall between them (a car on the track side of it is stopped by the pit wall, a car in the pit
## lane is held between the pit wall and the garages).
func wall_limits(s: float, lat: float) -> Vector2:
	if open_road:
		return Vector2(-wall_lat, wall_lat)
	var r := PitLane.rel(s, start_s, data.length)
	var left := -wall_lat
	var right := wall_lat
	if PitLane.in_zone(r):
		left = -maxf(wall_lat, PitLane.tarmac_left(r))
		if PitLane.has_wall(r):
			if lat > -PitLane.WALL_MID:
				left = -PitLane.WALL_IN
			else:
				right = -PitLane.WALL_OUT
				left = -PitLane.GARAGE_LAT
	return Vector2(left, right)


func is_pit_paved(s: float, lat: float) -> bool:
	if open_road:
		return false
	return PitLane.is_paved(PitLane.rel(s, start_s, data.length), lat)


## Where the car sits on the starting grid: world position and yaw.
func grid_slot() -> Dictionary:
	return slot_at(start_s - GRID_BEHIND_LINE)


## A spot on the centre line `s` metres into the lap: world position and yaw.
func slot_at(s: float) -> Dictionary:
	var smp := data.sample(s)
	var p: Vector2 = smp.pos
	return {"pos": Vector3(p.x, 0.0, p.y), "yaw": smp.yaw as float}


# ---------------- world interface used by VehiclePhysics ----------------

func project_onto_road(x: float, z: float, hint_idx: int) -> RoadProjection:
	var n := data.count
	var best := _nearest_node(x, z, posmod(hint_idx, n), WINDOW)
	if best.d2 > LOST_DIST * LOST_DIST:
		best = _nearest_node(x, z, 0, n >> 1)  # after a reset/teleport: look everywhere

	# Refine on the two segments touching the nearest node.
	var i: int = best.i
	var seg_a := i - 1
	var seg_b := i
	var best_seg := -1
	var best_t := 0.0
	var best_q := Vector2.ZERO
	var best_d2 := INF
	for a in [seg_a, seg_b]:
		var p0 := data.pos_at(a)
		var p1 := data.pos_at(a + 1)
		var ab := p1 - p0
		var t := clampf((Vector2(x, z) - p0).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var q := p0 + ab * t
		var d2 := q.distance_squared_to(Vector2(x, z))
		if d2 < best_d2:
			best_d2 = d2
			best_seg = a
			best_t = t
			best_q = q

	var y0 := data.yaw[posmod(best_seg, n)]
	var y1 := y0 + wrapf(data.yaw[posmod(best_seg + 1, n)] - y0, -PI, PI)
	var yw := lerpf(y0, y1, best_t)
	var tangent := Vector3(-sin(yw), 0.0, -cos(yw))
	var right := Vector3(cos(yw), 0.0, -sin(yw))

	var p := RoadProjection.new()
	p.node_idx = posmod(best_seg + (1 if best_t > 0.5 else 0), n)
	p.s = fposmod((float(best_seg) + best_t) * data.ds, data.length)
	p.lat_offset = (x - best_q.x) * right.x + (z - best_q.y) * right.z
	p.ground_y = 0.0
	p.up = Vector3.UP
	p.right = right
	p.tangent = tangent
	p.curvature = lerpf(data.curvature[posmod(best_seg, n)], data.curvature[posmod(best_seg + 1, n)], best_t)
	p.lat_slope = 0.0
	p.has_left_rail = false
	p.has_right_rail = false
	return p


## No props yet (tyre stacks, cones). Same shape as the flat road: Vector3(x, z, radius).
func get_nearby_colliders(_node_idx: int) -> Array:
	return []


## Nearest node to (x, z) among `half` nodes either side of `centre` (wrapping).
func _nearest_node(x: float, z: float, centre: int, half: int) -> Dictionary:
	var n := data.count
	var best_i := centre
	var best_d2 := INF
	for k in range(-half, half + 1):
		var i := posmod(centre + k, n)
		var dx := data.px[i] - x
		var dz := data.pz[i] - z
		var d2 := dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_i = i
	return {"i": best_i, "d2": best_d2}
