class_name GameMenus
extends CanvasLayer
## All the menu screens, built in code (no scene files). Pure UI: it edits a GameSettings and tells
## Main what to do through signals.
##
##   TITLE     The welcome screen: logo, RACE / FREE PRACTICE / GARAGE / OPTIONS / CONTROLS / QUIT,
##             your driver card, records and the circuit map, over the orbiting car.
##   SETUP     The garage and session setup: driver (name, number, helmet), car cards with stat bars,
##             session type and laps, tyres, time of day, gearbox and aids. START RACE starts at once.
##   OPTIONS   Graphics quality, the FPS counter and sound.
##   CONTROLS  The key list.
##   PAUSE     Resume, restart, setup, graphics, sound, retire, main menu, quit.
##   RESULTS   The classification after the chequered flag, a retirement or a practice session.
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
signal retire_requested         ## RETIRE / END SESSION from the pause menu
signal menu_requested           ## go to the title screen
signal screen_changed(screen: int)
signal circuit_changed          ## another circuit was chosen: Main rebuilds the world

enum Screen { NONE, TITLE, SETUP, OPTIONS, CONTROLS, PAUSE, RESULTS, CIRCUITS, CARS, TUNE }

const ACCENT := UiStyle.ACCENT
const INK := UiStyle.INK
const DIM := UiStyle.DIM

## The class choice on the title screen: id, name, description.
const SERIES_CARDS: Array[Array] = [
	["open", "OPEN-WHEEL", "4 CARS  ·  2004 TO 2026"],
	["gt", "GT CARS", "3 ROAD-GOING RACE CARS"],
]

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
const RULES_NOTES: Array[String] = [
	"Standing start. Track limits: 3 warnings = +5 s. A wrecked car retires (DNF). Penalties are served standing still in your pit box. Pit lane: 80 km/h limit (+5 s if you speed); repairs and tyres in your box. In 3+ lap races use two tyre compounds or take +20 s.",
	"No lap limit, no retirements. Laps still count and are deleted if you leave the track, unless you switch penalties off below. Pit stop works anywhere you stop.",
]

var settings: GameSettings
var muted: bool = false:
	set(v):
		muted = v
		if _mute_btn != null:
			_mute_btn.text = "SOUND: OFF" if muted else "SOUND: ON"
		_refresh_options()

var screen: int = Screen.NONE
var _theme: Theme
var _title: Control
var _setup: Control
var _options: Control
var _controls: Control
var _pause: Control
var _results: Control
var _results_box: VBoxContainer
var _name_edit: LineEdit
var _number_label: Label
var _tyre_note: Label
var _time_note: Label
var _rules_note: Label
var _laps_row: Control
var _free_row: Control
var _free_btns: Array = []          # one array of ON/OFF buttons per free-practice option
var _pause_name: Label
var _mute_btn: Button
var _start_btn: Button
var _resume_btn: Button
var _retire_btn: Button
var _cars: Array[CarSpec] = []
var _car_cards: Array[Button] = []     # the cards on the CARS screen
var _session_btns: Array[Button] = []
var _laps_btns: Array[Button] = []
var _gfx_buttons: Array[Button] = []
var _fps_buttons: Array[Button] = []
var _sound_buttons: Array[Button] = []
var _helmet_btns: Array[Button] = []
var _gfx_note: Label
var _gfx_pause_btn: Button
var _title_driver: Label
var _title_records: VBoxContainer
var _title_map: TrackMap
var _title_map_label: Label
var _circuits: Control
var _cars_screen: Control
var _tune: Control
var _return_screen: int = Screen.TITLE     # where the circuit screen goes back to
var _circuit_cards: Array[Button] = []
var _circuit_name_label: Label
var _circuit_info_label: Label
var _car_name_label: Label
var _car_info_label: Label
var _car_stats_box: VBoxContainer
var _tune_value_labels: Array[Label] = []
var _tune_effect_label: Label
var _tune_car_label: Label
var _tune_preset_btns: Array[Button] = []
var _result_map: TrackMap
var _track: TrackData
var _start_s: float = 0.0
var _title_buttons: Array[Button] = []
var _title_sub: Label
var _series_cards: Array[Button] = []   # the class choice on the title screen: open-wheel, GT
var _cars_heading: Label
var _cars_sub: Label
var _focus_after_show: Control


func _init(p_settings: GameSettings) -> void:
	settings = p_settings
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_cars = CarDatabase.selectable()
	_theme = _make_theme()
	_build_title()
	_build_setup()
	_build_circuits()
	_build_cars_screen()
	_build_tune()
	_build_options()
	_build_controls()
	_build_pause()
	_build_results()
	show_title()


# ---------------------------------------------------------------- public

func set_track(data: TrackData, start_s: float) -> void:
	_track = data
	_start_s = start_s
	_title_map.set_track(data, start_s)
	_result_map.set_track(data, start_s)
	var info := CircuitCatalog.by_id(settings.circuit_id)
	_title_map_label.text = "%s  ·  %s" % [str(info.name).to_upper(), _circuit_facts(info, data.length)]


func show_title() -> void:
	_show(Screen.TITLE)
	_refresh_title()
	_title_buttons[0].grab_focus()


func show_setup() -> void:
	_show(Screen.SETUP)
	_name_edit.text = settings.driver_name
	_refresh_setup()
	_start_btn.grab_focus()


func show_options() -> void:
	_show(Screen.OPTIONS)
	_refresh_options()


func show_controls() -> void:
	_show(Screen.CONTROLS)


## The list of circuits (from the title or the garage). Picking one comes back to `from_screen`.
func open_circuits(from_screen: int) -> void:
	_return_screen = from_screen
	_refresh_circuit_cards()
	_show(Screen.CIRCUITS)


func open_cars() -> void:
	_refresh_car_cards()
	_show(Screen.CARS)


func open_tune() -> void:
	_refresh_tune()
	_show(Screen.TUNE)


func show_pause() -> void:
	_pause_name.text = "%s  ·  %s  ·  %s" % [settings.driver_name, _spec().car_name,
		RaceRules.SESSION_NAMES[settings.session] + (" · %d LAPS" % settings.race_laps() if settings.session == 0 else "")]
	_retire_btn.text = "RETIRE FROM RACE" if settings.session == 0 else "END SESSION"
	refresh_graphics()
	_show(Screen.PAUSE)
	_resume_btn.grab_focus()


func hide_all() -> void:
	_show(Screen.NONE)
	get_viewport().gui_release_focus()


func is_title_open() -> bool:
	return screen == Screen.TITLE


func is_setup_open() -> bool:
	return screen == Screen.SETUP


func is_pause_open() -> bool:
	return screen == Screen.PAUSE


func is_results_open() -> bool:
	return screen == Screen.RESULTS


func is_menu_open() -> bool:
	return screen != Screen.NONE and screen != Screen.PAUSE and screen != Screen.RESULTS


func _show(s: int) -> void:
	screen = s
	_title.visible = s == Screen.TITLE
	_setup.visible = s == Screen.SETUP
	_options.visible = s == Screen.OPTIONS
	_controls.visible = s == Screen.CONTROLS
	_pause.visible = s == Screen.PAUSE
	_results.visible = s == Screen.RESULTS
	_circuits.visible = s == Screen.CIRCUITS
	_cars_screen.visible = s == Screen.CARS
	_tune.visible = s == Screen.TUNE
	screen_changed.emit(s)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match screen:
			Screen.NONE:
				if event.keycode == KEY_ESCAPE:
					pause_toggled.emit()
					get_viewport().set_input_as_handled()
			Screen.PAUSE:
				if event.keycode == KEY_ESCAPE:
					pause_toggled.emit()
					get_viewport().set_input_as_handled()
			Screen.SETUP:
				if event.keycode == KEY_ESCAPE:
					show_title()
					get_viewport().set_input_as_handled()
				elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
					_start()
					get_viewport().set_input_as_handled()
			Screen.OPTIONS, Screen.CONTROLS:
				if event.keycode == KEY_ESCAPE:
					show_title()
					get_viewport().set_input_as_handled()
			Screen.CIRCUITS:
				if event.keycode == KEY_ESCAPE:
					_close_circuits()
					get_viewport().set_input_as_handled()
			Screen.CARS, Screen.TUNE:
				if event.keycode == KEY_ESCAPE:
					show_setup()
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


