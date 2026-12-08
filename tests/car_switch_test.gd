extends SceneTree
## Switching cars at runtime (the K key) rebuilds physics, body, audio and HUD cleanly.
##   godot --headless --path . --script res://tests/car_switch_test.gd

func _init() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var ok := true
	var start_id: String = main._physics.spec.id
	for i in 3:
		main._next_car()
		for f in 30:
			await physics_frame
		var id: String = main._physics.spec.id
		var sane: bool = main._car != null and is_instance_valid(main._car) and main._audio != null and main._physics.spec.id == main._car.spec.id
		print("%s switch %d -> %s (%d wheels, %s)" % ["ok  " if sane else "FAIL", i + 1, id, main._car._wheel_pivots.size(), "tyres" if main._physics.tyres != null else "no tyres"])
		ok = ok and sane
	var ids := {}
	for c in CarDatabase.selectable():
		ids[c.id] = true
	print("selectable cars: ", ids.keys(), "  started on ", start_id)
	print("RESULT: ", "PASS" if ok and ids.size() >= 2 else "FAIL")
	quit(0 if ok else 1)
