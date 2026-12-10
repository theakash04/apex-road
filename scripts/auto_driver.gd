class_name AutoDriver
extends RefCounted
## A simple look-ahead driver used for dev playtests (`--bot`): aims at a point ahead on the
## centre line and brakes for the tightest corner in the next stretch. Not a racing line.

var lat_accel: float = 33.0     # cornering acceleration it is willing to use, m/s^2
var look: int = 260             # metres of road it scans for corners
var v_cap: float = 95.0


func _init(open_wheel: bool = true) -> void:
	lat_accel = 33.0 if open_wheel else 14.0
	look = 320 if open_wheel else 150
	v_cap = 95.0 if open_wheel else 90.0


func drive(phys: VehiclePhysics, world: CircuitWorld) -> Dictionary:
	var d := world.data
	var proj: RoadProjection = world.project_onto_road(phys.pos.x, phys.pos.z, phys.current_node_idx)
	var v := maxf(phys.speed, 1.0)
	# Pure pursuit: steer along the arc that reaches a point ahead on the centre line, as a fraction of the
	# lock the car has at this speed (so it works for any speed and any car).
	var ld := 6.0 + v * 0.3
	var ahead := d.sample(proj.s + ld)
	var target: Vector2 = ahead.pos
	var want := atan2(-(target.x - phys.pos.x), -(target.y - phys.pos.z))
	var err := wrapf(want - phys.yaw, -PI, PI)
	var delta := atan(2.0 * phys.spec.wheelbase * sin(err) / ld)
	var steer := clampf(delta / maxf(phys.steer_lock, 0.02), -1.0, 1.0)
	if not phys.spec.open_wheel:
		steer = clampf(err * 2.2, -1.0, 1.0)      # the road cars keep the original port's steering model
	# Speed profile: for every corner ahead, the speed we may carry now is what lets us brake down to that
	# corner's limit at a realistic deceleration by the time we reach it.
	var vmax := v_cap
	if phys.spec.open_wheel:
		# Open-wheel grip grows with speed (downforce), so the corner budget does too.
		var grip := clampf(phys.spec.grip_rear / 2.05, 0.8, 1.05)   # the older cars have less grip to spend
		for a in range(0, look, 8):
			var k := absf(d.sample(proj.s + a)["curvature"] as float)
			var v_corner := sqrt((12.0 + 0.26 * v) * grip / maxf(k, 1e-4))
			vmax = minf(vmax, sqrt(v_corner * v_corner + 2.0 * 13.0 * float(a)))
	else:
		# The road cars keep the original port's rule: slow for the tightest corner in the stretch ahead.
		var kmax := 0.0
		for a in range(0, look, 10):
			kmax = maxf(kmax, absf(d.sample(proj.s + a)["curvature"] as float))
		vmax = minf(sqrt(lat_accel / maxf(kmax, 1e-4)), v_cap)
	# Off the line: slow down until the car is back, so it does not keep pushing wide into the wall.
	if phys.spec.open_wheel:
		vmax *= clampf(1.0 - (absf(proj.lat_offset) - 2.0) * 0.1, 0.45, 1.0)
	return {
		"throttle": clampf((vmax - v) * 0.25, 0.0, 1.0),
		"brake": clampf((v - vmax) * (0.7 if phys.spec.open_wheel else 0.25), 0.0, 1.0),
		"steer": steer, "handbrake": 0.0, "neutral_rev": false, "boost": false,
	}
