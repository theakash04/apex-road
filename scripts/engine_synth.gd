class_name EngineSynth
extends RefCounted
## Port of `EngineAudioSystem` from car.html: the procedural internal-combustion
## engine sound. Nothing is sampled; the sound is built from the same graph as
## the Web Audio original, sample by sample:
##
##   4 harmonic oscillators (+ a pulse-AM noise "rasp") -> tanh waveshaper ->
##   load low-pass -> 3 formant peaks -> DC high-pass -> cabin low-pass ->
##   compressor -> bass/treble shelves -> master
##
## plus turbo whistle, gear whine, tyre squeal, rumble strip and wind layers, and
## one-shot voices (exhaust pop, shift clunk, blow-off valve, collision, starter).
##
## This class has no audio-device code. `update()` turns vehicle state into
## target parameters (call it every frame) and `render_block()` produces the
## next BLOCK mono samples (call it from the audio thread, see EngineAudio).
## That split lets tests render the engine offline.
##
## Known differences from Web Audio: the waveshaper is not 4x oversampled, and
## the compressor is a plain soft-knee feed-forward one (with the same
## threshold/knee/ratio/attack/release and Chromium's automatic make-up gain).

## Fires when the engine model wants a visible exhaust flame (particles, stage 4).
signal flame(intensity: float)

const BLOCK := 128
const TABLE := 2048
const NOISE_SECONDS := 3.0
const MAX_VOICES := 24
const ENGINE_BUS_GAIN := 0.65

## Mix stage added on top of the original graph. The original runs very hot (its
## output peaks near 2.0, which clips, and idle is as loud as full throttle), but
## its balance between layers is fine, so the stage only does three things:
##   - a trim (PRE_TRIM) on every layer before the compressor, so the compressor
##     is not slammed by an engine already at full scale,
##   - a mild loudness curve (quieter at idle, LOUDNESS_IDLE) on the engine only,
##   - a boost for the one-shot event sounds (EVENT_BOOST),
##   - a tanh soft limiter instead of a hard clip.
## `mix_stage = false` switches all three off and gives the original levels back;
## tests compare the port against the original that way.
const PRE_TRIM := 0.17
const LOUDNESS_IDLE := 0.4        # idle level relative to flat out (0.4 = -8 dB)
const EVENT_BOOST := 2.0          # pops, clunks, collisions: +6 dB, they are quiet beside the engine

const COMP_THRESHOLD_DB := -10.0
const COMP_KNEE_DB := 14.0
const COMP_RATIO := 5.5
const COMP_ATTACK := 0.003
const COMP_RELEASE := 0.14
const COMP_SUB := 32

enum Env { LIN, EXP, HOLD, SET }
enum Src { NOISE, TRIANGLE, SAW, SINE }


## A parameter that glides to its target like Web Audio `setTargetAtTime`.
class Smooth:
	var target: float
	var value: float
	var _k: float

	func _init(tau: float, initial: float, sample_rate: float) -> void:
		target = initial
		value = initial
		_k = 1.0 - exp(-float(BLOCK) / (sample_rate * tau))

	func step() -> float:
		value += (target - value) * _k
		return value


## One short sound (pop, clunk, collision, BOV, starter): a noise or oscillator
## source, optional band-pass (can sweep) and a piecewise gain envelope.
class Voice:
	var src: int = Src.NOISE
	var to_cabin: bool = false      # false: straight into the compressor
	var noise_pos: int = 0
	var phase: float = 0.0
	var freq: float = 100.0
	var freq_mul: float = 1.0       # per-sample factor while sweeping
	var sweep_left: int = 0
	var fm_phase: float = 0.0
	var fm_inc: float = 0.0
	var fm_depth: float = 0.0
	var bq: Biquad = null
	var bp_freq: float = 1000.0
	var bp_q: float = 1.0
	var bp_mul: float = 1.0         # per-sample factor while the band-pass sweeps
	var bp_sweep_left: int = 0
	var gain: float = 0.0
	var segs: Array = []            # each [samples, Env mode, target]
	var seg_i: int = 0
	var seg_left: int = 0
	var step: float = 0.0
	var mul: float = 1.0
	var done: bool = false

	func start() -> void:
		_next_segment()

	func _next_segment() -> void:
		while seg_i < segs.size():
			var sg: Array = segs[seg_i]
			seg_i += 1
			var ns: int = sg[0]
			var mode: int = sg[1]
			var tg: float = sg[2]
			if mode == Env.SET:
				gain = tg
				continue
			if ns <= 0:
				continue
			seg_left = ns
			step = 0.0
			mul = 1.0
			if mode == Env.LIN:
				step = (tg - gain) / float(ns)
			elif mode == Env.EXP:
				mul = pow(maxf(tg, 1.0e-6) / maxf(gain, 1.0e-6), 1.0 / float(ns))
			return
		done = true

	## Add this voice's next `n` samples into `dst`.
	func render(n: int, dst: PackedFloat32Array, noise: PackedFloat32Array, inv_sr: float,
			env_buf: PackedFloat32Array, tmp: PackedFloat32Array, boost: float) -> void:
		# 1. envelope for as many samples as the voice still lives
		var m := 0
		for i in n:
			if done:
				break
			env_buf[i] = gain
			m += 1
			if seg_left > 0:
				gain = gain * mul + step
				seg_left -= 1
				if seg_left == 0:
					_next_segment()
		if m == 0:
			return
		# 2. source
		var nlen := noise.size()
		if src == Src.NOISE:
			for i in m:
				tmp[i] = noise[noise_pos]
				noise_pos += 1
				if noise_pos >= nlen:
					noise_pos = 0
		else:
			for i in m:
				var f := freq
				if sweep_left > 0:
					freq *= freq_mul
					sweep_left -= 1
				if fm_depth != 0.0:
					fm_phase += fm_inc
					f += fm_depth * sin(TAU * fm_phase)
				phase += f * inv_sr
				phase -= floorf(phase)
				match src:
					Src.TRIANGLE:
						tmp[i] = 4.0 * absf(phase - 0.5) - 1.0
					Src.SAW:
						tmp[i] = 2.0 * phase - 1.0
					_:
						tmp[i] = sin(TAU * phase)
		# 3. band-pass (swept at block rate)
		if bq != null:
			if bp_sweep_left > 0:
				var k := mini(m, bp_sweep_left)
				bp_freq *= pow(bp_mul, float(k))
				bp_sweep_left -= k
			bq.set_params(Biquad.Type.BANDPASS, bp_freq, bp_q)
			bq.process(tmp, m)
		# 4. gain and mix
		for i in m:
			dst[i] += tmp[i] * env_buf[i] * boost


