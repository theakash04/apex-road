class_name TyreModel
extends RefCounted
## Four-corner tyre model for the open-wheel cars: compound, temperature and wear.
##
## What it reproduces from real open-wheel racing slicks (see docs/OPEN_WHEEL_NOTES.md):
##   * Grip depends on temperature and the working window is narrow. Too cold and the rubber
##     cannot conform to the road (and slides, which makes it wear faster); too hot and it
##     loses strength and degrades.
##   * Tyres heat up from the work they do: cornering load, braking and traction, wheelspin and
##     lock-ups. The outside tyres of a corner work hardest. They cool with airflow, so they
##     cool faster at speed.
##   * Wear is physical rubber loss. It lowers grip gently at first, then drops off steeply near
##     the end of the tyre's life (the "cliff"). Overheating accelerates it.
##   * Soft = most grip, least life; Hard = least grip, most life; Medium sits between. Real
##     races bring three dry compounds, marked with a red / yellow / white sidewall.
##   * Locking a front wheel flat-spots it, which costs front grip.
##
## Corner order everywhere: 0 front-left, 1 front-right, 2 rear-left, 3 rear-right.
## The physics calls `grip_front()` / `grip_rear()` to scale the spec's grip and feeds the
## loads back in with `update()` once per step.

const NAMES: Array[String] = ["SOFT", "MEDIUM", "HARD"]
const LETTERS: Array[String] = ["S", "M", "H"]
## Sidewall colours: red, yellow, white.
const COLORS: Array[Color] = [Color(0.93, 0.12, 0.12), Color(1.0, 0.82, 0.08), Color(0.93, 0.93, 0.93)]

## grip: grip scale. t_opt / window: best temperature and its width (deg C).
## wear: relative wear rate (1 = medium).
const COMPOUNDS: Array[Dictionary] = [
	{"grip": 1.05, "t_opt": 98.0, "window": 18.0, "wear": 1.7},
	{"grip": 1.00, "t_opt": 102.0, "window": 22.0, "wear": 1.0},
	{"grip": 0.955, "t_opt": 108.0, "window": 26.0, "wear": 0.6},
]

const START_TEMP := 85.0        # just off the tyre blankets
const WEAR_BASE := 0.0027       # wear per second at a medium's average load: a medium is spent in about 4.5 laps of 80 s
const HEAT_LAT := 10.0
const HEAT_LONG := 3.2
const HEAT_SPIN := 12.0
const HEAT_LOCK := 14.0

var compound: int = 1
var ambient: float = 36.0       # track temperature (deg C)
var temp: Array[float] = [START_TEMP, START_TEMP, START_TEMP, START_TEMP]
var wear_enabled: bool = true   # free practice can switch wear off
var wear: Array[float] = [0.0, 0.0, 0.0, 0.0]   # 0 new .. 1 finished
var flat_spot: float = 0.0      # 0..1, from front lock-ups


func fit(p_compound: int) -> void:
	compound = clampi(p_compound, 0, COMPOUNDS.size() - 1)
	for i in 4:
		temp[i] = START_TEMP
		wear[i] = 0.0
	flat_spot = 0.0


func compound_name() -> String:
	return NAMES[compound]


func compound_letter() -> String:
	return LETTERS[compound]


func compound_color() -> Color:
	return COLORS[compound]


## Grip multiplier for one corner (1.0 = the spec's grip).
func corner_grip(i: int) -> float:
	var c: Dictionary = COMPOUNDS[compound]
	var d: float = (temp[i] - float(c.t_opt)) / float(c.window)
	var k := 0.10 if d < 0.0 else 0.13    # overheating hurts a little more than being cold
	var g_temp := 1.0 - k * minf(d * d, 3.0)
	var w: float = wear[i]
	var cliff := smoothstep(0.6, 1.0, w) * 0.28
	var g_wear := 1.0 - 0.2 * w - cliff
	return float(c.grip) * maxf(g_temp * g_wear, 0.58)


func grip_front() -> float:
	return (corner_grip(0) + corner_grip(1)) * 0.5 * (1.0 - 0.07 * flat_spot)


func grip_rear() -> float:
	return (corner_grip(2) + corner_grip(3)) * 0.5


## Grip left as a percentage of a fresh tyre at its best temperature (HUD).
func grip_percent() -> float:
	var g := 0.0
	for i in 4:
		g += corner_grip(i)
	return clampf(g / 4.0 / float(COMPOUNDS[compound].grip) * 100.0, 0.0, 100.0)


## Average tyre temperature, per corner, for the HUD.
func temp_at(i: int) -> float:
	return temp[i]


## 0 = far too cold, 0.5 = in the window, 1 = far too hot (HUD colouring).
func temp_state(i: int) -> float:
	var c: Dictionary = COMPOUNDS[compound]
	var d: float = (temp[i] - float(c.t_opt)) / float(c.window)
	return clampf(0.5 + d * 0.25, 0.0, 1.0)


func wear_at(i: int) -> float:
	return wear[i]


func in_window() -> bool:
	for i in 4:
		if absf(temp[i] - float(COMPOUNDS[compound].t_opt)) > float(COMPOUNDS[compound].window) * 0.6:
			return false
	return true


## Advance the tyres by `dt`.
## u_*: how hard each axle's tyres are working, as a fraction of their grip (0..1.2).
## g_lat: felt lateral acceleration in g (positive in a left-hand corner), used to share load
## between the left and right tyres. `spin` is rear wheelspin, `lock` the front lock-up (0..1).
func update(dt: float, speed: float, g_lat: float, u_lat_f: float, u_lat_r: float,
		u_long_f: float, u_long_r: float, spin: float, lock: float) -> void:
	var c: Dictionary = COMPOUNDS[compound]
	var t_opt: float = c.t_opt
	# `g_lat` is the g you feel: positive in a LEFT-hand corner (it pushes you to the right). The
	# outside tyres carry more, so in a left-hander the right tyres share more of the load.
	var left_share := clampf(0.5 - 0.12 * g_lat, 0.2, 0.8)
	var share: Array[float] = [left_share, 1.0 - left_share, left_share, 1.0 - left_share]
	var v := absf(speed)

	for i in 4:
		var front := i < 2
		var s := clampf(share[i] * 2.0, 0.3, 1.7)
		var ul := (u_lat_f if front else u_lat_r) * s
		var ulong := (u_long_f if front else u_long_r)
		var heat := HEAT_LAT * ul * ul + HEAT_LONG * ulong * ulong * (0.7 + 0.3 * s)
		heat += 0.011 * v
		if front:
			heat += HEAT_LOCK * lock
		else:
			heat += HEAT_SPIN * spin
		var cool := (temp[i] - ambient) * (0.011 + 0.00045 * v)
		temp[i] = clampf(temp[i] + (heat - cool) * dt, ambient, 190.0)

		# Wear: more with load and slip, much more when overheated, extra when cold and sliding.
		var work := 0.35 + 1.2 * ul * ul + 1.0 * ulong * ulong + 1.5 * (spin if not front else 0.0) + 2.0 * (lock if front else 0.0)
		var hot := 1.0 + maxf(0.0, (temp[i] - (t_opt + 15.0)) / 35.0)
		var grain := 1.0
		if temp[i] < t_opt - 25.0 and (ul > 0.6 or ulong > 0.6):
			grain = 1.4
		if wear_enabled:
			wear[i] = minf(1.0, wear[i] + dt * WEAR_BASE * float(c.wear) * work * hot * grain)

	flat_spot = clampf(flat_spot + lock * dt * 0.12, 0.0, 1.0)
