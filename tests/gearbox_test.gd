extends SceneTree
## Automatic and manual gearbox on every car. Run:
##   godot --headless --path . --script res://tests/gearbox_test.gd

var _fails := 0

func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _init() -> void:
	for spec in CarDatabase.all():
		print("== ", spec.car_name, " (", spec.gears.size(), " gears)")
		_auto(spec)
		_manual(spec)
	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)


func _inp(throttle: float, brake: float) -> Dictionary:
	return {"throttle": throttle, "brake": brake, "steer": 0.0, "handbrake": 0.0, "neutral_rev": false, "boost": false}


func _auto(spec: CarSpec) -> void:
	var world := FlatRoad.new()
	var p := VehiclePhysics.new(spec)
	var dt := 1.0 / 120.0
	var top := 0
	var ups := 0
	var last := p.gear
	for i in 120 * 25:
		p.step(dt, _inp(1.0, 0.0), world)
		top = maxi(top, p.gear)
		if p.gear > last:
			ups += 1
		last = p.gear
	_check(top == spec.gears.size(), "auto: climbs to top gear (%d)" % top)
	_check(ups <= spec.gears.size() + 1, "auto: no hunting while accelerating (%d upshifts)" % ups)
	var downs := 0
	last = p.gear
	var g_before := p.gear
	for i in 120 * 12:
		p.step(dt, _inp(0.0, 1.0), world)
		if p.gear < last and p.gear >= 1:
			downs += 1
		last = p.gear
		if p.speed < 0.5:
			break  # holding the brake at a standstill would select reverse, as in the original
	_check(downs >= 2, "auto: downshifts under braking (%d)" % downs)
	_check(p.speed < 1.0, "auto: comes to a stop (%.1f m/s)" % p.speed)


func _manual(spec: CarSpec) -> void:
	var world := FlatRoad.new()
	var p := VehiclePhysics.new(spec)
	p.manual_trans = true
	var dt := 1.0 / 120.0
	for i in 120 * 2:
		p.step(dt, _inp(1.0, 0.0), world)
	_check(p.gear == 1, "manual: stays in 1st with no input")
	# Shift up on demand
	for target in range(2, spec.gears.size() + 1):
		p.request_shift(1)
		for i in 120:
			p.step(dt, _inp(1.0, 0.0), world)
		if p.gear != target:
			break
	_check(p.gear == spec.gears.size(), "manual: paddle up reaches top gear (%d)" % p.gear)
	p.request_shift(1)
	for i in 30:
		p.step(dt, _inp(1.0, 0.0), world)
	_check(p.gear == spec.gears.size(), "manual: cannot go above top gear")
	var g := p.gear
	p.request_shift(-1)
	for i in 30:
		p.step(dt, _inp(0.0, 0.0), world)
	_check(p.gear == g - 1, "manual: paddle down drops one gear")
	for i in 120 * 6:
		p.step(dt, _inp(0.0, 1.0), world)
	_check(p.gear == g - 1, "manual: no automatic shift while braking (gear %d)" % p.gear)