# ---------------------------------------------------------------- state

var sample_rate: float
var rng := RandomNumberGenerator.new()

var spec: CarSpec
## The exhaust is always the open race exhaust (no street / sport variants).
var cabin_mode: bool = false

var _inv_sr: float
var _mutex := Mutex.new()
var _pending: Array[Voice] = []
var _voices: Array[Voice] = []

# Per-car profile
var _tab_a := PackedFloat32Array()
var _tab_sub := PackedFloat32Array()
var _tab_int := PackedFloat32Array()
var _shape := PackedFloat32Array()
var _detune_ratio: float = 1.0
var _cam_lope: float = 0.09
var _whine_gain: float = 0.08
var _pop_chance: float = 0.7
var _pop_intensity: float = 0.85
var _raspy: float = 0.36
var _turbo: Dictionary = {}

# Smoothed parameters (name: Web Audio time constant)
var p_f_cycle: Smooth
var p_pulse: Smooth
var p_cam_f: Smooth
var p_cam_g: Smooth
var p_g_a: Smooth
var p_g_b: Smooth
var p_g_sub: Smooth
var p_g_intake: Smooth
var p_intake_f: Smooth
var p_g_rasp: Smooth
var p_rasp_f: Smooth
var p_load_f: Smooth
var p_load_q: Smooth
var p_fl_f: Smooth
var p_fm_f: Smooth
var p_fh_f: Smooth
var p_fl_g: Smooth
var p_fm_g: Smooth
var p_fh_g: Smooth
var p_cabin_f: Smooth
var p_turbo_f: Smooth
var p_turbo_band: Smooth
var p_turbo_g: Smooth
var p_whine_f: Smooth
var p_whine_g: Smooth
var p_tire_g: Smooth
var p_tire_f1: Smooth
var p_tire_f2: Smooth
var p_rumble_g: Smooth
var p_rumble_f: Smooth
var p_wind_g: Smooth
var p_wind_f: Smooth
var p_master: Smooth
var p_loudness: Smooth
var master_volume: float = 0.85
var muted: bool = false
## Mix stage on/off (see PRE_TRIM). Off = the original's levels.
var mix_stage: bool = true

# DSP state
var _noise := PackedFloat32Array()
var _ph_main: float = 0.0
var _ph_b: float = 0.0
var _ph_pulse: float = 0.0
var _ph_cam: float = 0.0
var _ph_turbo: float = 0.0
var _ph_whine: float = 0.0
var _pos_rasp: int = 0
var _pos_turbo: int = 0
var _pos_tire: int = 0
var _pos_rumble: int = 0
var _pos_wind: int = 0
var _comp_env: float = 0.0
var _comp_gain: float = 1.0
var _comp_makeup: float = 1.0

var _bq_intake: Biquad
var _bq_rasp: Biquad
var _bq_load: Biquad
var _bq_fl: Biquad
var _bq_fm: Biquad
var _bq_fh: Biquad
var _bq_dc: Biquad
var _bq_cabin: Biquad
var _bq_turbo: Biquad
var _bq_whine: Biquad
var _bq_tire1: Biquad
var _bq_tire2: Biquad
var _bq_rumble: Biquad
var _bq_wind: Biquad
var _bq_bass: Biquad
var _bq_treble: Biquad

# Block scratch buffers
var _out := PackedFloat32Array()
var _eng := PackedFloat32Array()
var _intk := PackedFloat32Array()
var _rasp := PackedFloat32Array()
var _saw := PackedFloat32Array()
var _bus := PackedFloat32Array()
var _aux := PackedFloat32Array()
var _aux2 := PackedFloat32Array()
var _fxc := PackedFloat32Array()   # layers that join before the cabin filter
var _fxp := PackedFloat32Array()   # layers that join after it
var _env_buf := PackedFloat32Array()
var _tmp := PackedFloat32Array()

