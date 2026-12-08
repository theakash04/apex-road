class_name CarDatabase
extends RefCounted
## All drivable cars. Stage 1 ships the first car; the rest are ported in stage 5.


static func all() -> Array[CarSpec]:
	var list: Array[CarSpec] = []
	list.append(_gt3rs())
	list.append(_rb22())
	list.append(_rb19())
	return list


## The cars you can drive in the game (the GT3 RS stays in the database for the physics tests).
static func selectable() -> Array[CarSpec]:
	var list: Array[CarSpec] = []
	list.append(by_id("rb22"))
	list.append(by_id("rb19"))
	return list


## The car the game starts with.
static func default_car() -> CarSpec:
	return by_id("rb22")


static func by_id(car_id: String) -> CarSpec:
	for c in all():
		if c.id == car_id:
			return c
	return all()[0]


static func _gt3rs() -> CarSpec:
	var s := CarSpec.new()
	s.id = "gt3rs"
	s.car_name = "911 GT3 RS 4.0"
	s.subtitle = "4.0L NATURALLY ASPIRATED FLAT-6 • 9,000 RPM"
	s.short_engine = "4.0L FLAT-6 N/A"
	s.style = "gt3"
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
	s.audio = {
		"primary_harmonics": [[3, 0.52], [6, 1.0], [9, 0.45], [12, 0.78], [15, 0.32], [18, 0.56], [24, 0.36], [30, 0.18]],
		"sub_harmonics": [[2, 0.35], [3, 0.85], [6, 0.72], [4, 0.2]],
		"intake_harmonics": [[6, 0.7], [12, 1.0], [18, 0.85], [24, 0.55], [30, 0.35]],
		"detune_cents": 6.5,
		"formant_low": 135.0,
		"formant_mid": 540.0,
		"formant_high": 1950.0,
		"drive_amount": 3.4,
		"cam_lope": 0.09,
		"whine_gain": 0.08,
		"pop_chance": 0.72,
		"pop_intensity": 0.85,
		"raspy_noise": 0.36,
	}
	return s


## Oracle Red Bull Racing RB22 (2026 Formula 1 regulations), approximated for this game.
## Real-world anchors (see docs/F1_NOTES.md): 1.6 L V6 turbo hybrid by Red Bull Ford Powertrains,
## roughly 50/50 combustion/electric (MGU-K 350 kW, no MGU-H), 15,000 rpm, 8-speed seamless
## gearbox, 768 kg minimum with driver, 3.4 m maximum wheelbase, active aero front and rear.
static func _rb22() -> CarSpec:
	var s := CarSpec.new()
	s.id = "rb22"
	s.car_name = "RB22"
	s.subtitle = "1.6L V6 TURBO HYBRID • 15,000 RPM • 2026 FORMULA 1"
	s.short_engine = "1.6L V6 HYBRID"
	s.style = "f1"
	s.card_specs = "~1000 HP • 15,000 RPM • 768 KG • Active Aero • 8-speed seamless"
	s.body_color = Color.hex(0x0c1d4aff)     # deep Red Bull blue
	s.accent_color = Color.hex(0xd6112bff)   # red
	s.caliper_color = Color.hex(0xffc906ff)  # yellow
	s.mass = 768.0
	s.drive_type = "RWD"
	s.idle_rpm = 4200.0
	s.redline = 15000.0
	s.max_rpm = 15400.0
	s.limiter_hz = 24.0
	s.flywheel_inertia = 0.065
	s.shift_time = 0.03
	s.peak_torque = 470.0
	s.torque_curve = [
		[4200.0, 0.74], [6500.0, 0.86], [9500.0, 0.96],
		[12500.0, 1.0], [14500.0, 0.95], [15000.0, 0.91],
	]
	s.gears = [5.49, 4.48, 3.66, 2.98, 2.43, 1.98, 1.62, 1.33]
	s.final_drive = 4.0
	# 18-inch wheels, about 705 mm overall diameter. Final drive scaled so the gearing is unchanged.
	s.wheel_radius = 0.352
	s.grip_front = 1.95
	s.grip_rear = 2.05
	s.downforce = 1.5
	s.drag_coeff = 1.0
	s.brake_force = 32000.0  # about what the tyres hold at top speed; below that the tyres are the limit
	s.turbo = {
		"max_psi": 28.0,
		"spool_rate": 6.5,
		"boost_torque_mult": 0.25,
		"whistle_freq_min": 2800.0,
		"whistle_freq_max": 9800.0,
		"whistle_gain": 0.14,
		"bov_type": "chirp",
	}
	s.wheelbase = 3.4
	s.front_weight = 0.455
	s.track_half = 0.80
	s.boost_mult = 1.12
	s.boost_label = "OVERTAKE"
	s.x_mode_drag = 0.22
	s.active_aero = true
	s.tyre_model = true
	s.tyre_width_front = 0.28
	s.tyre_width_rear = 0.375
	s.open_wheel = true
	s.shift_light_start = 0.80
	s.cam_cockpit = Vector3(0.0, 0.87, 0.06)
	s.cam_tcam = Vector3(0.0, 1.13, 0.45)
	s.tcam_color = Color(1.0, 0.85, 0.1)
	s.cam_bumper = Vector3(0.0, 0.36, -2.45)
	s.cam_chase_back = 5.9
	s.cam_chase_height = 1.75
	s.audio = {
		"primary_harmonics": [[3, 0.7], [6, 1.0], [9, 0.85], [12, 0.72], [18, 0.54], [24, 0.38]],
		"sub_harmonics": [[1.5, 0.3], [3, 0.5]],
		"intake_harmonics": [[6, 0.7], [12, 1.0], [18, 0.85], [24, 0.55], [30, 0.35]],
		"detune_cents": 4.0,
		"formant_low": 220.0,
		"formant_mid": 920.0,
		"formant_high": 2650.0,
		"drive_amount": 3.4,
		"cam_lope": 0.05,
		"whine_gain": 0.22,
		"pop_chance": 0.75,
		"pop_intensity": 0.85,
		"raspy_noise": 0.28,
	}
	return s


