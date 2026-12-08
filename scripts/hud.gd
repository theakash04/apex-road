class_name Hud
extends CanvasLayer
## Minimal stage-1 HUD: speed, gear, RPM bar, drift banner, toasts and a help
## line. The full glass-style HUD with the SVG speedometer arc, G-meter and
## corner radar is ported in stage 5.

const ACCENT := Color(1.0, 0.23, 0.19)
const AMBER := Color(1.0, 0.67, 0.0)

var _canvas: Control
var _speed_label: Label
var _gear_label: Label
var _unit_label: Label
var _car_label: Label
var _drift_label: Label
var _toast_label: Label
var _help_label: Label
var _rpm: float = 0.0
var _rpm_idle: float = 900.0
var _rpm_redline: float = 7000.0
var _boost_norm: float = 0.0
var _toast_tween: Tween


func _ready() -> void:
	layer = 10
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_gauges)
	add_child(_canvas)

	_car_label = _make_label(22, Color.WHITE)
	_car_label.position = Vector2(32, 24)
	_speed_label = _make_label(88, Color.WHITE)
	_gear_label = _make_label(64, AMBER)
	_unit_label = _make_label(18, Color(1, 1, 1, 0.6))
	_unit_label.text = "KM/H"
	_drift_label = _make_label(26, AMBER)
	_toast_label = _make_label(24, Color.WHITE)
	_toast_label.modulate.a = 0.0
	_help_label = _make_label(13, Color(1, 1, 1, 0.55))
	_help_label.text = "W/S gas·brake   A/D steer   Space handbrake   E/Q shift   M manual   T traction   C camera   B park   R reset   H hide HUD"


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
	_car_label.text = "%s\n%s" % [spec.car_name, spec.subtitle]
	_rpm_idle = spec.idle_rpm
	_rpm_redline = spec.redline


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
	var size := _canvas.size
	var kmh := int(round(absf(p.speed) * 3.6))
	_speed_label.text = str(kmh)

	var g := "N"
	if p.gear == -1:
		g = "R"
	elif p.gear > 0:
		g = str(p.gear)
	_gear_label.text = g + ("" if p.manual_trans else "A")

	var info: String = "TC " + ["OFF", "SPORT", "ON"][p.tc_mode]
	if p.parking_brake:
		info += "   PARK"
	_help_label.text = info + "   |   W/S gas·brake  A/D steer  Space handbrake  E/Q shift  M manual  T traction  C camera  B park  R reset  H hide"

	if p.drift_angle_deg > 8.0:
		_drift_label.text = "DRIFT ANGLE // %d°" % int(p.drift_angle_deg)
	else:
		_drift_label.text = ""

	_rpm = p.rpm
	_boost_norm = p.boost_norm

	# Layout (bottom-right cluster)
	_speed_label.position = Vector2(size.x - 330, size.y - 190)
	_unit_label.position = Vector2(size.x - 120, size.y - 100)
	_gear_label.position = Vector2(size.x - 130, size.y - 190)
	_drift_label.position = Vector2(size.x * 0.5 - 130, 90)
	_toast_label.position = Vector2(size.x * 0.5 - 140, 140)
	_help_label.position = Vector2(32, size.y - 36)
	_canvas.queue_redraw()


func _draw_gauges() -> void:
	var size := _canvas.size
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
