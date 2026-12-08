class_name GameMenus
extends CanvasLayer
## The setup screen shown before the race (driver, car, tyres, time of day, driver aids) and the
## pause menu. Pure UI: it edits a GameSettings and tells Main what to do through signals.
##
## Runs with process_mode ALWAYS so the pause menu keeps working while the tree is paused.

signal start_requested
signal setup_changed            ## any choice changed: Main previews it on the car / sky
signal resume_requested
signal restart_requested
signal setup_requested          ## "change setup" from the pause menu
signal mute_requested
signal quit_requested
signal pause_toggled

const ACCENT := Color(1.0, 0.23, 0.19)
const PANEL := Color(0.045, 0.05, 0.065, 0.92)
const INK := Color(0.93, 0.94, 0.96)
const DIM := Color(0.93, 0.94, 0.96, 0.58)

const TYRE_NOTES: Array[String] = [
	"Most grip, wears out fastest. Heats up quickly.",
	"Balanced: good grip and a decent stint.",
	"Least grip, lasts longest. Needs heat to work.",
]
const TIME_NOTES: Array[String] = [
	"Bright and hot: the track is at its warmest.",
	"Low sun, long shadows, warm light.",
	"Sunset with the street lamps coming on.",
	"Floodlit night race, cool track.",
]

var settings: GameSettings
var muted: bool = false:
	set(v):
		muted = v
		if _mute_btn != null:
			_mute_btn.text = "SOUND: OFF" if muted else "SOUND: ON"

var _theme: Theme
var _setup: Control
var _pause: Control
var _name_edit: LineEdit
var _car_note: Label
var _tyre_note: Label
var _time_note: Label
var _pause_name: Label
var _mute_btn: Button
var _start_btn: Button
var _resume_btn: Button
var _cars: Array[CarSpec] = []
var _gfx_buttons: Array[Button] = []
var _gfx_note: Label
var _gfx_pause_btn: Button


func _init(p_settings: GameSettings) -> void:
	settings = p_settings
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_cars = CarDatabase.selectable()
	_theme = _make_theme()
	_build_setup()
	_build_pause()
	show_setup()


# ---------------------------------------------------------------- public

func show_setup() -> void:
	_pause.visible = false
	_setup.visible = true
	_name_edit.text = settings.driver_name
	_start_btn.grab_focus()


func show_pause() -> void:
	_pause_name.text = "%s  ·  %s" % [settings.driver_name, _spec().car_name]
	refresh_graphics()
	_setup.visible = false
	_pause.visible = true
	_resume_btn.grab_focus()


func hide_all() -> void:
	_setup.visible = false
	_pause.visible = false
	get_viewport().gui_release_focus()


func is_setup_open() -> bool:
	return _setup.visible


