class_name EngineAudio
extends Node
## Petrol engine sound made of loops recorded at different revs (a real idle
## recording from Kenney, CC0, and loops from tools/engine_synth.py for the
## higher revs). Only the two loops nearest the current revs play, cross-faded,
## and each is only nudged a little in pitch, so it never sounds squeaky.
## Easing off the throttle makes it quieter and softer (the filter closes).
## Each engine type uses its own rev range and tone; the electric car hums.

const S := "res://assets/sounds/"
## [file, revs (rpm) the loop was made at]
const LAYERS := [
	["engine/engine_idle_kenney.wav", 840.0],
	["engine/engine_1500.wav", 1500.0],
	["engine/engine_2200.wav", 2200.0],
	["engine/engine_3000.wav", 3000.0],
	["engine/engine_3900.wav", 3900.0],
	["engine/engine_4900.wav", 4900.0],
	["engine/engine_6000.wav", 6000.0],
]

var kind := "car"
var volume := 0.8
var rpm_now := 840.0        # for tests
var _players: Array = []
var _hum: AudioStreamPlayer
var _start: AudioStreamPlayer
var _bus := 0
var _lp: AudioEffectLowPassFilter
var _cut := 7000.0
var _cut_now := 7000.0
var _started := 0.0
var _active := false
var _load := 0.0
var _range := Vector2(850.0, 5600.0)

func _ready() -> void:
	_bus = AudioServer.bus_count
	AudioServer.add_bus(_bus)
	AudioServer.set_bus_name(_bus, "Engine")
	AudioServer.set_bus_send(_bus, "Master")
	_lp = AudioEffectLowPassFilter.new()
	_lp.cutoff_hz = 9000.0
	AudioServer.add_bus_effect(_bus, _lp)
	for l in LAYERS:
		_players.append(_loop(l[0]))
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
	st.loop_end = int(st.get_length() * st.mix_rate)
	p.stream = st
	p.bus = "Engine"
	p.volume_db = -80.0
	add_child(p)
	return p

func set_kind(k: String) -> void:
	kind = k
	match kind:
		"truck":
			_cut = 1600.0
			_range = Vector2(650.0, 3000.0)
		"tractor":
			_cut = 2200.0
			_range = Vector2(600.0, 2100.0)
		"sports":
			_cut = 11000.0
			_range = Vector2(950.0, 6600.0)
		"electric":
			_cut = 9000.0
		_:
			_cut = 7000.0
			_range = Vector2(850.0, 5600.0)

func start(play_starter := true) -> void:
	_active = true
	if play_starter and kind != "electric":
		_start.volume_db = linear_to_db(maxf(volume * 0.8, 0.001))
		_start.play()
		_started = 1.4
	for p in _players + [_hum]:
		if not p.playing:
			p.play()

func stop() -> void:
	_active = false
	for p in _players + [_hum, _start]:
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
		for p in _players:
			p.volume_db = -80.0
		return
	_hum.volume_db = -80.0
	_load = lerpf(_load, load_amount, minf(1.0, dt * 6.0)) if dt > 0.0 else load_amount
	var r := lerpf(_range.x, _range.y, clampf(rpm, 0.0, 1.15))
	rpm_now = r
	# which two loops: the one below the revs and the one above
	var i := 0
	while i < LAYERS.size() - 2 and r > float(LAYERS[i + 1][1]):
		i += 1
	var r0: float = LAYERS[i][1]
	var r1: float = LAYERS[i + 1][1]
	var t := clampf((r - r0) / (r1 - r0), 0.0, 1.0)
	var loud := v * (0.5 + 0.35 * _load + 0.2 * clampf(rpm, 0.0, 1.0))
	for k in _players.size():
		var p: AudioStreamPlayer = _players[k]
		var w := 0.0
		if k == i:
			w = cos(t * PI * 0.5)
		elif k == i + 1:
			w = sin(t * PI * 0.5)
		if w < 0.01:
			p.volume_db = -80.0
			continue
		p.pitch_scale = clampf(r / float(LAYERS[k][1]), 0.6, 1.6)
		p.volume_db = _db(loud * w)
	# off the throttle the engine sounds softer and rounder
	var want_cut := _cut * (0.45 + 0.55 * _load)
	_cut_now = lerpf(_cut_now, want_cut, minf(1.0, dt * 5.0)) if dt > 0.0 else want_cut
	_lp.cutoff_hz = _cut_now
