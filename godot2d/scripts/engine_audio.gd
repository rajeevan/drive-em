class_name EngineAudio
extends Node
## Engine sound from real recordings: idle, low and high rev loops, pitched
## to the gearbox revs and cross-faded. Each engine type re-uses the same
## recordings with its own pitch range and tone (filter), so a truck rumbles
## and the sports car sings. The electric car hums.

const S := "res://assets/sounds/"
## firing frequency of each recording (Hz), measured from the files
const F_IDLE := 45.0
const F_LOW := 66.7
const F_HIGH := 84.0

var kind := "car"
var volume := 0.8
var _idle: AudioStreamPlayer
var _low: AudioStreamPlayer
var _high: AudioStreamPlayer
var _hum: AudioStreamPlayer
var _start: AudioStreamPlayer
var _bus := 0
var _lp: AudioEffectLowPassFilter
var _started := 0.0
var _active := false

func _ready() -> void:
	_bus = AudioServer.bus_count
	AudioServer.add_bus(_bus)
	AudioServer.set_bus_name(_bus, "Engine")
	AudioServer.set_bus_send(_bus, "Master")
	_lp = AudioEffectLowPassFilter.new()
	_lp.cutoff_hz = 9000.0
	AudioServer.add_bus_effect(_bus, _lp)
	_idle = _loop("oculus/engine_idle.wav")
	_low = _loop("oculus/engine_low.wav")
	_high = _loop("oculus/engine_high.wav")
	_hum = _loop("synth/electric.wav")
	_start = AudioStreamPlayer.new()
	_start.stream = load(S + "oculus/engine_start.wav")
	_start.bus = "Engine"
	add_child(_start)

func _loop(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var st: AudioStreamWAV = load(S + path).duplicate()
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_begin = 0
	st.loop_end = int(st.get_length() * st.mix_rate) - 1
	p.stream = st
	p.bus = "Engine"
	p.volume_db = -80.0
	add_child(p)
	return p

func set_kind(k: String) -> void:
	kind = k
	match kind:
		"truck": _lp.cutoff_hz = 1800.0
		"tractor": _lp.cutoff_hz = 2400.0
		"sports": _lp.cutoff_hz = 12000.0
		"electric": _lp.cutoff_hz = 9000.0
		_: _lp.cutoff_hz = 7000.0

func start(play_starter := true) -> void:
	_active = true
	if play_starter and kind != "electric":
		_start.volume_db = linear_to_db(maxf(volume, 0.001))
		_start.play()
		_started = 1.4
	for p in [_idle, _low, _high, _hum]:
		if not p.playing:
			p.play()

func stop() -> void:
	_active = false
	for p in [_idle, _low, _high, _hum, _start]:
		p.stop()

func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))

## rpm 0..1 from the gearbox, load 0..1 (throttle on), speed01 for the electric hum.
func update(dt: float, rpm: float, load_amount: float, speed01: float) -> void:
	if not _active:
		return
	var fade := 1.0
	if _started > 0.0:
		_started -= dt
		fade = clampf(1.0 - _started / 1.4, 0.0, 1.0)
	var v := volume * fade
	if kind == "electric":
		_hum.pitch_scale = 0.55 + speed01 * 1.6
		_hum.volume_db = _db(v * (0.35 + 0.4 * speed01 + 0.15 * load_amount))
		for p in [_idle, _low, _high]:
			p.volume_db = -80.0
		return
	_hum.volume_db = -80.0
	var mul := 1.0
	var top := 128.0
	match kind:
		"sports": mul = 1.18; top = 150.0
		"truck": mul = 0.72; top = 95.0
		"tractor": mul = 0.62; top = 70.0
	var f := (42.0 + rpm * top) * mul
	var w_idle := 1.0 - smoothstep(48.0 * mul, 62.0 * mul, f)
	var w_high := smoothstep(78.0 * mul, 100.0 * mul, f)
	var w_low := clampf(1.0 - w_idle - w_high, 0.0, 1.0)
	if kind == "tractor":
		# a tractor putters: mostly the idle recording, pitched up
		w_idle = 1.0 - smoothstep(0.5, 0.9, rpm) * 0.5
		w_low = 1.0 - w_idle
		w_high = 0.0
	var loud := v * (0.55 + 0.3 * load_amount + 0.25 * rpm)
	_idle.pitch_scale = clampf(f / F_IDLE, 0.5, 2.6)
	_low.pitch_scale = clampf(f / F_LOW, 0.5, 2.6)
	_high.pitch_scale = clampf(f / F_HIGH, 0.5, 2.6)
	_idle.volume_db = _db(loud * sqrt(w_idle) * 0.9)
	_low.volume_db = _db(loud * sqrt(w_low))
	_high.volume_db = _db(loud * sqrt(w_high) * (1.1 if kind == "sports" else 0.95))
