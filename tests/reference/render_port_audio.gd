extends SceneTree
## Renders the port's engine for the same steady states as render_original_audio.mjs and
## writes gd_<state>.wav. Args: --dir=<out-dir> --mix=0|1 (0 = original levels, the fair comparison).
const SR := 44100.0
func write_wav(path: String, d: PackedFloat32Array) -> void:
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = int(SR); w.stereo = false
	var b := PackedByteArray(); b.resize(d.size()*2)
	for i in d.size(): b.encode_s16(i*2, int(clampf(d[i], -1.0, 1.0)*32767.0))
	w.data = b; w.save_to_wav(path)
func run(spec: CarSpec, name: String, dir: String, mix: bool, rpm: float, thr: float, speed: float, slip: float, off: bool) -> void:
	var s := EngineSynth.new(SR, spec)
	s.mix_stage = mix
	var p := VehiclePhysics.new(spec)
	p.rpm = rpm; p.throttle = thr; p.gear = 3; p.speed = speed; p.tire_slip = slip; p.off_road = off
	var out := PackedFloat32Array()
	s.update(p, 1.0/60.0)
	for b in int(3.0*SR/128.0): out.append_array(s.render_block())
	write_wav("%s/gd_%s.wav" % [dir, name], out)
	var acc := 0.0; var pk := 0.0
	for i in range(out.size()/2, out.size()):
		acc += out[i]*out[i]; pk = maxf(pk, absf(out[i]))
	print("%-10s rms %.3f peak %.3f" % [name, sqrt(acc/(out.size()/2)), pk])
func _init() -> void:
	var dir := ""; var mix := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="): dir = a.substr(6)
		if a == "--mix=0": mix = false
	var spec := CarDatabase.all()[0]
	run(spec, "idle", dir, mix, 950, 0, 0, 0, false)
	run(spec, "r3000", dir, mix, 3000, 0.6, 20, 0, false)
	run(spec, "r6000", dir, mix, 6000, 1.0, 50, 0, false)
	run(spec, "r9000", dir, mix, 9000, 1.0, 75, 0, false)
	run(spec, "coast4000", dir, mix, 4000, 0.0, 40, 0, false)
	run(spec, "squeal", dir, mix, 950, 0, 40, 1.0, false)
	run(spec, "gravel", dir, mix, 950, 0, 40, 0, true)
	run(spec, "wind", dir, mix, 950, 0, 70, 0, false)
	quit()
