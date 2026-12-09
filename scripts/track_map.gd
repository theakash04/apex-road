class_name TrackMap
extends Control
## The circuit outline drawn into a box: used on the title and result screens.
## Give it points with `set_track`; the car marker is optional.

var _pts: PackedVector2Array = PackedVector2Array()
var _start: PackedVector2Array = PackedVector2Array()
var _bounds: Rect2 = Rect2()
var line_color: Color = Color(1, 1, 1, 0.85)
var line_width: float = 4.0
var marker: Vector2 = Vector2(-1, -1)   # in track units 0..1, or (-1,-1) for none


func set_track(data: TrackData, start_s: float) -> void:
	_bounds = data.bounds
	_pts = PackedVector2Array()
	for i in range(0, data.count, 2):
		_pts.append(data.pos_at(i))
	_pts.append(_pts[0])
	var smp := data.sample(start_s)
	var q: Vector2 = smp.pos
	var t := Vector2(-sin(smp.yaw as float), -cos(smp.yaw as float))
	_start = PackedVector2Array([q - t.orthogonal() * 40.0, q + t.orthogonal() * 40.0])
	queue_redraw()


func _draw() -> void:
	if _pts.size() < 2:
		return
	var margin := 14.0
	var avail := size - Vector2(margin, margin) * 2.0
	var k := minf(avail.x / maxf(_bounds.size.x, 1.0), avail.y / maxf(_bounds.size.y, 1.0))
	var off := Vector2(margin, margin) + (avail - _bounds.size * k) * 0.5 - _bounds.position * k
	var line := PackedVector2Array()
	for p in _pts:
		line.append(p * k + off)
	draw_polyline(line, Color(0, 0, 0, 0.45), line_width + 5.0, true)
	draw_polyline(line, line_color, line_width, true)
	if _start.size() == 2:
		draw_line(_start[0] * k + off, _start[1] * k + off, UiStyle.ACCENT, 5.0)