# ---------------------------------------------------------------- theme and widgets

func _flat(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 8, border_w: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = UiStyle.text()
	t.default_font_size = 18
	t.set_font("font", "Label", UiStyle.text())
	t.set_font_size("font_size", "Label", 18)
	t.set_color("font_color", "Label", INK)
	t.set_font("font", "Button", UiStyle.bold())
	t.set_font_size("font_size", "Button", 19)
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
	t.set_font("font", "LineEdit", UiStyle.bold())
	t.set_font_size("font_size", "LineEdit", 24)
	t.set_color("font_color", "LineEdit", Color.WHITE)
	t.set_color("caret_color", "LineEdit", ACCENT)
	return t


func _label(text: String, size: int = 18, color: Color = INK, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	return l


func _section(parent: Control, title: String) -> void:
	var l := _label(title, 14, DIM, UiStyle.bold())
	parent.add_child(l)


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _button(text: String, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 46)
	if accent:
		b.add_theme_stylebox_override("normal", _flat(ACCENT, ACCENT.lightened(0.25)))
		b.add_theme_stylebox_override("hover", _flat(ACCENT.lightened(0.15), Color.WHITE))
		b.add_theme_stylebox_override("pressed", _flat(ACCENT.darkened(0.15), Color.WHITE))
		b.add_theme_font_size_override("font_size", 24)
	return b


## A big title-screen button: a dark bar that grows a red edge when hovered or focused.
func _menu_button(text: String, primary: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(0, 48)
	b.add_theme_font_override("font", UiStyle.title_semi())
	b.add_theme_font_size_override("font_size", 24)
	var states := {"normal": [Color(0.045, 0.05, 0.065, 0.78), 4, Color(1, 1, 1, 0.18)],
		"hover": [Color(0.1, 0.11, 0.15, 0.92), 8, ACCENT], "focus": [Color(0.1, 0.11, 0.15, 0.92), 8, ACCENT],
		"pressed": [ACCENT.darkened(0.2), 8, Color.WHITE]}
	if primary:
		states["normal"] = [Color(0.8, 0.12, 0.1, 0.92), 8, Color.WHITE]
		states["hover"] = [Color(0.95, 0.2, 0.16, 1.0), 10, Color.WHITE]
		states["focus"] = [Color(0.95, 0.2, 0.16, 1.0), 10, Color.WHITE]
	states["disabled"] = [Color(0.04, 0.045, 0.055, 0.6), 4, Color(1, 1, 1, 0.08)]
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	for st: String in states:
		var sb := _flat(states[st][0], states[st][2], 6, 0)
		sb.border_width_left = states[st][1]
		sb.content_margin_left = 24
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		b.add_theme_stylebox_override(st, sb)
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
		b.custom_minimum_size = Vector2(0, 38)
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


## A side panel (full height) with a title; returns the VBox to fill.
func _side_panel(parent: Control, left: bool, width: float, heading: String, sub: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(UiStyle.PANEL_SOLID, Color(1, 1, 1, 0.08), 14))
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	if left:
		panel.anchor_left = 0.0
		panel.anchor_right = 0.0
		panel.offset_left = 28
		panel.offset_right = 28 + width
	else:
		panel.anchor_left = 1.0
		panel.anchor_right = 1.0
		panel.offset_left = -28 - width
		panel.offset_right = -28
	panel.offset_top = 24
	panel.offset_bottom = -24
	parent.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(54, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(bar)
	box.add_child(_label(heading, 34, Color.WHITE, UiStyle.title()))
	if sub != "":
		box.add_child(_label(sub, 14, DIM, UiStyle.bold()))
	box.add_child(_spacer(4))
	return box


func _vignette(parent: Control, from_left: bool, strength: float, reach: float) -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, strength))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 0.5) if from_left else Vector2(1, 0.5)
	gt.fill_to = Vector2(reach, 0.5) if from_left else Vector2(1.0 - reach, 0.5)
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(tr)


## A horizontal stat bar: name on the left, a track with a fill, value implied by the fill.
func _stat_row(parent: Control, name: String, value: float, color: Color) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l := _label(name, 13, DIM, UiStyle.bold())
	l.custom_minimum_size = Vector2(76, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(l)
	var track := Control.new()
	track.custom_minimum_size = Vector2(0, 10)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(track)
	var bg := ColorRect.new()
	bg.color = Color(1, 1, 1, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(bg)
	var fill := ColorRect.new()
	fill.color = color
	fill.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	fill.anchor_right = clampf(value, 0.0, 1.0)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)


# ---------------------------------------------------------------- title screen

func _build_title() -> void:
	_title = Control.new()
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.theme = _theme
	add_child(_title)
	_vignette(_title, true, 0.82, 0.62)
	_vignette(_title, false, 0.6, 0.42)

	# Left column: logo and the menu.
	var left := VBoxContainer.new()
	left.anchor_top = 0.0
	left.anchor_bottom = 1.0
	left.offset_left = 64
	left.offset_right = 64 + 440
	left.offset_top = 56
	left.offset_bottom = -40
	left.add_theme_constant_override("separation", 8)
	_title.add_child(left)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(88, 6)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(bar)
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -20)
	left.add_child(logo)
	logo.add_child(_label("APEX", 80, Color.WHITE, UiStyle.title()))
	logo.add_child(_label("ROADS", 80, ACCENT, UiStyle.title()))
	_title_sub = _label("", 16, DIM, UiStyle.bold())
	left.add_child(_title_sub)
	left.add_child(_spacer(6))
	left.add_child(_label("WHAT DO YOU WANT TO DRIVE?", 13, DIM, UiStyle.bold()))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 12)
	left.add_child(crow)
	for def: Array in SERIES_CARDS:
		var card := _card_button(214, 78)
		card.pressed.connect(_on_series.bind(str(def[0])))
		var cv := _card_content(card, 1)
		cv.add_child(_ignore(_label(str(def[1]), 26, Color.WHITE, UiStyle.title())))
		cv.add_child(_ignore(_label(str(def[2]), 13, DIM, UiStyle.bold())))
		crow.add_child(card)
		_series_cards.append(card)
	left.add_child(_spacer(6))

	var race := _menu_button("RACE", true)
	race.pressed.connect(func() -> void: _begin_setup(0))
	left.add_child(race)
	var prac := _menu_button("FREE PRACTICE")
	prac.pressed.connect(func() -> void: _begin_setup(1))
	left.add_child(prac)
	var garage := _menu_button("GARAGE")
	garage.pressed.connect(func() -> void: show_setup())
	left.add_child(garage)
	var opts := _menu_button("OPTIONS")
	opts.pressed.connect(show_options)
	left.add_child(opts)
	var ctl := _menu_button("CONTROLS")
	ctl.pressed.connect(show_controls)
	left.add_child(ctl)
	var quit := _menu_button("QUIT")
	quit.pressed.connect(func() -> void: quit_requested.emit())
	left.add_child(quit)
	_title_buttons = [race, prac, garage, opts, ctl, quit]
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(fill)
	left.add_child(_label("Circuit layout: © OpenStreetMap contributors (ODbL). Textures: Poly Haven (CC0). GT car bodies: Quaternius (CC0). Fonts: Rajdhani, Chakra Petch (OFL).",
		12, Color(1, 1, 1, 0.38), UiStyle.text()))
	(left.get_child(left.get_child_count() - 1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# Right column: driver card, records, circuit map.
	var right := VBoxContainer.new()
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.anchor_top = 0.0
	right.anchor_bottom = 1.0
	right.offset_left = -64 - 380
	right.offset_right = -64
	right.offset_top = 56
	right.offset_bottom = -40
	right.add_theme_constant_override("separation", 12)
	_title.add_child(right)

	var driver := PanelContainer.new()
	driver.add_theme_stylebox_override("panel", _flat(UiStyle.PANEL_SOLID, Color(1, 1, 1, 0.08), 12))
	right.add_child(driver)
	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 2)
	driver.add_child(dbox)
	dbox.add_child(_label("DRIVER", 13, DIM, UiStyle.bold()))
	_title_driver = _label("", 34, Color.WHITE, UiStyle.title_semi())
	dbox.add_child(_title_driver)

	var rec := PanelContainer.new()
	rec.add_theme_stylebox_override("panel", _flat(UiStyle.PANEL_SOLID, Color(1, 1, 1, 0.08), 12))
	right.add_child(rec)
	_title_records = VBoxContainer.new()
	_title_records.add_theme_constant_override("separation", 3)
	rec.add_child(_title_records)

	var map_panel := PanelContainer.new()
	map_panel.add_theme_stylebox_override("panel", _flat(UiStyle.PANEL_SOLID, Color(1, 1, 1, 0.08), 12))
	right.add_child(map_panel)
	var mbox := VBoxContainer.new()
	map_panel.add_child(mbox)
	_title_map_label = _label("CIRCUIT", 13, DIM, UiStyle.bold())
	mbox.add_child(_title_map_label)
	_title_map = TrackMap.new()
	_title_map.custom_minimum_size = Vector2(0, 330)
	mbox.add_child(_title_map)
	var change := _button("CHANGE CIRCUIT")
	change.pressed.connect(func() -> void: open_circuits(Screen.TITLE))
	mbox.add_child(change)


func _begin_setup(session: int) -> void:
	settings.session = 1 if settings.session_locked() else session
	settings.save()
	show_setup()
	setup_changed.emit()


func _on_series(ser: String) -> void:
	settings.pick_series(ser)
	settings.save()
	_refresh_title()
	_refresh_car_cards()
	setup_changed.emit()


func _refresh_title() -> void:
	var locked := settings.session_locked()
	_title_buttons[0].disabled = locked
	_title_buttons[0].text = "RACE  (NOT ON THIS ROAD)" if locked else "RACE"
	for i in _series_cards.size():
		_series_cards[i].set_pressed_no_signal(SERIES_CARDS[i][0] == settings.series)
	_title_sub.text = "%s  ·  %s" % ["GT RACING" if settings.series == "gt" else "OPEN-WHEEL RACING",
		str(CircuitCatalog.by_id(settings.circuit_id).name).to_upper()]
	var num := "%02d" % settings.driver_number
	_title_driver.text = "%s   %s" % [num, settings.driver_name]
	_title_driver.add_theme_color_override("font_color", Color.WHITE)
	for c in _title_records.get_children():
		c.queue_free()
	_title_records.add_child(_label("RECORDS", 13, DIM, UiStyle.bold()))
	_record_row(_title_records, "BEST LAP", LapTimer.fmt(settings.best_lap) if settings.best_lap > 0.0 else "--:--.---",
		UiStyle.PURPLE if settings.best_lap > 0.0 else DIM)
	for laps: int in RaceRules.LAP_OPTIONS:
		if settings.best_race.has(laps):
			_record_row(_title_records, "BEST %d-LAP RACE" % laps, LapTimer.fmt(settings.best_race[laps]), UiStyle.GREEN)
	_record_row(_title_records, "RACES FINISHED", str(settings.races_finished), INK)


func _record_row(parent: Control, name: String, value: String, color: Color) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var a := _label(name, 16, DIM, UiStyle.text())
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(a)
	row.add_child(_label(value, 20, color, UiStyle.bold()))


# ---------------------------------------------------------------- setup (garage) screen

func _build_setup() -> void:
	_setup = Control.new()
	_setup.set_anchors_preset(Control.PRESET_FULL_RECT)
	_setup.theme = _theme
	add_child(_setup)
	_vignette(_setup, true, 0.5, 0.3)
	_vignette(_setup, false, 0.5, 0.3)

	# ---- left: driver and car
	var box := _side_panel(_setup, true, 480, "DRIVER & CAR", "GARAGE")
	_section(box, "DRIVER NAME")
	_name_edit = LineEdit.new()
	_name_edit.max_length = GameSettings.MAX_NAME
	_name_edit.placeholder_text = "Your name"
	_name_edit.custom_minimum_size = Vector2(0, 44)
	_name_edit.text = settings.driver_name
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(func(_t: String) -> void: _start())
	box.add_child(_name_edit)

	var nh := HBoxContainer.new()
	nh.add_theme_constant_override("separation", 18)
	box.add_child(nh)
	var nbox := VBoxContainer.new()
	nh.add_child(nbox)
	_section(nbox, "RACE NUMBER")
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 6)
	nbox.add_child(nrow)
	var minus := _button("−")
	minus.custom_minimum_size = Vector2(44, 44)
	minus.pressed.connect(func() -> void: _on_number(-1))
	nrow.add_child(minus)
	_number_label = _label("07", 32, Color.WHITE, UiStyle.title())
	_number_label.custom_minimum_size = Vector2(64, 0)
	_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_number_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nrow.add_child(_number_label)
	var plus := _button("+")
	plus.custom_minimum_size = Vector2(44, 44)
	plus.pressed.connect(func() -> void: _on_number(1))
	nrow.add_child(plus)
	var hbox := VBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(hbox)
	_section(hbox, "HELMET")
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 5)
	hbox.add_child(hrow)
	var hgroup := ButtonGroup.new()
	for i in GameSettings.HELMETS.size():
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = hgroup
		b.custom_minimum_size = Vector2(34, 44)
		b.tooltip_text = GameSettings.HELMET_NAMES[i]
		var c := GameSettings.HELMETS[i]
		b.add_theme_stylebox_override("normal", _flat(c, Color(0, 0, 0, 0.4), 6, 1))
		b.add_theme_stylebox_override("hover", _flat(c.lightened(0.15), Color.WHITE, 6, 1))
		b.add_theme_stylebox_override("pressed", _flat(c, Color.WHITE, 6, 3))
		b.add_theme_stylebox_override("focus", _flat(c, Color.WHITE, 6, 2))
		b.pressed.connect(_on_helmet.bind(i))
		hrow.add_child(b)
		_helmet_btns.append(b)

	box.add_child(_spacer(2))
	_section(box, "CIRCUIT")
	var cbox := _summary_box(box)
	_circuit_name_label = _label("", 24, Color.WHITE, UiStyle.title())
	cbox.add_child(_circuit_name_label)
	_circuit_info_label = _label("", 14, DIM, UiStyle.text())
	cbox.add_child(_circuit_info_label)
	var change_circuit := _button("CHANGE CIRCUIT")
	change_circuit.pressed.connect(func() -> void: open_circuits(Screen.SETUP))
	cbox.add_child(change_circuit)
	box.add_child(_spacer(2))
	_section(box, "CAR")
	var carbox := _summary_box(box)
	_car_name_label = _label("", 24, Color.WHITE, UiStyle.title())
	carbox.add_child(_car_name_label)
	_car_info_label = _label("", 14, DIM, UiStyle.text())
	_car_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_car_info_label.custom_minimum_size = Vector2(400, 0)
	carbox.add_child(_car_info_label)
	_car_stats_box = VBoxContainer.new()
	_car_stats_box.add_theme_constant_override("separation", 3)
	carbox.add_child(_car_stats_box)
	carbox.add_child(_spacer(4))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	carbox.add_child(crow)
	var change_car := _button("CHANGE CAR")
	change_car.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	change_car.pressed.connect(open_cars)
	crow.add_child(change_car)
	var tune_btn := _button("CAR SETUP")
	tune_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tune_btn.pressed.connect(open_tune)
	crow.add_child(tune_btn)
	var tip_fill := Control.new()
	tip_fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(tip_fill)

	# ---- right: session
	var rbox := _side_panel(_setup, false, 480, "SESSION", "RACE WEEKEND")
	_section(rbox, "SESSION")
	_session_btns = _segmented(rbox, RaceRules.SESSION_NAMES, settings.session, _on_session)
	_laps_row = VBoxContainer.new()
	rbox.add_child(_laps_row)
	_section(_laps_row, "RACE LENGTH")
	var lap_names: Array[String] = []
	for n: int in RaceRules.LAP_OPTIONS:
		lap_names.append("%d LAP%s" % [n, "" if n == 1 else "S"])
	_laps_btns = _segmented(_laps_row, lap_names, settings.laps_idx, _on_laps)
	_rules_note = _label("", 14, DIM, UiStyle.text())
	_rules_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules_note.custom_minimum_size = Vector2(430, 0)
	rbox.add_child(_rules_note)

	# Free-practice options: only shown in free practice.
	_free_row = VBoxContainer.new()
	rbox.add_child(_free_row)
	_section(_free_row, "FREE PRACTICE OPTIONS")
	_free_row.add_child(_label("CAR DAMAGE", 13, DIM, UiStyle.bold()))
	_free_btns.append(_segmented(_free_row, ["ON", "OFF"], 0 if settings.free_damage else 1, _on_free.bind(0)))
	_free_row.add_child(_label("PENALTIES  (track limits, speeding)", 13, DIM, UiStyle.bold()))
	_free_btns.append(_segmented(_free_row, ["ON", "OFF"], 0 if settings.free_penalties else 1, _on_free.bind(1)))
	_free_row.add_child(_label("TYRE WEAR", 13, DIM, UiStyle.bold()))
	_free_btns.append(_segmented(_free_row, ["ON", "OFF"], 0 if settings.free_tyre_wear else 1, _on_free.bind(2)))

	_section(rbox, "STARTING TYRES")
	var comp_names: Array[String] = []
	var comp_cols: Array[Color] = []
	for i in TyreModel.NAMES.size():
		comp_names.append(TyreModel.NAMES[i])
		comp_cols.append(TyreModel.COLORS[i])
	_segmented(rbox, comp_names, settings.compound, _on_tyre, comp_cols)
	_tyre_note = _label("", 14, DIM, UiStyle.text())
	rbox.add_child(_tyre_note)

	_section(rbox, "TIME OF DAY")
	var times: Array[String] = []
	for i in TimeOfDay.PRESETS.size():
		times.append(TimeOfDay.preset_name(i).to_upper())
	_segmented(rbox, times, settings.time_idx, _on_time)
	_time_note = _label("", 14, DIM, UiStyle.text())
	rbox.add_child(_time_note)

	_section(rbox, "GEARBOX")
	_segmented(rbox, ["AUTOMATIC", "MANUAL"], 1 if settings.manual else 0, _on_gearbox)
	_section(rbox, "TRACTION & BRAKE AID")
	_segmented(rbox, ["OFF", "SPORT", "ON"], settings.tc_mode, _on_aid)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rbox.add_child(fill)
	_start_btn = _button("START RACE", true)
	_start_btn.custom_minimum_size = Vector2(0, 56)
	_start_btn.pressed.connect(_start)
	rbox.add_child(_start_btn)
	var back := _button("BACK")
	back.custom_minimum_size = Vector2(0, 40)
	back.pressed.connect(show_title)
	rbox.add_child(back)
	rbox.add_child(_label("Engine warm-up, five red lights, lights out: the start runs by itself.", 13, DIM, UiStyle.text()))
	_refresh_setup()


