class_name EngineAudio
extends Node
## Plays an EngineSynth through the speakers.
##
## The synth runs on its own thread and keeps an AudioStreamGenerator topped up
## to ~50 ms ahead, so frame-time hiccups in the game do not crackle the sound.
## The game thread only calls `synth.update()` and the `synth.trigger_*` methods.

const TARGET_FILL_SECONDS := 0.05
const BUFFER_SECONDS := 0.12

var synth: EngineSynth
var _spec: CarSpec
var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _thread: Thread
var _running: bool = false
var _capacity: int = 0
var _target_fill: int = 0


func _init(p_spec: CarSpec) -> void:
	_spec = p_spec


func _ready() -> void:
	var rate := AudioServer.get_mix_rate()
	synth = EngineSynth.new(rate, _spec)
	if DisplayServer.get_name() == "headless":
		return  # no sound device in headless runs (tests, CI); the synth still works

	var gen := AudioStreamGenerator.new()
	gen.mix_rate = rate
	gen.buffer_length = BUFFER_SECONDS
	_player = AudioStreamPlayer.new()
	_player.name = "Engine"
	_player.stream = gen
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	_capacity = _playback.get_frames_available()
	_target_fill = int(TARGET_FILL_SECONDS * rate)

	_running = true
	_thread = Thread.new()
	_thread.start(_run, Thread.PRIORITY_HIGH)


func _run() -> void:
	var frames := PackedVector2Array()
	frames.resize(EngineSynth.BLOCK)
	while _running:
		var free := _playback.get_frames_available()
		if _capacity - free < _target_fill and free >= EngineSynth.BLOCK:
			var mono := synth.render_block()
			for i in EngineSynth.BLOCK:
				frames[i] = Vector2(mono[i], mono[i])
			_playback.push_buffer(frames)
		else:
			OS.delay_usec(1000)


func _exit_tree() -> void:
	_running = false
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	_playback = null


## Engine start-up: starter motor, then a pop and a rev flare when it catches.
## `on_catch` runs when the engine lights (use it to raise the rpm, spit a flame).
func start_engine(on_catch: Callable = Callable()) -> void:
	synth.trigger_starter()
	get_tree().create_timer(0.41).timeout.connect(func() -> void:
		synth.trigger_pop(1.25)
		if on_catch.is_valid():
			on_catch.call())
