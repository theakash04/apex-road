class_name CarDatabase
extends RefCounted
## All drivable cars. Stage 1 ships the first car; the rest are ported in stage 5.


static func all() -> Array[CarSpec]:
	var list: Array[CarSpec] = []
	list.append(_gt3rs())
	list.append(_ar26())
	list.append(_ar23())
	list.append(_ar10())
	list.append(_ar04())
	list.append(_rc13())
	list.append(_gt_mako())
	list.append(_gt_lynx())
	list.append(_gt_bison())
	return list


## The cars you can drive in the game, both classes (the placeholder road car stays in the database for the physics tests).
static func selectable() -> Array[CarSpec]:
	var list: Array[CarSpec] = []
	list.append_array(selectable_in("open"))
	list.append_array(selectable_in("gt"))
	return list


## The cars of one class: "open" (open-wheel) or "gt".
static func selectable_in(series: String) -> Array[CarSpec]:
	var list: Array[CarSpec] = []
	var ids: Array = ["ar26", "ar23", "ar10", "ar04", "rc13"] if series == "open" else ["gt_mako", "gt_lynx", "gt_bison"]
	for id: String in ids:
		list.append(by_id(id))
	return list


## The class a car belongs to, "open" or "gt".
static func series_of(car_id: String) -> String:
	return by_id(car_id).series


## The car a class starts with.
static func default_in(series: String) -> CarSpec:
	return selectable_in(series)[0]


## The car the game starts with.
static func default_car() -> CarSpec:
	return by_id("ar26")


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


## Apex AR-26: an invented open-wheel car in the style of the 2026 regulations (active aero).
## Real-world anchors (see docs/OPEN_WHEEL_NOTES.md): 1.6 L V6 turbo hybrid (a hybrid unit, as in the real 2026 rules),
## roughly 50/50 combustion/electric (MGU-K 350 kW, no MGU-H), 15,000 rpm, 8-speed seamless
## gearbox, 768 kg minimum with driver, 3.4 m maximum wheelbase, active aero front and rear.
static func _ar26() -> CarSpec:
	var s := CarSpec.new()
	s.id = "ar26"
	s.car_name = "AR-26"
	s.nickname = "VECTOR"
	s.era = "2026 RULES  ·  ACTIVE AERO"
	s.blurb = "Light and agile. Wings open on the straights (X-mode); Shift is an overtake power boost."
	s.rating_speed = 0.94
	s.rating_accel = 0.95
	s.rating_grip = 0.82
	s.rating_braking = 0.84
	s.subtitle = "1.6L V6 TURBO HYBRID • 15,000 RPM • ACTIVE AERO"
	s.short_engine = "1.6L V6 HYBRID"
	s.style = "openwheel"
	s.card_specs = "~1000 HP • 15,000 RPM • 768 KG • Active Aero • 8-speed seamless"
	s.body_color = Color.hex(0x0c1d4aff)     # deep blue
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
	s.cam_tcam = Vector3(0.0, 1.12, 0.12)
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


## Apex AR-23: an invented open-wheel car in the style of the 2022-25 ground-effect era.
## 2022-25 style rules: 1.6 L V6 turbo hybrid limited to 15,000 rpm,
## 798 kg minimum, 8 speeds, drag-reduction flap. Power is quoted anywhere from 900 to 1,080 hp.
## Bigger, heavier and with more downforce than the AR-26, but no active aero.
static func _ar23() -> CarSpec:
	var s := CarSpec.new()
	s.id = "ar23"
	s.car_name = "AR-23"
	s.nickname = "FALCON"
	s.era = "2022-25 RULES  ·  GROUND EFFECT"
	s.blurb = "Heavier with huge downforce: it corners and brakes later. Hold Shift on a straight to open the flap."
	s.rating_speed = 0.88
	s.rating_accel = 0.86
	s.rating_grip = 0.96
	s.rating_braking = 0.94
	s.subtitle = "1.6L V6 TURBO HYBRID • 15,000 RPM • GROUND EFFECT"
	s.short_engine = "1.6L V6 HYBRID"
	s.style = "openwheel"
	s.card_specs = "~1000 HP • 15,000 RPM • 798 KG • Ground Effect • Flap"
	s.body_color = Color.hex(0x13225aff)     # blue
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
	# 720 mm tyres; final drive scaled with the radius so the gearing matches the AR-26's.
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
	s.boost_label = "FLAP"
	s.flap = true
	s.x_mode_drag = 0.30
	s.x_mode_downforce = 0.2
	s.open_wheel = true
	s.body_style = "gen22"
	s.tyre_model = true
	s.tyre_width_front = 0.305
	s.tyre_width_rear = 0.405
	s.shift_light_start = 0.80
	s.cam_cockpit = Vector3(0.0, 0.87, 0.06)
	s.cam_tcam = Vector3(0.0, 1.14, 0.12)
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