func _build_car_card(spec: CarSpec, index: int, group: ButtonGroup) -> Button:
	var card := Button.new()
	card.toggle_mode = true
	card.button_group = group
	card.custom_minimum_size = Vector2(350, 252)
	card.add_theme_stylebox_override("normal", _flat(Color(0.1, 0.11, 0.15, 0.9), Color(1, 1, 1, 0.1), 10))
	card.add_theme_stylebox_override("hover", _flat(Color(0.14, 0.15, 0.2, 0.95), Color(1, 1, 1, 0.3), 10))
	card.add_theme_stylebox_override("pressed", _flat(Color(0.13, 0.08, 0.09, 0.96), ACCENT, 10, 2))
	card.add_theme_stylebox_override("focus", _flat(Color(0, 0, 0, 0), Color(1, 1, 1, 0.5), 10, 2))
	card.pressed.connect(_on_car.bind(index))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	card.add_child(margin)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 3)
	margin.add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var swatch := ColorRect.new()
	swatch.color = spec.body_color.lightened(0.15)
	swatch.custom_minimum_size = Vector2(6, 26)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(swatch)
	var name := _label("  %s" % spec.car_name, 28, Color.WHITE, UiStyle.title())
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(name)
	var nick := _label("   %s" % spec.nickname, 16, DIM, UiStyle.bold())
	nick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nick.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(nick)
	var era := _label("%s  ·  %s" % [spec.era, spec.short_engine], 13, UiStyle.AMBER, UiStyle.bold())
	era.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(era)
	var blurb := _label(spec.blurb, 14, Color(1, 1, 1, 0.7), UiStyle.text())
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(318, 0)
	blurb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(blurb)
	_stat_row(v, "TOP SPEED", spec.rating_speed, UiStyle.CYAN)
	_stat_row(v, "ACCEL", spec.rating_accel, UiStyle.GREEN)
	_stat_row(v, "CORNERING", spec.rating_grip, UiStyle.AMBER)
	_stat_row(v, "BRAKING", spec.rating_braking, UiStyle.PURPLE)
	return card


