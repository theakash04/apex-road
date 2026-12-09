class_name TrackData
extends RefCounted
## A closed circuit centre line, resampled into evenly spaced road nodes (like
## the original's `DS = 6 m` nodes). Built from a lat/lon polyline:
##   lat/lon -> local metres -> centripetal Catmull-Rom -> light smoothing ->
##   uniform resample. Everything the physics, camera and HUD need from the
## road (position, yaw, curvature per node) comes from here.
##
## Coordinates follow the project convention: Y up, x = east, z = -north, so
## "north" is the car's default forward (-Z). Yaw is positive turning LEFT.

const EARTH_R := 6371008.8
const NODE_SPACING := 6.0        # target; the real spacing is length / count
const DENSE_STEP := 1.0          # spacing of the smoothing pass, metres
const SMOOTH_HALF_WINDOW := 8    # dense samples either side, two passes
const MIN_POINT_GAP := 0.05      # drop near-duplicate source points

var track_name: String = ""
var source: String = ""
var length: float = 0.0
var count: int = 0
var ds: float = NODE_SPACING
var px: PackedFloat32Array = PackedFloat32Array()
var pz: PackedFloat32Array = PackedFloat32Array()
var yaw: PackedFloat32Array = PackedFloat32Array()
## Signed curvature in 1/m, positive = turning left (same sign as yaw).
var curvature: PackedFloat32Array = PackedFloat32Array()
var bounds: Rect2 = Rect2()


static func load_json(path: String) -> TrackData:
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("TrackData: cannot read %s" % path)
		return null
	var t := TrackData.new()
	t.track_name = parsed.get("name", "")
	t.source = parsed.get("source", "")
	t._build(parsed.points, bool(parsed.get("local", false)))
	return t


func wrap_idx(i: int) -> int:
	return posmod(i, count)


## Arc length (m) of node `i` measured from node 0.
func s_of(i: int) -> float:
	return float(i) * ds


## Signed arc-length difference a - b, wrapped to (-length/2, length/2].
func s_diff(a: float, b: float) -> float:
	return wrapf(a - b, -length * 0.5, length * 0.5)


func pos_at(i: int) -> Vector2:
	var k := wrap_idx(i)
	return Vector2(px[k], pz[k])


## Point on the centre line at arc length `s`, with its yaw (interpolated).
func sample(s: float) -> Dictionary:
	var f := posmod(s, length) / ds
	var i0 := int(floorf(f)) % count
	var i1 := (i0 + 1) % count
	var t := f - floorf(f)
	var y0 := yaw[i0]
	var y1 := y0 + wrapf(yaw[i1] - y0, -PI, PI)
	return {
		"pos": Vector2(lerpf(px[i0], px[i1], t), lerpf(pz[i0], pz[i1], t)),
		"yaw": lerpf(y0, y1, t),
		"curvature": lerpf(curvature[i0], curvature[i1], t),
	}


## Smallest radius of curvature on the lap, in metres.
func min_radius() -> float:
	var k := 0.0
	for c in curvature:
		k = maxf(k, absf(c))
	return INF if k < 1e-6 else 1.0 / k


# ---------------------------------------------------------------- building

func _build(latlon: Array, local: bool = false) -> void:
	var pts := _local_points(latlon) if local else _to_local(latlon)
	var dense := _catmull_rom_closed(pts)
	dense = _resample_closed(dense, DENSE_STEP)
	for _pass in 2:
		dense = _smooth_closed(dense, SMOOTH_HALF_WINDOW)
	var nodes := _resample_closed(dense, NODE_SPACING)
	_finish(nodes)


