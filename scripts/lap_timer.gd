class_name LapTimer
extends RefCounted
## Times laps of a closed circuit from the car's arc-length position `s`.
## Lap 1 starts the first time the car crosses the start line (a standing start
## from the grid is not timed). A lap only counts if the car has driven most of
## the circuit since the previous crossing, so reversing back over the line or
## cutting across the infield never produces a time.

signal lap_completed(time: float, is_best: bool)

const MIN_PROGRESS := 0.9        # fraction of the lap that must be driven
const MAX_CROSSING_JUMP := 100.0 # a bigger one-step jump is a teleport (reset), not a crossing

var running: bool = false
var lap: int = 0
var lap_time: float = 0.0
var last: float = -1.0
var best: float = -1.0
var _prev_d: float = 0.0
var _have_prev: bool = false
var _progress: float = 0.0


func reset() -> void:
	running = false
	lap = 0
	lap_time = 0.0
	_have_prev = false
	_progress = 0.0


func update(dt: float, s: float, start_s: float, length: float) -> void:
	var d := wrapf(s - start_s, -length * 0.5, length * 0.5)
	if running:
		lap_time += dt
	if _have_prev:
		var step := wrapf(d - _prev_d, -length * 0.5, length * 0.5)
		if absf(step) < MAX_CROSSING_JUMP:
			_progress += step
			if _prev_d < 0.0 and d >= 0.0:
				_cross(length)
		else:
			_progress = 0.0
	_prev_d = d
	_have_prev = true


func _cross(length: float) -> void:
	if running:
		if _progress < MIN_PROGRESS * length:
			return  # not a full lap: keep timing
		last = lap_time
		var is_best := best < 0.0 or last < best
		if is_best:
			best = last
		lap_completed.emit(last, is_best)
	running = true
	lap += 1
	lap_time = 0.0
	_progress = 0.0


static func fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var ms := int(round(t * 1000.0))
	return "%d:%02d.%03d" % [floori(ms / 60000.0), floori(ms / 1000.0) % 60, ms % 1000]
