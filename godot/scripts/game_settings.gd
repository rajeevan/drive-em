class_name GameSettings
extends RefCounted
## Everything the settings menu changes, saved between plays.

const PATH := "user://settings.cfg"

var dial_on_right := false
var engine_volume := 0.8
var effects_volume := 0.9
var music_volume := 0.5
var zoom := 1.0
var gamepad := false      # gamepad-style buttons instead of the dial
var engine_sound := "auto"
var car_id := "sedan"
var colour := 0
var police_mode := false
var total_stars := 0
var unlock_all := false
var music_on := true
var pretty := false
## Off: north stays up and the car turns on screen (kinder on the eyes). On: the map turns with the car.
var turn_view := false
## City Rider: a low camera close behind the car, looking far ahead (the map turns too).
var rider_view := false
## Graphics: -1 auto, 0 low, 1 medium, 2 high. Auto starts at medium and steps
## down by itself (auto_level) if the game runs slowly on this device.
var quality := -1
var auto_level := 1
## Which map: one of World.MAPS.
var map := "town"
## Open worlds are laid out from this number; "New town" picks a fresh one (7 = the original).
var map_seed := 7
## On the Open Sea: "jetski" or "boat".
var boat_id := "jetski"
var horse_id := "chestnut"
var race_track := "park"
var kart_animal := "dog"
## Fuel: the tank starts full and slowly empties; fuel stations fill it up.
var fuel_on := true
## Maths game: answers float on the map instead of stars.
var maths_on := false
var maths_add := true
var maths_sub := true
var maths_mul := false
var maths_min := 0
var maths_max := 10
## Which times tables (1-10) the multiply sums use.
var maths_tables := [2, 5, 10]
## Delivery jobs in town (a game mode, like police chase).
var delivery_mode := false
## Weather: "sunny", "rain", "snow" or "changes" (it changes by itself now and then).
var weather := "sunny"
## Time of day: "day", "night" or "changes" (day and night take turns).
var daytime := "day"
## The car you had before the Ghost Town put you in the Bat-mobile.
var prev_car := ""
## Garage: stars spent, things bought, and which bought things are fitted.
var stars_spent := 0
var garage_owned := []
var garage_on := []

func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	dial_on_right = cf.get_value("s", "dial_on_right", dial_on_right)
	engine_volume = cf.get_value("s", "engine_volume", engine_volume)
	effects_volume = cf.get_value("s", "effects_volume", effects_volume)
	music_volume = cf.get_value("s", "music_volume", music_volume)
	zoom = cf.get_value("s", "zoom", zoom)
	engine_sound = cf.get_value("s", "engine_sound", engine_sound)
	if not GameData.ENGINES.has(engine_sound):
		engine_sound = "auto"
	car_id = cf.get_value("s", "car_id", car_id)
	colour = cf.get_value("s", "colour", colour)
	police_mode = cf.get_value("s", "police_mode", police_mode)
	total_stars = cf.get_value("s", "total_stars", total_stars)
	unlock_all = cf.get_value("s", "unlock_all", unlock_all)
	music_on = cf.get_value("s", "music_on", music_on)
	pretty = cf.get_value("s", "pretty", pretty)
	turn_view = cf.get_value("s", "turn_view", turn_view)
	rider_view = cf.get_value("s", "rider_view", rider_view)
	quality = cf.get_value("s", "quality", quality)
	auto_level = cf.get_value("s", "auto_level", auto_level)
	map = cf.get_value("s", "map", map)
	for k in ["delivery_mode", "weather", "daytime", "stars_spent", "garage_owned", "garage_on", "fuel_on", "maths_on", "maths_add", "maths_sub", "maths_mul", "maths_min", "maths_max", "maths_tables", "map_seed", "boat_id", "horse_id", "race_track", "kart_animal", "gamepad", "prev_car"]:
		set(k, cf.get_value("s", k, get(k)))
	if not map in World.MAPS:
		map = "town"

func save() -> void:
	var cf := ConfigFile.new()
	for k in ["dial_on_right", "engine_volume", "effects_volume", "music_volume", "zoom", "engine_sound",
			"car_id", "colour", "police_mode", "total_stars", "unlock_all", "music_on", "pretty", "turn_view", "rider_view", "map", "quality", "auto_level",
			"delivery_mode", "weather", "daytime", "stars_spent", "garage_owned", "garage_on",
			"fuel_on", "maths_on", "maths_add", "maths_sub", "maths_mul", "maths_min", "maths_max", "maths_tables", "map_seed", "boat_id", "horse_id", "race_track", "kart_animal", "gamepad", "prev_car"]:
		cf.set_value("s", k, get(k))
	cf.save(PATH)

func effective_quality() -> int:
	return clampi(auto_level if quality < 0 else quality, 0, 2)

## Stars you can still spend in the garage (cars unlock by stars collected, so
## spending never locks a car again).
func coins() -> int:
	return maxi(0, total_stars - stars_spent)

func garage_has(id: String) -> bool:
	return garage_on.has(id) and garage_owned.has(id)

func is_unlocked(car: Dictionary) -> bool:
	return unlock_all or total_stars >= int(car.stars)

## Cars play the chosen sound (A to F); trucks, tractor, vans, boats and the
## space racer always keep their own real-world engine.
func engine_for_car() -> String:
	if map == "sea":
		return GameData.boat_by_id(boat_id).engine
	var own: String = GameData.car_by_id(car_id).engine
	if map == "race":
		own = "supercar"
	elif police_mode:
		own = "v8"
	if engine_sound != "auto" and GameData.ENGINES.has(own) and GameData.ENGINES.has(engine_sound):
		return engine_sound
	return own