# update() state (main thread)
var _last_throttle: float = 0.0
var _pop_queue: int = 0
var _pop_timer: float = 0.0
var _bov_cooldown: float = 0.0
var _impact_cooldown: float = 0.0
var _prev_limiter_cut: bool = false


func _init(p_sample_rate: float = 44100.0, p_spec: CarSpec = null, seed_value: int = 12345) -> void:
	sample_rate = p_sample_rate
	_inv_sr = 1.0 / sample_rate
	rng.seed = seed_value

	var sr := sample_rate
	p_f_cycle = Smooth.new(0.014, 8.0, sr)
	p_pulse = Smooth.new(0.016, 24.0, sr)
	p_cam_f = Smooth.new(0.05, 6.5, sr)
	p_cam_g = Smooth.new(0.06, 0.0, sr)
	p_g_a = Smooth.new(0.018, 0.0, sr)
	p_g_b = Smooth.new(0.018, 0.0, sr)
	p_g_sub = Smooth.new(0.02, 0.0, sr)
	p_g_intake = Smooth.new(0.02, 0.0, sr)
	p_intake_f = Smooth.new(0.025, 1100.0, sr)
	p_g_rasp = Smooth.new(0.02, 0.0, sr)
	p_rasp_f = Smooth.new(0.025, 650.0, sr)
	p_load_f = Smooth.new(0.022, 900.0, sr)
	p_load_q = Smooth.new(0.03, 1.6, sr)
	p_fl_f = Smooth.new(0.05, 120.0, sr)
	p_fm_f = Smooth.new(0.05, 480.0, sr)
	p_fh_f = Smooth.new(0.05, 1900.0, sr)
	p_fl_g = Smooth.new(0.06, 6.5, sr)
	p_fm_g = Smooth.new(0.04, 5.0, sr)
	p_fh_g = Smooth.new(0.04, 3.5, sr)
	p_cabin_f = Smooth.new(0.08, 16000.0, sr)
	p_turbo_f = Smooth.new(0.04, 2000.0, sr)
	p_turbo_band = Smooth.new(0.04, 3400.0, sr)
	p_turbo_g = Smooth.new(0.04, 0.0, sr)
	p_whine_f = Smooth.new(0.03, 600.0, sr)
	p_whine_g = Smooth.new(0.04, 0.0, sr)
	p_tire_g = Smooth.new(0.04, 0.0, sr)
	p_tire_f1 = Smooth.new(0.05, 1120.0, sr)
	p_tire_f2 = Smooth.new(0.05, 2380.0, sr)
	p_rumble_g = Smooth.new(0.04, 0.0, sr)
	p_rumble_f = Smooth.new(0.05, 180.0, sr)
	p_wind_g = Smooth.new(0.08, 0.0, sr)
	p_wind_f = Smooth.new(0.08, 420.0, sr)
	p_master = Smooth.new(0.04, master_volume, sr)
	p_loudness = Smooth.new(0.05, LOUDNESS_IDLE, sr)

	for name in ["_bq_intake", "_bq_rasp", "_bq_load", "_bq_fl", "_bq_fm", "_bq_fh", "_bq_dc",
			"_bq_cabin", "_bq_turbo", "_bq_whine", "_bq_tire1", "_bq_tire2", "_bq_rumble",
			"_bq_wind", "_bq_bass", "_bq_treble"]:
		set(name, Biquad.new(sr))

	for buf: String in ["_out", "_eng", "_intk", "_rasp", "_saw", "_bus", "_aux", "_aux2", "_fxc", "_fxp", "_env_buf", "_tmp"]:
		var arr: PackedFloat32Array = get(buf)
		arr.resize(BLOCK)
		set(buf, arr)

	_noise = _make_noise(rng, int(sr * NOISE_SECONDS))
	_pos_rasp = 0
	_pos_turbo = int(_noise.size() * 0.17)
	_pos_tire = int(_noise.size() * 0.38)
	_pos_rumble = int(_noise.size() * 0.55)
	_pos_wind = int(_noise.size() * 0.79)

	# Chromium's compressor adds automatic make-up gain: (1 / gain at full scale) ^ 0.6.
	var full_scale_db := _comp_curve_db(0.0)
	_comp_makeup = pow(pow(10.0, -full_scale_db / 20.0), 0.6)

	if p_spec != null:
		apply_profile(p_spec)
	set_volume(master_volume)


## 3 s of pink-ish noise: the buffer every noise layer of the original loops over.
static func _make_noise(r: RandomNumberGenerator, length: int) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(length)
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	for i in length:
		var white := r.randf() * 2.0 - 1.0
		b0 = 0.997 * b0 + white * 0.029
		b1 = 0.985 * b1 + white * 0.032
		b2 = 0.95 * b2 + white * 0.048
		data[i] = clampf((b0 + b1 + b2 + white * 0.45) * 0.85, -1.0, 1.0)
	return data


## Gain change (dB, zero or negative) the soft-knee compressor applies at an input level in dB.
static func _comp_curve_db(level_db: float) -> float:
	var over := level_db - COMP_THRESHOLD_DB
	if over <= -COMP_KNEE_DB * 0.5:
		return 0.0
	if absf(over) <= COMP_KNEE_DB * 0.5:
		var x := over + COMP_KNEE_DB * 0.5
		return (1.0 / COMP_RATIO - 1.0) * x * x / (2.0 * COMP_KNEE_DB)
	return (1.0 / COMP_RATIO - 1.0) * over  # gain change in dB


