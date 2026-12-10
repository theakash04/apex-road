class_name KeyFilter
extends RefCounted
## Turns on/off key presses into smooth pedal and steering inputs, like an analogue controller.
##
## A key is either fully down or up, so without this a tap at 250 km/h is an instant full-lock
## input and the car snaps around. Steering builds up while the key is held (and a little faster
## at low speed), returns to centre quickly on release and reverses even faster so quick
## corrections still work. The throttle and brake also ease in and out.

const STEER_RISE := 3.4      # per second at low speed, while held (~0.3 s to full lock)
const STEER_RISE_FAST := 1.6 # per second at 320 km/h (~0.6 s to full lock)
const STEER_FALL := 6.0      # per second, back to centre on release (eased out)
const STEER_REVERSE := 8.5   # per second, when the opposite key is pressed
const THROTTLE_RISE := 6.5
const THROTTLE_FALL := 12.0
const BRAKE_RISE := 9.0
const BRAKE_FALL := 14.0
## How much of the S-curve (slow start, quick middle, slow end) is mixed into the steering, so a tap
## is a small correction and full lock has to be built up.
const STEER_EASE := 0.65

## The raw ramp (-1..1); `steer` is the eased value that is sent to the car.
var steer_raw: float = 0.0
var steer: float = 0.0
var throttle: float = 0.0
var brake: float = 0.0


func reset() -> void:
	steer = 0.0
	steer_raw = 0.0
	throttle = 0.0
	brake = 0.0


## `target` values are what the keys ask for (-1..1 steer, 0..1 pedals).
## `speed_kmh` makes the steering a little slower to build at speed.
func update(dt: float, target_steer: float, target_throttle: float, target_brake: float, speed_kmh: float) -> void:
	var speed_t := clampf(speed_kmh / 320.0, 0.0, 1.0)
	var rise := lerpf(STEER_RISE, STEER_RISE_FAST, speed_t)
	var fall := lerpf(STEER_FALL, STEER_FALL * 0.8, speed_t)
	if absf(target_steer) < 0.01:
		steer_raw = move_toward(steer_raw, 0.0, fall * dt)
	elif signf(target_steer) != signf(steer_raw) and absf(steer_raw) > 0.01:
		steer_raw = move_toward(steer_raw, target_steer, STEER_REVERSE * dt)
	else:
		steer_raw = move_toward(steer_raw, target_steer, rise * dt)
	var t := absf(steer_raw)
	steer = signf(steer_raw) * lerpf(t, t * t * (3.0 - 2.0 * t), STEER_EASE)
	throttle = move_toward(throttle, target_throttle, (THROTTLE_RISE if target_throttle > throttle else THROTTLE_FALL) * dt)
	brake = move_toward(brake, target_brake, (BRAKE_RISE if target_brake > brake else BRAKE_FALL) * dt)