## Apex AR-10: an invented open-wheel car in the style of the 2010-13 naturally aspirated V8 era:
## 2.4 L V8 limited to 18,000 rpm (about 750 hp), 640 kg, seven speeds and a drag-reduction flap, on narrower
## 13-inch-wheel tyres. No turbo and no hybrid: a lighter, smaller, simpler car than the AR-23.
static func _ar10() -> CarSpec:
	var s := CarSpec.new()
	s.id = "ar10"
	s.car_name = "AR-10"
	s.nickname = "HORNET"
	s.era = "2010-13 RULES  ·  V8 + FLAP"
	s.blurb = "Light and loud: a screaming 18,000 rpm V8 with no turbo. Less grip than the new cars, so it slides more. Hold Shift on a straight to open the flap."
	s.rating_speed = 0.8
	s.rating_accel = 0.8
	s.rating_grip = 0.68
	s.rating_braking = 0.7
	s.subtitle = "2.4L V8 NATURALLY ASPIRATED • 18,000 RPM • FLAP"
	s.short_engine = "2.4L V8 N/A"
	s.style = "openwheel"
	s.card_specs = "~750 HP • 18,000 RPM • 640 KG • 7-speed • Flap"
	s.body_color = Color.hex(0x0d4a3aff)     # racing green
	s.accent_color = Color.hex(0xc6ef00ff)   # lime
	s.caliper_color = Color.hex(0xf2f2f2ff)  # white
	s.mass = 640.0
	s.drive_type = "RWD"
	s.idle_rpm = 4800.0
	s.redline = 17800.0
	s.max_rpm = 18200.0
	s.limiter_hz = 26.0
	s.flywheel_inertia = 0.065
	s.shift_time = 0.03
	s.peak_torque = 345.0
	s.torque_curve = [
		[4800.0, 0.62], [7500.0, 0.78], [10500.0, 0.9],
		[13500.0, 0.98], [15500.0, 1.0], [17000.0, 0.96], [17800.0, 0.9],
	]
	s.gears = [4.2, 3.5, 3.0, 2.6, 2.28, 2.0, 1.78]
	s.final_drive = 3.55
	s.wheel_radius = 0.33
	s.rim_radius = 0.165
	s.grip_front = 1.86
	s.grip_rear = 1.98
	s.downforce = 1.40
	s.drag_coeff = 0.85
	s.brake_force = 29000.0
	s.wheelbase = 3.2
	s.front_weight = 0.455
	s.track_half = 0.76
	s.boost_mult = 1.0
	s.boost_label = "FLAP"
	s.flap = true
	s.x_mode_drag = 0.28
	s.x_mode_downforce = 0.15
	s.open_wheel = true
	s.body_style = "classic"
	s.tyre_model = true
	s.tyre_width_front = 0.245
	s.tyre_width_rear = 0.325
	s.shift_light_start = 0.82
	s.cam_cockpit = Vector3(0.0, 0.87, 0.06)
	s.cam_tcam = Vector3(0.0, 1.12, 0.12)
	s.tcam_color = Color(0.78, 0.94, 0.0)
	s.cam_bumper = Vector3(0.0, 0.4, -2.3)
	s.cam_chase_back = 5.7
	s.cam_chase_height = 1.7
	s.audio = {
		"primary_harmonics": [[4, 0.75], [8, 1.0], [12, 0.85], [16, 0.7], [24, 0.5], [32, 0.34]],
		"sub_harmonics": [[2, 0.35], [4, 0.5]],
		"intake_harmonics": [[8, 0.7], [16, 1.0], [24, 0.85], [32, 0.55], [40, 0.35]],
		"detune_cents": 4.0,
		"formant_low": 240.0,
		"formant_mid": 1000.0,
		"formant_high": 2900.0,
		"drive_amount": 3.2,
		"cam_lope": 0.1,
		"whine_gain": 0.04,
		"pop_chance": 0.6,
		"pop_intensity": 0.8,
		"raspy_noise": 0.34,
	}
	return s