# ---------------------------------------------------------------- profile

## Switch to another car's engine (applyCarProfile).
func apply_profile(p_spec: CarSpec) -> void:
	var a: Dictionary = p_spec.audio
	var tab_a := _build_wave(a.get("primary_harmonics", []))
	var tab_sub := _build_wave(a.get("sub_harmonics", []))
	var tab_int := _build_wave(a.get("intake_harmonics", a.get("primary_harmonics", [])))
	var shape := _build_shape(a.get("drive_amount", 25.0))

	_mutex.lock()
	spec = p_spec
	_tab_a = tab_a
	_tab_sub = tab_sub
	_tab_int = tab_int
	_shape = shape
	_detune_ratio = pow(2.0, float(a.get("detune_cents", 12.0)) / 1200.0)
	_cam_lope = a.get("cam_lope", 0.09)
	_whine_gain = a.get("whine_gain", 0.08)
	_pop_chance = a.get("pop_chance", 0.7)
	_pop_intensity = a.get("pop_intensity", 0.85)
	_raspy = a.get("raspy_noise", 0.36)
	_turbo = p_spec.turbo
	p_fl_f.target = a.get("formant_low", 260.0)
	p_fm_f.target = a.get("formant_mid", 950.0)
	p_fh_f.target = a.get("formant_high", 2800.0)
	_mutex.unlock()


## One cycle of the engine's firing waveform, from [harmonic, amplitude] pairs.
## Same recipe as the original's `buildPeriodicWave`, normalised to a peak of 1.
## The extra last entry repeats the first so interpolation never wraps.
static func _build_wave(harmonics: Array) -> PackedFloat32Array:
	var tab := PackedFloat32Array()
	tab.resize(TABLE + 1)
	var peak := 1.0e-9
	for k in TABLE:
		var ph := TAU * float(k) / float(TABLE)
		var v := 0.0
		for h: Array in harmonics:
			var n: int = h[0]
			var amp: float = h[1]
			if n >= 48:
				continue
			var sign := 1.0 if n % 2 == 0 else -1.0
			v += amp * 0.85 * sin(float(n) * ph) + amp * 0.35 * sign * cos(float(n) * ph)
		tab[k] = v
		peak = maxf(peak, absf(v))
	for k in TABLE:
		tab[k] /= peak
	tab[TABLE] = tab[0]
	return tab


## The asymmetric tanh waveshaper curve (`updateDistortionCurve`).
static func _build_shape(amount: float) -> PackedFloat32Array:
	var n := 2048
	var curve := PackedFloat32Array()
	curve.resize(n)
	var offset := tanh(0.12 * amount)
	for i in n:
		var x := -1.0 + 2.0 * float(i) / float(n - 1)
		curve[i] = tanh((x + 0.12) * amount) - offset
	return curve


func set_volume(v: float) -> void:
	master_volume = clampf(v, 0.0, 1.0)
	p_master.target = 0.0 if muted else master_volume


func set_muted(m: bool) -> void:
	muted = m
	set_volume(master_volume)


# ---------------------------------------------------------------- game-side update

