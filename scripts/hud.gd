class_name Hud
extends CanvasLayer
## Minimal HUD: lap timer, minimap, speed, gear, RPM bar, drift banner, toasts and a help
## line. The full glass-style HUD with the SVG speedometer arc, G-meter and
## corner radar is ported in stage 5.

const ACCENT := Color(1.0, 0.23, 0.19)
const AMBER := Color(1.0, 0.67, 0.0)

var _canvas: Control
var _speed_label: Label
var _gear_label: Label
var _unit_label: Label
var _cam_label: Label
var _drift_label: Label
var _toast_label: Label
var _help_label: Label
var _rpm: float = 0.0
var _rpm_idle: float = 900.0
var _rpm_redline: float = 7000.0
var _boost_norm: float = 0.0
var _toast_tween: Tween
var _lap_label: Label
## Extra status shown in the bottom line (mute).
var info_extra: String = ""
## Shown on the name plate (set from the setup screen).
var driver_name: String = "DRIVER"
## Helmet camera: draw the visor frame around the picture.
var visor: float = 0.0
var _visor_size := Vector2.ZERO
var _visor_polys: Array[PackedVector2Array] = []
var _visor_cols: Array[PackedColorArray] = []
var _name_label: Label
var _panel_box: StyleBoxFlat
var _damage: Array[float] = [0.0, 0.0, 0.0, 0.0]   # front, rear, left, right
var _damage_total: float = 0.0
## Set by main each frame: the race-start state machine and whether the boost key is held.
var race: RaceStart
var boost_on: bool = false
var _spec: CarSpec
var _mode_label: Label
var _aero_label: Label
var _msg_label: Label
var _g_lat: float = 0.0
var _g_long: float = 0.0
var _aero_x: float = 0.0
var _limiter: bool = false
var _manual: bool = false
var _flash: float = 0.0
var _tyres: TyreModel
var _lock: float = 0.0
var _map_pts: PackedVector2Array = PackedVector2Array()
var _map_start: PackedVector2Array = PackedVector2Array()
var _map_scale: float = 1.0
var _map_offset: Vector2 = Vector2.ZERO
var _car_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	layer = 10
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_gauges)
	add_child(_canvas)

	_panel_box = StyleBoxFlat.new()
	_panel_box.bg_color = Color(0.03, 0.035, 0.05, 0.55)
	_panel_box.set_corner_radius_all(12)
	_panel_box.border_color = Color(1, 1, 1, 0.07)
	_panel_box.set_border_width_all(1)
	_name_label = _make_label(28, Color.WHITE)
	_name_label.position = Vector2(48, 20)
	_cam_label = _make_label(15, Color(1, 1, 1, 0.65))
	_cam_label.position = Vector2(250, 32)
	_cam_label.size = Vector2(150, 24)
	_cam_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label = _make_label(88, Color.WHITE)
	_gear_label = _make_label(64, AMBER)
	_unit_label = _make_label(18, Color(1, 1, 1, 0.6))
	_unit_label.text = "KM/H"
	_drift_label = _make_label(26, AMBER)
	_toast_label = _make_label(24, Color.WHITE)
	_toast_label.modulate.a = 0.0
	_lap_label = _make_label(19, Color.WHITE)
	_lap_label.position = Vector2(34, 64)
	_mode_label = _make_label(20, Color(1, 1, 1, 0.85))
	_aero_label = _make_label(16, Color(1, 1, 1, 0.8))
	_msg_label = _make_label(34, Color.WHITE)
	_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help_label = _make_label(13, Color(1, 1, 1, 0.55))
	_help_label.text = ""


func _make_label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(l)
	return l


func set_car(spec: CarSpec) -> void:
	_spec = spec
	_rpm_idle = spec.idle_rpm
	_rpm_redline = spec.redline


## Give the HUD the circuit outline for the minimap (north is up).
func set_track(data: TrackData, start_s: float) -> void:
	const MAP := 210.0
	var b := data.bounds
	_map_scale = MAP / maxf(b.size.x, b.size.y)
	_map_offset = -b.position * _map_scale + (Vector2(MAP, MAP) - b.size * _map_scale) * 0.5
	_map_pts.clear()
	for i in range(0, data.count, 2):
		_map_pts.append(data.pos_at(i) * _map_scale + _map_offset)
	_map_pts.append(_map_pts[0])
	var smp := data.sample(start_s)
	var q: Vector2 = smp.pos * _map_scale + _map_offset
	var t := Vector2(-sin(smp.yaw as float), -cos(smp.yaw as float))
	_map_start = PackedVector2Array([q - t.orthogonal() * 5.0, q + t.orthogonal() * 5.0])


