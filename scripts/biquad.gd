class_name Biquad
extends RefCounted
## One biquad filter, with the same coefficient formulas as the Web Audio
## `BiquadFilterNode` (RBJ cookbook). The original synth is built from these,
## so using the same maths keeps the port sounding the same.
##
## Web Audio detail worth keeping: for lowpass/highpass `q` is in DECIBELS of
## resonance, for bandpass/peaking it is a plain Q. Shelves ignore `q`.
##
## Processing is block based (`process` runs over a whole buffer) because a
## GDScript call per sample would cost more than the filter itself.

enum Type { LOWPASS, HIGHPASS, BANDPASS, PEAKING, LOWSHELF, HIGHSHELF }

var sample_rate: float
var _b0: float = 1.0
var _b1: float = 0.0
var _b2: float = 0.0
var _a1: float = 0.0
var _a2: float = 0.0
var _z1: float = 0.0
var _z2: float = 0.0
var _last_key: float = -1.0


func _init(p_sample_rate: float = 44100.0) -> void:
	sample_rate = p_sample_rate


func reset() -> void:
	_z1 = 0.0
	_z2 = 0.0


## Recompute coefficients (cheap, call once per block). A repeat call with the
## same arguments is skipped.
func set_params(type: Type, freq: float, q: float = 1.0, gain_db: float = 0.0) -> void:
	var key := float(type) * 1.0e9 + freq * 1.0e3 + q * 7.0e-1 + gain_db * 1.3e-1
	if key == _last_key:
		return
	_last_key = key

	var f := clampf(freq, 1.0, sample_rate * 0.495)
	var w0 := TAU * f / sample_rate
	var cw := cos(w0)
	var sw := sin(w0)
	var b0 := 1.0
	var b1 := 0.0
	var b2 := 0.0
	var a0 := 1.0
	var a1 := 0.0
	var a2 := 0.0

	match type:
		Type.LOWPASS:
			var alpha := sw / (2.0 * pow(10.0, q / 20.0))
			b0 = (1.0 - cw) * 0.5
			b1 = 1.0 - cw
			b2 = b0
			a0 = 1.0 + alpha
			a1 = -2.0 * cw
			a2 = 1.0 - alpha
		Type.HIGHPASS:
			var alpha := sw / (2.0 * pow(10.0, q / 20.0))
			b0 = (1.0 + cw) * 0.5
			b1 = -(1.0 + cw)
			b2 = b0
			a0 = 1.0 + alpha
			a1 = -2.0 * cw
			a2 = 1.0 - alpha
		Type.BANDPASS:
			var alpha := sw / (2.0 * maxf(q, 0.0001))
			b0 = alpha
			b1 = 0.0
			b2 = -alpha
			a0 = 1.0 + alpha
			a1 = -2.0 * cw
			a2 = 1.0 - alpha
		Type.PEAKING:
			var amp := pow(10.0, gain_db / 40.0)
			var alpha := sw / (2.0 * maxf(q, 0.0001))
			b0 = 1.0 + alpha * amp
			b1 = -2.0 * cw
			b2 = 1.0 - alpha * amp
			a0 = 1.0 + alpha / amp
			a1 = -2.0 * cw
			a2 = 1.0 - alpha / amp
		Type.LOWSHELF:
			var amp := pow(10.0, gain_db / 40.0)
			var tsa := 2.0 * sqrt(amp) * (sw * 0.5 * sqrt(2.0))  # shelf slope S = 1
			b0 = amp * ((amp + 1.0) - (amp - 1.0) * cw + tsa)
			b1 = 2.0 * amp * ((amp - 1.0) - (amp + 1.0) * cw)
			b2 = amp * ((amp + 1.0) - (amp - 1.0) * cw - tsa)
			a0 = (amp + 1.0) + (amp - 1.0) * cw + tsa
			a1 = -2.0 * ((amp - 1.0) + (amp + 1.0) * cw)
			a2 = (amp + 1.0) + (amp - 1.0) * cw - tsa
		Type.HIGHSHELF:
			var amp := pow(10.0, gain_db / 40.0)
			var tsa := 2.0 * sqrt(amp) * (sw * 0.5 * sqrt(2.0))
			b0 = amp * ((amp + 1.0) + (amp - 1.0) * cw + tsa)
			b1 = -2.0 * amp * ((amp - 1.0) + (amp + 1.0) * cw)
			b2 = amp * ((amp + 1.0) + (amp - 1.0) * cw - tsa)
			a0 = (amp + 1.0) - (amp - 1.0) * cw + tsa
			a1 = 2.0 * ((amp - 1.0) - (amp + 1.0) * cw)
			a2 = (amp + 1.0) - (amp - 1.0) * cw - tsa

	var inv := 1.0 / a0
	_b0 = b0 * inv
	_b1 = b1 * inv
	_b2 = b2 * inv
	_a1 = a1 * inv
	_a2 = a2 * inv


## Filter the first `n` samples of `buf` in place.
func process(buf: PackedFloat32Array, n: int) -> void:
	var b0 := _b0
	var b1 := _b1
	var b2 := _b2
	var a1 := _a1
	var a2 := _a2
	var z1 := _z1
	var z2 := _z2
	for i in n:
		var x := buf[i]
		var y := b0 * x + z1
		z1 = b1 * x - a1 * y + z2
		z2 = b2 * x - a2 * y
		buf[i] = y
	# Flush tiny values so a long silence never runs into slow denormal maths.
	_z1 = 0.0 if absf(z1) < 1.0e-18 else z1
	_z2 = 0.0 if absf(z2) < 1.0e-18 else z2