## Turn the vehicle state into target parameters and fire the event sounds that
## depend on it (limiter pops, lift-off crackle, blow-off valve). Call once per
## rendered frame with the frame time.
func update(p: VehiclePhysics, dt: float) -> void:
	_impact_cooldown = maxf(0.0, _impact_cooldown - dt)

	var rpm := clampf(p.rpm, 400.0, spec.max_rpm + 300.0)
	var rpm_norm := clampf((rpm - spec.idle_rpm) / (spec.redline - spec.idle_rpm), 0.0, 1.15)
	var throttle := clampf(p.throttle, 0.0, 1.0)
	var load_amt := 0.05
	if not p.limiter_cut:
		load_amt = clampf(throttle * 0.85 + (-0.3 if p.is_shifting else 0.15), 0.05, 1.0)
	var valve := 1.0

	var f_cycle := clampf(rpm / 120.0, 4.5, 135.0)
	var f_crank := f_cycle * 2.0
	p_f_cycle.target = f_cycle
	p_pulse.target = clampf(f_crank * 1.5, 12.0, 420.0)

	var idle_factor := clampf(1.0 - (rpm - spec.idle_rpm) / 1400.0, 0.0, 1.0)
	p_cam_f.target = clampf(f_cycle * 0.85, 4.5, 14.0)
	p_cam_g.target = _cam_lope * idle_factor

	var cut_mul := 0.18 if (p.limiter_cut or p.is_shifting) else 1.0
	var base_presence := (0.52 + 0.56 * load_amt + 0.38 * rpm_norm) * cut_mul
	p_g_a.target = 0.56 * base_presence
	p_g_b.target = 0.46 * base_presence
	p_g_sub.target = (0.52 + 0.44 * load_amt) * (1.0 - 0.25 * rpm_norm) * cut_mul

	var intake_bloom := pow(rpm_norm, 1.45) * (0.25 + 0.85 * throttle) * cut_mul
	p_g_intake.target = 0.55 * intake_bloom
	p_intake_f.target = clampf(550.0 + rpm_norm * 2400.0 + throttle * 600.0, 300.0, 5200.0)

	p_g_rasp.target = _raspy * 1.35 * (0.28 + 0.82 * load_amt) * (0.45 + 0.9 * rpm_norm) * valve * cut_mul
	p_rasp_f.target = clampf(320.0 + rpm_norm * 1650.0 + load_amt * 450.0, 220.0, 3800.0)

	var open_cutoff := (680.0 + load_amt * 2600.0 + rpm_norm * 3600.0) * 1.22
	p_load_f.target = clampf(open_cutoff, 360.0, 11000.0)
	p_load_q.target = 1.1 + load_amt * 1.4

	p_fl_g.target = 7.0
	p_fm_g.target = 6.2 + load_amt * 2.4
	p_fh_g.target = 4.8 + rpm_norm * 3.5
	p_cabin_f.target = 4200.0 if cabin_mode else 16500.0
	p_loudness.target = lerpf(LOUDNESS_IDLE, 1.0, clampf(0.55 * rpm_norm + 0.5 * throttle, 0.0, 1.0))

	# Rev-limiter bounce: a pop when the fuel cut ends under throttle.
	if _prev_limiter_cut and not p.limiter_cut and throttle > 0.5:
		trigger_pop(0.85)
		flame.emit(0.85)
	_prev_limiter_cut = p.limiter_cut

	# Lift-off crackle and blow-off valve.
	var throttle_drop := _last_throttle - throttle
	_bov_cooldown = maxf(0.0, _bov_cooldown - dt)
	if throttle_drop > 0.25 and rpm_norm > 0.34:
		var pop_count := int(floorf((1.0 + rng.randf() * 4.0) * _pop_chance * 1.4))
		_pop_queue = mini(6, _pop_queue + pop_count)
		_pop_timer = 0.04 + rng.randf() * 0.06
		if not _turbo.is_empty() and p.boost_norm > 0.28 and _bov_cooldown <= 0.0:
			trigger_bov(p.boost_norm)
			_bov_cooldown = 0.45
	_last_throttle = throttle

	if _pop_queue > 0:
		_pop_timer -= dt
		if _pop_timer <= 0.0:
			if throttle < 0.22 and rpm_norm > 0.22:
				var intensity := 0.45 + rng.randf() * 0.65 * rpm_norm
				trigger_pop(intensity)
				if intensity > 0.62:
					flame.emit(intensity)
			_pop_queue -= 1
			_pop_timer = 0.055 + rng.randf() * 0.14

	# Turbo whistle
	if not _turbo.is_empty():
		var b := clampf(p.boost_norm, 0.0, 1.0)
		var t_freq := lerpf(float(_turbo.get("whistle_freq_min", 1850.0)), float(_turbo.get("whistle_freq_max", 7400.0)), pow(b, 0.78))
		p_turbo_f.target = t_freq
		p_turbo_band.target = t_freq * 0.88
		p_turbo_g.target = float(_turbo.get("whistle_gain", 0.11)) * pow(b, 1.35) * (0.4 + 0.6 * throttle)
	else:
		p_turbo_g.target = 0.0

	# Gear whine
	var speed_kmh := absf(p.speed) * 3.6
	p_whine_f.target = clampf(240.0 + speed_kmh * (4.2 + (7.0 - float(maxi(1, p.gear))) * 1.15), 200.0, 3200.0)
	var whine_on := not _turbo.is_empty() and spec.id != "f40" and p.gear > 0
	p_whine_g.target = (_whine_gain * clampf(speed_kmh / 140.0, 0.0, 1.0) * (0.35 + 0.65 * load_amt)) if whine_on else 0.0

	# Tyres, rumble strip / gravel, wind
	var slip := clampf(p.tire_slip, 0.0, 1.4)
	var tire_gain := 0.0
	if slip > 0.2 and not p.off_road:
		tire_gain = clampf((slip - 0.2) * 0.26, 0.0, 0.24) * clampf(speed_kmh / 28.0, 0.0, 1.0)
	p_tire_g.target = tire_gain
	p_tire_f1.target = 980.0 + slip * 260.0
	p_tire_f2.target = 2180.0 + slip * 410.0

	var rumble := 0.0
	if p.off_road:
		rumble = clampf(speed_kmh / 80.0, 0.0, 1.0) * 0.36
	elif p.on_shoulder:
		rumble = clampf(speed_kmh / 90.0, 0.0, 1.0) * 0.14
	p_rumble_g.target = rumble
	p_rumble_f.target = 110.0 + speed_kmh * 1.2

	var wind_norm := clampf(speed_kmh / 260.0, 0.0, 1.0)
	p_wind_g.target = wind_norm * wind_norm * (0.14 if cabin_mode else 0.26)
	p_wind_f.target = 260.0 + wind_norm * 950.0


# ---------------------------------------------------------------- event sounds

func _queue(v: Voice) -> void:
	v.start()
	_mutex.lock()
	_pending.append(v)
	_mutex.unlock()


func _secs(s: float) -> int:
	return int(round(s * sample_rate))


