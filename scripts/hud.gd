class_name Hud
extends CanvasLayer
## The in-race HUD, drawn in one pass (see UiStyle for the look).
##
##   top left      driver plate (number, name, car), lap panel (lap x/y, time, delta to your best lap,
##                 last / best, three sector chips, race clock and penalties)
##   top centre    start lights, race-control messages, flag banners (go, chequered, retired, pit stop)
##   top right     circuit map, penalty and warning chips
##   bottom left   car status (tyre temperature and wear, damage diagram) and the G meter
##   bottom centre shift lights, pit prompts
##   bottom right  rev arc with gear, speed, pedals and steering, driver-aid state
##
## Main feeds it every frame: `update(physics)`, `update_lap(timer)`, `set_inputs(inp)`; the rules
## object (`rules`) provides the race state; `message()` shows a race-control message.

const ACCENT := UiStyle.ACCENT
const AMBER := UiStyle.AMBER

var _canvas: Control
var _rpm: float = 0.0
var _rpm_idle: float = 900.0
var _rpm_redline: float = 7000.0
var _boost_norm: float = 0.0
var _speed_kmh: int = 0
var _gear_text: String = "N"
var _manual: bool = false
var _tc_mode: int = 1
var _parking: bool = false
var _aero_text: String = ""
var _aero_color: Color = Color.WHITE
var _drift_deg: float = 0.0
var _lap: LapTimer
var _in: Dictionary = {"throttle": 0.0, "brake": 0.0, "steer": 0.0}
## Extra status shown in the bottom line (mute).
var info_extra: String = ""
## Shown on the driver plate (set from the setup screen).
var driver_name: String = "DRIVER"
var driver_number: int = 7
var helmet_color: Color = Color.WHITE
## Helmet camera: draw the visor frame around the picture.
var visor: float = 0.0
var _visor_size := Vector2.ZERO
var _visor_polys: Array[PackedVector2Array] = []
var _visor_cols: Array[PackedColorArray] = []
var _damage: Array[float] = [0.0, 0.0, 0.0, 0.0]   # front, rear, left, right
var _damage_total: float = 0.0
## Set by main: the race-start state machine, the rules, and whether the boost key is held.
var race: RaceStart
var rules: RaceRules
var pit_limiter: bool = false
var boost_on: bool = false
var _spec: CarSpec
var _cam_text: String = ""
var _cam_color: Color = Color(1, 1, 1, 0.65)
var _g_lat: float = 0.0
var _g_long: float = 0.0
var _limiter: bool = false
var _flash: float = 0.0
var _tyres: TyreModel
var _lock: float = 0.0
var _map_pts: PackedVector2Array = PackedVector2Array()
var _map_start: PackedVector2Array = PackedVector2Array()
var _map_scale: float = 1.0
var _map_offset: Vector2 = Vector2.ZERO
var _car_pos: Vector2 = Vector2.ZERO
var _toast: String = ""
var _toast_t: float = 0.0
## Race-control messages: {text, severity, age}.
var _rc: Array[Dictionary] = []
var _banner: String = ""
var _banner_color: Color = Color.WHITE
var _banner_t: float = 0.0
var _banner_hold: bool = false


func _ready() -> void:
	layer = 10
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_all)
	add_child(_canvas)


func set_car(spec: CarSpec) -> void:
	_spec = spec
	_rpm_idle = spec.idle_rpm
	_rpm_redline = spec.redline


## Give the HUD the circuit outline for the minimap (north is up).
func set_track(data: TrackData, start_s: float) -> void:
	const MAP := 190.0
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
	_lap = timer


func set_inputs(inp: Dictionary) -> void:
	_in = inp


## Name of the active camera (a coloured one for the T-Cam pod).
func set_camera(text: String, color: Color = Color(1, 1, 1, 0.65)) -> void:
	_cam_text = text
	_cam_color = color


## A short message in the middle of the top edge (one at a time).
func toast(text: String) -> void:
	_toast = text
	_toast_t = 2.2


## A race-control message (kept in a short list that fades).
func message(text: String, severity: int = RaceRules.Severity.INFO) -> void:
	_rc.append({"text": text, "severity": severity, "age": 0.0})
	while _rc.size() > 4:
		_rc.pop_front()


## A big banner under the start lights. `hold` keeps it until `clear_banner`.
func banner(text: String, color: Color = Color.WHITE, seconds: float = 3.0, hold: bool = false) -> void:
	_banner = text
	_banner_color = color
	_banner_t = seconds
	_banner_hold = hold


func clear_banner() -> void:
	_banner = ""
	_banner_hold = false
	_banner_t = 0.0


func clear_messages() -> void:
	_rc.clear()
	clear_banner()
	_toast_t = 0.0


func toggle_visible() -> void:
	_canvas.visible = not _canvas.visible


