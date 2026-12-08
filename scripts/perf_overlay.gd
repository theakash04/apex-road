class_name PerfOverlay
extends CanvasLayer
## Small frame-rate read-out in the top-right corner (F3 toggles it). It keeps running while the
## game is paused or the setup screen is up, so you can see what a graphics change did.

var _label: Label
var _acc: float = 0.0
var _frames: int = 0
var _worst: float = 0.0
## Filled in by Main: the preset in use and what the scene is rendered at.
var quality_name: String = ""


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 5)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_label.offset_right = -14
	_label.offset_top = 2
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


func _process(delta: float) -> void:
	_acc += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _acc < 0.5:
		return
	var fps := float(_frames) / _acc
	var vp := get_viewport()
	var scale3d := vp.scaling_3d_scale
	var win := vp.get_visible_rect().size
	var res := Vector2i(int(win.x * scale3d), int(win.y * scale3d))
	# The visible rect is in canvas units; with canvas_items stretch the window is what counts.
	var real := DisplayServer.window_get_size()
	res = Vector2i(int(real.x * scale3d), int(real.y * scale3d))
	_label.text = "%d FPS  ·  %.1f ms  (worst %.0f)  ·  %d×%d  ·  %s" % [
		roundi(fps), 1000.0 / maxf(fps, 0.1), _worst * 1000.0, res.x, res.y, quality_name]
	_label.add_theme_color_override("font_color",
		Color(0.45, 1.0, 0.55) if fps >= 55.0 else (Color(1.0, 0.8, 0.3) if fps >= 30.0 else Color(1.0, 0.4, 0.35)))
	_acc = 0.0
	_frames = 0
	_worst = 0.0