func _noise_voice(to_cabin: bool, bp_f: float, bp_q: float, gain0: float, segs: Array) -> Voice:
	var v := Voice.new()
	v.src = Src.NOISE
	v.to_cabin = to_cabin
	v.noise_pos = int(rng.randf() * float(_noise.size() - 1))
	v.bq = Biquad.new(sample_rate)
	v.bp_freq = bp_f
	v.bp_q = bp_q
	v.gain = gain0
	v.segs = segs
	return v


func _tone_voice(src: int, to_cabin: bool, f0: float, f1: float, sweep_s: float, gain0: float, segs: Array) -> Voice:
	var v := Voice.new()
	v.src = src
	v.to_cabin = to_cabin
	v.freq = f0
	if sweep_s > 0.0:
		v.sweep_left = _secs(sweep_s)
		v.freq_mul = pow(f1 / f0, 1.0 / float(v.sweep_left))
	v.gain = gain0
	v.segs = segs
	return v


func trigger_pop(intensity: float = 1.0) -> void:
	var valve_mult := 1.22
	var power := clampf(intensity * _pop_intensity * valve_mult, 0.15, 1.6)
	var dur := 0.032 + rng.randf() * 0.042
	_queue(_noise_voice(false, 750.0 + rng.randf() * 1450.0, 1.8 + rng.randf() * 2.2,
			0.32 * power, [[_secs(dur), Env.EXP, 0.001]]))
	_queue(_tone_voice(Src.TRIANGLE, false, 145.0 + rng.randf() * 55.0, 38.0, 0.068,
			0.38 * power, [[_secs(0.075), Env.EXP, 0.001]]))


func trigger_collision(intensity: float = 0.6, metallic: bool = true) -> void:
	if _impact_cooldown > 0.0:
		return
	_impact_cooldown = 0.22
	var pwr := clampf(intensity, 0.15, 1.0)
	_queue(_tone_voice(Src.TRIANGLE, false, 110.0, 32.0, 0.14,
			0.45 * pwr, [[_secs(0.16), Env.EXP, 0.001]]))
	_queue(_noise_voice(false, 1800.0 if metallic else 480.0, 3.2 if metallic else 1.2,
			0.28 * pwr, [[_secs(0.18), Env.EXP, 0.001]]))


func trigger_shift_bang(throttle: float, rpm_norm: float) -> void:
	_queue(_tone_voice(Src.TRIANGLE, true, 125.0, 48.0, 0.045,
			0.18, [[_secs(0.055), Env.EXP, 0.001]]))
	if rpm_norm < 0.42:
		return
	if spec.id == "f40":
		trigger_bov(maxf(0.85, rpm_norm))
	var lambo_mult := 1.85 if spec.style == "lambo" else 1.0
	var strength := (0.55 + throttle * 0.65) * rpm_norm * lambo_mult
	trigger_pop(strength * 1.15)


func trigger_bov(boost_norm: float) -> void:
	if _turbo.is_empty() or boost_norm < 0.25:
		return
	var flutter := str(_turbo.get("bov_type", "hiss")) == "flutter"
	var segs: Array = []
	var v: Voice
	if flutter:
		segs.append([0, Env.SET, 0.001])
		for i in 6:
			segs.append([_secs(0.016), Env.LIN, 0.34 * boost_norm * pow(0.76, float(i))])
			segs.append([_secs(0.066), Env.EXP, 0.008])
			segs.append([_secs(0.006), Env.HOLD, 0.008])
		segs.append([_secs(0.04), Env.EXP, 0.001])
		v = _noise_voice(true, 2800.0, 7.5, 0.001, segs)
		v.bp_sweep_left = _secs(0.58)
		v.bp_mul = pow(1150.0 / 2800.0, 1.0 / float(v.bp_sweep_left))
	else:
		segs.append([_secs(0.02), Env.LIN, 0.28 * boost_norm])
		segs.append([_secs(0.32), Env.EXP, 0.001])
		v = _noise_voice(true, 4200.0, 3.2, 0.001, segs)
		v.bp_sweep_left = _secs(0.34)
		v.bp_mul = pow(1150.0 / 4200.0, 1.0 / float(v.bp_sweep_left))
	_queue(v)


## The starter motor (0.5 s). The caller adds the 0.41 s "light-off" pop.
func trigger_starter() -> void:
	var v := _tone_voice(Src.SAW, false, 145.0, 145.0, 0.0, 0.001, [
		[_secs(0.05), Env.LIN, 0.18],
		[_secs(0.35), Env.HOLD, 0.18],
		[0, Env.SET, 0.16],
		[_secs(0.1), Env.EXP, 0.001],
	])
	v.fm_depth = 32.0
	v.fm_inc = 9.5 * _inv_sr
	v.bq = Biquad.new(sample_rate)
	v.bp_freq = 520.0
	v.bp_q = 2.5
	_queue(v)


# ---------------------------------------------------------------- rendering

## Copy of the next `n` noise samples for a looping reader; returns the new position.
func _read_noise(buf: PackedFloat32Array, pos: int, n: int) -> int:
	var total := _noise.size()
	var first := mini(n, total - pos)
	for i in first:
		buf[i] = _noise[pos + i]
	var rest := n - first
	for i in rest:
		buf[first + i] = _noise[i]
	return (pos + n) % total