func update_lap(timer: LapTimer) -> void:
	var text := "LAP %d" % maxi(timer.lap, 1) if timer.running else "LAP  --   (cross the line)"
	text += "\nTIME  %s" % LapTimer.fmt(timer.lap_time if timer.running else -1.0)
	text += "\nLAST  %s" % LapTimer.fmt(timer.last)
	text += "\nBEST  %s" % LapTimer.fmt(timer.best)
	_lap_label.text = text


## Name of the active camera in the name plate (a coloured one for the T-Cam pod).
func set_camera(text: String, color: Color = Color(1, 1, 1, 0.65)) -> void:
	_cam_label.text = text
	_cam_label.add_theme_color_override("font_color", color)


## The visor opening of a helmet: a dark, soft-edged frame with rounded corners.
func _build_visor(size: Vector2) -> void:
	_visor_size = size
	_visor_polys.clear()
	_visor_cols.clear()
	var c := size * 0.5
	var a := size.x * 0.5 * 0.9
	var b := size.y * 0.5 * 0.82
	const N := 72
	var inner: Array[Vector2] = []
	var mid: Array[Vector2] = []
	var outer: Array[Vector2] = []
	for i in N:
		var t := TAU * float(i) / float(N)
		var cs := cos(t)
		var sn := sin(t)
		var d := Vector2(signf(cs) * pow(absf(cs), 0.5), signf(sn) * pow(absf(sn), 0.5))   # squarish ellipse
		var p := Vector2(d.x * a, d.y * b)
		inner.append(c + p)
		mid.append(c + p * 1.1)
		var far := p.normalized() * (size.length())
		outer.append(c + far)
	for i in N:
		var j := (i + 1) % N
		_visor_polys.append(PackedVector2Array([inner[i], inner[j], mid[j], mid[i]]))
		_visor_cols.append(PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.01, 0.01, 0.015, 0.92), Color(0.01, 0.01, 0.015, 0.92)]))
		_visor_polys.append(PackedVector2Array([mid[i], mid[j], outer[j], outer[i]]))
		_visor_cols.append(PackedColorArray([Color(0.01, 0.01, 0.015, 0.92), Color(0.01, 0.01, 0.015, 0.92), Color(0.01, 0.01, 0.015, 1), Color(0.01, 0.01, 0.015, 1)]))


func _draw_visor(size: Vector2) -> void:
	if size != _visor_size:
		_build_visor(size)
	for i in _visor_polys.size():
		_canvas.draw_polygon(_visor_polys[i], _visor_cols[i])
	# A faint tint strip along the top of the visor, like a sun-strip.
	_canvas.draw_rect(Rect2(size.x * 0.12, size.y * 0.115, size.x * 0.76, size.y * 0.02), Color(0.2, 0.3, 0.5, 0.12))


func toast(text: String) -> void:
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.2)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.5)


func toggle_visible() -> void:
	_canvas.visible = not _canvas.visible