## Apex AR-04: an invented open-wheel car in the style of the early-2000s naturally aspirated V10 era:
## 3.0 L V10 revving to about 19,000 rpm (about 850-900 hp), 605 kg, seven speeds, no halo and no flap, on
## narrow 13-inch-wheel tyres. The lightest and loudest car, with the least downforce.
static func _ar04() -> CarSpec:
	var s := CarSpec.new()
	s.id = "ar04"
	s.car_name = "AR-04"
	s.nickname = "BANSHEE"
	s.era = "2004 RULES  ·  V10"
	s.blurb = "The screamer: a 19,000 rpm V10 in a 605 kg car. Huge power for its weight but little downforce: brake early and be gentle on the throttle."
	s.rating_speed = 0.84
	s.rating_accel = 0.9
	s.rating_grip = 0.6
	s.rating_braking = 0.62
	s.subtitle = "3.0L V10 NATURALLY ASPIRATED • 19,000 RPM"
	s.short_engine = "3.0L V10 N/A"
	s.style = "openwheel"
	s.card_specs = "~870 HP • 19,000 RPM • 605 KG • 7-speed • No halo"
	s.body_color = Color.hex(0xaab0bcff)     # silver
	s.accent_color = Color.hex(0xff6a13ff)   # orange
	s.caliper_color = Color.hex(0xffd000ff)  # yellow
	s.mass = 605.0
	s.drive_type = "RWD"
	s.idle_rpm = 5000.0
	s.redline = 18500.0
	s.max_rpm = 19000.0
	s.limiter_hz = 28.0
	s.flywheel_inertia = 0.065
	s.shift_time = 0.03
	s.peak_torque = 365.0
	s.torque_curve = [
		[5000.0, 0.6], [8000.0, 0.75], [11000.0, 0.87],
		[14500.0, 0.97], [16500.0, 1.0], [18000.0, 0.96], [18500.0, 0.92],
	]
	s.gears = [4.3, 3.65, 3.1, 2.65, 2.3, 2.0, 1.78]
	s.final_drive = 3.45
	s.wheel_radius = 0.33
	s.rim_radius = 0.165
	s.grip_front = 1.80
	s.grip_rear = 1.92
	s.downforce = 1.25
	s.drag_coeff = 0.66
	s.brake_force = 28000.0
	s.wheelbase = 3.1
	s.front_weight = 0.45
	s.track_half = 0.74
	s.boost_mult = 1.0
	s.boost_label = "BOOST"
	s.open_wheel = true
	s.body_style = "classic"
	s.tyre_model = true
	s.tyre_width_front = 0.27
	s.tyre_width_rear = 0.37
	s.shift_light_start = 0.85
	s.cam_cockpit = Vector3(0.0, 0.87, 0.06)
	s.cam_tcam = Vector3(0.0, 1.12, 0.12)
	s.tcam_color = Color(1.0, 0.5, 0.05)
	s.cam_bumper = Vector3(0.0, 0.4, -2.2)
	s.cam_chase_back = 5.6
	s.cam_chase_height = 1.7
	s.audio = {
		"primary_harmonics": [[5, 0.7], [10, 1.0], [15, 0.85], [20, 0.72], [30, 0.52], [40, 0.36]],
		"sub_harmonics": [[2.5, 0.3], [5, 0.5]],
		"intake_harmonics": [[10, 0.7], [20, 1.0], [30, 0.85], [40, 0.55], [50, 0.35]],
		"detune_cents": 5.0,
		"formant_low": 260.0,
		"formant_mid": 1100.0,
		"formant_high": 3100.0,
		"drive_amount": 3.0,
		"cam_lope": 0.08,
		"whine_gain": 0.02,
		"pop_chance": 0.5,
		"pop_intensity": 0.8,
		"raspy_noise": 0.38,
	}
	return s


