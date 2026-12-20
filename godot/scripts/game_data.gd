class_name GameData
## Shared constants: the car catalogue, paint colours, zones.

const K := "res://assets/kenney/"

## Cars the child can pick. "stars" = total stars needed to unlock.
## "paint": true if the body colour can be changed. "engine": default engine sound.
const CARS := [
	{"id": "sedan", "label": "Family car", "model": "res://assets/cars/rally/street_wagon_rapadura", "len": 5.1, "paint_mat": "Body", "stars": 0, "paint": true, "engine": "car"},
	{"id": "hatch", "label": "Zippy", "model": "res://assets/cars/rally/street_hatchback_rastilho", "len": 4.6, "paint_mat": "Body", "stars": 0, "paint": true, "engine": "sports"},
	{"id": "suv", "label": "Jeep", "model": "res://assets/cars/rally/rally_suv_citrino", "len": 5.1, "stars": 0, "paint": false, "engine": "car"},
	{"id": "taxi", "label": "Taxi", "model": "car/taxi", "stars": 10, "paint": false, "engine": "car"},
	{"id": "pickup", "label": "Pick-up", "model": "res://assets/cars/rally/rally_pickup_cuscuz", "len": 5.5, "stars": 15, "paint": false, "engine": "truck"},
	{"id": "icecream", "label": "Ice cream van", "model": "res://assets/cars/toy/icecream_pink", "len": 5.0, "stars": 20, "paint": false, "engine": "truck"},
	{"id": "tractor", "label": "Tractor", "model": "car/tractor", "stars": 30, "paint": false, "engine": "tractor"},
	{"id": "fire", "label": "Fire truck", "model": "res://assets/cars/toy/fire_red", "len": 6.0, "stars": 45, "paint": false, "engine": "truck"},
	{"id": "monster", "label": "Monster truck", "model": "res://assets/cars/toy/monster_orange", "len": 4.8, "stars": 55, "paint": false, "engine": "truck"},
	{"id": "ambulance", "label": "Ambulance", "model": "car/ambulance", "stars": 65, "paint": false, "engine": "truck"},
	{"id": "race", "label": "Muscle car", "model": "res://assets/cars/toy/muscle_blue", "len": 4.6, "stars": 75, "paint": false, "engine": "sports"},
	{"id": "bathtub", "label": "Bathtub", "model": "furniture/bathtub", "stars": 90, "paint": false, "engine": "tractor", "extra": "bathtub"},
	{"id": "rallyvan", "label": "Rally van", "model": "res://assets/cars/rally/rally_van_cafune", "len": 5.3, "stars": 100, "paint": false, "engine": "car"},
	{"id": "future", "paint_cell": [15, 1], "label": "Space racer", "model": "car/race-future", "stars": 110, "paint": true, "engine": "electric"},
	{"id": "garbage", "label": "Bin lorry", "model": "car/garbage-truck", "stars": 130, "paint": false, "engine": "truck"},
]
## What you ride on the Open Sea.
const BOATS := [
	{"id": "jetski", "label": "Jet ski", "model": "watercraft/boat-speed-g", "len": 4.0, "stars": 0, "paint": false, "engine": "sports", "boat": true, "extra": "jetski"},
	{"id": "boat", "label": "Speed boat", "model": "watercraft/boat-speed-j", "len": 6.2, "stars": 0, "paint": false, "engine": "truck", "boat": true},
]

static func boat_by_id(id: String) -> Dictionary:
	for b in BOATS:
		if b.id == id:
			return b
	return BOATS[0]

const POLICE_MODEL := "res://assets/cars/toy/police_classic"
const POLICE_LEN := 4.7
const ROBBER_MODEL := "res://assets/cars/rally/street_coupe_dengo"
const ROBBER_LEN := 4.9

## Full path of a car model: Kenney kit models are given relative to K.
static func model_path(m: String) -> String:
	return (m if m.begins_with("res://") else K + m) + ".glb"

const COLOURS := [
	Color("f03a32"), Color("ff8c00"), Color("ffd000"), Color("3cc84a"), Color("19b5f0"),
	Color("3a6dff"), Color("b15cff"), Color("ff6fb5"), Color("ffffff"), Color("333744"),
]

const ENGINES := ["auto", "car", "sports", "truck", "tractor", "electric"]
const ENGINE_LABELS := {"auto": "Match car", "car": "Car", "sports": "Sports", "truck": "Big truck", "tractor": "Tractor", "electric": "Electric"}

enum Zone { TOWN, CANDY, SAFARI, FARM, BEACH }
const ZONE_LABELS := ["Toy Town", "Candy Land", "Safari Park", "Happy Farm", "Sunny Beach"]
const ZONE_GROUND := [Color("7bd389"), Color("ffb3d9"), Color("c8d96f"), Color("9ad45f"), Color("f6e3a1")]

static func zone_at(x: float, z: float) -> int:
	if absf(x) < 80.0 and absf(z) < 80.0:
		return Zone.TOWN
	if x >= 0.0 and z >= 0.0:
		return Zone.CANDY
	if x < 0.0 and z >= 0.0:
		return Zone.SAFARI
	if x < 0.0 and z < 0.0:
		return Zone.FARM
	return Zone.BEACH

static func car_by_id(id: String) -> Dictionary:
	for c in CARS:
		if c.id == id:
			return c
	return CARS[0]

## Things to buy in the garage with stars.
const GARAGE := [
	{"id": "roof_star", "label": "Roof star", "cost": 5},
	{"id": "number", "label": "Race number", "cost": 8},
	{"id": "spoiler", "label": "Spoiler", "cost": 10},
	{"id": "flames", "label": "Flames", "cost": 15},
	{"id": "gold_wheels", "label": "Gold wheels", "cost": 20},
	{"id": "neon", "label": "Neon glow", "cost": 25},
]

