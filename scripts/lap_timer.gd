class_name LapTimer
extends RefCounted
## Times laps of a closed circuit from the car's arc-length position `s`.
## Lap 1 starts the first time the car crosses the start line (a standing start
## from the grid is not timed). A lap only counts if the car has driven most of
## the circuit since the previous crossing, so reversing back over the line or
## cutting across the infield never produces a time.

signal lap_completed(time: float, is_best: bool)
signal sector_completed(sector: int, time: float, color: int)   ## color: SectorColor

const MIN_PROGRESS := 0.9        # fraction of the lap that must be driven
const MAX_CROSSING_JUMP := 100.0 # a bigger one-step jump is a teleport (reset), not a crossing

var running: bool = false
var lap: int = 0
var lap_time: float = 0.0
var last: float = -1.0
var best: float = -1.0
var best_lap_no: int = 0        # which lap set `best`
## False when the lap just finished was deleted (track limits); `last` is still shown.
var last_valid: bool = true
## The current lap no longer counts for the best-lap record.
var lap_invalid: bool = false
## Sector times of the lap in progress, of the last lap and the best of each (-1 = none).
var sectors: Array[float] = [-1.0, -1.0, -1.0]
var last_sectors: Array[float] = [-1.0, -1.0, -1.0]
var best_sectors: Array[float] = [-1.0, -1.0, -1.0]
var sector_colors: Array[int] = [0, 0, 0]
## Time gap to the best lap at this point of the lap (seconds, + = slower), valid when `has_delta`.
var delta: float = 0.0
var has_delta: bool = false
var _prev_d: float = 0.0
var _have_prev: bool = false
var _progress: float = 0.0
var _sector_start: float = 0.0
var _sector_idx: int = 0
var _cur_profile: PackedFloat32Array = PackedFloat32Array()
var _best_profile: PackedFloat32Array = PackedFloat32Array()
var _lap_length: float = 0.0

enum SectorColor { NONE, SLOWER, BEST }   ## yellow = slower than your best, purple = a new best

const SECTORS := 3
const BINS := 256


func reset() -> void:
	running = false
	lap = 0
	lap_time = 0.0
	_have_prev = false
	_progress = 0.0
	_begin_lap_data()
	has_delta = false
	delta = 0.0


## Forget the records too (a new session).
func reset_records() -> void:
	reset()
	last = -1.0
	best = -1.0
	best_lap_no = 0
	last_valid = true
	last_sectors = [-1.0, -1.0, -1.0]
	best_sectors = [-1.0, -1.0, -1.0]
	sector_colors = [0, 0, 0]
	_best_profile = PackedFloat32Array()


## Delete the lap in progress (the driver went beyond the track limits).
func invalidate() -> void:
	lap_invalid = true


func _begin_lap_data() -> void:
	lap_invalid = false
	sectors = [-1.0, -1.0, -1.0]
	_sector_start = 0.0
	_sector_idx = 0
	_cur_profile.resize(BINS)
	_cur_profile.fill(-1.0)


func update(dt: float, s: float, start_s: float, length: float) -> void:
	var d := wrapf(s - start_s, -length * 0.5, length * 0.5)
	if running:
		lap_time += dt
	_lap_length = length
	if _have_prev:
		var step := wrapf(d - _prev_d, -length * 0.5, length * 0.5)
		if absf(step) < MAX_CROSSING_JUMP:
			_progress += step
			if _prev_d < 0.0 and d >= 0.0:
				_cross(length)
			elif running:
				_track_lap(length)
		else:
			_progress = 0.0
	_prev_d = d
	_have_prev = true


## Per-step bookkeeping inside a lap: sector splits and the delta to the best lap.
func _track_lap(length: float) -> void:
	var frac := clampf(_progress / length, 0.0, 0.9999)
	var bin := int(frac * BINS)
	if _cur_profile.size() == BINS and _cur_profile[bin] < 0.0:
		_cur_profile[bin] = lap_time
	if _best_profile.size() == BINS and _best_profile[bin] >= 0.0:
		delta = lap_time - _best_profile[bin]
		has_delta = true
	var sec := mini(int(frac * SECTORS), SECTORS - 1)
	if sec > _sector_idx:
		_finish_sector(_sector_idx, lap_time)
		_sector_idx = sec


func _finish_sector(idx: int, at: float) -> void:
	var t := at - _sector_start
	_sector_start = at
	sectors[idx] = t
	var col := SectorColor.SLOWER
	if not lap_invalid and (best_sectors[idx] < 0.0 or t < best_sectors[idx]):
		best_sectors[idx] = t
		col = SectorColor.BEST
	sector_colors[idx] = col
	sector_completed.emit(idx, t, col)


func _cross(length: float) -> void:
	if running:
		if _progress < MIN_PROGRESS * length:
			return  # not a full lap: keep timing
		_finish_sector(SECTORS - 1, lap_time)
		last = lap_time
		last_valid = not lap_invalid
		last_sectors = sectors.duplicate()
		var is_best := last_valid and (best < 0.0 or last < best)
		if is_best:
			best = last
			best_lap_no = lap
			_best_profile = _cur_profile.duplicate()
		lap_completed.emit(last, is_best)
	running = true
	lap += 1
	lap_time = 0.0
	_progress = 0.0
	has_delta = false
	delta = 0.0
	_begin_lap_data()


## The best lap you could string together from your best sectors (-1 until all three are set).
func ideal_lap() -> float:
	if best_sectors[0] < 0.0 or best_sectors[1] < 0.0 or best_sectors[2] < 0.0:
		return -1.0
	return best_sectors[0] + best_sectors[1] + best_sectors[2]


static func fmt(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var ms := int(round(t * 1000.0))
	return "%d:%02d.%03d" % [floori(ms / 60000.0), floori(ms / 1000.0) % 60, ms % 1000]
