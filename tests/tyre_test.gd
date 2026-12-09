extends SceneTree
## Tyre model: compounds, temperature window, heating, wear, lock-ups.
##   godot --headless --path . --script res://tests/tyre_test.gd

var _fails := 0
const DT := 1.0 / 120.0

func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails += 1


func _inp(th: float, br: float, steer: float) -> Dictionary:
	return {"throttle": th, "brake": br, "steer": steer, "handbrake": 0.0, "neutral_rev": false, "boost": false}


func _init() -> void:
	var spec := CarDatabase.by_id("ar26")
	var world := FlatRoad.new()

	print("== grip window")
	var t := TyreModel.new()
	var grips: Array[float] = []
	for c in 3:
		t.fit(c)
		for i in 4:
			t.temp[i] = TyreModel.COMPOUNDS[c].t_opt
		grips.append(t.grip_front())
	_check(grips[0] > grips[1] and grips[1] > grips[2], "soft > medium > hard grip when warm (%.3f %.3f %.3f)" % [grips[0], grips[1], grips[2]])
	t.fit(1)
	var g := {}
	for temp in [50.0, 85.0, 102.0, 125.0, 150.0]:
		for i in 4:
			t.temp[i] = temp
		g[temp] = t.grip_front()
	_check(g[102.0] > g[85.0] and g[85.0] > g[50.0], "colder tyres grip less (%.2f at 50, %.2f at 85, %.2f at 102)" % [g[50.0], g[85.0], g[102.0]])
	_check(g[102.0] > g[125.0] and g[125.0] > g[150.0], "overheated tyres grip less (%.2f at 125, %.2f at 150)" % [g[125.0], g[150.0]])
	for i in 4:
		t.temp[i] = 102.0
		t.wear[i] = 0.5
	var half := t.grip_front()
	for i in 4:
		t.wear[i] = 0.95
	var gone := t.grip_front()
	_check(half < g[102.0] and gone < half - 0.1, "wear costs grip, with a drop-off near the end (%.2f -> %.2f -> %.2f)" % [g[102.0], half, gone])

	print("== heating and wear in a corner")
	var p := VehiclePhysics.new(spec)
	_check(p.tyres != null, "the AR-26 has the tyre model")
	var start := p.tyres.temp[1]
	while p.speed * 3.6 < 180.0:
		p.step(DT, _inp(1.0, 0.0, 0.0), world)
	for i in 120 * 6:
		var th := 0.5 if p.speed * 3.6 > 180.0 else 1.0
		p.step(DT, _inp(th, 0.0, 0.5), world)
	_check(p.tyres.temp[1] > p.tyres.temp[0] + 1.0, "turning left heats the outside (right) tyres more (%.1f vs %.1f C)" % [p.tyres.temp[1], p.tyres.temp[0]])
	_check(p.tyres.temp[3] > start, "cornering and driving warm the tyres (%.0f -> %.0f C)" % [start, p.tyres.temp[3]])
	_check(p.tyres.wear[1] > 0.0 and p.tyres.wear[1] > p.tyres.wear[0], "outside tyres wear faster")

	var soft := VehiclePhysics.new(spec)
	soft.tyres.fit(0)
	var hard := VehiclePhysics.new(spec)
	hard.tyres.fit(2)
	for car: VehiclePhysics in [soft, hard]:
		while car.speed * 3.6 < 150.0:
			car.step(DT, _inp(1.0, 0.0, 0.0), world)
		for i in 120 * 20:
			car.step(DT, _inp(0.45, 0.0, 0.7), world)
	_check(soft.tyres.wear[1] > hard.tyres.wear[1] * 1.5, "soft tyres wear much faster than hard (%.1f%% vs %.1f%%)" % [soft.tyres.wear[1] * 100.0, hard.tyres.wear[1] * 100.0])

	print("== cold tyres corner slower")
	var peaks := {}
	for temp in [50.0, 102.0]:
		var c := VehiclePhysics.new(spec)
		while c.speed * 3.6 < 150.0:
			c.step(DT, _inp(1.0, 0.0, 0.0), world)
		for i in 4:
			c.tyres.temp[i] = temp
		var peak := 0.0
		for i in 120 * 2:
			c.step(DT, _inp(0.0, 0.0, 0.35), world)
			peak = maxf(peak, absf(c.g_lat))
		peaks[temp] = peak
	_check(peaks[102.0] > peaks[50.0] * 1.08, "cold tyres give less cornering grip (%.2f g at 50 C, %.2f g at 102 C)" % [peaks[50.0], peaks[102.0]])

	print("== braking and lock-ups")
	var res := {}
	for tc in [0, 2]:
		var b := VehiclePhysics.new(spec)
		b.tc_mode = tc
		for i in 4:
			b.tyres.temp[i] = 102.0
		while b.speed * 3.6 < 220.0:
			b.step(DT, _inp(1.0, 0.0, 0.0), world)
		var z0 := b.pos.z
		var max_lock := 0.0
		var low_wheel := 1.0
		var n := 0
		while b.speed > 1.0 and n < 120 * 15:
			b.step(DT, _inp(0.0, 1.0, 0.0), world)
			max_lock = maxf(max_lock, b.lock_front)
			if b.speed > 15.0:
				low_wheel = minf(low_wheel, b.wheel_speed_front / b.speed)
			n += 1
		res[tc] = {"dist": absf(b.pos.z - z0), "lock": max_lock, "wheel": low_wheel, "flat": b.tyres.flat_spot}
	_check(res[0].lock > 0.3, "TC OFF: full pedal locks the front wheels (lock %.2f)" % res[0].lock)
	_check(res[0].wheel < 0.5, "locked wheels turn much slower than the road (wheel/road %.2f)" % res[0].wheel)
	_check(res[0].flat > 0.0, "a lock-up leaves a flat spot (%.2f)" % res[0].flat)
	_check(res[2].lock == 0.0 and res[2].wheel > 0.9, "TC ON: the brake assist prevents lock-ups")
	_check(res[2].dist < res[0].dist, "braking at the limit stops shorter than locking up (%.0f m vs %.0f m)" % [res[2].dist, res[0].dist])

	print("== road car unaffected")
	var gt3 := VehiclePhysics.new(CarDatabase.by_id("gt3rs"))
	_check(gt3.tyres == null, "the GT3 RS has no tyre model (its physics stays identical to the original)")

	print("RESULT: ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
