class_name EngineAudio
extends Node
## Engine sound made of loops recorded at steady revs (Stunt Rally's engine set
## by CryHam, CC BY 4.0, recorded in engine-sim; see assets/sounds/engines).
## Only the two loops nearest the current revs play, cross-faded, each nudged a
## little in pitch. Easing off the throttle makes it quieter and softer.
## Every kind has its own recordings, rev range and tone; the electric car hums.

const S := "res://assets/sounds/"
## kind: files = engines/<set>/<rpm>.wav, range = revs at rpm 0..1, cut = brightest tone
const KINDS := {
	"boxer4":   {"set": "boxer4",   "rpms": [1000, 2000, 3000, 4000, 5000, 6000, 7000], "range": Vector2(900, 5800), "cut": 9000.0, "gain": 1.0},
	"family4":  {"set": "family4",  "rpms": [1000, 2000, 3000, 4000, 5000, 6000], "range": Vector2(850, 5000), "cut": 8000.0, "gain": 1.0},
	"inline6":  {"set": "inline6",  "rpms": [1000, 2000, 3000, 4000, 5000, 6000, 7000], "range": Vector2(850, 6000), "cut": 9000.0, "gain": 1.0},
	"v8":       {"set": "v8",       "rpms": [1000, 2000, 3000, 4000, 5000, 6000, 7000], "range": Vector2(850, 5800), "cut": 9000.0, "gain": 1.0},
	"hotrod":   {"set": "hotrod",   "rpms": [1000, 2000, 3000, 4000, 5000, 6000, 7000], "range": Vector2(900, 5800), "cut": 9000.0, "gain": 1.0},
	"supercar": {"set": "supercar", "rpms": [1000, 2000, 3000, 4000, 5000, 6000, 7000, 8000], "range": Vector2(1000, 7600), "cut": 11000.0, "gain": 1.0},
	"van":      {"set": "van",      "rpms": [1000, 2000, 3000, 4000, 5000], "range": Vector2(800, 4200), "cut": 6000.0, "gain": 1.0},
	"monster":  {"set": "v8",       "rpms": [1000, 2000, 3000, 4000, 5000, 6000, 7000], "range": Vector2(750, 4600), "cut": 4500.0, "gain": 1.1},
	"diesel":   {"set": "diesel",   "rpms": [630, 1000, 1500, 2000, 2350], "range": Vector2(520, 2300), "cut": 5000.0, "gain": 1.0},
	"tractor":  {"set": "diesel",   "rpms": [630, 1000, 1500, 2000, 2350], "range": Vector2(360, 1600), "cut": 2600.0, "gain": 1.1},
}
## Older saved kinds map onto the new recordings.
const OLD := {"car": "family4", "sports": "v8", "truck": "diesel"}

var kind := ""
var volume := 0.8
var rpm_now := 900.0        # for tests
var _players: Array = []
var _rpms: Array = []
var _hum: AudioStreamPlayer
var _start: AudioStreamPlayer
var _bus := 0
var _lp: AudioEffectLowPassFilter
var _cut := 9000.0
var _cut_now := 9000.0
var _gain := 1.0
var _started := 0.0
var _active := false
var _load := 0.0
var _range := Vector2(850.0, 5600.0)
var _preview := 0.0

func _ready() -> void:
	_bus = AudioServer.bus_count
	AudioServer.add_bus(_bus)
	AudioServer.set_bus_name(_bus, "Engine")
	AudioServer.set_bus_send(_bus, "Master")
	_lp = AudioEffectLowPassFilter.new()
	_lp.cutoff_hz = 9000.0
	AudioServer.add_bus_effect(_bus, _lp)
	_hum = _loop("synth/electric.wav")
	_start = AudioStreamPlayer.new()
	_start.stream = load(S + "oculus/engine_start.wav")
	_start.bus = "Engine"
	add_child(_start)
	set_kind("family4")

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
	k = OLD.get(k, k)
	if k != "electric" and not KINDS.has(k):
		k = "family4"
	if k == kind:
		return
	kind = k
	if kind == "electric":
		_cut = 9000.0
		return
	var d: Dictionary = KINDS[kind]
	_range = d.range
	_cut = d.cut
	_gain = d.gain
	# load this engine's recordings (only one engine is ever loaded)
	for p in _players:
		(p as Node).queue_free()
	_players.clear()
	_rpms = []
	for r in d.rpms:
		var p := _loop("engines/%s/%d.wav" % [d.set, r])
		_players.append(p)
		_rpms.append(float(r))
		if _active:
			p.play()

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

## A short rev so you can hear the engine you just picked (works while paused).
func preview() -> void:
	_preview = 2.8

func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))

## rpm 0..1 from the gearbox, load 0..1 (throttle on), speed01 for the electric hum.
func update(dt: float, rpm: float, load_amount: float, speed01: float) -> void:
	if not _active:
		return
	if _preview > 0.0:
		_preview -= dt
		var e := 2.8 - _preview           # time since the rev started
		if e > 0.5 and e < 1.5:
			rpm = (e - 0.5) * 0.85
			load_amount = 1.0
		elif e >= 1.5:
			rpm = maxf(0.0, 0.85 - (e - 1.5) * 0.9)
			load_amount = 0.0
		speed01 = rpm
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
	while i < _rpms.size() - 2 and r > float(_rpms[i + 1]):
		i += 1
	var r0: float = _rpms[i]
	var r1: float = _rpms[i + 1]
	var t := clampf((r - r0) / (r1 - r0), 0.0, 1.0)
	var loud := v * _gain * (0.5 + 0.3 * _load + 0.25 * clampf(rpm, 0.0, 1.0))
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
		p.pitch_scale = clampf(r / float(_rpms[k]), 0.45, 2.1)
		p.volume_db = _db(loud * w)
	# off the throttle the engine sounds softer and rounder
	var want_cut := _cut * (0.4 + 0.6 * _load)
	_cut_now = lerpf(_cut_now, want_cut, minf(1.0, dt * 5.0)) if dt > 0.0 else want_cut
	_lp.cutoff_hz = _cut_now