func update(p: VehiclePhysics) -> void:
	_car_pos = Vector2(p.pos.x, p.pos.z) * _map_scale + _map_offset
	var size := _canvas.size
	var kmh := int(round(absf(p.speed) * 3.6))
	_speed_label.text = str(kmh)

	var g := "N"
	if p.gear == -1:
		g = "R"
	elif p.gear > 0:
		g = str(p.gear)
	_gear_label.text = g
	_mode_label.text = "MANUAL" if p.manual_trans else "AUTO"
	_mode_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.2) if p.manual_trans else Color(0.4, 0.9, 0.55))
	if _spec != null and _spec.drs:
		var open := p.aero_x > 0.5
		_aero_label.text = "DRS  OPEN  low drag" if open else ("DRS  hold Shift on a straight" if not boost_on else "DRS  waiting for a straight")
		_aero_label.add_theme_color_override("font_color", Color(0.35, 0.95, 0.5) if open else Color(1, 1, 1, 0.7))
	elif _spec != null and _spec.active_aero:
		var x_mode := p.aero_x > 0.5
		_aero_label.text = ("AERO  X-MODE  low drag" if x_mode else "AERO  Z-MODE  downforce") + ("     OVERTAKE" if boost_on else "")
		_aero_label.add_theme_color_override("font_color", Color(0.35, 0.85, 1.0) if x_mode else Color(1, 1, 1, 0.8))
	else:
		_aero_label.text = ("BOOST" if boost_on else "")

	var info: String = "TC " + ["OFF", "SPORT", "ON"][p.tc_mode]
	if p.parking_brake:
		info += "   PARK"
	if info_extra != "":
		info += "   " + info_extra
	_help_label.text = info + "   |   Esc pause & controls   R restart   C camera   P pit stop (stopped)"
	_name_label.text = driver_name
	_damage = [p.damage_front, p.damage_rear, p.damage_left, p.damage_right]
	_damage_total = p.damage_total()
	_g_lat = p.g_lat
	_g_long = p.g_long
	_aero_x = p.aero_x
	_limiter = p.limiter_cut
	_tyres = p.tyres
	_lock = p.lock_front
	_manual = p.manual_trans
	_flash += get_process_delta_time()

	if p.drift_angle_deg > 8.0:
		_drift_label.text = "DRIFT ANGLE // %d°" % int(p.drift_angle_deg)
	else:
		_drift_label.text = ""

	_rpm = p.rpm
	_boost_norm = p.boost_norm

	# Layout (bottom-right cluster)
	_speed_label.position = Vector2(size.x - 330, size.y - 190)
	_unit_label.position = Vector2(size.x - 300, size.y - 96)
	_gear_label.position = Vector2(size.x - 130, size.y - 190)
	_mode_label.position = Vector2(size.x - 138, size.y - 112)
	_aero_label.position = Vector2(size.x * 0.5 - 150, size.y - 108)
	_msg_label.size = Vector2(size.x, 60)
	_msg_label.position = Vector2(0, 132)
	if race != null:
		var m := race.message
		if race.state == RaceStart.State.GO:
			m = "GO!"
			if race.reaction_time >= 0.0:
				m += "   REACTION %.3f s" % race.reaction_time
			elif race.launch_held:
				m += "   LAUNCH %d RPM" % int(race.launch_rpm)
		elif race.state == RaceStart.State.RACING:
			m = ""
		_msg_label.text = m
		_msg_label.add_theme_color_override("font_color", Color(0.3, 1, 0.45) if race.state == RaceStart.State.GO else Color.WHITE)
	else:
		_msg_label.text = ""
	_drift_label.position = Vector2(size.x * 0.5 - 130, 90)
	_toast_label.position = Vector2(size.x * 0.5 - 140, 140)
	_help_label.position = Vector2(32, size.y - 36)
	_canvas.queue_redraw()


func _draw_minimap(origin: Vector2) -> void:
	if _map_pts.size() < 2:
		return
	_canvas.draw_rect(Rect2(origin - Vector2(10, 10), Vector2(230, 230)), Color(0, 0, 0, 0.35))
	var line := PackedVector2Array()
	for pt in _map_pts:
		line.append(origin + pt)
	_canvas.draw_polyline(line, Color(1, 1, 1, 0.75), 3.0, true)
	_canvas.draw_line(origin + _map_start[0], origin + _map_start[1], ACCENT, 3.0)
	_canvas.draw_circle(origin + _car_pos, 5.0, AMBER)


func _draw_gauges() -> void:
	var size := _canvas.size
	# Panel backings: name + lap times, tyres + damage, speed cluster.
	if visor > 0.0:
		_draw_visor(size)
	_canvas.draw_style_box(_panel_box, Rect2(18, 12, 400, 160))
	_canvas.draw_rect(Rect2(18, 12, 6, 160), ACCENT)
	_canvas.draw_style_box(_panel_box, Rect2(18, 180, 178, 236))
	_canvas.draw_style_box(_panel_box, Rect2(size.x - 380.0, size.y - 214.0, 360.0, 196.0))
	_draw_minimap(Vector2(size.x - 240.0, 30.0))
	_draw_gmeter(Vector2(120.0, size.y - 150.0))
	if _tyres != null:
		_draw_tyres(Vector2(34.0, 188.0))
	_draw_damage(Vector2(34.0, 358.0))
	_draw_shift_lights(Vector2(size.x * 0.5, size.y - 128.0))
	if race != null:
		_draw_start_lights(Vector2(size.x * 0.5, 62.0))
		_draw_engine_temp(Vector2(size.x - 360.0, size.y - 52.0))
	var x0 := size.x - 360.0
	var y0 := size.y - 70.0
	var w := 330.0
	var h := 14.0
	_canvas.draw_rect(Rect2(x0, y0, w, h), Color(0, 0, 0, 0.55))
	var norm := clampf((_rpm - _rpm_idle) / (_rpm_redline - _rpm_idle), 0.0, 1.12)
	var red_start := 0.86
	var fill := minf(norm, 1.0) * w
	var col := ACCENT if norm > red_start else AMBER if norm > 0.7 else Color(0.22, 0.74, 0.97)
	_canvas.draw_rect(Rect2(x0, y0, fill, h), col)
	_canvas.draw_rect(Rect2(x0 + w * red_start, y0 - 3, 2, h + 6), Color(1, 1, 1, 0.5))
	_canvas.draw_rect(Rect2(x0, y0, w, h), Color(1, 1, 1, 0.25), false, 1.0)
	if _boost_norm > 0.01:
		_canvas.draw_rect(Rect2(x0, y0 + h + 4, w * _boost_norm, 4), Color(0.22, 0.77, 0.37))


