class_name RaceConfig
extends Resource
## Everything chosen before a race starts: the map, the petrol and who sits in each seat.
## A setup menu or an online lobby fills one in; RaceSession plays it.

## Seat controller kinds. Only local humans exist so far; "bot" and "network" come later.
const CONTROLLER_LOCAL_HUMAN := "local_human"

const DRIVERS := [
	{"name": "Rusty Gasket", "color": Color("ff5a4e"), "helmet": Color("ffd23f")},
	{"name": "Penny Pitstop", "color": Color("3d8bfd"), "helmet": Color("ffffff")},
	{"name": "Vroom Vroomski", "color": Color("a855f7"), "helmet": Color("7cc46a")},
	{"name": "Dotty Diesel", "color": Color("f97316"), "helmet": Color("3d8bfd")},
]

@export_file("*.json") var map_path := "res://maps/cliffside.json"
@export var start_fuel := 120
## 0 keeps the map's own lap count.
@export var laps := 0
## One entry per seat: {"name", "color", "helmet", "controller"}.
@export var seats: Array[Dictionary] = []


## A race with the first `player_count` default drivers, all playing on this computer.
static func local_hot_seat(player_count: int) -> RaceConfig:
	var config := RaceConfig.new()
	for i in clampi(player_count, 1, DRIVERS.size()):
		var seat: Dictionary = DRIVERS[i].duplicate()
		seat["controller"] = CONTROLLER_LOCAL_HUMAN
		config.seats.append(seat)
	return config