func _on_name_changed(t: String) -> void:
	settings.driver_name = GameSettings.clean_name(t)


func _on_number(delta: int) -> void:
	settings.driver_number = posmod(settings.driver_number + delta, 100)
	_refresh_setup()
	setup_changed.emit()


func _on_helmet(i: int) -> void:
	settings.helmet = i
	setup_changed.emit()


func _on_car(i: int) -> void:
	settings.set_car(_cars[i].id)
	show_setup()
	setup_changed.emit()


func _on_session(i: int) -> void:
	settings.session = 1 if settings.session_locked() else i
	_refresh_setup()
	setup_changed.emit()


func _on_laps(i: int) -> void:
	settings.laps_idx = i
	_refresh_setup()
	setup_changed.emit()


func _on_free(i: int, which: int) -> void:
	var on := i == 0
	match which:
		0:
			settings.free_damage = on
		1:
			settings.free_penalties = on
		_:
			settings.free_tyre_wear = on
	_refresh_setup()
	setup_changed.emit()


func _on_tyre(i: int) -> void:
	settings.compound = i
	_refresh_setup()
	setup_changed.emit()


func _on_time(i: int) -> void:
	settings.time_idx = i
	_refresh_setup()
	setup_changed.emit()


func _on_gearbox(i: int) -> void:
	settings.manual = i == 1
	setup_changed.emit()


func _on_aid(i: int) -> void:
	settings.tc_mode = i
	setup_changed.emit()


