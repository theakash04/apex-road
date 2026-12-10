extends SceneTree
## The circuit choice: the catalog, per-circuit records in the settings file, and the setup screen's selector.
##   godot --headless --path . --script res://tests/circuit_select_test.gd

var _fails := 0


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _init() -> void:
	GameSettings.path = "user://circuit_select_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))

	print("== catalog")
	var ids := CircuitCatalog.ids()
	_check(ids.size() == 6 and ids.has("buddh") and ids.has("spielberg") and ids.has("highway") and ids.has("monza") and ids.has("barcelona") and ids.has("bahrain"), "six circuits: %s" % str(ids))
	_check(CircuitCatalog.by_id("nonsense").id == "buddh", "an unknown id falls back to the default circuit")
	for c in CircuitCatalog.all():
		_check(FileAccess.file_exists(c.path), "%s data file exists" % c.id)
		var text := (str(c.name) + str(c.short) + str(c.blurb)).to_lower()
		for bad in ["red bull", "f1", "formula", "motogp", "fia", "pirelli"]:
			_check(not text.contains(bad), "%s text does not contain '%s'" % [c.id, bad])
	_check(CircuitCatalog.by_id("spielberg").level == "EASY", "the second circuit is the easy one")
	var w := CircuitWorld.new("spielberg")
	_check(w.circuit_id == "spielberg" and w.data.track_name == "Spielberg Circuit", "CircuitWorld loads the chosen circuit")
	_check(is_equal_approx(w.start_s, w.data.length - 370.0), "the start line sits 370 m before the first corner")

	print("== records are kept per circuit")
	var s := GameSettings.new()
	s.car_id = "ar26"
	s.circuit_id = "buddh"
	s.record_result({"best_lap": 100.0, "status": "FINISHED", "session": 0, "total_laps": 3, "total_time": 320.0})
	s.switch_circuit("spielberg")
	_check(s.best_lap < 0.0 and s.best_race.is_empty() and s.races_finished == 0, "a circuit with no results starts empty")
	s.record_result({"best_lap": 70.0, "status": "FINISHED", "session": 0, "total_laps": 3, "total_time": 220.0})
	var back := GameSettings.load_saved()
	_check(back.circuit_id == "spielberg", "the chosen circuit is remembered")
	_check(is_equal_approx(back.best_lap, 70.0) and is_equal_approx(float(back.best_race[3]), 220.0), "its own records are loaded")
	back.switch_circuit("buddh")
	back.save()
	var back2 := GameSettings.load_saved()
	_check(back2.circuit_id == "buddh" and is_equal_approx(back2.best_lap, 100.0) and is_equal_approx(float(back2.best_race[3]), 320.0),
		"the other circuit's records survived")

	print("== setup screen selector")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var menus: GameMenus = main._menus
	_check(menus != null and menus._circuit_cards.size() == CircuitCatalog.all().size(), "the circuit screen has a card per circuit")
	_check(main._world.circuit_id == "buddh", "the world was built for the saved circuit")
	var changes: Array[int] = [0]
	menus.circuit_changed.disconnect(main._on_circuit_changed)      # the real handler would reload the scene
	menus.circuit_changed.connect(func() -> void: changes[0] += 1)
	menus.open_circuits(GameMenus.Screen.TITLE)
	_check(menus.screen == GameMenus.Screen.CIRCUITS, "CHANGE CIRCUIT opens the circuit screen")
	menus._circuit_cards[0].pressed.emit()
	_check(menus.screen == GameMenus.Screen.TITLE and changes[0] == 0, "choosing the current circuit just goes back")
	menus.open_circuits(GameMenus.Screen.SETUP)
	menus._circuit_cards[1].pressed.emit()
	_check(menus.screen == GameMenus.Screen.SETUP, "choosing a circuit returns to the screen that opened the list")
	_check(changes[0] == 1 and main._settings.circuit_id == "spielberg", "choosing SPIELBERG switches the circuit")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path))
	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)
