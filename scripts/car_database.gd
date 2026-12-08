class_name CarDatabase
extends RefCounted
## All drivable cars. Stage 1 ships the first car; the rest are ported in stage 5.


static func all() -> Array[CarSpec]:
	var list: Array[CarSpec] = []
	list.append(_gt3rs())
	return list


static func _gt3rs() -> CarSpec:
	var s := CarSpec.new()
	s.id = "gt3rs"
	s.car_name = "911 GT3 RS 4.0"
	s.subtitle = "4.0L NATURALLY ASPIRATED FLAT-6 • 9,000 RPM"
	s.short_engine = "4.0L FLAT-6 N/A"
	s.card_specs = "525 HP • 9,000 RPM • RWD • Razor-sharp PDK"
	s.body_color = Color.hex(0x1680dbff)
	s.accent_color = Color.hex(0x11151cff)
	s.caliper_color = Color.hex(0xfacc15ff)
	s.mass = 1430.0
	s.drive_type = "RWD"
	s.idle_rpm = 950.0
	s.redline = 9000.0
	s.max_rpm = 9250.0
	s.limiter_hz = 18.0
	s.flywheel_inertia = 0.16
	s.shift_time = 0.085
	s.peak_torque = 485.0
	s.torque_curve = [
		[1000.0, 0.62], [2500.0, 0.72], [4500.0, 0.85],
		[6250.0, 1.0], [8200.0, 0.96], [9000.0, 0.89],
	]
	s.gears = [3.75, 2.38, 1.72, 1.34, 1.09, 0.91]
	s.final_drive = 4.18
	s.wheel_radius = 0.35
	s.grip_front = 1.36
	s.grip_rear = 1.42
	s.downforce = 0.82
	s.drag_coeff = 0.33
	s.brake_force = 20500.0
	return s