func _refresh_setup() -> void:
	if _number_label == null:
		return
	_number_label.text = "%02d" % settings.driver_number
	for i in _helmet_btns.size():
		_helmet_btns[i].set_pressed_no_signal(i == settings.helmet)
	_refresh_garage_summary()
	for i in _session_btns.size():
		_session_btns[i].set_pressed_no_signal(i == settings.session)
	for i in _laps_btns.size():
		_laps_btns[i].set_pressed_no_signal(i == settings.laps_idx)
	if _session_btns.size() > 0:
		_session_btns[0].disabled = settings.session_locked()
	_laps_row.visible = settings.session == 0
	_free_row.visible = settings.session == 1
	var free_vals: Array[bool] = [settings.free_damage, settings.free_penalties, settings.free_tyre_wear]
	for k in _free_btns.size():
		for b_i in (_free_btns[k] as Array).size():
			((_free_btns[k] as Array)[b_i] as Button).set_pressed_no_signal((b_i == 0) == free_vals[k])
	_rules_note.text = RULES_NOTES[clampi(settings.session, 0, 1)]
	_tyre_note.text = TYRE_NOTES[settings.compound]
	_time_note.text = TIME_NOTES[clampi(settings.time_idx, 0, TIME_NOTES.size() - 1)]
	_start_btn.text = "START RACE" if settings.session == 0 else "START PRACTICE"



# ---------------------------------------------------------------- garage summary, pickers, car setup

## A dark rounded box for a summary block in the garage.
func _summary_box(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(Color(0.1, 0.11, 0.15, 0.9), Color(1, 1, 1, 0.1), 10))
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	return v


func _refresh_garage_summary() -> void:
	var info := CircuitCatalog.by_id(settings.circuit_id)
	_circuit_name_label.text = str(info.name).to_upper()
	var length_km := (_track.length / 1000.0) if _track != null else 0.0
	_circuit_info_label.text = "%s  ·  %.2f km  ·  %d corners" % [str(info.level), length_km, int(info.corners)]
	var sp := _spec()
	_car_name_label.text = "%s  %s" % [sp.car_name, sp.nickname]
	var setup := settings.setup_for(sp)
	_car_info_label.text = "%s\n%s  ·  %d kg  ·  %s" % [sp.subtitle.replace(" • ", "  ·  "), sp.era, int(sp.mass), setup.summary(sp)]
	for c in _car_stats_box.get_children():
		c.queue_free()
	_stat_row(_car_stats_box, "TOP SPEED", sp.rating_speed, UiStyle.CYAN)
	_stat_row(_car_stats_box, "ACCEL", sp.rating_accel, UiStyle.GREEN)
	_stat_row(_car_stats_box, "CORNERING", sp.rating_grip, UiStyle.AMBER)
	_stat_row(_car_stats_box, "BRAKING", sp.rating_braking, UiStyle.PURPLE)


## A full-screen picker: dim backdrop, a heading, a scrolling flow of cards and a BACK button.
## Returns [root, flow, back_button].
func _build_picker(heading: String, sub: String) -> Array:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = _theme
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.04, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 30)
	root.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	margin.add_child(v)
	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(54, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(bar)
	var head_label := _label(heading, 40, Color.WHITE, UiStyle.title())
	v.add_child(head_label)
	var sub_label := _label(sub, 15, DIM, UiStyle.bold())
	v.add_child(sub_label)
	v.add_child(_spacer(6))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 16)
	flow.add_theme_constant_override("v_separation", 16)
	scroll.add_child(flow)
	var back := _button("BACK", true)
	back.custom_minimum_size = Vector2(260, 50)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(back)
	return [root, flow, back, head_label, sub_label]


func _card_button(width: float, height: float, selected_style: bool = false) -> Button:
	var card := Button.new()
	card.toggle_mode = true
	card.custom_minimum_size = Vector2(width, height)
	card.add_theme_stylebox_override("normal", _flat(Color(0.1, 0.11, 0.15, 0.94), Color(1, 1, 1, 0.12), 12))
	card.add_theme_stylebox_override("hover", _flat(Color(0.14, 0.15, 0.2, 0.97), Color(1, 1, 1, 0.35), 12))
	card.add_theme_stylebox_override("pressed", _flat(Color(0.14, 0.08, 0.09, 0.97), ACCENT, 12, 3))
	card.add_theme_stylebox_override("focus", _flat(Color(0, 0, 0, 0), Color(1, 1, 1, 0.5), 12, 2))
	return card


func _card_content(card: Button, sep: int = 4) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", sep)
	margin.add_child(v)
	return v


func _ignore(l: Control) -> Control:
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---- circuits screen

## "5.12 KM  ·  16 CORNERS", or for a free-drive road "33.4 KM  ·  NO RACE".
func _circuit_facts(info: Dictionary, length_m: float) -> String:
	if bool(info.get("free_only", false)):
		return "%.1f KM  ·  FREE DRIVE ONLY" % (length_m / 1000.0)
	return "%.2f KM  ·  %d CORNERS" % [length_m / 1000.0, int(info.corners)]


func _level_color(level: String) -> Color:
	match level:
		"FREE DRIVE":
			return UiStyle.CYAN
		"EASY":
			return UiStyle.GREEN
		"MEDIUM":
			return UiStyle.AMBER
	return UiStyle.ACCENT


func _build_circuits() -> void:
	var parts := _build_picker("CIRCUITS", "CHOOSE WHERE TO RACE  ·  MORE CIRCUITS WILL BE ADDED")
	_circuits = parts[0]
	var flow: HFlowContainer = parts[1]
	(parts[2] as Button).pressed.connect(_close_circuits)
	for info: Dictionary in CircuitCatalog.all():
		var card := _card_button(380, 360)
		card.pressed.connect(_pick_circuit.bind(str(info.id)))
		var v := _card_content(card)
		var map := TrackMap.new()
		map.custom_minimum_size = Vector2(0, 170)
		map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		map.line_width = 3.0
		var data := TrackData.load_json(str(info.path))
		if data != null:
			map.set_track(data, data.length - float(info.line_before_turn1))
		v.add_child(map)
		var head := HBoxContainer.new()
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(head)
		var name := _label(str(info.name).to_upper(), 19, Color.WHITE, UiStyle.title())
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name.custom_minimum_size = Vector2(340, 0)
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		head.add_child(name)
		var km := (data.length / 1000.0) if data != null else 0.0
		var facts := HBoxContainer.new()
		facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		facts.add_theme_constant_override("separation", 10)
		v.add_child(facts)
		facts.add_child(_ignore(_label(str(info.level), 15, _level_color(str(info.level)), UiStyle.title_semi())))
		facts.add_child(_ignore(_label(_circuit_facts(info, km * 1000.0), 14, DIM, UiStyle.bold())))
		var blurb := _label(str(info.blurb), 14, Color(1, 1, 1, 0.72), UiStyle.text())
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blurb.custom_minimum_size = Vector2(340, 0)
		v.add_child(_ignore(blurb))
		var fill := Control.new()
		fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(fill)
		var best := _label("", 15, UiStyle.PURPLE, UiStyle.bold())
		best.name = "Best"
		v.add_child(_ignore(best))
		flow.add_child(card)
		_circuit_cards.append(card)


func _refresh_circuit_cards() -> void:
	var infos := CircuitCatalog.all()
	for i in _circuit_cards.size():
		var info: Dictionary = infos[i]
		_circuit_cards[i].set_pressed_no_signal(info.id == settings.circuit_id)
		var best: Label = _circuit_cards[i].find_child("Best", true, false)
		var t := settings.best_lap_of(str(info.id))
		best.text = ("YOUR BEST  %s" % LapTimer.fmt(t)) if t > 0.0 else "NO LAP SET YET"
		best.add_theme_color_override("font_color", UiStyle.PURPLE if t > 0.0 else DIM)


func _close_circuits() -> void:
	_show(_return_screen)


## A different circuit rebuilds the world: Main reloads the scene and comes back to the screen we return to.
func _pick_circuit(id: String) -> void:
	_show(_return_screen)
	if id == settings.circuit_id:
		return
	settings.switch_circuit(id)
	settings.save()
	circuit_changed.emit()