func update(p: VehiclePhysics) -> void:
	_car_pos = Vector2(p.pos.x, p.pos.z) * _map_scale + _map_offset
	_speed_kmh = int(round(absf(p.speed) * 3.6))
	_gear_text = "N"
	if p.gear == -1:
		_gear_text = "R"
	elif p.gear > 0:
		_gear_text = str(p.gear)
	_manual = p.manual_trans
	_tc_mode = p.tc_mode
	_parking = p.parking_brake
	if _spec != null and _spec.flap:
		var open := p.aero_x > 0.5
		_aero_text = "FLAP OPEN" if open else ("FLAP: HOLD SHIFT ON A STRAIGHT" if not boost_on else "FLAP: WAITING FOR A STRAIGHT")
		_aero_color = UiStyle.GREEN if open else UiStyle.DIM
	elif _spec != null and _spec.active_aero:
		var x_mode := p.aero_x > 0.5
		_aero_text = ("X-MODE: LOW DRAG" if x_mode else "Z-MODE: DOWNFORCE") + ("   OVERTAKE" if boost_on else "")
		_aero_color = UiStyle.CYAN if x_mode else UiStyle.DIM
	else:
		_aero_text = "BOOST" if boost_on else ""
		_aero_color = UiStyle.AMBER
	_damage = [p.damage_front, p.damage_rear, p.damage_left, p.damage_right]
	_damage_total = p.damage_total()
	_g_lat = p.g_lat
	_g_long = p.g_long
	_limiter = p.limiter_cut
	_tyres = p.tyres
	_lock = p.lock_front
	_drift_deg = p.drift_angle_deg
	_rpm = p.rpm
	_boost_norm = p.boost_norm
	var dt := get_process_delta_time()
	_flash += dt
	_toast_t = maxf(0.0, _toast_t - dt)
	for m in _rc:
		m.age += dt
	while not _rc.is_empty() and float(_rc[0].age) > 7.0:
		_rc.pop_front()
	if not _banner_hold:
		_banner_t = maxf(0.0, _banner_t - dt)
	_canvas.queue_redraw()


# ---------------------------------------------------------------- drawing helpers

