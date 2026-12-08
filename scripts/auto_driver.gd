class_name AutoDriver
extends RefCounted
## A simple look-ahead driver used for dev playtests (`--bot`): aims at a point ahead on the
## centre line and brakes for the tightest corner in the next stretch. Not a racing line.

var lat_accel: float = 38.0     # cornering acceleration it is willing to use, m/s^2
var look: int = 260             # metres of road it scans for corners
var v_cap: float = 95.0


func _init(open_wheel: bool = true) -> void:
	lat_accel = 38.0 if open_wheel else 14.0
	look = 260 if open_wheel else 150
	v_cap = 95.0 if open_wheel else 90.0


func drive(phys: VehiclePhysics, world: CircuitWorld) -> Dictionary:
	var d := world.data
	var proj: RoadProjection = world.project_onto_road(phys.pos.x, phys.pos.z, phys.current_node_idx)
	var v := maxf(phys.speed, 1.0)
	var ahead := d.sample(proj.s + 8.0 + v * 0.55)
	var target: Vector2 = ahead.pos
	var want := atan2(-(target.x - phys.pos.x), -(target.y - phys.pos.z))
	var err := wrapf(want - phys.yaw, -PI, PI)
	var steer := clampf(err * 2.2, -1.0, 1.0)
	var k := 0.0
	for a in range(0, look, 10):
		k = maxf(k, absf(d.sample(proj.s + a)["curvature"] as float))
	var vmax := minf(sqrt(lat_accel / maxf(k, 1e-4)), v_cap)
	return {
		"throttle": clampf((vmax - v) * 0.25, 0.0, 1.0),
		"brake": clampf((v - vmax) * 0.25, 0.0, 1.0),
		"steer": steer, "handbrake": 0.0, "neutral_rev": false, "boost": false,
	}