# ---- cars screen

func _build_cars_screen() -> void:
	var parts := _build_picker("CHOOSE YOUR CAR", "")
	_cars_screen = parts[0]
	_cars_heading = parts[3]
	_cars_sub = parts[4]
	var flow: HFlowContainer = parts[1]
	(parts[2] as Button).pressed.connect(show_setup)
	var group := ButtonGroup.new()
	for i in _cars.size():
		var card := _build_car_card(_cars[i], i, group)
		flow.add_child(card)
		_car_cards.append(card)


func _refresh_car_cards() -> void:
	for i in _car_cards.size():
		_car_cards[i].visible = _cars[i].series == settings.series
		_car_cards[i].set_pressed_no_signal(_cars[i].id == settings.car_id)
	if settings.series == "gt":
		_cars_heading.text = "CHOOSE YOUR GT CAR"
		_cars_sub.text = "THREE ROAD-GOING RACE CARS  ·  INVENTED, NOT COPIES OF REAL CARS  ·  BODIES: FREE CC0 MODELS (QUATERNIUS)"
	else:
		_cars_heading.text = "CHOOSE YOUR OPEN-WHEEL CAR"
		_cars_sub.text = "FOUR OPEN-WHEEL CARS FROM DIFFERENT ERAS  ·  INVENTED, NOT COPIES OF REAL CARS"


# ---- car setup screen

const TUNE_ROWS: Array[Dictionary] = [
	{"name": "FRONT WING", "hint": "More angle: more front grip and drag. Sharper turn-in, but the rear can step out."},
	{"name": "REAR WING", "hint": "More angle: more rear grip and drag. A stable car that pushes wide, slower on the straights."},
	{"name": "BRAKE BIAS", "hint": "Share of braking at the front. Too far forward and the front wheels lock; too far back and the rears do."},
	{"name": "GEARING", "hint": "Short gears pull harder but run out of speed sooner. Long gears reach a higher top speed."},
]


func _build_tune() -> void:
	_tune = Control.new()
	_tune.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tune.theme = _theme
	add_child(_tune)
	_vignette(_tune, true, 0.6, 0.45)
	var box := _side_panel(_tune, true, 560, "CAR SETUP", "WINGS  ·  BRAKES  ·  GEARS")
	_tune_car_label = _label("", 16, UiStyle.AMBER, UiStyle.bold())
	box.add_child(_tune_car_label)
	box.add_child(_spacer(4))
	_section(box, "PRESETS")
	_tune_preset_btns = _segmented(box, ["STANDARD", "DOWNFORCE", "LOW DRAG"], 0, _on_tune_preset)
	box.add_child(_spacer(6))
	_tune_value_labels.clear()
	for k in TUNE_ROWS.size():
		var row_info: Dictionary = TUNE_ROWS[k]
		_section(box, str(row_info.name))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		box.add_child(row)
		var minus := _button("−")
		minus.custom_minimum_size = Vector2(56, 40)
		minus.pressed.connect(_on_tune_step.bind(k, -1))
		row.add_child(minus)
		var val := _label("", 22, Color.WHITE, UiStyle.title())
		val.custom_minimum_size = Vector2(200, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(val)
		_tune_value_labels.append(val)
		var plus := _button("+")
		plus.custom_minimum_size = Vector2(56, 40)
		plus.pressed.connect(_on_tune_step.bind(k, 1))
		row.add_child(plus)
		var hint := _label(str(row_info.hint), 13, DIM, UiStyle.text())
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(500, 0)
		box.add_child(hint)
	box.add_child(_spacer(4))
	_tune_effect_label = _label("", 15, UiStyle.CYAN, UiStyle.bold())
	_tune_effect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tune_effect_label.custom_minimum_size = Vector2(500, 0)
	box.add_child(_tune_effect_label)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(fill)
	var reset := _button("RESET TO STANDARD")
	reset.pressed.connect(func() -> void:
		settings.reset_setup()
		_refresh_tune()
		setup_changed.emit())
	box.add_child(reset)
	var back := _button("BACK", true)
	back.pressed.connect(show_setup)
	box.add_child(back)


func _on_tune_step(row: int, dir: int) -> void:
	match row:
		0:
			settings.tune_front_wing = clampi(settings.tune_front_wing + dir, CarSetup.WING_MIN, CarSetup.WING_MAX)
		1:
			settings.tune_rear_wing = clampi(settings.tune_rear_wing + dir, CarSetup.WING_MIN, CarSetup.WING_MAX)
		2:
			var cur := settings.tune_bias if settings.tune_bias >= 0 else int(round(_spec().brake_bias * 100.0))
			settings.tune_bias = clampi(cur + dir, CarSetup.BIAS_MIN, CarSetup.BIAS_MAX)
		3:
			settings.tune_gear = clampi(settings.tune_gear + dir, CarSetup.GEAR_MIN, CarSetup.GEAR_MAX)
	_refresh_tune()
	setup_changed.emit()


## The three presets: a standard car, a high-downforce one for twisty circuits, a low-drag one for fast ones.
func _on_tune_preset(i: int) -> void:
	settings.reset_setup()
	match i:
		1:
			settings.tune_front_wing = 2
			settings.tune_rear_wing = 3
			settings.tune_gear = -1
		2:
			settings.tune_front_wing = -2
			settings.tune_rear_wing = -3
			settings.tune_gear = 1
	_refresh_tune()
	setup_changed.emit()


func _refresh_tune() -> void:
	var sp := _spec()
	var setup := settings.setup_for(sp)
	_tune_car_label.text = "%s  %s  ·  %s" % [sp.car_name, sp.nickname, sp.short_engine]
	_tune_value_labels[0].text = "%+d" % setup.front_wing if setup.front_wing != 0 else "STANDARD"
	_tune_value_labels[1].text = "%+d" % setup.rear_wing if setup.rear_wing != 0 else "STANDARD"
	_tune_value_labels[2].text = "%d %% FRONT" % setup.brake_bias
	_tune_value_labels[3].text = "%+d" % setup.gearing if setup.gearing != 0 else "STANDARD"
	var tuned := setup.apply(sp)
	var df := (tuned.downforce / maxf(sp.downforce, 0.001) - 1.0) * 100.0
	var dr := (tuned.drag_coeff / maxf(sp.drag_coeff, 0.001) - 1.0) * 100.0
	var top := _top_speed_estimate(tuned)
	_tune_effect_label.text = "DOWNFORCE %+d %%   DRAG %+d %%   FRONT AERO BALANCE %d %%\nGEARING: top gear tops out at about %d km/h (engine limit)" % [
		int(round(df)), int(round(dr)), int(round(tuned.aero_front_share * 100.0)), int(top)]
	var preset := 0
	if setup.front_wing >= 2 and setup.rear_wing >= 2:
		preset = 1
	elif setup.front_wing <= -2 and setup.rear_wing <= -2:
		preset = 2
	for i in _tune_preset_btns.size():
		_tune_preset_btns[i].set_pressed_no_signal(i == preset and not setup.is_default(sp) or (i == 0 and setup.is_default(sp)))


## Speed (km/h) at the redline in the top gear: the engine limit, before drag has its say.
func _top_speed_estimate(sp: CarSpec) -> float:
	var ratio := float(sp.gears[sp.gears.size() - 1]) * sp.final_drive
	return sp.redline * TAU / 60.0 * sp.wheel_radius / ratio * 3.6


# ---------------------------------------------------------------- options and controls

func _build_options() -> void:
	_options = Control.new()
	_options.set_anchors_preset(Control.PRESET_FULL_RECT)
	_options.theme = _theme
	add_child(_options)
	_vignette(_options, true, 0.7, 0.55)
	var box := _side_panel(_options, true, 520, "OPTIONS", "GRAPHICS · FPS · SOUND")
	_section(box, "GRAPHICS QUALITY  (lower it if the game is slow)")
	_gfx_buttons = _segmented(box, ["AUTO", "LOW", "MEDIUM", "HIGH", "ULTRA"], settings.quality + 1, _on_graphics)
	_gfx_note = _label("", 14, DIM, UiStyle.text())
	_gfx_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gfx_note.custom_minimum_size = Vector2(470, 0)
	box.add_child(_gfx_note)
	box.add_child(_spacer(8))
	_section(box, "FPS COUNTER  (F3)")
	_fps_buttons = _segmented(box, ["ON", "OFF"], 0 if settings.show_fps else 1, _on_fps)
	box.add_child(_spacer(8))
	_section(box, "SOUND  (N)")
	_sound_buttons = _segmented(box, ["ON", "OFF"], 1 if muted else 0, _on_sound)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(fill)
	var back := _button("BACK", true)
	back.pressed.connect(show_title)
	box.add_child(back)
	refresh_graphics()


func _on_graphics(i: int) -> void:
	settings.quality = i - 1
	settings.save()
	refresh_graphics()
	setup_changed.emit()


func _on_fps(i: int) -> void:
	settings.show_fps = i == 0
	settings.save()
	setup_changed.emit()


func _on_sound(i: int) -> void:
	if (i == 1) != muted:
		mute_requested.emit()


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


func _refresh_options() -> void:
	for i in _fps_buttons.size():
		_fps_buttons[i].set_pressed_no_signal(i == (0 if settings.show_fps else 1))
	for i in _sound_buttons.size():
		_sound_buttons[i].set_pressed_no_signal(i == (1 if muted else 0))


const CONTROL_ROWS := [
	["W / S  ·  ↑ / ↓", "throttle / brake"], ["A / D  ·  ← / →", "steer"], ["Space", "handbrake"],
	["E / Q", "shift up / down (manual)"], ["M", "auto / manual gearbox"], ["Shift", "overtake boost / flap"],
	["T", "traction & brake aid"], ["C", "camera (8 views)"], ["Y", "time of day"],
	["P  ·  1 2 3", "pit stop in the pit box: next / soft / medium / hard"], ["L", "pit limiter (80 km/h)"], ["R", "restart"], ["K", "switch car (stopped)"],
	["H", "hide HUD"], ["N", "sound on / off"], ["F2 / F3", "graphics quality / FPS counter"], ["Esc", "pause"],
]


func _controls_grid(parent: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	for r: Array in CONTROL_ROWS:
		grid.add_child(_label(r[0], 17, Color(1.0, 0.8, 0.3), UiStyle.bold()))
		grid.add_child(_label(r[1], 17, INK))


func _build_controls() -> void:
	_controls = Control.new()
	_controls.set_anchors_preset(Control.PRESET_FULL_RECT)
	_controls.theme = _theme
	add_child(_controls)
	_vignette(_controls, true, 0.7, 0.6)
	var box := _side_panel(_controls, true, 600, "CONTROLS", "KEYBOARD · GAMEPAD: STICK STEERS, TRIGGERS DRIVE, BUMPERS SHIFT")
	_controls_grid(box)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(fill)
	box.add_child(_label("The start runs by itself. In the race: stay inside the white lines, watch the damage,\nand use the pit lane (entry road on the left of the main straight, 80 km/h limit) to stop in your box for tyres and repairs.", 15, DIM, UiStyle.text()))
	var back := _button("BACK", true)
	back.pressed.connect(show_title)
	box.add_child(back)


# ---------------------------------------------------------------- pause menu

func _build_pause() -> void:
	_pause = Control.new()
	_pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.theme = _theme
	add_child(_pause)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.6)
	_pause.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(center)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	center.add_child(row)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(UiStyle.PANEL_SOLID, Color(1, 1, 1, 0.08), 14))
	panel.custom_minimum_size = Vector2(400, 0)
	row.add_child(panel)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(m)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	m.add_child(box)

	var bar := ColorRect.new()
	bar.color = ACCENT
	bar.custom_minimum_size = Vector2(54, 4)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(bar)
	box.add_child(_label("PAUSED", 42, Color.WHITE, UiStyle.title()))
	_pause_name = _label("", 15, DIM, UiStyle.bold())
	box.add_child(_pause_name)
	box.add_child(_spacer(4))

	_resume_btn = _button("RESUME", true)
	_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	box.add_child(_resume_btn)
	var restart := _button("RESTART")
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
	_retire_btn = _button("RETIRE FROM RACE")
	_retire_btn.pressed.connect(func() -> void: retire_requested.emit())
	box.add_child(_retire_btn)
	var menu := _button("MAIN MENU")
	menu.pressed.connect(func() -> void: menu_requested.emit())
	box.add_child(menu)
	var quit := _button("QUIT GAME")
	quit.pressed.connect(func() -> void: quit_requested.emit())
	box.add_child(quit)

	# Key reference
	var keys := PanelContainer.new()
	keys.add_theme_stylebox_override("panel", _flat(UiStyle.PANEL_SOLID, Color(1, 1, 1, 0.08), 14))
	row.add_child(keys)
	var km := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		km.add_theme_constant_override("margin_" + side, 22)
	keys.add_child(km)
	var kv := VBoxContainer.new()
	km.add_child(kv)
	kv.add_child(_label("CONTROLS", 14, DIM, UiStyle.bold()))
	kv.add_child(_spacer(6))
	_controls_grid(kv)


