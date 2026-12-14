class_name SavedGame
extends RefCounted
## A race saved part-way, as one JSON file per slot: the setup (RaceConfig), the whole rules
## state (GameState.to_dict) and a summary for the slot list. Saving to a slot replaces it.

## Where the game keeps its slots (app/boot.gd); tools and tests use their own folder or none.
const DIR := "user://"
const SLOTS := 4
const VERSION := 1


## The file of slot `slot` (0 to SLOTS - 1) in folder `dir`; "" when `dir` is "" (no saving).
static func slot_path(dir: String, slot: int) -> String:
	return "" if dir.is_empty() else dir.path_join("saved_game_%d.json" % (slot + 1))


static func exists(path: String) -> bool:
	return not path.is_empty() and FileAccess.file_exists(path)


## Deletes the save at `path`, if there is one.
static func delete(path: String) -> void:
	if exists(path):
		DirAccess.remove_absolute(path)


## Whether any slot in `dir` holds a save.
static func any(dir: String) -> bool:
	for slot in SLOTS:
		if exists(slot_path(dir, slot)):
			return true
	return false


## What the slot list shows for a save: {"circuit" (message id), "lap", "laps", "saved_at"
## (unix seconds)}, or {} when there is none.
static func summary(path: String) -> Dictionary:
	if not exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.has("summary"):
		return {}
	return data["summary"]


## Writes `session` to `path`. Returns false when the file could not be written.
static func write(path: String, session: RaceSession) -> bool:
	var config := session.config
	var seats := []
	for seat in config.seats:
		seats.append({"name": seat["name"], "color": (seat["color"] as Color).to_html(),
			"helmet": (seat["helmet"] as Color).to_html(),
			"controller": seat.get("controller", RaceConfig.CONTROLLER_LOCAL_HUMAN)})
	var state := session.state
	var lap := 1
	for i in state.players.size():
		lap = maxi(lap, state.lap_of(i))
	var data := {"version": VERSION, "map_path": config.map_path, "start_fuel": config.start_fuel,
		"laps": config.laps, "seats": seats, "state": state.to_dict(),
		"summary": {"circuit": session.track.name, "lap": lap, "laps": state.laps,
			"saved_at": int(Time.get_unix_time_from_system())}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SavedGame: cannot write %s" % path)
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


## Reads a save: {"config": RaceConfig, "state": Dictionary for GameState.from_dict}, or {}
## when there is none or it cannot be read.
static func read(path: String) -> Dictionary:
	if not exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.has("state") or not data.has("seats"):
		push_warning("SavedGame: %s is not a saved game" % path)
		return {}
	var config := RaceConfig.new()
	config.map_path = str(data.get("map_path", config.map_path))
	config.start_fuel = int(data.get("start_fuel", config.start_fuel))
	config.laps = int(data.get("laps", 0))
	for seat: Dictionary in data["seats"]:
		config.seats.append({"name": str(seat["name"]), "color": Color.html(seat["color"]),
			"helmet": Color.html(seat["helmet"]),
			"controller": str(seat.get("controller", RaceConfig.CONTROLLER_LOCAL_HUMAN))})
	var state: Dictionary = data["state"]
	if config.seats.is_empty() or (state.get("players", []) as Array).size() != config.seats.size():
		push_warning("SavedGame: %s does not match its seats" % path)
		return {}
	return {"config": config, "state": state}
