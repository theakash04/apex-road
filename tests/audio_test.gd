extends SceneTree
## Headless check of the engine audio synth (no sound device needed). It renders
## the synth offline, checks levels, pitch tracking, events and speed, and can
## write a demo WAV you can listen to:
##   godot --headless --path . --script res://tests/audio_test.gd
##   godot --headless --path . --script res://tests/audio_test.gd -- --out=/tmp/engine.wav

const SR := 44100.0
const FRAME := 1.0 / 60.0
const BLOCKS_PER_FRAME := 6   # 6 x 128 samples ~= one 60 Hz frame

var _fails := 0
var _spec: CarSpec


func _check(ok: bool, msg: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + msg)
	if not ok:
		_fails += 1


func _init() -> void:
	_spec = CarDatabase.by_id("gt3rs")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--car="):
			_spec = CarDatabase.by_id(arg.substr(6))
	print("car: ", _spec.car_name)
	_test_biquads()
	_test_engine()
	_test_original_levels()
	_test_events()
	_test_misc()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_write_demo(arg.substr(6))
	print("RESULT: %s" % ("PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- helpers

func _state(rpm: float, throttle: float) -> VehiclePhysics:
	var p := VehiclePhysics.new(_spec)
	p.rpm = rpm
	p.throttle = throttle
	p.gear = 3
	return p


## Run `seconds` of game time, calling `update()` each frame, and return the mono output.
func _render(s: EngineSynth, p: VehiclePhysics, seconds: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for _f in int(seconds / FRAME):
		s.update(p, FRAME)
		for _b in BLOCKS_PER_FRAME:
			out.append_array(s.render_block())
	return out


func _rms(a: PackedFloat32Array, from: int = 0, to: int = -1) -> float:
	if to < 0:
		to = a.size()
	var acc := 0.0
	for i in range(from, to):
		acc += a[i] * a[i]
	return sqrt(acc / maxf(1.0, float(to - from)))


func _peak(a: PackedFloat32Array) -> float:
	var m := 0.0
	for v in a:
		m = maxf(m, absf(v))
	return m


## Hann-windowed single-bin DFT power at `freq` over `a[from..to)`.
func _power(a: PackedFloat32Array, from: int, to: int, freq: float) -> float:
	var n := to - from
	var re := 0.0
	var im := 0.0
	var w := TAU * freq / SR
	for i in n:
		var win := 0.5 - 0.5 * cos(TAU * float(i) / float(n - 1))
		var v := a[from + i] * win
		re += v * cos(w * i)
		im -= v * sin(w * i)
	return (re * re + im * im) / float(n * n)


func _db(x: float) -> float:
	return 10.0 * log(maxf(x, 1.0e-30)) / log(10.0)


func _finite(a: PackedFloat32Array) -> bool:
	for v in a:
		if is_nan(v) or is_inf(v):
			return false
	return true


# ---------------------------------------------------------------- tests

func _test_biquads() -> void:
	print("== biquad filters")
	var tone := func(f: float, bq: Biquad) -> float:
		var buf := PackedFloat32Array()
		buf.resize(8192)
		for i in 8192:
			buf[i] = sin(TAU * f * i / SR)
		bq.process(buf, 8192)
		return _rms(buf, 4096, 8192) * sqrt(2.0)  # amplitude of the settled half

	var lp := Biquad.new(SR)
	lp.set_params(Biquad.Type.LOWPASS, 1000.0, 0.0)
	_check(absf(_db(tone.call(100.0, lp) ** 2)) < 0.5, "low-pass 1 kHz passes 100 Hz")
	lp.reset()
	_check(_db(tone.call(8000.0, lp) ** 2) < -30.0, "low-pass 1 kHz cuts 8 kHz by > 30 dB")
	var pk := Biquad.new(SR)
	pk.set_params(Biquad.Type.PEAKING, 500.0, 1.5, 6.0)
	_check(absf(_db(tone.call(500.0, pk) ** 2) - 6.0) < 0.5, "peaking +6 dB at its centre frequency")
	var hs := Biquad.new(SR)
	hs.set_params(Biquad.Type.HIGHSHELF, 3200.0, 1.0, 4.5)
	_check(absf(_db(tone.call(12000.0, hs) ** 2) - 4.5) < 0.6, "high shelf +4.5 dB well above its corner")
	var ls := Biquad.new(SR)
	ls.set_params(Biquad.Type.LOWSHELF, 110.0, 1.0, 6.5)
	_check(absf(_db(tone.call(25.0, ls) ** 2) - 6.5) < 0.8, "low shelf +6.5 dB well below its corner")
	var bp := Biquad.new(SR)
	bp.set_params(Biquad.Type.BANDPASS, 1000.0, 4.0)
	_check(absf(_db(tone.call(1000.0, bp) ** 2)) < 0.5, "band-pass is 0 dB at its centre")


func _test_engine() -> void:
	print("== engine")
	var s := EngineSynth.new(SR, _spec)
	var idle := _render(s, _state(950.0, 0.0), 2.0)
	var s2 := EngineSynth.new(SR, _spec)
	var full := _render(s2, _state(9000.0, 1.0), 2.0)
	var idle_rms := _rms(idle, idle.size() / 2)
	var full_rms := _rms(full, full.size() / 2)
	print("  idle rms %.3f   9000 rpm full throttle rms %.3f   peak %.3f" % [idle_rms, full_rms, _peak(full)])
	_check(_finite(idle) and _finite(full), "no NaN or infinity")
	_check(idle_rms > 0.03, "idle is audible")
	_check(full_rms > idle_rms * 1.3, "full throttle at 9000 rpm is louder than idle")
	_check(_peak(full) <= 1.0 and _peak(idle) <= 1.0, "output never exceeds full scale")
	_check(_peak(full) > 0.2 and _peak(full) < 0.9, "full-throttle peak sits at a healthy level with headroom")

	# Pitch: at 3000 rpm the firing frequency is rpm/20 = 150 Hz, and the spectrum
	# should sit on harmonics of rpm/120 = 25 Hz.
	var s3 := EngineSynth.new(SR, _spec)
	var mid := _render(s3, _state(3000.0, 0.8), 3.0)
	var from := int(SR * 1.0)
	var to := mid.size()
	var on_h := _power(mid, from, to, 150.0)
	var off_h := (_power(mid, from, to, 137.5) + _power(mid, from, to, 162.5)) * 0.5
	print("  3000 rpm: 150 Hz line is %.1f dB above its neighbours" % (_db(on_h) - _db(off_h)))
	_check(_db(on_h) - _db(off_h) > 8.0, "the 6th-order firing line at 3000 rpm is 150 Hz")

	var s4 := EngineSynth.new(SR, _spec)
	var hi := _render(s4, _state(6000.0, 0.8), 3.0)
	var on_hi := _power(hi, from, hi.size(), 300.0)
	var off_hi := (_power(hi, from, hi.size(), 275.0) + _power(hi, from, hi.size(), 325.0)) * 0.5
	_check(_db(on_hi) - _db(off_hi) > 8.0, "the firing line follows rpm (300 Hz at 6000 rpm)")

	# Cabin mode muffles the highs.
	var open_air := EngineSynth.new(SR, _spec)
	var cab := EngineSynth.new(SR, _spec)
	cab.cabin_mode = true
	var a := _render(open_air, _state(7000.0, 1.0), 2.0)
	var b := _render(cab, _state(7000.0, 1.0), 2.0)
	var hf_a := _power(a, SR * 0.5, a.size(), 6000.0)
	var hf_b := _power(b, SR * 0.5, b.size(), 6000.0)
	_check(_db(hf_a) - _db(hf_b) > 3.0, "cockpit camera cuts the highs (%.0f dB at 6 kHz)" % (_db(hf_a) - _db(hf_b)))

	# Speed: rendering must be far faster than real time on the audio thread.
	var timer := EngineSynth.new(SR, _spec)
	var t0 := Time.get_ticks_usec()
	_render(timer, _state(7000.0, 1.0), 4.0)
	var took := (Time.get_ticks_usec() - t0) / 1.0e6
	print("  rendered 4.0 s of audio in %.2f s (%.0f%% of one core)" % [took, took / 4.0 * 100.0])
	_check(took < 4.0 * 0.5, "synth uses under half a core")


func _test_original_levels() -> void:
	# With the mix stage off the port should land near the ORIGINAL's levels. The
	# reference numbers come from rendering the original EngineAudioSystem offline
	# (node-web-audio-api): rms idle 0.72, 3000 rpm 0.77, 6000 rpm 0.65, 9000 rpm 0.59.
	print("== against the original (mix stage off)")
	var cases := [[950.0, 0.0, 0.72], [3000.0, 0.6, 0.77], [6000.0, 1.0, 0.65], [9000.0, 1.0, 0.59]]
	for c: Array in cases:
		var s := EngineSynth.new(SR, _spec)
		s.mix_stage = false
		var o := _render(s, _state(c[0], c[1]), 2.0)
		var r := _rms(o, o.size() / 2)
		_check(absf(_db(r * r) - _db(c[2] * c[2])) < 6.0, "%d rpm: rms %.2f vs original %.2f (within 6 dB)" % [int(c[0]), r, c[2]])


func _test_events() -> void:
	print("== events")
	# A pop on top of an identical run without it: the difference is the pop alone.
	var control := EngineSynth.new(SR, _spec)
	var popped := EngineSynth.new(SR, _spec)
	var quiet := _state(950.0, 0.0)
	_render(control, quiet, 1.0)
	_render(popped, quiet, 1.0)
	popped.trigger_pop(1.0)
	var o1 := _render(control, quiet, 0.4)
	var o2 := _render(popped, quiet, 0.4)
	var diff := PackedFloat32Array()
	diff.resize(o1.size())
	for i in o1.size():
		diff[i] = o2[i] - o1[i]
	var early := _rms(diff, 0, int(SR * 0.1))
	var late := _rms(diff, int(SR * 0.3), diff.size())
	print("  pop: rms %.3f in the first 100 ms, %.4f after 300 ms" % [early, late])
	_check(early > 0.02 and late < early * 0.2, "an exhaust pop is a short, clearly audible burst")

	var c := EngineSynth.new(SR, _spec)
	c.trigger_collision(0.9, true)
	c.trigger_collision(0.9, true)
	c.render_block()
	_check(c._voices.size() == 2, "a collision is 2 voices, and a second hit within 0.22 s is ignored (%d)" % c._voices.size())

	var st := EngineSynth.new(SR, _spec)
	st.trigger_starter()
	var start := _render(st, _state(950.0, 0.0), 0.7)
	_check(_finite(start) and _peak(start) > 0.05, "the starter motor makes sound")

	var lim := EngineSynth.new(SR, _spec)
	var p := _state(8900.0, 1.0)
	p.limiter_cut = true
	_render(lim, p, 0.2)
	var flames := [0]
	lim.flame.connect(func(_i: float) -> void: flames[0] += 1)
	p.limiter_cut = false
	_render(lim, p, 0.1)
	_check(flames[0] == 1, "coming off the rev limiter under throttle pops and flames")

	# Lift-off crackle: a big throttle drop at high rpm queues pops.
	var lo := EngineSynth.new(SR, _spec)
	_render(lo, _state(7500.0, 1.0), 0.5)
	var lift := _state(7000.0, 0.0)
	var crackle := _render(lo, lift, 1.5)
	var tail_rms := _rms(crackle, int(SR * 0.2), crackle.size())
	_check(_finite(crackle) and tail_rms > 0.005, "lift-off at high rpm stays clean (no NaN)")


func _test_misc() -> void:
	print("== misc")
	var a := EngineSynth.new(SR, _spec, 7)
	var b := EngineSynth.new(SR, _spec, 7)
	var oa := _render(a, _state(5000.0, 0.7), 0.5)
	var ob := _render(b, _state(5000.0, 0.7), 0.5)
	_check(oa == ob, "same seed gives identical audio")

	var m := EngineSynth.new(SR, _spec)
	_render(m, _state(5000.0, 1.0), 0.5)
	m.set_muted(true)
	var tail := _render(m, _state(5000.0, 1.0), 1.0)
	_check(_peak(tail.slice(int(SR * 0.6))) < 0.001, "mute silences the output within a second")

	# Tyre squeal: compare the 2-4 kHz band with and without slip (idle engine, like the reference).
	var sq_state := _state(950.0, 0.0)
	sq_state.speed = 40.0
	sq_state.tire_slip = 1.0
	var sq := _render(EngineSynth.new(SR, _spec), sq_state, 1.5)
	var ns_state := _state(950.0, 0.0)
	ns_state.speed = 40.0
	var no_sq := _render(EngineSynth.new(SR, _spec), ns_state, 1.5)
	var band_sq := _band(sq, int(SR * 0.7), 2000.0, 4000.0)
	var band_no := _band(no_sq, int(SR * 0.7), 2000.0, 4000.0)
	_check(_db(band_sq) - _db(band_no) > 3.0, "tyre slip adds squeal in the 2-4 kHz band (+%.0f dB)" % (_db(band_sq) - _db(band_no)))


## Mean power over `from..end` of the band lo..hi Hz (20 evenly spaced probes).
func _band(a: PackedFloat32Array, from: int, lo: float, hi: float) -> float:
	var acc := 0.0
	for k in 20:
		acc += _power(a, from, a.size(), lo + (hi - lo) * (float(k) + 0.5) / 20.0)
	return acc / 20.0


# ---------------------------------------------------------------- demo wav

## A short scripted drive for listening: start, idle, three pulls with upshifts,
## lift-off crackle, a corner with tyre squeal, a gravel off, a wall hit.
func _write_demo(path: String) -> void:
	var s := EngineSynth.new(SR, _spec)
	var p := VehiclePhysics.new(_spec)
	var out := PackedFloat32Array()
	var t := 0.0
	var step := func(seconds: float) -> void:
		for _f in int(seconds / FRAME):
			s.update(p, FRAME)
			for _b in BLOCKS_PER_FRAME:
				out.append_array(s.render_block())
			t += FRAME

	p.rpm = 950.0
	p.throttle = 0.0
	p.gear = 1
	s.trigger_starter()
	step.call(0.41)
	s.trigger_pop(1.25)
	p.rpm = 2850.0
	for i in 60:   # settle to idle
		p.rpm = lerpf(p.rpm, 950.0, 0.06)
		step.call(FRAME)
	step.call(0.5)
	# three pulls with upshifts
	for gear in [1, 2, 3]:
		p.gear = gear
		var from_rpm := 3200.0 if gear > 1 else 1500.0
		for i in int(1.6 / FRAME):
			var u := float(i) / (1.6 / FRAME)
			p.rpm = lerpf(from_rpm, 8800.0, u)
			p.throttle = 1.0
			p.speed = (10.0 + gear * 18.0) * (0.5 + u)
			step.call(FRAME)
		if gear < 3:
			p.is_shifting = true
			p.throttle = 0.4
			s.trigger_shift_bang(1.0, 0.95)
			step.call(0.12)
			p.is_shifting = false
	# lift off: crackle
	p.throttle = 0.0
	for i in int(1.6 / FRAME):
		p.rpm = lerpf(8800.0, 4200.0, float(i) / (1.6 / FRAME))
		step.call(FRAME)
	# cornering with squeal
	p.throttle = 0.6
	p.tire_slip = 0.9
	p.speed = 35.0
	step.call(1.5)
	p.tire_slip = 0.0
	# gravel and a wall hit
	p.off_road = true
	step.call(1.2)
	s.trigger_collision(0.9, true)
	p.off_road = false
	p.throttle = 0.0
	for i in 60:
		p.rpm = lerpf(p.rpm, 950.0, 0.05)
		step.call(FRAME)
	step.call(0.5)

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = int(SR)
	wav.stereo = false
	var bytes := PackedByteArray()
	bytes.resize(out.size() * 2)
	for i in out.size():
		bytes.encode_s16(i * 2, int(clampf(out[i], -1.0, 1.0) * 32767.0))
	wav.data = bytes
	var err := wav.save_to_wav(path)
	print("  demo: %.1f s written to %s (%s)" % [out.size() / SR, path, "ok" if err == OK else "error %d" % err])