## Points that are already in metres (x, z), as the generated open road has them.
func _local_points(pts_in: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Array in pts_in:
		var v := Vector2(p[0], p[1])
		if out.is_empty() or v.distance_to(out[out.size() - 1]) > MIN_POINT_GAP:
			out.append(v)
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= MIN_POINT_GAP:
		out.resize(out.size() - 1)
	return out


func _to_local(latlon: Array) -> PackedVector2Array:
	var min_lat := INF
	var max_lat := -INF
	var min_lon := INF
	var max_lon := -INF
	for p: Array in latlon:
		min_lat = minf(min_lat, p[0])
		max_lat = maxf(max_lat, p[0])
		min_lon = minf(min_lon, p[1])
		max_lon = maxf(max_lon, p[1])
	var lat0 := (min_lat + max_lat) * 0.5
	var lon0 := (min_lon + max_lon) * 0.5
	var kx := deg_to_rad(1.0) * EARTH_R * cos(deg_to_rad(lat0))
	var ky := deg_to_rad(1.0) * EARTH_R
	var out := PackedVector2Array()
	for p: Array in latlon:
		var v := Vector2((p[1] - lon0) * kx, -(p[0] - lat0) * ky)  # x east, z = -north
		if out.is_empty() or v.distance_to(out[out.size() - 1]) > MIN_POINT_GAP:
			out.append(v)
	if out.size() > 1 and out[0].distance_to(out[out.size() - 1]) <= MIN_POINT_GAP:
		out.resize(out.size() - 1)
	return out


## Centripetal Catmull-Rom (Barry-Goldman form) through every point, closed.
func _catmull_rom_closed(pts: PackedVector2Array) -> PackedVector2Array:
	var n := pts.size()
	var out := PackedVector2Array()
	for i in n:
		var p0 := pts[posmod(i - 1, n)]
		var p1 := pts[i]
		var p2 := pts[(i + 1) % n]
		var p3 := pts[(i + 2) % n]
		var t0 := 0.0
		var t1 := t0 + sqrt(p0.distance_to(p1))
		var t2 := t1 + sqrt(p1.distance_to(p2))
		var t3 := t2 + sqrt(p2.distance_to(p3))
		var steps := maxi(2, int(ceilf(p1.distance_to(p2) / 0.5)))
		for k in steps:
			var t := lerpf(t1, t2, float(k) / float(steps))
			var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
			var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
			var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
			var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
			var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
			out.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)))
	return out


## Resample a closed polyline to equal arc-length spacing (~`step`).
func _resample_closed(poly: PackedVector2Array, step: float) -> PackedVector2Array:
	var n := poly.size()
	var cum := PackedFloat64Array()
	cum.resize(n + 1)
	for i in n:
		cum[i + 1] = cum[i] + poly[i].distance_to(poly[(i + 1) % n])
	var total := cum[n]
	var m := maxi(8, int(roundf(total / step)))
	var out := PackedVector2Array()
	out.resize(m)
	var seg := 0
	for k in m:
		var target := total * float(k) / float(m)
		while seg < n - 1 and cum[seg + 1] < target:
			seg += 1
		var seg_len := cum[seg + 1] - cum[seg]
		var t := 0.0 if seg_len <= 0.0 else (target - cum[seg]) / seg_len
		out[k] = poly[seg].lerp(poly[(seg + 1) % n], t)
	return out


func _smooth_closed(poly: PackedVector2Array, half: int) -> PackedVector2Array:
	var n := poly.size()
	var out := PackedVector2Array()
	out.resize(n)
	var w := float(half * 2 + 1)
	for i in n:
		var acc := Vector2.ZERO
		for k in range(-half, half + 1):
			acc += poly[posmod(i + k, n)]
		out[i] = acc / w
	return out


func _finish(nodes: PackedVector2Array) -> void:
	count = nodes.size()
	var total := 0.0
	for i in count:
		total += nodes[i].distance_to(nodes[(i + 1) % count])
	length = total
	ds = total / float(count)

	px.resize(count)
	pz.resize(count)
	yaw.resize(count)
	curvature.resize(count)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in count:
		px[i] = nodes[i].x
		pz[i] = nodes[i].y
		lo = lo.min(nodes[i])
		hi = hi.max(nodes[i])
	bounds = Rect2(lo, hi - lo)

	for i in count:
		var d := nodes[(i + 1) % count] - nodes[posmod(i - 1, count)]
		yaw[i] = atan2(-d.x, -d.y)  # forward = (-sin yaw, -cos yaw)

	var raw := PackedFloat32Array()
	raw.resize(count)
	for i in count:
		var dy := wrapf(yaw[(i + 1) % count] - yaw[posmod(i - 1, count)], -PI, PI)
		raw[i] = dy / (2.0 * ds)
	for _pass in 2:
		var tmp := PackedFloat32Array()
		tmp.resize(count)
		for i in count:
			tmp[i] = 0.25 * raw[posmod(i - 1, count)] + 0.5 * raw[i] + 0.25 * raw[(i + 1) % count]
		raw = tmp
	curvature = raw
