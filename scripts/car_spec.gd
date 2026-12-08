class_name CarSpec
extends Resource
## Static description of one car: chassis, engine, drivetrain and tyres.
## Values are taken one-to-one from CAR_SPECS in the original car.html.

@export var id: String = ""
@export var car_name: String = ""
@export var subtitle: String = ""
@export var short_engine: String = ""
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

## Empty = naturally aspirated. Otherwise keys: spool_rate, max_psi, boost_torque_mult.
@export var turbo: Dictionary = {}
