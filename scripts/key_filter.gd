class_name KeyFilter
extends RefCounted
## Turns on/off key presses into smooth pedal and steering inputs, like an analogue controller.
##
## A key is either fully down or up, so without this a tap at 250 km/h is an instant full-lock
## input and the car snaps around. Steering builds up while the key is held (and a little faster
## at low speed), returns to centre quickly on release and reverses even faster so quick
## corrections still work. The throttle and brake also ease in and out.

const STEER_RISE := 4.0      # per second, while held (about 0.25 s to full lock)
const STEER_FALL := 6.5      # per second, back to centre on release
const STEER_REVERSE := 9.0   # per second, when the opposite key is pressed
const THROTTLE_RISE := 4.5
const THROTTLE_FALL := 9.0
const BRAKE_RISE := 5.0
const BRAKE_FALL := 10.0

var steer: float = 0.0
var throttle: float = 0.0
var brake: float = 0.0


func reset() -> void:
	steer = 0.0
	throttle = 0.0
	brake = 0.0


## `target` values are what the keys ask for (-1..1 steer, 0..1 pedals).
## `speed_kmh` makes the steering a little slower to build at speed.
func update(dt: float, target_steer: float, target_throttle: float, target_brake: float, speed_kmh: float) -> void:
	var speed_scale := lerpf(1.25, 0.8, clampf(speed_kmh / 300.0, 0.0, 1.0))
	if absf(target_steer) < 0.01:
		steer = move_toward(steer, 0.0, STEER_FALL * dt)
	elif signf(target_steer) != signf(steer) and absf(steer) > 0.01:
		steer = move_toward(steer, target_steer, STEER_REVERSE * dt)
	else:
		steer = move_toward(steer, target_steer, STEER_RISE * speed_scale * dt)
	throttle = move_toward(throttle, target_throttle, (THROTTLE_RISE if target_throttle > throttle else THROTTLE_FALL) * dt)
	brake = move_toward(brake, target_brake, (BRAKE_RISE if target_brake > brake else BRAKE_FALL) * dt)