## Friction-circle style G meter: the dot shows lateral (x) and longitudinal (y) acceleration.
func _draw_gmeter(c: Vector2) -> void:
	var rng_g := 5.0 if (_spec != null and _spec.open_wheel) else 2.0
	var r := 62.0
	_canvas.draw_circle(c, r + 6.0, Color(0, 0, 0, 0.38))
	for k in [0.5, 1.0]:
		_canvas.draw_arc(c, r * k, 0.0, TAU, 48, Color(1, 1, 1, 0.22), 1.0, true)
	_canvas.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(1, 1, 1, 0.18), 1.0)
	_canvas.draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(1, 1, 1, 0.18), 1.0)
	# +g_lat is to the car's right; accelerating pushes the dot down (you are pushed back in the seat).
	var d := Vector2(_g_lat, _g_long) / rng_g * r
	if d.length() > r:
		d = d.normalized() * r
	_canvas.draw_circle(c + d, 6.0, AMBER)
	var f := ThemeDB.fallback_font
	_canvas.draw_string(f, c + Vector2(-r, r + 24.0), "LAT %+.1fG   LONG %+.1fG" % [_g_lat, -_g_long], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.8))


## 15 LEDs like an F1 steering wheel: 5 green, 5 red, 5 blue; flash at the limiter.
func _draw_shift_lights(c: Vector2) -> void:
	if _spec == null:
		return
	var norm := (_rpm - _rpm_idle) / (_rpm_redline - _rpm_idle)
	var start := _spec.shift_light_start
	var frac := clampf((norm - start) / (0.985 - start), 0.0, 1.0)
	var lit := int(round(frac * 15.0))
	var flash_on := fmod(_flash, 0.12) < 0.06
	for i in 15:
		var col: Color
		if i < 5:
			col = Color(0.15, 0.9, 0.3)
		elif i < 10:
			col = Color(1.0, 0.15, 0.1)
		else:
			col = Color(0.25, 0.5, 1.0)
		var on := i < lit
		if norm > 0.99 or _limiter:
			on = flash_on
		var x := c.x + (float(i) - 7.0) * 22.0
		_canvas.draw_circle(Vector2(x, c.y), 8.0, col if on else Color(col, 0.14))


## The five-light start gantry, mirrored on screen so it is visible from every camera.
func _draw_start_lights(c: Vector2) -> void:
	if race.state == RaceStart.State.RACING:
		return
	_canvas.draw_rect(Rect2(c - Vector2(150, 40), Vector2(300, 100)), Color(0, 0, 0, 0.5))
	for i in 5:
		for row in 2:
			var p := c + Vector2((float(i) - 2.0) * 56.0, -8.0 + row * 44.0)
			var col := Color(0.2, 0.03, 0.03)
			if race.green:
				col = Color(0.15, 1.0, 0.35)
			elif i < race.lit:
				col = Color(1.0, 0.12, 0.08)
			_canvas.draw_circle(p, 19.0, col)
			_canvas.draw_arc(p, 19.0, 0.0, TAU, 28, Color(0, 0, 0, 0.6), 2.0, true)


