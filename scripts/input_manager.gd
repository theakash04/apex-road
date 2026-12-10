class_name InputManager
extends Node
## Keyboard + gamepad input. Actions are registered in code so the project has
## no hand-edited InputMap section.
##
## Keys (same as the web version):
##   W/Up gas   S/Down brake   A/D or Left/Right steer   Space handbrake
##   F neutral-rev   Shift boost   E shift up   Q/Ctrl shift down
##   C camera   M manual/auto   T traction control   B parking brake   R reset
##   H toggle HUD   N mute   F2 graphics quality   F3 FPS counter
##   P / 1 2 3 pit stop (in the pit box)
##   L          pit-lane speed limiter

signal shift_requested(delta: int)

const ACTIONS := {
	"gas": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"neutral_rev": [KEY_F],
	"boost": [KEY_SHIFT],
	"shift_up": [KEY_E],
	"shift_down": [KEY_Q, KEY_CTRL],
	"cycle_cam": [KEY_C],
	"toggle_trans": [KEY_M],
	"cycle_tc": [KEY_T],
	"parking_brake": [KEY_B],
	"reset_car": [KEY_R],
	"toggle_hud": [KEY_H],
	"toggle_sound": [KEY_N],
	"cycle_time": [KEY_Y],
	"change_tyres": [KEY_P],
	"change_car": [KEY_K],
	"start_race": [KEY_ENTER, KEY_KP_ENTER, KEY_G],
	"cycle_quality": [KEY_F2],
	"toggle_fps": [KEY_F3],
	"pit_soft": [KEY_1],
	"pit_medium": [KEY_2],
	"pit_hard": [KEY_3],
	"pit_limiter": [KEY_L],
}


static func register_actions() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for key: int in ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)

	# Gamepad: left stick steer, triggers gas/brake, A handbrake, bumpers shift.
	var pad_axes := {
		"steer_left": [JOY_AXIS_LEFT_X, -1.0],
		"steer_right": [JOY_AXIS_LEFT_X, 1.0],
		"gas": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
		"brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	}
	for action: String in pad_axes:
		var ev := InputEventJoypadMotion.new()
		ev.axis = pad_axes[action][0] as JoyAxis
		ev.axis_value = pad_axes[action][1]
		InputMap.action_add_event(action, ev)
	var pad_buttons := {
		"handbrake": JOY_BUTTON_A,
		"shift_up": JOY_BUTTON_RIGHT_SHOULDER,
		"shift_down": JOY_BUTTON_LEFT_SHOULDER,
		"cycle_cam": JOY_BUTTON_Y,
		"reset_car": JOY_BUTTON_BACK,
		"start_race": JOY_BUTTON_X,
	}
	for action: String in pad_buttons:
		var ev := InputEventJoypadButton.new()
		ev.button_index = pad_buttons[action] as JoyButton
		InputMap.action_add_event(action, ev)


var _filter := KeyFilter.new()


static func _is_analog(v: float) -> bool:
	var a := absf(v)
	return a > 0.02 and a < 0.98


func reset_filter() -> void:
	_filter.reset()


func _ready() -> void:
	register_actions()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("shift_up"):
		shift_requested.emit(1)
	elif event.is_action_pressed("shift_down"):
		shift_requested.emit(-1)


## Current driver inputs in the shape VehiclePhysics.step expects.
## Steering: +1 = left, -1 = right (matches the physics convention).
## Keys are eased through `KeyFilter` so a tap is not an instant full-lock/full-throttle input;
## analogue (gamepad) values that are clearly between 0 and 1 pass straight through.
func sample(dt: float = 1.0 / 120.0, speed_kmh: float = 0.0) -> Dictionary:
	var throttle := Input.get_action_strength("gas")
	var neutral_rev := Input.is_action_pressed("neutral_rev")
	if neutral_rev:
		throttle = maxf(throttle, 0.96)
	var brake := Input.get_action_strength("brake")
	var steer := Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	_filter.update(dt, steer, throttle, brake, speed_kmh)
	if _is_analog(steer):
		_filter.steer = steer
		_filter.steer_raw = steer
	if _is_analog(throttle):
		_filter.throttle = throttle
	if _is_analog(brake):
		_filter.brake = brake
	return {
		"throttle": _filter.throttle,
		"brake": _filter.brake,
		"steer": _filter.steer,
		"handbrake": 1.0 if Input.is_action_pressed("handbrake") else 0.0,
		"neutral_rev": neutral_rev,
		"boost": Input.is_action_pressed("boost"),
	}
