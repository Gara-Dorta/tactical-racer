class_name RaceConfig
extends Resource
## Everything chosen before a race starts: the map, laps, petrol and who sits in each seat.
## The setup menu (or later an online lobby) fills one in; RaceSession plays it.

## Seat controller kinds. A remote seat is played on another computer in an online race: its
## "peer" is the server's number for that player (the host is 1).
const CONTROLLER_LOCAL_HUMAN := "local_human"
const CONTROLLER_BOT := "bot"
const CONTROLLER_REMOTE := "remote"

const MAX_SEATS := 8
## Most laps the setup screen offers.
const MAX_LAPS := 5
## The petrol choice (an index into Track.fuel_options(), easy to hard) a race starts with by default.
const DEFAULT_FUEL_LEVEL := 1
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
const DEFAULT_MAP := "res://maps/volcano_bay.json"

@export_file("*.json") var map_path := DEFAULT_MAP
## Starting petrol: easy, default or hard (0..2), worth Track.fuel_options()[fuel_level] cl.
@export var fuel_level := DEFAULT_FUEL_LEVEL
## 0 keeps the map's own lap count.
@export var laps := 0
## One entry per seat: {"name", "livery" (an index into LIVERIES), "controller"}, and "peer"
## (int) for a remote seat.
@export var seats: Array[Dictionary] = []


## The petrol each car starts with on `track`, in cl.
func start_fuel(track: Track) -> int:
	var options := track.fuel_options()
	return options[clampi(fuel_level, 0, options.size() - 1)]


## The {"color", "helmet"} a seat's car wears.
static func livery_of(seat: Dictionary) -> Dictionary:
	return LIVERIES[seat["livery"]]


## The first of LIVERIES not in `taken`.
static func free_livery(taken: Array) -> int:
	for i in LIVERIES.size():
		if not taken.has(i):
			return i
	return 0


## A seat with the default name and livery for position `index`.
static func default_seat(index: int) -> Dictionary:
	return {"name": DEFAULT_NAMES[index], "livery": index % LIVERIES.size(), "controller": CONTROLLER_LOCAL_HUMAN}


## Seat `index` as saved, in today's form: a setup from before liveries were numbered stored
## the paint itself, which becomes its livery, or the seat's default one if no livery has it.
static func _upgrade_seat(seat: Dictionary, index: int) -> Dictionary:
	var livery := int(seat.get("livery", -1))
	if livery < 0 and seat.has("color"):
		var paint := Color(seat["color"]) if seat["color"] is Color else Color.html(str(seat["color"]))
		livery = LIVERIES.find_custom(func(l: Dictionary) -> bool: return (l["color"] as Color).is_equal_approx(paint))
	if livery < 0 or livery >= LIVERIES.size():
		livery = index % LIVERIES.size()
	var out := {"name": str(seat.get("name", "")), "livery": livery,
		"controller": str(seat.get("controller", CONTROLLER_LOCAL_HUMAN))}
	if seat.has("peer"):
		out["peer"] = int(seat["peer"])
	return out


## The first of `seats` driven by player `peer` at another computer, or -1.
static func seat_of_peer(seats_: Array[Dictionary], peer: int) -> int:
	return seats_.find_custom(func(seat: Dictionary) -> bool:
		return seat["controller"] == CONTROLLER_REMOTE and int(seat.get("peer", 0)) == peer)


## Changes the name (unless "") and livery (unless it is -1 or another of `seats` wears it) of
## player `peer`'s car in `seats`, as they asked. Returns whether anything changed.
static func update_player_seat(seats_: Array[Dictionary], peer: int, new_name: String, livery: int) -> bool:
	var index := seat_of_peer(seats_, peer)
	if index < 0:
		return false
	var seat := seats_[index]
	var before := seat.duplicate()
	if not new_name.is_empty():
		seat["name"] = new_name
	if livery >= 0 and livery < LIVERIES.size() \
			and not seats_.any(func(other: Dictionary) -> bool: return other["livery"] == livery):
		seat["livery"] = livery
	return seat != before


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


## The setup used last time, or a two-player default. If its circuit has been hidden since, the
## default circuit takes its place.
static func load_last() -> RaceConfig:
	if ResourceLoader.exists(SAVE_PATH):
		var saved := ResourceLoader.load(SAVE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as RaceConfig
		if saved and not saved.seats.is_empty():
			for i in saved.seats.size():
				saved.seats[i] = _upgrade_seat(saved.seats[i], i)
			if MapCatalog.index_of(saved.map_path) < 0:
				saved.map_path = DEFAULT_MAP
				saved.laps = 0
			return saved
	return local_hot_seat(2)


## The setup as plain data (JSON-safe), for a saved game.
func to_dict() -> Dictionary:
	var seat_data := seats.map(func(seat: Dictionary) -> Dictionary: return seat.duplicate())
	return {"map_path": map_path, "fuel_level": fuel_level, "laps": laps, "seats": seat_data}


## Rebuilds a setup saved with to_dict().
static func from_dict(data: Dictionary) -> RaceConfig:
	var config := RaceConfig.new()
	config.map_path = str(data.get("map_path", config.map_path))
	config.fuel_level = int(data.get("fuel_level", config.fuel_level))
	config.laps = int(data.get("laps", 0))
	var saved: Array = data.get("seats", [])
	for i in saved.size():
		config.seats.append(_upgrade_seat(saved[i], i))
	return config


func save_as_last() -> void:
	ResourceSaver.save(self, SAVE_PATH)