## The RC-13: the AR-04's numbers (V10, 605 kg, no halo) in a downloaded 2000s-era open-wheel body (assets/cars/CREDITS.md).
static func _rc13() -> CarSpec:
	var s := _ar04()
	s.id = "rc13"
	s.car_name = "RC-13"
	s.nickname = "CLASSIC"
	s.era = "2000s  ·  V10  ·  REAL BODY"
	s.blurb = "A detailed early-2000s open-wheeler with the AR-04's screaming V10 and little downforce: brake early, be gentle on the throttle."
	s.model_path = "res://assets/cars/racecar_rc13.glb"
	s.model_rear_wheels = ["tires_004"]
	s.body_length = 4.5
	s.paint_materials = []
	s.track_half = 0.84
	s.cam_cockpit = Vector3(0.0, 0.95, 0.2)
	s.cam_tcam = Vector3(0.0, 1.32, 0.5)
	s.cam_bumper = Vector3(0.0, 0.4, -2.2)
	return s


## ---- The GT class: three invented road-going race cars with downloaded 3D bodies (assets/cars/CREDITS.md). ----
## The physics numbers are tuned for this game, in the spirit of production-based race cars: heavier than the open-wheelers,
## far less downforce, taller tyres, a gearbox of six ratios.

static func _gt_common(s: CarSpec) -> void:
	s.series = "gt"
	s.circuit_car = true
	s.style = "gt3"
	s.tyre_model = true
	s.flywheel_inertia = 0.1
	s.shift_time = 0.06
	s.limiter_hz = 18.0
	s.shift_light_start = 0.85
	s.boost_mult = 1.0
	s.cam_chase_back = 6.0
	s.cam_chase_height = 2.1


## Apex AG-3 "Mako": a 4.0 L flat-six that revs to 9,000 rpm, rear-engined, light and sharp. The most grip of the GT cars.
static func _gt_mako() -> CarSpec:
	var s := CarSpec.new()
	_gt_common(s)
	s.id = "gt_mako"
	s.car_name = "AG-3"
	s.nickname = "MAKO"
	s.era = "GT CLASS  ·  RWD"
	s.blurb = "A screaming 9,000 rpm flat-six behind the driver. Light, precise and grippy: the benchmark GT car, but the rear gets loose if you lift mid-corner."
	s.rating_speed = 0.62
	s.rating_accel = 0.6
	s.rating_grip = 0.62
	s.rating_braking = 0.6
	s.subtitle = "4.0L FLAT-6 NATURALLY ASPIRATED • 9,000 RPM • RWD"
	s.short_engine = "4.0L FLAT-6 N/A"
	s.card_specs = "~520 HP • 9,000 RPM • 1,310 KG • 6-speed • RWD"
	s.body_color = Color.hex(0x1c6fd1ff)
	s.accent_color = Color.hex(0x11151cff)
	s.caliper_color = Color.hex(0xfacc15ff)
	s.model_path = "res://assets/cars/coupe_a.glb"
	s.paint_materials = ["White"]
	s.body_length = 4.5
	s.mass = 1310.0
	s.drive_type = "RWD"
	s.idle_rpm = 950.0
	s.redline = 8800.0
	s.max_rpm = 9100.0
	s.peak_torque = 470.0
	s.torque_curve = [
		[1000.0, 0.62], [2500.0, 0.72], [4500.0, 0.85],
		[6250.0, 1.0], [8200.0, 0.96], [9000.0, 0.89],
	]
	s.gears = [3.75, 2.38, 1.72, 1.34, 1.09, 0.91]
	s.final_drive = 4.18
	s.wheel_radius = 0.34
	s.grip_front = 1.5
	s.grip_rear = 1.56
	s.downforce = 0.6
	s.drag_coeff = 0.34
	s.brake_force = 22000.0
	s.wheelbase = 2.87
	s.front_weight = 0.42
	s.track_half = 0.83
	s.brake_bias = 0.6
	s.aero_front_share = 0.34
	s.tyre_width_front = 0.28
	s.tyre_width_rear = 0.32
	s.cam_cockpit = Vector3(-0.36, 1.0, 0.1)
	s.cam_hood = Vector3(0, 1.1, -0.6)
	s.cam_bumper = Vector3(0, 0.5, -2.3)
	s.cam_tcam = Vector3(0, 1.45, 0.3)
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