## Engine temperature: fills as you rev, the green band is the optimum window.
func _draw_engine_temp(o: Vector2) -> void:
	if race.state == RaceStart.State.RACING and race.engine_temp > 0.97:
		return
	var w := 330.0
	_canvas.draw_rect(Rect2(o.x, o.y, w, 8), Color(0, 0, 0, 0.55))
	var col := Color(0.35, 0.6, 1.0).lerp(Color(1.0, 0.65, 0.1), clampf(race.engine_temp, 0.0, 1.0))
	_canvas.draw_rect(Rect2(o.x, o.y, w * race.engine_temp, 8), col)
	_canvas.draw_rect(Rect2(o.x + w * 0.8, o.y - 2, 2, 12), Color(0.3, 1, 0.45, 0.9))
	_canvas.draw_string(ThemeDB.fallback_font, Vector2(o.x, o.y - 4), "ENGINE TEMP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.7))


## Four tyres seen from above: colour = temperature (blue cold, green in the window, red hot),
## the bar beside each tyre = rubber left. Press P (stationary) to fit a new set.
func _draw_tyres(o: Vector2) -> void:
	var f := ThemeDB.fallback_font
	var comp_col := _tyres.compound_color()
	_canvas.draw_circle(o + Vector2(12, 12), 12.0, comp_col)
	_canvas.draw_string(f, o + Vector2(7, 17), _tyres.compound_letter(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0, 0, 0, 0.85))
	_canvas.draw_string(f, o + Vector2(32, 17), "%s TYRES" % _tyres.compound_name(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.9))
	if _lock > 0.15 and fmod(_flash, 0.2) < 0.1:
		_canvas.draw_string(f, o + Vector2(120, 17), "LOCK-UP", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.25, 0.2))
	for i in 4:
		var col := i % 2
		var row := i / 2
		var x := o.x + 6.0 + col * 70.0
		var y := o.y + 30.0 + row * 62.0
		var st := _tyres.temp_state(i)
		var c: Color
		if st < 0.5:
			c = Color(0.25, 0.5, 1.0).lerp(Color(0.2, 0.9, 0.35), st * 2.0)
		else:
			c = Color(0.2, 0.9, 0.35).lerp(Color(1.0, 0.2, 0.15), (st - 0.5) * 2.0)
		_canvas.draw_rect(Rect2(x, y, 30, 52), Color(0, 0, 0, 0.45))
		_canvas.draw_rect(Rect2(x + 2, y + 2, 26, 48), c)
		var left := 1.0 - _tyres.wear_at(i)
		var bar_x := x + (-8.0 if col == 0 else 36.0)
		_canvas.draw_rect(Rect2(bar_x, y, 5, 52), Color(0, 0, 0, 0.45))
		_canvas.draw_rect(Rect2(bar_x, y + 52.0 * (1.0 - left), 5, 52.0 * left), Color(0.95, 0.95, 0.95, 0.9))
		_canvas.draw_string(f, Vector2(x + 2, y + 31), "%d°" % int(round(_tyres.temp_at(i))), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.85))


## Top view of the car with the four damage zones: front wing, rear wing, left and right corners.
func _draw_damage(o: Vector2) -> void:
	var f := ThemeDB.fallback_font
	_canvas.draw_string(f, o + Vector2(0, 4), "DAMAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.75))
	var pct := "%d%%" % int(round(_damage_total * 100.0))
	_canvas.draw_string(f, o + Vector2(112, 4), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, _damage_color(_damage_total))
	var c := o + Vector2(54, 32)
	_canvas.draw_rect(Rect2(c.x - 5, c.y - 18, 10, 36), Color(1, 1, 1, 0.55))              # body
	_canvas.draw_rect(Rect2(c.x - 22, c.y - 24, 44, 5), _damage_color(_damage[0]))          # front wing
	_canvas.draw_rect(Rect2(c.x - 16, c.y + 20, 32, 5), _damage_color(_damage[1]))          # rear wing
	_canvas.draw_rect(Rect2(c.x - 20, c.y - 14, 11, 30), _damage_color(_damage[2]))         # left side
	_canvas.draw_rect(Rect2(c.x + 9, c.y - 14, 11, 30), _damage_color(_damage[3]))          # right side


func _damage_color(d: float) -> Color:
	if d < 0.02:
		return Color(0.3, 0.85, 0.45, 0.9)
	if d < 0.5:
		return Color(0.3, 0.85, 0.45).lerp(Color(1.0, 0.75, 0.1), d * 2.0)
	return Color(1.0, 0.75, 0.1).lerp(Color(1.0, 0.2, 0.15), (d - 0.5) * 2.0)
