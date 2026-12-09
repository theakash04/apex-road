extends SceneTree
## Setup screen -> automatic race start -> pause -> resume -> restart, without touching the real
## settings file.   godot --headless --path . --script res://tests/menu_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _init() -> void:
	GameSettings.path = "user://menu_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))

	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	print("== title screen")
	_check(main._mode == main.Mode.MENU, "game opens on a menu")
	_check(main._menus.is_title_open(), "the welcome screen is the first thing you see")
	_check(not main._hud.visible, "HUD hidden behind the menus")
	main._menus._title_buttons[1].pressed.emit()   # FREE PRACTICE
	_check(main._menus.is_setup_open() and main._settings.session == 1, "FREE PRACTICE opens the setup with the practice session")
	main._menus._title_buttons[0].pressed.emit()   # (still on setup: no effect on the screen)
	main._menus.show_title()
	main._menus._title_buttons[0].pressed.emit()   # RACE
	_check(main._menus.is_setup_open() and main._settings.session == 0, "RACE opens the setup with the race session")
	main._menus.show_options()
	_check(main._menus.screen == GameMenus.Screen.OPTIONS, "options screen opens")
	main._menus.show_controls()
	_check(main._menus.screen == GameMenus.Screen.CONTROLS, "controls screen opens")
	main._menus.show_setup()

	print("== setup screen")
	_check(main._menus.is_setup_open(), "setup panel is visible")
	await _frames(30)
	_check(absf(main._physics.speed) < 0.01 and main._race.state == RaceStart.State.GRID, "car waits on the grid, no start sequence yet")

	print("== choices apply live")
	main._settings.car_id = "ar23"
	main._settings.compound = 0
	main._settings.time_idx = 3
	main._settings.driver_name = GameSettings.clean_name("  max  ")
	main._settings.manual = true
	main._menus.setup_changed.emit()
	await _frames(5)
	_check(main._physics.spec.id == "ar23", "car choice swaps the car")
	_check(main._physics.tyres.compound == 0, "tyre choice fits soft tyres")
	_check(main._time_idx == 3, "time of day choice applied")
	_check(main._physics.manual_trans, "gearbox choice applied")
	_check(main._settings.driver_name == "MAX", "driver name is trimmed and upper-cased")
	_check(GameSettings.clean_name("") == "DRIVER" and GameSettings.clean_name("a".repeat(40)).length() == GameSettings.MAX_NAME,
		"empty name falls back, long name is cut")

	print("== free-practice options")
	main._settings.session = 1
	main._menus.setup_changed.emit()
	main._menus._refresh_setup()
	_check(main._menus._free_row.visible, "free practice shows its options")
	main._menus._free_btns[0][1].pressed.emit()      # damage OFF
	main._menus._free_btns[1][1].pressed.emit()      # penalties OFF
	main._menus._free_btns[2][1].pressed.emit()      # tyre wear OFF
	await _frames(5)
	_check(not main._physics.damage_enabled and not main._rules.penalties_enabled and not main._physics.tyres.wear_enabled, "all three switches reach the game")
	main._settings.session = 0
	main._menus.setup_changed.emit()
	main._menus._refresh_setup()
	await _frames(5)
	_check(not main._menus._free_row.visible and main._physics.damage_enabled and main._rules.penalties_enabled, "a race always uses the full rules")
	main._settings.session = 1
	main._settings.free_damage = true
	main._settings.free_penalties = true
	main._settings.free_tyre_wear = true
	main._settings.session = 0
	main._menus.setup_changed.emit()
	await _frames(3)

	print("== START RACE begins the sequence by itself")
	main._menus._name_edit.text = "  max  "
	main._menus._start()   # what the START RACE button / Enter does
	await _frames(10)
	_check(main._mode == main.Mode.PLAYING, "mode is PLAYING")
	_check(not main._menus.is_setup_open() and main._hud.visible, "setup hidden, HUD shown")
	_check(main._race.state == RaceStart.State.WARMUP, "warm-up started without pressing Enter")
	_check(main._hud.driver_name == "MAX", "driver name reaches the HUD")
	var saved := ConfigFile.new()
	_check(saved.load(GameSettings.path) == OK and str(saved.get_value("driver", "name", "")) == "MAX", "choices are saved")

	print("== pause")
	main._toggle_pause()
	_check(paused and main._mode == main.Mode.PAUSED and main._menus.is_pause_open(), "tree paused, pause menu open")
	var z0: float = main._physics.pos.z
	await _frames(20)
	_check(is_equal_approx(main._physics.pos.z, z0), "simulation is frozen while paused")
	main._toggle_pause()
	_check(not paused and main._mode == main.Mode.PLAYING and not main._menus.is_pause_open(), "resume continues")

	print("== restart restarts the whole procedure")
	main._restart_race()
	await _frames(5)
	_check(main._race.state == RaceStart.State.WARMUP, "restart runs the warm-up again")
	_check(absf(main._physics.speed) < 0.5, "car back on the grid")

	print("== change setup returns to the menu")
	main._enter_setup()
	_check(main._mode == main.Mode.MENU and main._menus.is_setup_open() and not paused, "back on the setup screen")
	main._enter_menu()
	_check(main._mode == main.Mode.MENU and main._menus.is_title_open(), "MAIN MENU goes to the welcome screen")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
