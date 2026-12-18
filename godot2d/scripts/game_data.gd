class_name GameData
## Shared constants: the car catalogue, paint colours, zones.

const K := "res://assets/kenney/"

## Cars the child can pick. "stars" = total stars needed to unlock.
## "paint": true if the body colour can be changed. "engine": default engine sound.
const CARS := [
	{"id": "sedan", "paint_cell": [13, 1], "label": "Family car", "model": "car/sedan", "stars": 0, "paint": true, "engine": "car"},
	{"id": "hatch", "paint_cell": [7, 1], "label": "Zippy", "model": "car/hatchback-sports", "stars": 0, "paint": true, "engine": "sports"},
	{"id": "suv", "paint_cell": [7, 1], "label": "Jeep", "model": "car/suv", "stars": 0, "paint": true, "engine": "car"},
	{"id": "taxi", "label": "Taxi", "model": "car/taxi", "stars": 10, "paint": false, "engine": "car"},
	{"id": "icecream", "paint_cell": [15, 1], "label": "Ice cream van", "model": "car/van", "stars": 20, "paint": true, "engine": "truck", "extra": "icecream"},
	{"id": "tractor", "label": "Tractor", "model": "car/tractor", "stars": 30, "paint": false, "engine": "tractor"},
	{"id": "fire", "label": "Fire truck", "model": "car/firetruck", "stars": 45, "paint": false, "engine": "truck"},
	{"id": "ambulance", "label": "Ambulance", "model": "car/ambulance", "stars": 60, "paint": false, "engine": "truck"},
	{"id": "race", "paint_cell": [13, 1], "label": "Race car", "model": "car/race", "stars": 75, "paint": true, "engine": "sports"},
	{"id": "bathtub", "label": "Bathtub", "model": "furniture/bathtub", "stars": 90, "paint": false, "engine": "tractor", "extra": "bathtub"},
	{"id": "future", "paint_cell": [15, 1], "label": "Space racer", "model": "car/race-future", "stars": 110, "paint": true, "engine": "electric"},
	{"id": "garbage", "label": "Bin lorry", "model": "car/garbage-truck", "stars": 130, "paint": false, "engine": "truck"},
]
const POLICE_MODEL := "car/police"
const ROBBER_MODEL := "car/sedan-sports"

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
