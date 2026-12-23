class_name GameData
## Shared constants: the car catalogue, paint colours, zones.

const K := "res://assets/kenney/"

## Cars the child can pick. "stars" = total stars needed to unlock.
## "paint": true if the body colour can be changed. "engine": default engine sound.
const CARS := [
	{"id": "sedan", "label": "Family car", "model": "res://assets/cars/rally/street_wagon_rapadura", "len": 5.1, "paint_mat": "Body", "stars": 0, "paint": true, "engine": "family4"},
	{"id": "hatch", "label": "Zippy", "model": "res://assets/cars/rally/street_hatchback_rastilho", "len": 4.6, "paint_mat": "Body", "stars": 0, "paint": true, "engine": "boxer4"},
	{"id": "suv", "label": "Jeep", "model": "res://assets/cars/rally/rally_suv_citrino", "len": 5.1, "stars": 0, "paint": false, "engine": "inline6"},
	{"id": "taxi", "label": "Taxi", "model": "car/taxi", "stars": 10, "paint": false, "engine": "family4"},
	{"id": "pickup", "label": "Pick-up", "model": "res://assets/cars/rally/rally_pickup_cuscuz", "len": 5.5, "stars": 15, "paint": false, "engine": "van"},
	{"id": "icecream", "label": "Ice cream van", "model": "res://assets/cars/toy/icecream_pink", "len": 5.0, "stars": 20, "paint": false, "engine": "van"},
	{"id": "tractor", "label": "Tractor", "model": "car/tractor", "stars": 30, "paint": false, "engine": "tractor"},
	{"id": "fire", "label": "Fire truck", "model": "res://assets/cars/toy/fire_red", "len": 6.0, "stars": 45, "paint": false, "engine": "diesel"},
	{"id": "monster", "label": "Monster truck", "model": "res://assets/cars/toy/monster_orange", "len": 4.8, "stars": 55, "paint": false, "engine": "monster"},
	{"id": "ambulance", "label": "Ambulance", "model": "car/ambulance", "stars": 65, "paint": false, "engine": "van"},
	{"id": "race", "label": "Muscle car", "model": "res://assets/cars/toy/muscle_blue", "len": 4.6, "stars": 75, "paint": false, "engine": "hotrod"},
	{"id": "rallyvan", "label": "Rally van", "model": "res://assets/cars/rally/rally_van_cafune", "len": 5.3, "stars": 100, "paint": false, "engine": "boxer4"},
	{"id": "future", "paint_cell": [15, 1], "label": "Space racer", "model": "car/race-future", "stars": 110, "paint": true, "engine": "electric"},
	{"id": "batmobile", "label": "Bat-mobile", "model": "res://assets/cars/toy/muscle_blue", "len": 4.8, "stars": 0, "paint": false, "engine": "v8", "extra": "bat"},
	{"id": "garbage", "label": "Bin lorry", "model": "car/garbage-truck", "stars": 130, "paint": false, "engine": "diesel"},
]
## What you ride on the Open Sea.
const BOATS := [
	{"id": "jetski", "label": "Jet ski", "model": "watercraft/boat-speed-g", "len": 4.0, "stars": 0, "paint": false, "engine": "boxer4", "boat": true, "extra": "jetski"},
	{"id": "boat", "label": "Speed boat", "model": "watercraft/boat-speed-j", "len": 6.2, "stars": 0, "paint": false, "engine": "van", "boat": true},
]

## What you ride in the Wetland (see HorseModel).
const HORSES := [
	{"id": "chestnut", "label": "Chestnut", "horse": "chestnut", "len": 3.0, "stars": 0, "paint": false},
	{"id": "grey", "label": "Dapple grey", "horse": "grey", "len": 3.0, "stars": 0, "paint": false},
	{"id": "palomino", "label": "Palomino", "horse": "palomino", "len": 3.0, "stars": 0, "paint": false},
]

static func horse_by_id(id: String) -> Dictionary:
	for h in HORSES:
		if h.id == id:
			return h
	return HORSES[0]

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

## Engine sounds a kid can choose for cars (A to F). Trucks, tractor, vans and
## the space racer always keep their own real-world sound.
const ENGINES := ["auto", "boxer4", "family4", "inline6", "v8", "hotrod", "supercar"]
const ENGINE_LABELS := {"auto": "Match car", "boxer4": "A  Rally", "family4": "B  Family", "inline6": "C  Smooth six", "v8": "D  V8", "hotrod": "E  Hot rod", "supercar": "F  Supercar"}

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