func is_pause_open() -> bool:
	return _pause.visible


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and not _setup.visible:
			pause_toggled.emit()
			get_viewport().set_input_as_handled()
		elif (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and _setup.visible:
			_start()
			get_viewport().set_input_as_handled()


func _spec() -> CarSpec:
	for c in _cars:
		if c.id == settings.car_id:
			return c
	return _cars[0]


func _start() -> void:
	settings.driver_name = GameSettings.clean_name(_name_edit.text)
	_name_edit.text = settings.driver_name
	settings.save()
	start_requested.emit()


# ---------------------------------------------------------------- theme

func _flat(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 8, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.set_font_size("font_size", "Label", 16)
	t.set_color("font_color", "Label", INK)
	t.set_font_size("font_size", "Button", 17)
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_stylebox("normal", "Button", _flat(Color(0.12, 0.13, 0.17, 0.95), Color(1, 1, 1, 0.1)))
	t.set_stylebox("hover", "Button", _flat(Color(0.2, 0.21, 0.27, 0.98), Color(1, 1, 1, 0.3)))
	t.set_stylebox("pressed", "Button", _flat(ACCENT, ACCENT.lightened(0.2)))
	t.set_stylebox("focus", "Button", _flat(Color(0, 0, 0, 0), Color(1, 1, 1, 0.55), 8, 2))
	t.set_stylebox("normal", "LineEdit", _flat(Color(0.02, 0.025, 0.035, 0.9), Color(1, 1, 1, 0.22)))
	t.set_stylebox("focus", "LineEdit", _flat(Color(0.02, 0.025, 0.035, 0.95), ACCENT, 8, 2))
	t.set_font_size("font_size", "LineEdit", 22)
	t.set_color("font_color", "LineEdit", Color.WHITE)
	t.set_color("caret_color", "LineEdit", ACCENT)
	return t


func _label(text: String, size: int = 16, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _section(parent: Control, title: String) -> void:
	var l := _label(title, 13, DIM)
	l.add_theme_constant_override("line_spacing", 0)
	parent.add_child(l)


func _button(text: String, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 46)
	if accent:
		b.add_theme_stylebox_override("normal", _flat(ACCENT, ACCENT.lightened(0.25)))
		b.add_theme_stylebox_override("hover", _flat(ACCENT.lightened(0.15), Color.WHITE))
		b.add_theme_stylebox_override("pressed", _flat(ACCENT.darkened(0.15), Color.WHITE))
		b.add_theme_font_size_override("font_size", 22)
	return b


## A row of mutually exclusive buttons. `colors` (optional) tints each pressed button.
func _segmented(parent: Control, labels: Array, selected: int, cb: Callable, colors: Array = []) -> Array[Button]:
	var buttons: Array[Button] = []
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var group := ButtonGroup.new()
	for i in labels.size():
		var b := Button.new()
		b.text = str(labels[i])
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.button_pressed = i == selected
		if i < colors.size():
			var c: Color = colors[i]
			b.add_theme_stylebox_override("pressed", _flat(c, c.lightened(0.3)))
			b.add_theme_color_override("font_pressed_color", Color(0.05, 0.05, 0.06))
			b.add_theme_color_override("font_hover_pressed_color", Color(0.05, 0.05, 0.06))
		b.pressed.connect(cb.bind(i))
		row.add_child(b)
		buttons.append(b)
	return buttons


# ---------------------------------------------------------------- setup screen

func _build_setup() -> void:
	_setup = Control.new()
	_setup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup.theme = _theme
	add_child(_setup)

	# Soft vignette on the left so the panel reads over any sky.
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.62))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0.5)
	gt.fill_to = Vector2(0.62, 0.5)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_setup.add_child(tr)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(PANEL, Color(1, 1, 1, 0.08), 14))
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 28
	panel.offset_right = 28 + 470
	panel.offset_top = 24
	panel.offset_bottom = -24
	_setup.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	margin.add_child(box)

	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(54, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(bar)
	box.add_child(_label("APEX ROADS", 32, Color.WHITE))
	box.add_child(_label("BUDDH INTERNATIONAL CIRCUIT  ·  5.125 KM  ·  RACE SETUP", 13, DIM))
	box.add_child(_spacer(2))

	_section(box, "DRIVER NAME")
	_name_edit = LineEdit.new()
	_name_edit.max_length = GameSettings.MAX_NAME
	_name_edit.placeholder_text = "Your name"
	_name_edit.custom_minimum_size = Vector2(0, 40)
	_name_edit.text = settings.driver_name
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _start())
	box.add_child(_name_edit)
	_section(box, "CAR")
	var car_names: Array[String] = []
	var car_sel := 0
	for i in _cars.size():
		car_names.append(_cars[i].car_name)
		if _cars[i].id == settings.car_id:
			car_sel = i
	_segmented(box, car_names, car_sel, _on_car)
	_car_note = _label("", 13, DIM)
	_car_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_car_note.custom_minimum_size = Vector2(420, 0)
	box.add_child(_car_note)

	_section(box, "TYRES")
	var comp_names: Array[String] = []
	var comp_cols: Array[Color] = []
	for i in TyreModel.NAMES.size():
		comp_names.append(TyreModel.NAMES[i])
		comp_cols.append(TyreModel.COLORS[i])
	_segmented(box, comp_names, settings.compound, _on_tyre, comp_cols)
	_tyre_note = _label("", 13, DIM)
	box.add_child(_tyre_note)

	_section(box, "TIME OF DAY")
	var times: Array[String] = []
	for i in TimeOfDay.PRESETS.size():
		times.append(TimeOfDay.preset_name(i).to_upper())
	_segmented(box, times, settings.time_idx, _on_time)
	_time_note = _label("", 13, DIM)
	box.add_child(_time_note)

	_section(box, "GEARBOX")
	_segmented(box, ["AUTOMATIC", "MANUAL"], 1 if settings.manual else 0, _on_gearbox)
	_section(box, "TRACTION & BRAKE AID")
	_segmented(box, ["OFF", "SPORT", "ON"], settings.tc_mode, _on_aid)

	_section(box, "GRAPHICS  (lower it if the game is slow)")
	_gfx_buttons = _segmented(box, ["AUTO", "LOW", "MEDIUM", "HIGH", "ULTRA"], settings.quality + 1, _on_graphics)
	_gfx_note = _label("", 13, DIM)
	_gfx_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gfx_note.custom_minimum_size = Vector2(420, 0)
	box.add_child(_gfx_note)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(fill)

	_start_btn = _button("START RACE", true)
	_start_btn.custom_minimum_size = Vector2(0, 50)
	_start_btn.pressed.connect(_start)
	box.add_child(_start_btn)
	var quit := _button("QUIT GAME")
	quit.custom_minimum_size = Vector2(0, 36)
	quit.pressed.connect(func() -> void: quit_requested.emit())
	box.add_child(quit)
	var hint := _label("Engine warm-up, five red lights, lights out: the race starts by itself.", 12, DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_refresh_notes()
	refresh_graphics()


func _on_name_changed(t: String) -> void:
	settings.driver_name = GameSettings.clean_name(t)


func _on_car(i: int) -> void:
	settings.car_id = _cars[i].id
	_refresh_notes()
	setup_changed.emit()


func _on_tyre(i: int) -> void:
	settings.compound = i
	_refresh_notes()
	setup_changed.emit()


func _on_time(i: int) -> void:
	settings.time_idx = i
	_refresh_notes()
	setup_changed.emit()


func _on_gearbox(i: int) -> void:
	settings.manual = i == 1
	setup_changed.emit()


func _on_graphics(i: int) -> void:
	settings.quality = i - 1
	settings.save()
	refresh_graphics()
	setup_changed.emit()


## Show the current graphics choice (also called when F2 changes it).
func refresh_graphics() -> void:
	for i in _gfx_buttons.size():
		_gfx_buttons[i].set_pressed_no_signal(i == settings.quality + 1)
	var level := GraphicsQuality.resolve(settings.quality)
	var p: Dictionary = GraphicsQuality.PRESETS[level]
	if _gfx_note != null:
		_gfx_note.text = "%s: 3D at %d%%, %s shadows, %s. F2 cycles, F3 = FPS." % [
			GraphicsQuality.setting_name(settings.quality), int(float(p.scale) * 100.0),
			"no" if not p.shadows else "soft", "AO" if int(p.ssao) > 0 else "no AO"]
	if _gfx_pause_btn != null:
		_gfx_pause_btn.text = "GRAPHICS: %s" % GraphicsQuality.setting_name(settings.quality)


func _on_aid(i: int) -> void:
	settings.tc_mode = i
	setup_changed.emit()


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _refresh_notes() -> void:
	var sp := _spec()
	var aero := "DRS rear flap" if sp.drs else ("active aero, X/Z modes" if sp.active_aero else "fixed aero")
	_car_note.text = "%s  ·  %d kg  ·  %s" % [sp.subtitle.replace(" • ", "  ·  "), int(sp.mass), aero]
	_tyre_note.text = TYRE_NOTES[settings.compound]
	_time_note.text = TIME_NOTES[clampi(settings.time_idx, 0, TIME_NOTES.size() - 1)]


# ---------------------------------------------------------------- pause menu

func _build_pause() -> void:
	_pause = Control.new()
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.theme = _theme
	add_child(_pause)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.58)
	_pause.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(center)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	center.add_child(row)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(PANEL, Color(1, 1, 1, 0.08), 14))
	panel.custom_minimum_size = Vector2(380, 0)
	row.add_child(panel)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	m.add_child(box)

	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(54, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(bar)
	box.add_child(_label("PAUSED", 36, Color.WHITE))
	_pause_name = _label("", 15, DIM)
	box.add_child(_pause_name)
	box.add_child(_spacer(6))

	_resume_btn = _button("RESUME", true)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	box.add_child(_resume_btn)
	var restart := _button("RESTART RACE")
	restart.pressed.connect(func() -> void: restart_requested.emit())
	box.add_child(restart)
	var setup := _button("CHANGE SETUP")
	setup.pressed.connect(func() -> void: setup_requested.emit())
	box.add_child(setup)
	_gfx_pause_btn = _button("GRAPHICS")
	_gfx_pause_btn.pressed.connect(func() -> void:
		settings.quality = (settings.quality + 2) % (GraphicsQuality.NAMES.size() + 1) - 1
		settings.save()
		refresh_graphics()
		setup_changed.emit())
	box.add_child(_gfx_pause_btn)
	_mute_btn = _button("SOUND: ON")
	_mute_btn.pressed.connect(func() -> void: mute_requested.emit())
	box.add_child(_mute_btn)
	var quit := _button("QUIT GAME")
	quit.pressed.connect(func() -> void: quit_requested.emit())
	box.add_child(quit)

	# Key reference
	var keys := PanelContainer.new()
	keys.add_theme_stylebox_override("panel", _flat(PANEL, Color(1, 1, 1, 0.08), 14))
	row.add_child(keys)
	var km := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		km.add_theme_constant_override("margin_" + side, 22)
	keys.add_child(km)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 5)
	km.add_child(grid)
	var head := _label("CONTROLS", 13, DIM)
	grid.add_child(head)
	grid.add_child(_label("", 13))
	var rows := [
		["W / S", "throttle / brake"], ["A / D", "steer"], ["E / Q", "shift up / down"],
		["Shift", "DRS / overtake mode"], ["M", "auto / manual gearbox"], ["T", "traction & brake aid"],
		["C", "camera (8 views)"], ["Y", "time of day"], ["F2 / F3", "graphics quality / FPS"], ["P", "pit: new tyres + repairs (stopped)"],
		["K", "switch car (stopped)"], ["R", "restart the race"], ["H", "hide HUD"], ["N", "sound on / off"],
		["Esc", "pause"],
	]
	for r: Array in rows:
		var k := _label(r[0], 15, Color(1.0, 0.8, 0.3))
		grid.add_child(k)
		grid.add_child(_label(r[1], 15, INK))
