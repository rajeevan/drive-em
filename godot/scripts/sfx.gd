class_name Sfx
extends Node
## One-shot sound effects with a small pool of players, so sounds can overlap.

const S := "res://assets/sounds/"
const FILES := {
	"boing1": "oculus/boing1.wav", "boing2": "oculus/boing2.wav", "boing3": "oculus/boing3.wav", "boing4": "oculus/boing4.wav",
	"shift": "oculus/shift.wav", "star": "engine/star_soft.wav", "star_big": "oculus/star.wav", "coin": "oculus/coin.wav", "powerup": "oculus/powerup.wav",
	"powerup2": "oculus/powerup2.wav", "victory": "oculus/victory.wav", "levelup": "oculus/levelup.wav",
	"banjo": "oculus/banjo.wav", "banjo2": "oculus/banjo2.wav", "sheep": "oculus/sheep.wav", "pig": "oculus/pig.wav",
	"dog": "oculus/dog.wav", "horse": "oculus/horse.wav", "laugh": "oculus/laugh.wav", "laugh2": "oculus/laugh2.wav",
	"whoosh": "oculus/whoosh.wav", "swoosh": "oculus/swoosh.wav", "click": "oculus/click.wav", "open": "oculus/open.wav",
	"close": "oculus/close.wav", "bubbles": "oculus/bubbles.wav", "door": "oculus/door.wav", "plop": "oculus/plop.wav",
	"burp": "oculus/burp.wav", "snare": "oculus/snare.wav",
	"horn_beep": "synth/horn_beep.wav", "horn_trumpet": "synth/horn_trumpet.wav", "quack": "synth/quack.wav",
	"moo": "synth/moo.wav", "siren_short": "synth/siren_short.wav",
	"siren_fire": "synth/siren_fire.wav", "siren_amb": "synth/siren_amb.wav", "air_horn": "synth/air_horn.wav",
	"tractor_horn": "synth/tractor_horn.wav", "icecream_chime": "synth/icecream_chime.wav", "reverse_beep": "synth/reverse_beep.wav",
	"brake_squeak": "engine/brake.wav", "balloon_pop": "synth/balloon_pop.wav", "wheee": "synth/wheee.wav",
	"land": "synth/land.wav", "splash": "synth/splash.wav", "heart": "synth/heart.wav", "cluck": "synth/cluck.wav",
	"boost": "synth/boost.wav", "caught": "synth/caught.wav",
	"ghost_pop": "synth/ghost_pop.wav", "spooky_horn": "synth/spooky_horn.wav",
	"glug": "synth/glug.wav", "ding": "synth/ding.wav", "uhoh": "synth/uhoh.wav", "doorbell": "synth/doorbell.wav",
}
## Random funny horns
const HORNS := ["horn_beep", "horn_beep", "quack", "moo", "horn_trumpet", "sheep", "pig", "dog", "horse", "laugh", "burp"]

var volume := 0.9
var _streams := {}
var _pool: Array = []
var _next := 0
var _skid: AudioStreamPlayer
var _last_played := {}

func _ready() -> void:
	for k in FILES:
		_streams[k] = load(S + FILES[k])
	for i in 12:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in 3:
		_streams["hoof%d" % (i + 1)] = _make_hoof(i)
	_skid = AudioStreamPlayer.new()
	var st: AudioStreamWAV = load(S + "engine/skid_kenney.wav").duplicate()
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = int(st.get_length() * st.mix_rate) - 1
	_skid.stream = st
	_skid.volume_db = -80.0
	add_child(_skid)

## Plays a sound. min_gap stops the same sound machine-gunning.
func play(name: String, vol := 1.0, pitch := 1.0, min_gap := 0.0) -> AudioStreamPlayer:
	if not _streams.has(name):
		return null
	var now := Time.get_ticks_msec() / 1000.0
	if min_gap > 0.0 and now - float(_last_played.get(name, -10.0)) < min_gap:
		return null
	_last_played[name] = now
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[name]
	p.volume_db = linear_to_db(maxf(volume * vol, 0.0001))
	p.pitch_scale = pitch
	p.play()
	return p

func horn() -> String:
	var h: String = HORNS[randi() % HORNS.size()]
	play(h, 1.0, randf_range(0.95, 1.08))
	return h

func boing(strength: float) -> void:
	var names := ["boing1", "boing2", "boing3", "boing4"]
	play(names[randi() % names.size()], clampf(0.5 + strength / 20.0, 0.4, 1.0), randf_range(0.9, 1.15), 0.15)

func skid(on: bool, amount := 1.0) -> void:
	if on:
		if not _skid.playing:
			_skid.play()
		_skid.volume_db = linear_to_db(maxf(volume * 0.35 * amount, 0.0001))
	elif _skid.playing:
		_skid.stop()


## A soft wooden "clop" for a hoof, made from two quickly fading tones and a
## tiny burst of noise (three slightly different ones, so a gallop is not a machine gun).
func _make_hoof(variant: int) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.16)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 100 + variant
	var f1 := 210.0 + variant * 25.0
	var f2 := 480.0 + variant * 40.0
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var tone := sin(TAU * f1 * t) * exp(-t * 38.0) * 0.7 + sin(TAU * f2 * t) * exp(-t * 60.0) * 0.4
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.35
		var click := lp * exp(-t * 180.0) * 0.8
		var v := clampf((tone + click) * 0.8, -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
