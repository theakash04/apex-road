class_name CircuitWorld
extends Node3D
## Stage 2: a closed real-world circuit (Buddh International Circuit) behind the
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
const TRACK_PATH := "res://data/buddh_centerline.json"
## The start/finish line sits this far before Turn 1 (the end of the main straight).
const LINE_BEFORE_TURN1 := 400.0
## The car starts this far behind the line, so lap 1 begins at the first crossing.
const GRID_BEHIND_LINE := 12.0
const WINDOW := 16               # nodes searched either side of the hint
const LOST_DIST := 40.0          # farther than this from the hint window: search every node

var data: TrackData
var start_s: float = 0.0
var _visuals: CircuitVisuals
var _scenery: Scenery


func _init() -> void:
	data = TrackData.load_json(TRACK_PATH)
	start_s = data.length - LINE_BEFORE_TURN1


func _ready() -> void:
	_visuals = CircuitVisuals.new()
	_visuals.name = "Visuals"
	add_child(_visuals)
	_visuals.build(data, start_s)
	_scenery = Scenery.new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	_scenery.build(data, start_s)


## Keep the ground plane centred under the car. Call every frame.
## Draw distances for a graphics preset.
func set_quality(p: Dictionary) -> void:
	_scenery.set_quality(p)


func follow(car_pos: Vector3) -> void:
	_visuals.follow(car_pos)
	_scenery.follow(car_pos)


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