## Oracle Red Bull Racing RB19, the 2023 Formula 1 champion (21 wins from 22 races).
## 2022-25 ground-effect regulations: Honda RBPT 1.6 L V6 turbo hybrid limited to 15,000 rpm,
## 798 kg minimum, 8 speeds, DRS. Power is quoted anywhere from 900 to 1,080 hp.
## Bigger, heavier and with more downforce than the RB22, but no active aero.
static func _rb19() -> CarSpec:
	var s := CarSpec.new()
	s.id = "rb19"
	s.car_name = "RB19"
	s.subtitle = "1.6L V6 TURBO HYBRID • 15,000 RPM • 2023 FORMULA 1"
	s.short_engine = "1.6L V6 HYBRID"
	s.style = "f1"
	s.card_specs = "~1000 HP • 15,000 RPM • 798 KG • Ground Effect • DRS"
	s.body_color = Color.hex(0x13225aff)     # Red Bull blue
	s.accent_color = Color.hex(0xe10a30ff)   # red
	s.caliper_color = Color.hex(0xffc800ff)  # yellow
	s.mass = 798.0
	s.drive_type = "RWD"
	s.idle_rpm = 4200.0
	s.redline = 15000.0
	s.max_rpm = 15400.0
	s.limiter_hz = 24.0
	s.flywheel_inertia = 0.065
	s.shift_time = 0.03
	s.peak_torque = 480.0
	s.torque_curve = [
		[4200.0, 0.74], [6500.0, 0.86], [9500.0, 0.96],
		[12500.0, 1.0], [14500.0, 0.95], [15000.0, 0.91],
	]
	s.gears = [5.49, 4.48, 3.66, 2.98, 2.43, 1.98, 1.62, 1.33]
	# 720 mm tyres; final drive scaled with the radius so the gearing matches the RB22's.
	s.wheel_radius = 0.36
	s.final_drive = 4.364
	s.grip_front = 1.97
	s.grip_rear = 2.07
	s.downforce = 2.0
	s.drag_coeff = 1.12
	s.brake_force = 34000.0
	s.turbo = {
		"max_psi": 28.0,
		"spool_rate": 6.5,
		"boost_torque_mult": 0.25,
		"whistle_freq_min": 2800.0,
		"whistle_freq_max": 9800.0,
		"whistle_gain": 0.16,
		"bov_type": "chirp",
	}
	s.wheelbase = 3.6
	s.front_weight = 0.455
	s.track_half = 0.85
	s.boost_mult = 1.0
	s.boost_label = "DRS"
	s.drs = true
	s.x_mode_drag = 0.30
	s.x_mode_downforce = 0.2
	s.open_wheel = true
	s.body_style = "f1_2022"
	s.tyre_model = true
	s.tyre_width_front = 0.305
	s.tyre_width_rear = 0.405
	s.shift_light_start = 0.80
	s.cam_cockpit = Vector3(0.0, 0.87, 0.06)
	s.cam_tcam = Vector3(0.0, 1.15, 0.45)
	s.tcam_color = Color(0.04, 0.04, 0.05)
	s.cam_bumper = Vector3(0.0, 0.44, -2.45)
	s.cam_chase_back = 6.1
	s.cam_chase_height = 1.8
	s.audio = {
		"primary_harmonics": [[3, 0.7], [6, 1.0], [9, 0.85], [12, 0.72], [18, 0.54], [24, 0.38]],
		"sub_harmonics": [[1.5, 0.3], [3, 0.5]],
		"intake_harmonics": [[6, 0.7], [12, 1.0], [18, 0.85], [24, 0.55], [30, 0.35]],
		"detune_cents": 3.0,
		"formant_low": 200.0,
		"formant_mid": 880.0,
		"formant_high": 2500.0,
		"drive_amount": 3.5,
		"cam_lope": 0.05,
		"whine_gain": 0.26,
		"pop_chance": 0.7,
		"pop_intensity": 0.85,
		"raspy_noise": 0.3,
	}
	return s
