class_name CarSpec
extends Resource
## Static description of one car: chassis, engine, drivetrain and tyres.
## Values are taken one-to-one from CAR_SPECS in the original car.html.

@export var id: String = ""
@export var car_name: String = ""
@export var subtitle: String = ""
@export var short_engine: String = ""
## Body style tag from the original ("gt3", "lambo", ...). The audio uses it for a few tweaks.
@export var style: String = ""
@export var card_specs: String = ""

@export var body_color: Color = Color.WHITE
@export var accent_color: Color = Color.BLACK
@export var caliper_color: Color = Color.YELLOW

@export var mass: float = 1400.0
@export_enum("RWD", "FWD", "AWD") var drive_type: String = "RWD"

@export var idle_rpm: float = 900.0
@export var redline: float = 7000.0
@export var max_rpm: float = 7300.0
@export var limiter_hz: float = 18.0
@export var flywheel_inertia: float = 0.16
@export var shift_time: float = 0.1
@export var peak_torque: float = 400.0
## Array of [rpm, normalised_torque] pairs, ascending in rpm.
@export var torque_curve: Array = []
@export var gears: Array = []
@export var final_drive: float = 4.0
@export var wheel_radius: float = 0.35

@export var grip_front: float = 1.3
@export var grip_rear: float = 1.3
@export var downforce: float = 0.5
@export var drag_coeff: float = 0.33
@export var brake_force: float = 20000.0

## Empty = naturally aspirated. Otherwise keys: spool_rate, max_psi, boost_torque_mult,
## and for the audio: whistle_freq_min, whistle_freq_max, whistle_gain, bov_type ("hiss" / "flutter").
@export var turbo: Dictionary = {}

## Engine sound profile (`audio` in the original CAR_SPECS). Keys:
##   primary_harmonics / sub_harmonics / intake_harmonics: Array of [harmonic, amplitude]
##   detune_cents, formant_low, formant_mid, formant_high (Hz), drive_amount,
##   cam_lope, whine_gain, pop_chance, pop_intensity, raspy_noise
@export var audio: Dictionary = {}

## --- Chassis geometry (defaults reproduce the original road-car model) ---
@export var wheelbase: float = 2.72
## Static share of weight on the front axle (the original uses 0.48).
@export var front_weight: float = 0.48
@export var track_half: float = 0.84
## Multiplier on drive force while the boost key is held (original: 1.65).
@export var boost_mult: float = 1.65
## Name of the boost key's feature for the HUD ("BOOST", "OVERTAKE").
@export var boost_label: String = "BOOST"
## 2026-style active aero: low-drag "X mode" on straights, high-downforce "Z mode" otherwise.
@export var active_aero: bool = false
@export var x_mode_drag: float = 0.34     # fraction of drag removed in X mode
@export var x_mode_downforce: float = 0.5 # fraction of downforce removed in X mode
## Camera anchors in car space (+Z is backwards, -Z forwards).
@export var cam_cockpit: Vector3 = Vector3(-0.34, 1.07, 0.14)
@export var cam_hood: Vector3 = Vector3(0, 1.15, -0.52)
@export var cam_bumper: Vector3 = Vector3(0, 0.45, -2.28)
@export var cam_tcam: Vector3 = Vector3(0, 1.15, -0.52)
## Roll-hoop camera pod colour (how fans tell the two cars of a team apart).
@export var tcam_color: Color = Color(1.0, 0.85, 0.1)
## Halo camera (on the front of the halo, looking back at the driver) and shoulder camera
## (outboard of the cockpit, looking across at the driver). Car space, -Z forward.
@export var cam_halo: Vector3 = Vector3(0.0, 1.0, -0.66)
@export var cam_shoulder: Vector3 = Vector3(0.78, 1.08, 0.62)
@export var cam_chase_back: float = 5.55
@export var cam_chase_height: float = 2.02
## Engine-speed shift lights light up between these fractions of the redline.
@export var shift_light_start: float = 0.82
## Open-wheeler: the model builder draws open wheels and the HUD shows a LED bar.
@export var open_wheel: bool = false
## Which class the car belongs to: "open" (open-wheel) or "gt" (road-going race cars). The first screen chooses one.
@export var series: String = "open"
## A car that races on the circuits (walls, pit lane, tyre rules) but is not an open-wheeler: the GT cars.
@export var circuit_car: bool = false
## A downloaded 3D model (a .glb under assets/cars) used instead of the built-in body; see ImportedCarBuilder.
@export var model_path: String = ""
## Length (m) the model is scaled to, and the names of the model's materials that take the body colour.
@export var body_length: float = 4.5
@export var paint_materials: Array = []
## Wheel meshes of a model whose names do not say front or rear: the names listed here are the rear wheels.
@export var model_rear_wheels: Array = []
## Share of the downforce that loads the front axle (the rest loads the rear). Wing settings move it.
@export var aero_front_share: float = 0.38
## Share of the braking force that goes to the front axle (brake bias).
@export var brake_bias: float = 0.65
## Wheel rim radius (m): 0.2286 = the modern 18-inch wheels; older cars ran 13-inch wheels (0.165) with taller tyres.
@export var rim_radius: float = 0.2286
## Four-corner tyre model (compound, temperature, wear, lock-ups). Off for the road car.
@export var tyre_model: bool = false
## Tyre width (m) at the front and rear, for the model.
@export var tyre_width_front: float = 0.30
@export var tyre_width_rear: float = 0.30
## Bodywork the open-wheel builder draws: "gen26" (AR-26) or "gen22" (ground-effect-era cars such as the AR-23).
@export var body_style: String = "gen26"
## Drag-reduction flap: a rear-wing flap the driver opens (hold the boost key) on a straight for less drag.
@export var flap: bool = false

## --- Garage card (setup screen) ---
## A short name and description, and 0..1 ratings for the stat bars (hand-tuned from the measured
## numbers in docs/OPEN_WHEEL_NOTES.md; they are only a guide for choosing).
@export var nickname: String = ""
## The era of the car, shown on its card ("2026 rules", "naturally aspirated").
@export var era: String = ""
@export var blurb: String = ""
@export var rating_speed: float = 0.5
@export var rating_accel: float = 0.5
@export var rating_grip: float = 0.5
@export var rating_braking: float = 0.5
