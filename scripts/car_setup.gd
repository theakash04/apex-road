class_name CarSetup
extends RefCounted
## The driver's car setup: what the garage's CAR SETUP screen changes. It is applied to a copy of the
## car's CarSpec, so the database cars stay untouched.
##
##   front / rear wing  -4..+4 steps. More wing = more downforce and more drag. The balance moves with the
##                      difference: more front wing than rear gives the front more grip (sharper turn-in,
##                      a loose rear), more rear wing the opposite (a stable but pushing car).
##   brake bias         front share of the braking, 52 .. 72 %. Too far forward locks the front wheels,
##                      too far back locks the rears.
##   gearing            -3..+3 steps of 2.5 % on the final drive. Short gears accelerate harder and run out of
##                      speed sooner; long gears the other way.
##
## The numbers are tuned for this game's physics, not copied from a real car.

const WING_MIN := -4
const WING_MAX := 4
const BIAS_MIN := 52
const BIAS_MAX := 72
const GEAR_MIN := -3
const GEAR_MAX := 3
const DOWNFORCE_PER_STEP := 0.04     # of the car's base downforce, per wing step (average of front and rear)
const DRAG_PER_STEP := 0.03
const BALANCE_PER_STEP := 0.022      # shift of the front aero share per (front - rear) wing step
const GEARING_PER_STEP := 0.025

var front_wing: int = 0
var rear_wing: int = 0
var brake_bias: int = 65             # percent to the front; set from the car by `for_car`
var gearing: int = 0


## Defaults for a car: brake bias as the car was built.
static func for_car(spec: CarSpec) -> CarSetup:
	var s := CarSetup.new()
	s.brake_bias = int(round(spec.brake_bias * 100.0))
	return s


func is_default(spec: CarSpec) -> bool:
	return front_wing == 0 and rear_wing == 0 and gearing == 0 and brake_bias == int(round(spec.brake_bias * 100.0))


func clamp_values() -> void:
	front_wing = clampi(front_wing, WING_MIN, WING_MAX)
	rear_wing = clampi(rear_wing, WING_MIN, WING_MAX)
	brake_bias = clampi(brake_bias, BIAS_MIN, BIAS_MAX)
	gearing = clampi(gearing, GEAR_MIN, GEAR_MAX)


## A copy of `spec` with the setup applied. Cars without wings to adjust (the road car) come back unchanged.
func apply(spec: CarSpec) -> CarSpec:
	clamp_values()
	var out: CarSpec = spec.duplicate()
	if not (spec.open_wheel or spec.circuit_car):
		return out
	var wing := float(front_wing + rear_wing) * 0.5
	out.downforce = spec.downforce * (1.0 + DOWNFORCE_PER_STEP * wing)
	out.drag_coeff = spec.drag_coeff * (1.0 + DRAG_PER_STEP * wing)
	out.aero_front_share = clampf(spec.aero_front_share + BALANCE_PER_STEP * float(front_wing - rear_wing), 0.3, 0.46)
	out.brake_bias = float(brake_bias) / 100.0
	out.final_drive = spec.final_drive * (1.0 + GEARING_PER_STEP * float(gearing))
	return out


## One line for the car card / HUD: what differs from the standard setup.
func summary(spec: CarSpec) -> String:
	if is_default(spec):
		return "STANDARD SETUP"
	return "FW %+d  RW %+d  BIAS %d%%  GEARS %+d" % [front_wing, rear_wing, brake_bias, gearing]
