extends SceneTree
## Nothing built beside the track may sit on any part of it: grandstand footprints stay beside
## their own stretch of road, trees keep clear of every section, the pit building is clear.
##   godot --headless --path . --script res://tests/scenery_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


## Brute-force distance from (x, z) to the nearest centre-line node.
func _nearest(d: TrackData, x: float, z: float) -> float:
	var best := INF
	for i in d.count:
		best = minf(best, Vector2(d.px[i] - x, d.pz[i] - z).length())
	return best


func _init() -> void:
	var world := CircuitWorld.new()
	root.add_child(world)
	await process_frame
	var sc: Scenery = world._scenery
	var d := world.data

	print("== grandstands")
	print("  %d stand chunks built, %d footprint samples" % [sc.stand_chunks, sc.stand_points.size()])
	_check(sc.stand_chunks > 40, "a useful number of stand pieces were built")
	var worst := INF
	var bad := 0
	for pt in sc.stand_points:
		# The nearest centre-line point must be its own stretch of track: distance ~ home lateral offset.
		var dist := _nearest(d, pt.x, pt.y)
		worst = minf(worst, dist - pt.z)
		if dist < pt.z - 3.0:
			bad += 1
	print("  closest any footprint gets to the track relative to its own lateral offset: %+.1f m" % worst)
	_check(bad == 0, "no stand footprint is nearer to another part of the track than to its own (%d bad)" % bad)

	print("== trees")
	print("  %d trees" % sc.tree_positions.size())
	_check(sc.tree_positions.size() > 800, "the circuit has plenty of trees")
	var min_gap := INF
	for p in sc.tree_positions:
		min_gap = minf(min_gap, _nearest(d, p.x, p.z))
	print("  nearest tree to any track centre line: %.1f m (road edge is %.1f, barrier %.1f)" % [min_gap, CircuitWorld.ROAD_HALF, CircuitWorld.WALL_LAT])
	_check(min_gap >= CircuitWorld.WALL_LAT + 15.0, "every tree is at least 15 m behind the barrier")

	print("== pit building")
	var pit := sc.pit_points
	var pit_min := INF
	for pt in pit:
		pit_min = minf(pit_min, _nearest(d, pt.x, pt.y) - pt.z)
	_check(pit.size() > 0 and pit_min > -3.0, "pit building is beside the main straight, not on other track (%+.1f m)" % pit_min)

	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