## Apex AG-2 "Lynx": a 3.0 L twin-turbo V6 with all-wheel drive. Huge mid-range torque and traction out of corners.
static func _gt_lynx() -> CarSpec:
	var s := CarSpec.new()
	_gt_common(s)
	s.id = "gt_lynx"
	s.car_name = "AG-2"
	s.nickname = "LYNX"
	s.era = "GT CLASS  ·  AWD"
	s.blurb = "Twin-turbo V6 with all-wheel drive. Enormous mid-range punch and traction out of slow corners, but it is heavy and understeers on the way in."
	s.rating_speed = 0.66
	s.rating_accel = 0.72
	s.rating_grip = 0.58
	s.rating_braking = 0.55
	s.subtitle = "3.0L V6 TWIN-TURBO • 7,800 RPM • AWD"
	s.short_engine = "3.0L V6 TWIN-TURBO"
	s.card_specs = "~600 HP • 7,800 RPM • 1,420 KG • 6-speed • AWD"
	s.body_color = Color.hex(0xe5601aff)
	s.accent_color = Color.hex(0x15171cff)
	s.caliper_color = Color.hex(0xf2f2f2ff)
	s.model_path = "res://assets/cars/coupe_c.glb"
	s.paint_materials = ["Orange", "DarkOrange"]
	s.body_length = 4.5
	s.mass = 1420.0
	s.drive_type = "AWD"
	s.idle_rpm = 1000.0
	s.redline = 7600.0
	s.max_rpm = 7900.0
	s.peak_torque = 640.0
	s.torque_curve = [
		[1500.0, 0.5], [2500.0, 0.85], [3500.0, 1.0],
		[5500.0, 0.98], [7000.0, 0.86], [7800.0, 0.76],
	]
	s.turbo = {
		"max_psi": 22.0,
		"spool_rate": 4.5,
		"boost_torque_mult": 0.3,
		"whistle_freq_min": 1800.0,
		"whistle_freq_max": 7200.0,
		"whistle_gain": 0.15,
		"bov_type": "hiss",
	}
	s.gears = [3.6, 2.3, 1.65, 1.28, 1.02, 0.82]
	s.final_drive = 3.9
	s.wheel_radius = 0.34
	s.grip_front = 1.4
	s.grip_rear = 1.4
	s.downforce = 0.5
	s.drag_coeff = 0.33
	s.brake_force = 20500.0
	s.wheelbase = 2.77
	s.front_weight = 0.5
	s.track_half = 0.8
	s.brake_bias = 0.64
	s.aero_front_share = 0.4
	s.tyre_width_front = 0.3
	s.tyre_width_rear = 0.3
	s.cam_cockpit = Vector3(-0.36, 0.98, 0.1)
	s.cam_hood = Vector3(0, 1.08, -0.6)
	s.cam_bumper = Vector3(0, 0.5, -2.3)
	s.cam_tcam = Vector3(0, 1.4, 0.3)
	s.audio = {
		"primary_harmonics": [[3, 0.6], [6, 1.0], [9, 0.55], [12, 0.6], [18, 0.4], [24, 0.22]],
		"sub_harmonics": [[1.5, 0.4], [3, 0.8], [6, 0.5]],
		"intake_harmonics": [[6, 0.8], [12, 1.0], [18, 0.7], [24, 0.4]],
		"detune_cents": 5.0,
		"formant_low": 150.0,
		"formant_mid": 600.0,
		"formant_high": 2100.0,
		"drive_amount": 3.0,
		"cam_lope": 0.06,
		"whine_gain": 0.1,
		"pop_chance": 0.85,
		"pop_intensity": 0.9,
		"raspy_noise": 0.3,
	}
	return s


