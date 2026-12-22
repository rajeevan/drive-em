class_name Parental
extends RefCounted
## Parental play-time limit: how many minutes a child may play in each 12-hour
## period, protected by a 4-digit PIN. The time is counted while the game is
## open. When it runs out the game shows a "time for a break" screen until the
## 12 hours are over, or until a grown-up enters the PIN and gives fresh time.
##
## Kept in the app's CACHE folder on purpose: clearing the app's cache (or its
## storage) in Android settings removes the PIN and the limit, which is the way
## back in if the PIN is forgotten. Stars and settings are kept elsewhere.

const PERIOD := 12.0 * 3600.0
const CHOICES := [0, 15, 30, 45, 60, 90, 120, 180]   # minutes; 0 = no limit

var path := OS.get_cache_dir().path_join("little_drivers_parental.cfg")
var pin_hash := ""
var limit_min := 0
var window_start := 0.0     # unix time the current 12 hours began
var used := 0.0             # seconds played in this window
var _save_in := 0.0
var _warned := {}

func load_state() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	pin_hash = cf.get_value("p", "pin", "")
	limit_min = int(cf.get_value("p", "limit", 0))
	window_start = float(cf.get_value("p", "start", 0.0))
	used = float(cf.get_value("p", "used", 0.0))

func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("p", "pin", pin_hash)
	cf.set_value("p", "limit", limit_min)
	cf.set_value("p", "start", window_start)
	cf.set_value("p", "used", used)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	cf.save(path)

static func now() -> float:
	return Time.get_unix_time_from_system()

func has_pin() -> bool:
	return pin_hash != ""

static func _hash(pin: String) -> String:
	return ("little-drivers:" + pin).sha256_text()

func set_pin(pin: String) -> void:
	pin_hash = _hash(pin)
	save()

func check_pin(pin: String) -> bool:
	return has_pin() and _hash(pin) == pin_hash

func active() -> bool:
	return has_pin() and limit_min > 0

func set_limit(minutes: int) -> void:
	limit_min = minutes
	fresh_time()

## A grown-up gives a fresh allowance: a new 12 hours starting now.
func fresh_time() -> void:
	window_start = now()
	used = 0.0
	_warned.clear()
	save()

## Starts a new 12 hours once the old ones are over.
func _roll(t: float) -> void:
	if window_start <= 0.0 or t - window_start >= PERIOD:
		window_start = t
		used = 0.0
		_warned.clear()

func seconds_left() -> float:
	if not active():
		return INF
	_roll(now())
	return maxf(0.0, limit_min * 60.0 - used)

func locked() -> bool:
	return active() and seconds_left() <= 0.0

## Unix time when the 12 hours are over (and play time comes back by itself).
func unlock_time() -> float:
	return window_start + PERIOD

## Count playing time. Returns "5" / "1" when a warning should show, "up" when time just ran out.
func tick(dt: float) -> String:
	if not active():
		return ""
	var was_locked := locked()
	if not was_locked:
		used += clampf(dt, 0.0, 0.5)
	_save_in -= dt
	if _save_in <= 0.0:
		_save_in = 10.0
		save()
	var left := seconds_left()
	if left <= 0.0 and not was_locked:
		save()
		return "up"
	for m in [5, 1]:
		if left <= m * 60.0 and left > 0.0 and not _warned.has(m) and limit_min > m:
			_warned[m] = true
			return str(m)
	return ""

static func clock(t: float) -> String:
	var d := Time.get_datetime_dict_from_unix_time(int(t + Time.get_time_zone_from_system().bias * 60))
	var h: int = d.hour
	var ampm := "AM" if h < 12 else "PM"
	h = h % 12
	if h == 0:
		h = 12
	return "%d:%02d %s" % [h, d.minute, ampm]