## Render the next BLOCK mono samples. Safe to call from a thread other than the one calling update().
func render_block() -> PackedFloat32Array:
	var n := BLOCK
	_mutex.lock()
	var tab_a := _tab_a
	var tab_sub := _tab_sub
	var tab_int := _tab_int
	var shape := _shape
	var detune := _detune_ratio
	var has_turbo := not _turbo.is_empty()
	if not _pending.is_empty():
		_voices.append_array(_pending)
		_pending.clear()
		while _voices.size() > MAX_VOICES:
			_voices.pop_front()
	_mutex.unlock()
	if tab_a.is_empty():
		_out.fill(0.0)
		return _out

	# --- parameters for this block
	var f_cycle := p_f_cycle.step()
	var pulse := p_pulse.step()
	var cam_f := p_cam_f.step()
	var cam_g := p_cam_g.step()
	var g_a := p_g_a.step()
	var g_b := p_g_b.step()
	var g_sub := p_g_sub.step()
	var g_intake := p_g_intake.step()
	var intake_f := p_intake_f.step()
	var g_rasp := p_g_rasp.step()
	var rasp_f := p_rasp_f.step()
	var load_f := p_load_f.step()
	var load_q := p_load_q.step()
	var fl_f := p_fl_f.step()
	var fm_f := p_fm_f.step()
	var fh_f := p_fh_f.step()
	var fl_g := p_fl_g.step()
	var fm_g := p_fm_g.step()
	var fh_g := p_fh_g.step()
	var cabin_f := p_cabin_f.step()
	var turbo_g := p_turbo_g.step()
	var turbo_f := p_turbo_f.step()
	var turbo_band := p_turbo_band.step()
	var whine_g := p_whine_g.step()
	var whine_f := p_whine_f.step()
	var tire_g := p_tire_g.step()
	var tire_f1 := p_tire_f1.step()
	var tire_f2 := p_tire_f2.step()
	var rumble_g := p_rumble_g.step()
	var rumble_f := p_rumble_f.step()
	var wind_g := p_wind_g.step()
	var wind_f := p_wind_f.step()
	var master := p_master.step()
	var loudness := p_loudness.step()

	# --- oscillators (A, sub and intake share one phase, B is detuned) ---
	var inc_a := f_cycle * _inv_sr
	var inc_b := inc_a * detune
	var inc_pulse := pulse * _inv_sr
	var inc_cam := cam_f * _inv_sr
	var ph := _ph_main
	var phb := _ph_b
	var php := _ph_pulse
	var phc := _ph_cam
	var eng := _eng
	var intk := _intk
	var saw := _saw
	var bus := _bus
	for i in n:
		ph += inc_a
		if ph >= 1.0:
			ph -= 1.0
		phb += inc_b
		if phb >= 1.0:
			phb -= 1.0
		var fa := ph * float(TABLE)
		var k := int(fa)
		var fr := fa - float(k)
		var a := tab_a[k] + (tab_a[k + 1] - tab_a[k]) * fr
		var sb := tab_sub[k] + (tab_sub[k + 1] - tab_sub[k]) * fr
		intk[i] = tab_int[k] + (tab_int[k + 1] - tab_int[k]) * fr
		var fb := phb * float(TABLE)
		var kb := int(fb)
		var frb := fb - float(kb)
		var b := tab_a[kb] + (tab_a[kb + 1] - tab_a[kb]) * frb
		eng[i] = g_a * a + g_b * b + g_sub * sb
		php += inc_pulse
		if php >= 1.0:
			php -= 1.0
		saw[i] = 2.0 * php - 1.0
		phc += inc_cam
		if phc >= 1.0:
			phc -= 1.0
		bus[i] = ENGINE_BUS_GAIN + cam_g * sin(TAU * phc)
	_ph_main = ph
	_ph_b = phb
	_ph_pulse = php
	_ph_cam = phc

	# --- intake resonance and pulse-AM rasp, summed in before the bus gain ---
	_bq_intake.set_params(Biquad.Type.BANDPASS, intake_f, 1.2)
	_bq_intake.process(intk, n)
	_pos_rasp = _read_noise(_rasp, _pos_rasp, n)
	_bq_rasp.set_params(Biquad.Type.BANDPASS, rasp_f, 1.4)
	_bq_rasp.process(_rasp, n)
	var rasp := _rasp
	for i in n:
		eng[i] = (eng[i] + g_intake * intk[i] + g_rasp * (0.6 + 0.45 * saw[i]) * rasp[i]) * bus[i]

	# --- tanh waveshaper (lookup table, linear interpolation) ---
	var last := shape.size() - 1
	for i in n:
		var x := clampf(eng[i], -1.0, 1.0)
		var fi := (x + 1.0) * 0.5 * float(last)
		var ki := mini(int(fi), last - 1)
		eng[i] = shape[ki] + (shape[ki + 1] - shape[ki]) * (fi - float(ki))

	# --- load low-pass, formants, DC high-pass ---
	_bq_load.set_params(Biquad.Type.LOWPASS, load_f, load_q)
	_bq_load.process(eng, n)
	_bq_fl.set_params(Biquad.Type.PEAKING, fl_f, 1.3, fl_g)
	_bq_fl.process(eng, n)
	_bq_fm.set_params(Biquad.Type.PEAKING, fm_f, 1.8, fm_g)
	_bq_fm.process(eng, n)
	_bq_fh.set_params(Biquad.Type.PEAKING, fh_f, 1.5, fh_g)
	_bq_fh.process(eng, n)
	_bq_dc.set_params(Biquad.Type.HIGHPASS, 26.0, 1.0)
	_bq_dc.process(eng, n)
	var pre := PRE_TRIM if mix_stage else 1.0
	var engine_gain := pre * loudness if mix_stage else 1.0
	for i in n:
		eng[i] *= engine_gain
	var fxc := _fxc
	var fxp := _fxp
	fxc.fill(0.0)
	fxp.fill(0.0)

	# --- layers that join before the cabin filter: turbo, gear whine, cabin voices ---
	if has_turbo and turbo_g > 1.0e-5:
		_pos_turbo = _read_noise(_aux, _pos_turbo, n)
		_bq_turbo.set_params(Biquad.Type.BANDPASS, turbo_band, 4.5)
		_bq_turbo.process(_aux, n)
		var pt := _ph_turbo
		var it := turbo_f * _inv_sr
		for i in n:
			pt += it
			pt -= floorf(pt)
			fxc[i] += (sin(TAU * pt) + _aux[i]) * turbo_g
		_ph_turbo = pt
	if whine_g > 1.0e-5:
		var pw := _ph_whine
		var iw := whine_f * _inv_sr
		for i in n:
			pw += iw
			pw -= floorf(pw)
			_aux[i] = 4.0 * absf(pw - 0.5) - 1.0
		_ph_whine = pw
		_bq_whine.set_params(Biquad.Type.BANDPASS, 1400.0, 2.0)
		_bq_whine.process(_aux, n)
		for i in n:
			fxc[i] += _aux[i] * whine_g
	_render_voices(true, fxc, n)
	for i in n:
		eng[i] += fxc[i] * pre

	_bq_cabin.set_params(Biquad.Type.LOWPASS, cabin_f, 1.0)
	_bq_cabin.process(eng, n)

	# --- layers that join after it: tyres, rumble, wind, event voices ---
	if tire_g > 1.0e-5:
		_pos_tire = _read_noise(_aux, _pos_tire, n)
		for i in n:
			_aux2[i] = _aux[i]
		_bq_tire1.set_params(Biquad.Type.BANDPASS, tire_f1, 9.0)
		_bq_tire1.process(_aux, n)
		_bq_tire2.set_params(Biquad.Type.BANDPASS, tire_f2, 11.0)
		_bq_tire2.process(_aux2, n)
		for i in n:
			fxp[i] += (_aux[i] + _aux2[i]) * tire_g
	if rumble_g > 1.0e-5:
		_pos_rumble = _read_noise(_aux, _pos_rumble, n)
		_bq_rumble.set_params(Biquad.Type.LOWPASS, rumble_f, 1.0)
		_bq_rumble.process(_aux, n)
		for i in n:
			fxp[i] += _aux[i] * rumble_g
	if wind_g > 1.0e-5:
		_pos_wind = _read_noise(_aux, _pos_wind, n)
		_bq_wind.set_params(Biquad.Type.BANDPASS, wind_f, 0.7)
		_bq_wind.process(_aux, n)
		for i in n:
			fxp[i] += _aux[i] * wind_g
	_render_voices(false, fxp, n)
	for i in n:
		eng[i] += fxp[i] * pre

	# --- compressor, shelves, master ---
	_compress(eng, n)
	_bq_bass.set_params(Biquad.Type.LOWSHELF, 110.0, 1.0, 6.5)
	_bq_bass.process(eng, n)
	_bq_treble.set_params(Biquad.Type.HIGHSHELF, 3200.0, 1.0, 4.5)
	_bq_treble.process(eng, n)
	var out := _out
	if mix_stage:
		for i in n:
			out[i] = tanh(eng[i] * master)   # soft limiter: never hard-clips
	else:
		for i in n:
			out[i] = clampf(eng[i] * master, -1.0, 1.0)
	return out