# ---------------------------------------------------------------- results

func _build_results() -> void:
	_results = Control.new()
	_results.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results.theme = _theme
	add_child(_results)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.68)
	_results.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_results.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(UiStyle.PANEL_SOLID, Color(1, 1, 1, 0.1), 16))
	panel.custom_minimum_size = Vector2(980, 0)
	center.add_child(panel)
	var m := MarginContainer.new()
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 30)
	m.add_theme_constant_override("margin_top", 22)
	m.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(m)
	_results_box = VBoxContainer.new()
	_results_box.add_theme_constant_override("separation", 8)
	m.add_child(_results_box)
	_result_map = TrackMap.new()
	_result_map.custom_minimum_size = Vector2(200, 160)


func show_results(result: Dictionary, broke: Dictionary) -> void:
	for c in _results_box.get_children():
		if c != _result_map:
			c.queue_free()
	if _result_map.get_parent() != null:
		_result_map.get_parent().remove_child(_result_map)
	var status: String = result.status
	var is_race := int(result.session) == 0
	var heading := "RACE COMPLETE"
	var head_col := UiStyle.GREEN
	var sub := ""
	if status == "DNF":
		heading = "DID NOT FINISH"
		head_col = UiStyle.ACCENT
		sub = str(result.reason)
	elif not is_race:
		heading = "SESSION SUMMARY"
		head_col = UiStyle.CYAN
	elif result.penalty_seconds > 0.0:
		sub = "CLASSIFIED WITH %d s OF PENALTIES" % int(result.penalty_seconds)
	elif float(result.get("penalty_served", 0.0)) > 0.0:
		sub = "PENALTIES SERVED IN THE PIT: NOTHING ADDED"
	else:
		sub = "CLEAN RACE: NO PENALTIES"

	var bar := ColorRect.new()
	bar.color = head_col
	bar.custom_minimum_size = Vector2(70, 5)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_results_box.add_child(bar)
	_results_box.add_child(_label(heading, 46, head_col, UiStyle.title()))
	var who := "%02d   %s   ·   %s   ·   %s" % [settings.driver_number, settings.driver_name, _spec().car_name,
		("%d LAPS" % int(result.total_laps)) if is_race else "FREE PRACTICE"]
	_results_box.add_child(_label(who, 18, DIM, UiStyle.bold()))
	if sub != "":
		_results_box.add_child(_label(sub, 18, INK, UiStyle.bold()))
	_results_box.add_child(_spacer(6))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 30)
	_results_box.add_child(body)

	# left: big time and the tiles
	var lcol := VBoxContainer.new()
	lcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lcol.add_theme_constant_override("separation", 6)
	body.add_child(lcol)
	if is_race and status == "FINISHED":
		lcol.add_child(_label("TOTAL TIME", 13, DIM, UiStyle.bold()))
		lcol.add_child(_label(LapTimer.fmt(result.total_time), 64, Color.WHITE, UiStyle.title_semi()))
		if broke.race:
			lcol.add_child(_label("NEW PERSONAL BEST RACE", 16, UiStyle.PURPLE, UiStyle.bold()))
	elif status == "DNF":
		lcol.add_child(_label("LAPS COMPLETED", 13, DIM, UiStyle.bold()))
		lcol.add_child(_label("%d / %d" % [int(result.laps_completed), int(result.total_laps)], 64, Color.WHITE, UiStyle.title_semi()))
	else:
		lcol.add_child(_label("LAPS DRIVEN", 13, DIM, UiStyle.bold()))
		lcol.add_child(_label(str(int(result.laps_completed)), 64, Color.WHITE, UiStyle.title_semi()))
	var tiles := GridContainer.new()
	tiles.columns = 3
	tiles.add_theme_constant_override("h_separation", 12)
	tiles.add_theme_constant_override("v_separation", 8)
	lcol.add_child(tiles)
	var compounds := ""
	for c: int in result.compounds:
		compounds += (" " if compounds != "" else "") + TyreModel.LETTERS[c]
	var best_lap: float = result.best_lap
	_tile(tiles, "BEST LAP", LapTimer.fmt(best_lap) if best_lap > 0.0 else "--:--.---", UiStyle.PURPLE if broke.lap else INK)
	_tile(tiles, "RACE TIME", LapTimer.fmt(result.race_time), INK)
	_tile(tiles, "PENALTIES", "+%d s" % int(result.penalty_seconds) if result.penalty_seconds > 0.0 else "NONE", UiStyle.ACCENT if result.penalty_seconds > 0.0 else UiStyle.GREEN)
	_tile(tiles, "TOP SPEED", "%d km/h" % int(result.top_speed), INK)
	_tile(tiles, "PIT STOPS", str(int(result.pit_stops)), INK)
	_tile(tiles, "TYRES USED", compounds if compounds != "" else "-", INK)
	if broke.lap:
		lcol.add_child(_label("NEW PERSONAL BEST LAP", 16, UiStyle.PURPLE, UiStyle.bold()))
	for pen: Dictionary in result.penalties:
		var served: bool = pen.get("served", false)
		lcol.add_child(_label("%s%d s   %s   (lap %d)%s" % ["" if served else "+", int(pen.seconds), pen.reason, int(pen.lap), "   SERVED" if served else ""], 15, UiStyle.GREEN if served else Color(1.0, 0.5, 0.42), UiStyle.text()))

	# right: lap table and map
	var rcol := VBoxContainer.new()
	rcol.custom_minimum_size = Vector2(420, 0)
	rcol.add_theme_constant_override("separation", 4)
	body.add_child(rcol)
	rcol.add_child(_label("LAPS", 13, DIM, UiStyle.bold()))
	var laps: Array = result.laps
	if laps.is_empty():
		rcol.add_child(_label("no lap completed", 16, DIM, UiStyle.text()))
	# The fastest of each sector over the valid laps, and which lap set it.
	var best_sec: Array[float] = [-1.0, -1.0, -1.0]
	var best_sec_lap: Array[int] = [0, 0, 0]
	for i in laps.size():
		var l: Dictionary = laps[i]
		var secs: Array = l.get("sectors", [])
		if not l.valid or secs.size() < 3:
			continue
		for k in 3:
			var v: float = secs[k]
			if v > 0.0 and (best_sec[k] < 0.0 or v < best_sec[k]):
				best_sec[k] = v
				best_sec_lap[k] = i + 1
	var head := HBoxContainer.new()
	rcol.add_child(head)
	for hdr in ["", "S1", "S2", "S3", "LAP"]:
		var hl := _label(hdr, 12, DIM, UiStyle.bold())
		hl.custom_minimum_size = Vector2(90 if hdr == "LAP" else (70 if hdr != "" else 52), 0)
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if hdr != "" else HORIZONTAL_ALIGNMENT_LEFT
		head.add_child(hl)
	for i in mini(laps.size(), 10):
		var l: Dictionary = laps[i]
		var row := HBoxContainer.new()
		rcol.add_child(row)
		var n := _label("L%d" % (i + 1), 16, DIM, UiStyle.text())
		n.custom_minimum_size = Vector2(52, 0)
		row.add_child(n)
		var secs: Array = l.get("sectors", [])
		for k in 3:
			var st := "-"
			var scol := INK
			if secs.size() == 3 and float(secs[k]) > 0.0:
				st = "%.3f" % float(secs[k])
				if l.valid and is_equal_approx(float(secs[k]), best_sec[k]):
					scol = UiStyle.PURPLE
			var sl := _label(st, 15, scol if l.valid else DIM, UiStyle.bold())
			sl.custom_minimum_size = Vector2(70, 0)
			sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(sl)
		var col := INK
		var txt := LapTimer.fmt(l.time)
		if not l.valid:
			col = Color(1.0, 0.45, 0.4)
			txt += " X"
		elif is_equal_approx(float(l.time), best_lap):
			col = UiStyle.PURPLE
		var tl := _label(txt, 17, col, UiStyle.bold())
		tl.custom_minimum_size = Vector2(90, 0)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(tl)
	if laps.size() > 10:
		rcol.add_child(_label("+ %d more" % (laps.size() - 10), 14, DIM, UiStyle.text()))
	if best_sec[0] > 0.0 and best_sec[1] > 0.0 and best_sec[2] > 0.0:
		var ideal := best_sec[0] + best_sec[1] + best_sec[2]
		rcol.add_child(_spacer(4))
		rcol.add_child(_label("FASTEST SECTORS", 13, DIM, UiStyle.bold()))
		rcol.add_child(_label("S1 %.3f (L%d)   S2 %.3f (L%d)   S3 %.3f (L%d)" % [best_sec[0], best_sec_lap[0], best_sec[1], best_sec_lap[1], best_sec[2], best_sec_lap[2]], 14, UiStyle.PURPLE, UiStyle.bold()))
		rcol.add_child(_label("IDEAL LAP  " + LapTimer.fmt(ideal), 15, INK, UiStyle.bold()))
	if laps.size() > 0:
		rcol.add_child(_label("X = lap deleted (track limits)   purple = fastest", 12, DIM, UiStyle.text()))
	rcol.add_child(_result_map)
	_result_map.size_flags_vertical = Control.SIZE_EXPAND_FILL

	_results_box.add_child(_spacer(8))
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	_results_box.add_child(btns)
	var again := _button("RACE AGAIN" if is_race else "NEW SESSION", true)
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(func() -> void: restart_requested.emit())
	btns.add_child(again)
	var setup := _button("CHANGE SETUP")
	setup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	setup.pressed.connect(func() -> void: setup_requested.emit())
	btns.add_child(setup)
	var menu := _button("MAIN MENU")
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(func() -> void: menu_requested.emit())
	btns.add_child(menu)
	var quit := _button("QUIT")
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit.pressed.connect(func() -> void: quit_requested.emit())
	btns.add_child(quit)
	_show(Screen.RESULTS)
	again.grab_focus()


func _tile(parent: Control, name: String, value: String, color: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.07), 8))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	v.add_child(_label(name, 12, DIM, UiStyle.bold()))
	v.add_child(_label(value, 22, color, UiStyle.bold()))