## Apex AG-5 "Bison": a front-engined 6.2 L V8 muscle car. Torque everywhere, a long nose and the least grip and downforce.
static func _gt_bison() -> CarSpec:
	var s := CarSpec.new()
	_gt_common(s)
	s.id = "gt_bison"
	s.car_name = "AG-5"
	s.nickname = "BISON"
	s.era = "GT CLASS  ·  RWD"
	s.blurb = "A big front-engined V8 with torque everywhere and very little downforce. Heavy, loud and happy to slide: brake early, steer gently, and smoke the tyres out of the corners."
	s.rating_speed = 0.7
	s.rating_accel = 0.64
	s.rating_grip = 0.46
	s.rating_braking = 0.46
	s.subtitle = "6.2L V8 NATURALLY ASPIRATED • 6,800 RPM • RWD"
	s.short_engine = "6.2L V8 N/A"
	s.card_specs = "~600 HP • 6,800 RPM • 1,560 KG • 6-speed • RWD"
	s.body_color = Color.hex(0xf2c200ff)
	s.accent_color = Color.hex(0x111111ff)
	s.caliper_color = Color.hex(0xd8231eff)
	s.model_path = "res://assets/cars/muscle_b.glb"
	s.paint_materials = []
	s.body_length = 4.7
	s.mass = 1560.0
	s.drive_type = "RWD"
	s.idle_rpm = 900.0
	s.redline = 6600.0
	s.max_rpm = 6900.0
	s.flywheel_inertia = 0.14
	s.peak_torque = 660.0
	s.torque_curve = [
		[1000.0, 0.7], [2000.0, 0.86], [3500.0, 1.0],
		[5000.0, 0.97], [6200.0, 0.88], [6800.0, 0.8],
	]
	s.gears = [3.2, 2.1, 1.5, 1.18, 0.95, 0.78]
	s.final_drive = 3.9
	s.wheel_radius = 0.34
	s.grip_front = 1.24
	s.grip_rear = 1.32
	s.downforce = 0.2
	s.drag_coeff = 0.4
	s.brake_force = 19000.0
	s.wheelbase = 2.78
	s.front_weight = 0.54
	s.track_half = 0.82
	s.brake_bias = 0.66
	s.aero_front_share = 0.45
	s.tyre_width_front = 0.28
	s.tyre_width_rear = 0.32
	s.cam_cockpit = Vector3(-0.36, 1.0, 0.2)
	s.cam_hood = Vector3(0, 1.1, -0.3)
	s.cam_bumper = Vector3(0, 0.5, -2.4)
	s.cam_tcam = Vector3(0, 1.4, 0.4)
	s.audio = {
		"primary_harmonics": [[4, 0.7], [8, 1.0], [12, 0.7], [16, 0.5], [20, 0.3]],
		"sub_harmonics": [[2, 0.5], [4, 0.9], [6, 0.4]],
		"intake_harmonics": [[8, 0.6], [16, 0.9], [24, 0.5]],
		"detune_cents": 7.0,
		"formant_low": 105.0,
		"formant_mid": 420.0,
		"formant_high": 1500.0,
		"drive_amount": 3.6,
		"cam_lope": 0.22,
		"whine_gain": 0.0,
		"pop_chance": 0.85,
		"pop_intensity": 1.0,
		"raspy_noise": 0.42,
	}
	return s