func _render_voices(cabin: bool, dst: PackedFloat32Array, n: int) -> void:
	var i := 0
	while i < _voices.size():
		var v := _voices[i]
		if v.to_cabin == cabin:
			v.render(n, dst, _noise, _inv_sr, _env_buf, _tmp, EVENT_BOOST if mix_stage else 1.0)
		if v.done:
			_voices.remove_at(i)
		else:
			i += 1


func _compress(buf: PackedFloat32Array, n: int) -> void:
	var ka := 1.0 - exp(-float(COMP_SUB) / (sample_rate * COMP_ATTACK))
	var kr := 1.0 - exp(-float(COMP_SUB) / (sample_rate * COMP_RELEASE))
	var s := 0
	while s < n:
		var e := mini(s + COMP_SUB, n)
		var peak := 0.0
		for i in range(s, e):
			peak = maxf(peak, absf(buf[i]))
		_comp_env += (peak - _comp_env) * (ka if peak > _comp_env else kr)
		var level_db := 20.0 * log(maxf(_comp_env, 1.0e-6)) / log(10.0)
		var target := pow(10.0, _comp_curve_db(level_db) / 20.0) * _comp_makeup
		var g := _comp_gain
		var dg := (target - g) / float(e - s)
		for i in range(s, e):
			g += dg
			buf[i] *= g
		_comp_gain = target
		s = e
