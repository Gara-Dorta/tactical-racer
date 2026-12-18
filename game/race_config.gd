class_name RaceConfig
extends Resource
## Everything chosen before a race starts: the map, laps, petrol and who sits in each seat.
## The setup menu (or later an online lobby) fills one in; RaceSession plays it.

## Seat controller kinds; "network" comes later.
const CONTROLLER_LOCAL_HUMAN := "local_human"
const CONTROLLER_BOT := "bot"

const MAX_SEATS := 8
## Most laps the setup screen offers.
const MAX_LAPS := 5
## Petrol choices, easy to hard, and the default (the middle one). A short circuit has its own,
## cut to match: flat out, a race there uses about as much more than the default as on a long one.
const DEFAULT_START_FUEL := 230
const START_FUEL_OPTIONS := [260, DEFAULT_START_FUEL, 200]
const SHORT_START_FUEL_OPTIONS := [150, 135, 115]
## Car paint and helmet pairs a driver can pick from, one per driver. The paints are kept
## apart from each other and from the board's red, yellow and blue squares, so a car never
## blends into the track.
const LIVERIES := [
	{"color": Color("9b1030"), "helmet": Color("ffd23f")},
	{"color": Color("3d8bfd"), "helmet": Color("ffffff")},
	{"color": Color("a855f7"), "helmet": Color("7cc46a")},
	{"color": Color("f4f4f5"), "helmet": Color("e11d48")},
	{"color": Color("16a34a"), "helmet": Color("fdf3e1")},
	{"color": Color("f472b6"), "helmet": Color("2b2118")},
	{"color": Color("22d3ee"), "helmet": Color("9b1030")},
	{"color": Color("d9f23a"), "helmet": Color("a855f7")},
]
## Stored in English; screens show them through tr(), so each language has its own (see
## locale/). A name the player typed is not a message id and shows as typed.
const DEFAULT_NAMES := ["Rusty Gasket", "Penny Pitstop", "Vroom Vroomski", "Dotty Diesel",
	"Benny Bumper", "Clara Clutch", "Turbo Tilly", "Max Muffler"]
const SAVE_PATH := "user://last_race.tres"

@export_file("*.json") var map_path := "res://maps/volcano_bay.json"
## The ruleset's allowance: 230 cl.
@export var start_fuel := DEFAULT_START_FUEL
## 0 keeps the map's own lap count.
@export var laps := 0
## One entry per seat: {"name", "color", "helmet", "controller"}.
@export var seats: Array[Dictionary] = []


## The petrol choices on `track`, easy to hard.
static func fuel_options(track: Track) -> Array:
	return SHORT_START_FUEL_OPTIONS if track.short else START_FUEL_OPTIONS


## The default petrol on `track`.
static func default_fuel(track: Track) -> int:
	return fuel_options(track)[1]


## Which of LIVERIES paints a car `color`, or -1 if none does (a setup saved before a change).
static func livery_index(color: Color) -> int:
	for i in LIVERIES.size():
		if (LIVERIES[i]["color"] as Color).is_equal_approx(color):
			return i
	return -1


## A seat with the default name and livery for position `index`.
static func default_seat(index: int) -> Dictionary:
	var livery: Dictionary = LIVERIES[index % LIVERIES.size()]
	return {"name": DEFAULT_NAMES[index], "color": livery["color"],
		"helmet": livery["helmet"], "controller": CONTROLLER_LOCAL_HUMAN}


## The name seat `index` races under: what the player typed, or the default name if blank.
static func seat_name(seat: Dictionary, index: int) -> String:
	var typed := str(seat.get("name", "")).strip_edges()
	return typed if not typed.is_empty() else DEFAULT_NAMES[index]


## A race with the first `player_count` default drivers, all playing on this computer.
static func local_hot_seat(player_count: int) -> RaceConfig:
	var config := RaceConfig.new()
	for i in clampi(player_count, 1, MAX_SEATS):
		config.seats.append(default_seat(i))
	return config


## The setup used last time, or a two-player default.
static func load_last() -> RaceConfig:
	if ResourceLoader.exists(SAVE_PATH):
		var saved := ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as RaceConfig
		if saved and not saved.seats.is_empty():
			return saved
	return local_hot_seat(2)


## The setup as plain data (JSON-safe), for a saved game.
func to_dict() -> Dictionary:
	var seat_data := []
	for seat in seats:
		seat_data.append({"name": seat["name"], "color": (seat["color"] as Color).to_html(),
			"helmet": (seat["helmet"] as Color).to_html(),
			"controller": seat.get("controller", CONTROLLER_LOCAL_HUMAN)})
	return {"map_path": map_path, "start_fuel": start_fuel, "laps": laps, "seats": seat_data}


## Rebuilds a setup saved with to_dict().
static func from_dict(data: Dictionary) -> RaceConfig:
	var config := RaceConfig.new()
	config.map_path = str(data.get("map_path", config.map_path))
	config.start_fuel = int(data.get("start_fuel", config.start_fuel))
	config.laps = int(data.get("laps", 0))
	for seat: Dictionary in data.get("seats", []):
		config.seats.append({"name": str(seat["name"]), "color": Color.html(seat["color"]),
			"helmet": Color.html(seat["helmet"]),
			"controller": str(seat.get("controller", CONTROLLER_LOCAL_HUMAN))})
	return config


func save_as_last() -> void:
	ResourceSaver.save(self, SAVE_PATH)