func _txt(text: String, pos: Vector2, size: int, color: Color = UiStyle.INK, font: Font = null, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	var f: Font = font if font != null else UiStyle.bold()
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		# For right alignment `pos.x` is the right edge of the text.
		pos.x -= f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		align = HORIZONTAL_ALIGNMENT_LEFT
		width = -1.0
	_canvas.draw_string(f, pos + Vector2(1.5, 1.5), text, align, width, size, Color(0, 0, 0, 0.55 * color.a))
	_canvas.draw_string(f, pos, text, align, width, size, color)


func _panel(r: Rect2, edge_color: Color = UiStyle.EDGE, bar: Color = Color(0, 0, 0, 0), radius: int = 10) -> void:
	_canvas.draw_style_box(UiStyle.box(UiStyle.PANEL, edge_color, radius), r)
	if bar.a > 0.0:
		_canvas.draw_rect(Rect2(r.position.x, r.position.y + 6, 4, r.size.y - 12), bar)


func _draw_all() -> void:
	var size := _canvas.size
	if visor > 0.0:
		_draw_visor(size)
	_draw_driver_plate(Vector2(18, 14))
	_draw_lap_panel(Vector2(18, 82))
	_draw_status_panel(Vector2(18, size.y - 206.0))
	_draw_gmeter(Vector2(374.0, size.y - 112.0))
	_draw_minimap(Vector2(size.x - 226.0, 14.0))
	_draw_race_chips(Vector2(size.x - 226.0, 232.0))
	_draw_cluster(Vector2(size.x - 436.0, size.y - 218.0))
	_draw_shift_lights(Vector2(size.x * 0.5, size.y - 52.0))
	var y := 14.0
	if race != null and race.state != RaceStart.State.RACING:
		_draw_start_lights(Vector2(size.x * 0.5, 66.0))
		y = 176.0
	y = _draw_messages(size, y)
	_draw_banner(size, y + 8.0)
	_draw_toast(size)
	_draw_pit_overlay(size)
	_draw_prompts(size)
	if race != null:
		_draw_engine_temp(Vector2(size.x - 436.0, size.y - 238.0))


# ---------------------------------------------------------------- top left

func _draw_driver_plate(o: Vector2) -> void:
	var r := Rect2(o, Vector2(340, 58))
	_panel(r)
	_canvas.draw_rect(Rect2(o + Vector2(0, 0), Vector2(62, 58)), ACCENT if _spec == null else _team_color())
	_canvas.draw_rect(Rect2(o + Vector2(62, 0), Vector2(5, 58)), helmet_color)
	_txt("%d" % driver_number, o + Vector2(0, 46), 40, Color.WHITE, UiStyle.title(), HORIZONTAL_ALIGNMENT_CENTER, 62.0)
	_txt(driver_name, o + Vector2(80, 31), 28, Color.WHITE, UiStyle.bold())
	var car := "" if _spec == null else _spec.car_name
	_txt(car, o + Vector2(80, 51), 15, UiStyle.DIM, UiStyle.text())
	_txt(_cam_text, o + Vector2(330, 51), 14, _cam_color, UiStyle.text(), HORIZONTAL_ALIGNMENT_RIGHT, 170.0)


func _team_color() -> Color:
	var c := _spec.accent_color
	return c if c.get_luminance() > 0.06 else _spec.body_color.lightened(0.25)


func _draw_lap_panel(o: Vector2) -> void:
	var r := Rect2(o, Vector2(340, 196))
	_panel(r)
	var racing := rules != null and rules.session == RaceRules.Session.RACE
	var lap_no := 1
	if _lap != null:
		lap_no = maxi(_lap.lap, 1)
	if racing:
		lap_no = mini(lap_no, rules.total_laps)
		_txt("LAP %d / %d" % [lap_no, rules.total_laps], o + Vector2(16, 30), 26, Color.WHITE)
		_txt("RACE", o + Vector2(324, 28), 14, UiStyle.ACCENT, UiStyle.bold(), HORIZONTAL_ALIGNMENT_RIGHT, 80.0)
	else:
		_txt("LAP %d" % lap_no, o + Vector2(16, 30), 26, Color.WHITE)
		_txt("PRACTICE", o + Vector2(324, 28), 14, UiStyle.CYAN, UiStyle.bold(), HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
	if _lap == null:
		return
	# Lap time (big), turns red when the lap is deleted.
	var running := _lap.running
	var tcol := Color.WHITE
	var tag := ""
	if _lap.lap_invalid and running:
		tcol = Color(1.0, 0.4, 0.35)
		tag = "DELETED"
	_txt(LapTimer.fmt(_lap.lap_time if running else -1.0), o + Vector2(16, 76), 44, tcol, UiStyle.title_semi())
	if tag != "":
		_txt(tag, o + Vector2(324, 74), 15, Color(1.0, 0.4, 0.35), UiStyle.bold(), HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
	elif not running:
		_txt("cross the line to start timing", o + Vector2(16, 98), 14, UiStyle.DIM, UiStyle.text())
	# Delta to the best lap: a bar centred at its middle, green to the left (faster), red to the right.
	if running and _lap.has_delta and not _lap.lap_invalid:
		var d := clampf(_lap.delta, -2.0, 2.0)
		var bx := o.x + 16.0
		var bw := 308.0
		var by := o.y + 90.0
		_canvas.draw_rect(Rect2(bx, by, bw, 6), Color(1, 1, 1, 0.1))
		var mid := bx + bw * 0.5
		var half := bw * 0.5 * (d / 2.0)
		var col := UiStyle.delta_color(_lap.delta)
		_canvas.draw_rect(Rect2(minf(mid, mid + half), by, absf(half), 6), col)
		_canvas.draw_rect(Rect2(mid - 1, by - 3, 2, 12), Color(1, 1, 1, 0.6))
		_txt(UiStyle.fmt_delta(_lap.delta), o + Vector2(324, 74), 20, col, UiStyle.bold(), HORIZONTAL_ALIGNMENT_RIGHT, 100.0)
	# Last and best.
	var last_col := Color.WHITE if _lap.last_valid else Color(1.0, 0.45, 0.4)
	_txt("LAST", o + Vector2(16, 126), 14, UiStyle.DIM, UiStyle.text())
	_txt(LapTimer.fmt(_lap.last) + ("" if _lap.last_valid or _lap.last < 0.0 else "  X"), o + Vector2(62, 127), 20, last_col)
	_txt("BEST", o + Vector2(190, 126), 14, UiStyle.DIM, UiStyle.text())
	_txt(LapTimer.fmt(_lap.best), o + Vector2(236, 127), 20, UiStyle.PURPLE if _lap.best > 0.0 else UiStyle.DIM)
	# Sector chips.
	for i in 3:
		var sx := o.x + 16.0 + float(i) * 104.0
		var sr := Rect2(sx, o.y + 138.0, 98.0, 24.0)
		var col := Color(1, 1, 1, 0.08)
		var txt_col := UiStyle.DIM
		var shown := _lap.sectors[i]
		if shown < 0.0 and not running:
			shown = _lap.last_sectors[i]
		if shown >= 0.0:
			var c: int = _lap.sector_colors[i]
			if c == LapTimer.SectorColor.BEST:
				col = Color(UiStyle.PURPLE, 0.55)
			elif c == LapTimer.SectorColor.SLOWER:
				col = Color(UiStyle.AMBER, 0.4)
			txt_col = Color.WHITE
		var active := running and i == _current_sector()
		_canvas.draw_rect(sr, col)
		if active:
			_canvas.draw_rect(sr, Color(1, 1, 1, 0.55), false, 1.5)
		_txt("S%d" % (i + 1), Vector2(sr.position.x + 6, sr.position.y + 18), 13, UiStyle.DIM, UiStyle.text())
		var st := "-" if shown < 0.0 else "%.3f" % shown
		_txt(st, Vector2(sr.position.x + 92, sr.position.y + 18), 16, txt_col, UiStyle.bold(), HORIZONTAL_ALIGNMENT_RIGHT, 60.0)
	# Race clock and penalties.
	if racing:
		_txt("RACE", o + Vector2(16, 184), 14, UiStyle.DIM, UiStyle.text())
		var shown_time := rules.race_time
		_txt(LapTimer.fmt(shown_time), o + Vector2(62, 185), 20, Color.WHITE)
		if rules.penalty_seconds > 0.0:
			_txt("+%d s" % int(rules.penalty_seconds), o + Vector2(324, 185), 20, UiStyle.ACCENT, UiStyle.bold(), HORIZONTAL_ALIGNMENT_RIGHT, 80.0)


func _current_sector() -> int:
	if _lap == null:
		return 0
	for i in 3:
		if _lap.sectors[i] < 0.0:
			return i
	return 2


# ---------------------------------------------------------------- top right

func _draw_minimap(o: Vector2) -> void:
	if _map_pts.size() < 2:
		return
	_panel(Rect2(o - Vector2(4, 0), Vector2(216, 216)), UiStyle.EDGE, Color(0, 0, 0, 0), 12)
	var base := o + Vector2(6, 12)
	var line := PackedVector2Array()
	for pt in _map_pts:
		line.append(base + pt)
	_canvas.draw_polyline(line, Color(0, 0, 0, 0.5), 7.0, true)
	_canvas.draw_polyline(line, Color(1, 1, 1, 0.8), 3.0, true)
	_canvas.draw_line(base + _map_start[0], base + _map_start[1], ACCENT, 3.5)
	if rules != null:
		pass
	_canvas.draw_circle(base + _car_pos, 7.0, Color(0, 0, 0, 0.6))
	_canvas.draw_circle(base + _car_pos, 5.0, AMBER)


## Penalty and warning chips under the map (race only), and the compound being run.
func _draw_race_chips(o: Vector2) -> void:
	if rules == null or rules.session != RaceRules.Session.RACE:
		return
	var r := Rect2(o - Vector2(4, 0), Vector2(216, 56))
	_panel(r)
	_txt("TRACK LIMITS", o + Vector2(8, 20), 13, UiStyle.DIM, UiStyle.text())
	for i in RaceRules.STRIKES_PER_PENALTY:
		var c := o + Vector2(140.0 + float(i) * 22.0, 15.0)
		var lit := i < rules.warnings
		_canvas.draw_circle(c, 7.0, UiStyle.AMBER if lit else Color(1, 1, 1, 0.12))
	var pen := "PENALTIES  +%d s" % int(rules.penalty_seconds) if rules.penalty_seconds > 0.0 else "NO PENALTIES"
	if rules.penalty_owed > 0.0:
		pen += "  (SERVE IN PIT)"
	elif rules.penalty_served > 0.0 and rules.penalty_seconds <= 0.0:
		pen = "PENALTY SERVED"
	_txt(pen, o + Vector2(8, 44), 16, UiStyle.ACCENT if rules.penalty_seconds > 0.0 else UiStyle.GREEN)


# ---------------------------------------------------------------- bottom left

func _draw_status_panel(o: Vector2) -> void:
	var r := Rect2(o, Vector2(320, 188))
	_panel(r)
	_txt("CAR STATUS", o + Vector2(16, 24), 14, UiStyle.DIM, UiStyle.text())
	if _tyres != null:
		_draw_tyres(o + Vector2(16, 34))
	_draw_damage(o + Vector2(206, 34))
	var pct := "%d%%" % int(round(_damage_total * 100.0))
	_txt("DAMAGE " + pct, o + Vector2(306, 24), 16, _damage_color(_damage_total), UiStyle.bold(), HORIZONTAL_ALIGNMENT_RIGHT, 140.0)


## Four tyres seen from above: colour = temperature (blue cold, green in the window, red hot),
## the bar beside each tyre = rubber left.
func _draw_tyres(o: Vector2) -> void:
	var comp_col := _tyres.compound_color()
	_canvas.draw_circle(o + Vector2(11, 11), 11.0, comp_col)
	_txt(_tyres.compound_letter(), o + Vector2(0, 17), 15, Color(0, 0, 0, 0.85), UiStyle.title(), HORIZONTAL_ALIGNMENT_CENTER, 22.0)
	_txt(_tyres.compound_name(), o + Vector2(30, 17), 15, UiStyle.INK)
	if _lock > 0.15 and fmod(_flash, 0.2) < 0.1:
		_txt("LOCK-UP", o + Vector2(100, 17), 14, UiStyle.ACCENT)
	for i in 4:
		var col := i % 2
		var row := i / 2
		var x := o.x + 14.0 + col * 82.0
		var y := o.y + 30.0 + row * 62.0
		var st := _tyres.temp_state(i)
		var c: Color
		if st < 0.5:
			c = Color(0.25, 0.5, 1.0).lerp(Color(0.2, 0.9, 0.35), st * 2.0)
		else:
			c = Color(0.2, 0.9, 0.35).lerp(Color(1.0, 0.2, 0.15), (st - 0.5) * 2.0)
		_canvas.draw_rect(Rect2(x, y, 32, 54), Color(0, 0, 0, 0.5))
		_canvas.draw_rect(Rect2(x + 2, y + 2, 28, 50), c)
		var left := 1.0 - _tyres.wear_at(i)
		var bar_x := x + (-9.0 if col == 0 else 38.0)
		_canvas.draw_rect(Rect2(bar_x, y, 5, 54), Color(0, 0, 0, 0.5))
		var wc := Color(0.95, 0.95, 0.95, 0.9) if left > 0.3 else UiStyle.ACCENT
		_canvas.draw_rect(Rect2(bar_x, y + 54.0 * (1.0 - left), 5, 54.0 * left), wc)
		_txt("%d°" % int(round(_tyres.temp_at(i))), Vector2(x, y + 33), 14, Color(0, 0, 0, 0.9), UiStyle.bold(), HORIZONTAL_ALIGNMENT_CENTER, 32.0)


## Top view of the car with the four damage zones: front wing, rear wing, left and right corners.
func _draw_damage(o: Vector2) -> void:
	var c := o + Vector2(50, 70)
	var warn := _damage_total > 0.6 and fmod(_flash, 0.6) < 0.3
	_canvas.draw_rect(Rect2(c.x - 8, c.y - 44, 16, 88), Color(1, 1, 1, 0.5))                      # body
	_canvas.draw_rect(Rect2(c.x - 34, c.y - 56, 68, 8), _damage_color(_damage[0]))                 # front wing
	_canvas.draw_rect(Rect2(c.x - 26, c.y + 48, 52, 8), _damage_color(_damage[1]))                 # rear wing
	_canvas.draw_rect(Rect2(c.x - 32, c.y - 34, 18, 72), _damage_color(_damage[2]))                # left side
	_canvas.draw_rect(Rect2(c.x + 14, c.y - 34, 18, 72), _damage_color(_damage[3]))                # right side
	if warn:
		_canvas.draw_rect(Rect2(c.x - 40, c.y - 62, 80, 130), UiStyle.ACCENT, false, 2.0)


func _damage_color(d: float) -> Color:
	if d < 0.02:
		return Color(0.3, 0.85, 0.45, 0.9)
	if d < 0.5:
		return Color(0.3, 0.85, 0.45).lerp(Color(1.0, 0.75, 0.1), d * 2.0)
	return Color(1.0, 0.75, 0.1).lerp(Color(1.0, 0.2, 0.15), (d - 0.5) * 2.0)


## Friction-circle style G meter: the dot shows lateral (x) and longitudinal (y) acceleration.
func _draw_gmeter(c: Vector2) -> void:
	var rng_g := 5.0 if (_spec != null and _spec.open_wheel) else 2.0
	var r := 52.0
	_canvas.draw_circle(c, r + 5.0, Color(0.035, 0.04, 0.055, 0.72))
	for k in [0.5, 1.0]:
		_canvas.draw_arc(c, r * k, 0.0, TAU, 48, Color(1, 1, 1, 0.2), 1.0, true)
	_canvas.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(1, 1, 1, 0.16), 1.0)
	_canvas.draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(1, 1, 1, 0.16), 1.0)
	# +g_lat is to the car's right; accelerating pushes the dot down (you are pushed back in the seat).
	var d := Vector2(_g_lat, _g_long) / rng_g * r
	if d.length() > r:
		d = d.normalized() * r
	_canvas.draw_circle(c + d, 6.0, AMBER)
	_txt("%.1f G" % Vector2(_g_lat, _g_long).length(), c + Vector2(-r, r + 24.0), 15, UiStyle.DIM, UiStyle.bold(), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0)


# ---------------------------------------------------------------- bottom right: the cluster

func _draw_cluster(o: Vector2) -> void:
	_panel(Rect2(o, Vector2(418, 200)))
	var c := o + Vector2(104, 106)
	var r := 82.0
	var a0 := deg_to_rad(135.0)
	var span := deg_to_rad(270.0)
	_canvas.draw_arc(c, r, a0, a0 + span, 64, Color(1, 1, 1, 0.1), 12.0, true)
	var norm := clampf((_rpm - _rpm_idle) / maxf(_rpm_redline - _rpm_idle, 1.0), 0.0, 1.0)
	# Colour by zone: blue, amber from 70 %, red from 86 % (the shift-light zone).
	var zones: Array = [[0.0, 0.7, Color(0.22, 0.74, 0.97)], [0.7, 0.86, AMBER], [0.86, 1.0, ACCENT]]
	for z: Array in zones:
		var lo: float = z[0]
		var hi: float = minf(z[1], norm)
		if hi > lo:
			_canvas.draw_arc(c, r, a0 + span * lo, a0 + span * hi, maxi(4, int(40.0 * (hi - lo))), z[2], 12.0, true)
	var flash_on := fmod(_flash, 0.12) < 0.06
	if norm > 0.985 or _limiter:
		_canvas.draw_arc(c, r + 12.0, a0, a0 + span, 64, Color(ACCENT, 0.9 if flash_on else 0.2), 3.0, true)
	# Tick marks every 1000 rpm are too many at 15k rpm: draw a tick every 10 % and the redline mark.
	for k in 11:
		var a := a0 + span * float(k) / 10.0
		var dir := Vector2(cos(a), sin(a))
		_canvas.draw_line(c + dir * (r + 11.0), c + dir * (r + (17.0 if k % 5 == 0 else 14.0)), Color(1, 1, 1, 0.35), 1.5)
	# Gear in the middle.
	var gcol := Color.WHITE
	if _gear_text == "N":
		gcol = UiStyle.GREEN
	elif _gear_text == "R":
		gcol = UiStyle.ACCENT
	_txt(_gear_text, c + Vector2(-40, 26), 84, gcol, UiStyle.title(), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	_txt("%d" % int(round(_rpm)), c + Vector2(-40, 58), 15, UiStyle.DIM, UiStyle.bold(), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	_txt("RPM", c + Vector2(-40, 73), 11, UiStyle.DIM, UiStyle.text(), HORIZONTAL_ALIGNMENT_CENTER, 80.0)
	# Speed on the right.
	var sx := o.x + 206.0
	_txt(str(_speed_kmh), Vector2(sx + 150.0, o.y + 76), 74, Color.WHITE, UiStyle.title_semi(), HORIZONTAL_ALIGNMENT_RIGHT, 150.0)
	_txt("KM/H", Vector2(sx + 156.0, o.y + 76), 16, UiStyle.DIM, UiStyle.bold())
	# Mode chips.
	var mode_col := Color(1.0, 0.55, 0.25) if _manual else UiStyle.GREEN
	_txt("MANUAL" if _manual else "AUTO", Vector2(sx, o.y + 102), 17, mode_col)
	_txt("TC " + ["OFF", "SPORT", "ON"][_tc_mode], Vector2(sx + 78.0, o.y + 102), 17, UiStyle.INK if _tc_mode > 0 else UiStyle.DIM)
	if pit_limiter:
		_txt("PIT %d" % int(PitLane.SPEED_LIMIT_KMH), Vector2(sx + 148.0, o.y + 102), 17, UiStyle.AMBER)
	elif _parking:
		_txt("PARK", Vector2(sx + 148.0, o.y + 102), 17, UiStyle.ACCENT)
	# Pedals and steering.
	var thr := clampf(float(_in.get("throttle", 0.0)), 0.0, 1.0)
	var brk := clampf(float(_in.get("brake", 0.0)), 0.0, 1.0)
	var steer := clampf(float(_in.get("steer", 0.0)), -1.0, 1.0)
	var bx := sx
	var bw := 192.0
	_txt("THR", Vector2(bx, o.y + 128), 12, UiStyle.DIM, UiStyle.text())
	_canvas.draw_rect(Rect2(bx + 34, o.y + 118, bw - 34, 9), Color(1, 1, 1, 0.1))
	_canvas.draw_rect(Rect2(bx + 34, o.y + 118, (bw - 34) * thr, 9), UiStyle.GREEN)
	_txt("BRK", Vector2(bx, o.y + 144), 12, UiStyle.DIM, UiStyle.text())
	_canvas.draw_rect(Rect2(bx + 34, o.y + 134, bw - 34, 9), Color(1, 1, 1, 0.1))
	_canvas.draw_rect(Rect2(bx + 34, o.y + 134, (bw - 34) * brk, 9), UiStyle.ACCENT)
	_txt("STR", Vector2(bx, o.y + 160), 12, UiStyle.DIM, UiStyle.text())
	var sm := bx + 34.0 + (bw - 34.0) * 0.5
	_canvas.draw_rect(Rect2(bx + 34, o.y + 150, bw - 34, 9), Color(1, 1, 1, 0.1))
	# steer > 0 is left in the physics convention, so it fills to the left of the middle.
	var half := (bw - 34.0) * 0.5 * steer
	_canvas.draw_rect(Rect2(sm - maxf(half, 0.0), o.y + 150, absf(half), 9), UiStyle.CYAN)
	_canvas.draw_rect(Rect2(sm - 1, o.y + 147, 2, 15), Color(1, 1, 1, 0.5))
	# Aero / flap line and the overtake energy.
	if _aero_text != "":
		_txt(_aero_text, Vector2(o.x + 16.0, o.y + 190.0), 14, _aero_color, UiStyle.bold())
	if _boost_norm > 0.01:
		_canvas.draw_rect(Rect2(o.x + 206.0, o.y + 171.0, 192.0 * _boost_norm, 4), UiStyle.GREEN)
	if _drift_deg > 8.0:
		_txt("DRIFT %d°" % int(_drift_deg), Vector2(o.x + 206.0, o.y + 190.0), 14, AMBER, UiStyle.bold())


## 15 LEDs like a racing steering wheel: 5 green, 5 red, 5 blue; flash at the limiter.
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


# ---------------------------------------------------------------- centre

## The five-light start gantry, mirrored on screen so it is visible from every camera.
func _draw_start_lights(c: Vector2) -> void:
	_canvas.draw_style_box(UiStyle.box(Color(0, 0, 0, 0.55), UiStyle.EDGE, 10), Rect2(c - Vector2(150, 52), Vector2(300, 108)))
	for i in 5:
		for row in 2:
			var p := c + Vector2((float(i) - 2.0) * 56.0, -22.0 + row * 44.0)
			var col := Color(0.2, 0.03, 0.03)
			if race.green:
				col = Color(0.15, 1.0, 0.35)
			elif i < race.lit:
				col = Color(1.0, 0.12, 0.08)
			_canvas.draw_circle(p, 19.0, col)
			_canvas.draw_arc(p, 19.0, 0.0, TAU, 28, Color(0, 0, 0, 0.6), 2.0, true)
	var m := race.message
	if race.state == RaceStart.State.GO:
		m = "GO!"
		if race.reaction_time >= 0.0:
			m += "   REACTION %.3f s" % race.reaction_time
		elif race.launch_held:
			m += "   LAUNCH %d RPM" % int(race.launch_rpm)
	if m != "":
		var col := UiStyle.GREEN if race.state == RaceStart.State.GO else Color.WHITE
		_txt(m, Vector2(c.x - 400.0, c.y + 84.0), 26, col, UiStyle.bold(), HORIZONTAL_ALIGNMENT_CENTER, 800.0)


## Race-control messages as stacked strips; returns the y below the last one.
func _draw_messages(size: Vector2, y0: float) -> float:
	var y := y0
	for m in _rc:
		var a := 1.0 - smoothstep(5.5, 7.0, float(m.age))
		var sev: int = m.severity
		var col := UiStyle.INK
		match sev:
			RaceRules.Severity.GOOD:
				col = UiStyle.GREEN
			RaceRules.Severity.WARNING:
				col = UiStyle.AMBER
			RaceRules.Severity.PENALTY:
				col = Color(1.0, 0.4, 0.35)
		var text: String = m.text
		var w := UiStyle.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 52.0
		var r := Rect2(size.x * 0.5 - w * 0.5, y, w, 32)
		_canvas.draw_style_box(UiStyle.box(Color(0.03, 0.035, 0.05, 0.8 * a), Color(col, 0.7 * a), 8), r)
		_canvas.draw_rect(Rect2(r.position.x, r.position.y + 5, 4, 22), Color(col, a))
		_txt(text, Vector2(r.position.x + 20, r.position.y + 23), 20, Color(col, a))
		y += 38.0
	return y


func _draw_banner(size: Vector2, y: float) -> void:
	if _banner == "" or (_banner_t <= 0.0 and not _banner_hold):
		return
	var a := 1.0 if _banner_hold else clampf(_banner_t / 0.5, 0.0, 1.0)
	if rules != null and rules.phase == RaceRules.Phase.FINISHED and _banner == "CHEQUERED FLAG":
		_draw_chequered(size, y, a)
		return
	_txt(_banner, Vector2(0, y + 40.0), 54, Color(_banner_color, a), UiStyle.title(), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_chequered(size: Vector2, y: float, a: float) -> void:
	var w := 420.0
	var h := 24.0
	var cell := 12.0
	var x0 := size.x * 0.5 - w * 0.5
	for row in 2:
		for col in int(w / cell):
			var white := (row + col) % 2 == 0
			_canvas.draw_rect(Rect2(x0 + col * cell, y + row * cell, cell, cell), Color(0.95, 0.95, 0.95, a) if white else Color(0.05, 0.05, 0.06, a))
	_txt("CHEQUERED FLAG", Vector2(0, y + h + 52.0), 52, Color(1, 1, 1, a), UiStyle.title(), HORIZONTAL_ALIGNMENT_CENTER, size.x)


func _draw_toast(size: Vector2) -> void:
	if _toast_t <= 0.0:
		return
	var a := clampf(_toast_t / 0.5, 0.0, 1.0)
	var text := _toast
	var w := UiStyle.bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 40.0
	var r := Rect2(size.x * 0.5 - w * 0.5, size.y - 120.0, w, 34)
	_canvas.draw_style_box(UiStyle.box(Color(0.03, 0.035, 0.05, 0.78 * a), Color(1, 1, 1, 0.14 * a), 8), r)
	_txt(text, Vector2(r.position.x, r.position.y + 25), 22, Color(1, 1, 1, a), UiStyle.bold(), HORIZONTAL_ALIGNMENT_CENTER, w)


## Pit stop in progress: crew panel with a progress bar.
func _draw_pit_overlay(size: Vector2) -> void:
	if rules == null or not rules.in_pit_stop():
		return
	var r := Rect2(size.x * 0.5 - 220.0, size.y * 0.5 - 90.0, 440, 130)
	_canvas.draw_style_box(UiStyle.box(Color(0.03, 0.035, 0.05, 0.88), Color(UiStyle.CYAN, 0.7), 12, 2), r)
	_txt("PIT STOP", Vector2(r.position.x, r.position.y + 42), 34, Color.WHITE, UiStyle.title(), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var done := 1.0 - rules.pit_remaining / maxf(rules.pit_total, 0.01)
	_canvas.draw_rect(Rect2(r.position.x + 24, r.position.y + 62, r.size.x - 48, 12), Color(1, 1, 1, 0.12))
	_canvas.draw_rect(Rect2(r.position.x + 24, r.position.y + 62, (r.size.x - 48) * done, 12), UiStyle.CYAN)
	var what := "FITTING %s TYRES" % TyreModel.NAMES[clampi(rules.pit_compound, 0, 2)]
	if _damage_total > 0.02:
		what += "  +  REPAIRS"
	var count := rules.pit_remaining
	if rules.is_serving_penalty():
		what = "SERVING PENALTY: HANDS OFF"
		count = rules.pit_remaining - rules.pit_work
	_txt(what, Vector2(r.position.x, r.position.y + 102), 20, UiStyle.ACCENT if rules.is_serving_penalty() else UiStyle.INK, UiStyle.bold(), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_txt("%.1f s" % count, Vector2(r.position.x, r.position.y + 124), 14, UiStyle.DIM, UiStyle.text(), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


## Small prompts near the bottom centre: pit box, critical damage, track limits.
func _draw_prompts(size: Vector2) -> void:
	if rules == null or rules.in_pit_stop():
		return
	var lines: Array[Array] = []
	if rules.phase == RaceRules.Phase.RACING or rules.session == RaceRules.Session.PRACTICE:
		if rules.in_pit_box and absf(float(_speed_kmh)) < 5.0:
			lines.append(["PIT BOX   1 SOFT   2 MEDIUM   3 HARD   P NEXT SET", UiStyle.CYAN])
			if rules.penalty_owed > 0.0:
				lines.append(["%d s PENALTY WILL BE SERVED FIRST" % int(rules.penalty_owed), UiStyle.AMBER])
		elif rules.in_pit_box:
			lines.append(["PIT BOX: STOP HERE", UiStyle.CYAN])
		elif rules.in_pit_lane and rules.box_ahead > 0.0 and rules.box_ahead < 300.0:
			lines.append(["PIT BOX AHEAD  %d m  (left)" % int(rules.box_ahead), UiStyle.CYAN])
		elif not rules.in_pit_lane and rules.pit_entry_ahead > 0.0 and rules.pit_entry_ahead < 600.0 and (rules.damage_critical or _worn() or rules.penalty_owed > 0.0):
			var why := "SERVE %d s PENALTY" % int(rules.penalty_owed) if rules.penalty_owed > 0.0 else "PIT ENTRY"
			lines.append(["%s  %d m  (left)   L = LIMITER" % [why, int(rules.pit_entry_ahead)], UiStyle.CYAN])
		if rules.in_pit_lane:
			if rules.pit_speeding:
				lines.append(["SLOW DOWN: PIT LANE LIMIT %d km/h" % int(RaceRules.PIT_SPEED_LIMIT_KMH), UiStyle.ACCENT if fmod(_flash, 0.6) < 0.35 else UiStyle.AMBER])
			else:
				lines.append(["PIT LANE  %d km/h LIMIT" % int(RaceRules.PIT_SPEED_LIMIT_KMH), UiStyle.AMBER])
		if rules.damage_critical and rules.session == RaceRules.Session.RACE:
			lines.append(["DAMAGE CRITICAL: PIT OR RETIRE", UiStyle.ACCENT if fmod(_flash, 0.8) < 0.5 else UiStyle.AMBER])
		if rules.stopped_for >= RaceRules.STOPPED_WARN and rules.session == RaceRules.Session.RACE:
			lines.append(["STOPPED: RETIRED IN %d s" % int(ceil(RaceRules.STOPPED_RETIRE - rules.stopped_for)), UiStyle.ACCENT])
		if rules.beyond_line:
			lines.append(["BEYOND THE WHITE LINE", UiStyle.AMBER])
	var y := size.y - 96.0
	for ln in lines:
		_txt(str(ln[0]), Vector2(size.x * 0.5 - 400.0, y), 22, ln[1], UiStyle.bold(), HORIZONTAL_ALIGNMENT_CENTER, 800.0)
		y -= 28.0


func _worn() -> bool:
	if _tyres == null:
		return false
	var w := 0.0
	for i in 4:
		w = maxf(w, _tyres.wear_at(i))
	return w > 0.6


## Engine temperature: fills as you rev (grid and start only).
func _draw_engine_temp(o: Vector2) -> void:
	if race.state == RaceStart.State.RACING or race.state == RaceStart.State.GO:
		return
	var w := 418.0
	_canvas.draw_rect(Rect2(o.x, o.y, w, 8), Color(0, 0, 0, 0.55))
	var col := Color(0.35, 0.6, 1.0).lerp(Color(1.0, 0.65, 0.1), clampf(race.engine_temp, 0.0, 1.0))
	_canvas.draw_rect(Rect2(o.x, o.y, w * race.engine_temp, 8), col)
	_canvas.draw_rect(Rect2(o.x + w * 0.8, o.y - 2, 2, 12), Color(0.3, 1, 0.45, 0.9))
	_txt("ENGINE TEMP", Vector2(o.x, o.y - 5), 12, UiStyle.DIM, UiStyle.text())


# ---------------------------------------------------------------- helmet visor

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
