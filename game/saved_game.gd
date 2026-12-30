class_name SavedGame
extends RefCounted
## A race saved part-way, as one JSON file per slot: the setup (RaceConfig), the whole rules
## state (GameState.to_dict) and a summary for the slot list. Saving to a slot replaces it.

## Where the game keeps its slots (app/boot.gd); tools and tests use their own folder or none.
const DIR := "user://"
const SLOTS := 4
## The save file format: a save in any other is refused (see read). Raise it when a race saved
## before a change could not carry on properly after it, or the other way round: new rules or
## saved fields, or a circuit whose spaces move (a save holds distances, not the circuit).
## 2: roll-offs, the finishing round, lapped cars, and Volcano Bay and Mirage Mesa redrawn.
const VERSION := 2


## The file of slot `slot` (0 to SLOTS - 1) in folder `dir`; "" when `dir` is "" (no saving).
static func slot_path(dir: String, slot: int) -> String:
	return "" if dir.is_empty() else dir.path_join("saved_game_%d.json" % (slot + 1))


static func exists(path: String) -> bool:
	return not path.is_empty() and FileAccess.file_exists(path)


## Whether the save at `path` is in this build's format, so that it may be loaded.
static func is_current(path: String) -> bool:
	return int(_load(path).get("version", 0)) == VERSION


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


## The game's version (application/config/version in project.godot), e.g. "0.1.0".
static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## What the slot list shows for a save: {"circuit" (message id), "lap", "laps", "saved_at"
## (unix seconds)}, or {} when there is none.
static func summary(path: String) -> Dictionary:
	return _load(path).get("summary", {})


## Writes `session` to `path`. Returns false when the file could not be written.
static func write(path: String, session: RaceSession) -> bool:
	var state := session.state
	var data := session.config.to_dict()
	data.merge({"version": VERSION, "game_version": game_version(), "state": state.to_dict(),
		"summary": {"circuit": session.track.name, "lap": state.leader_lap(), "laps": state.laps,
			"saved_at": int(Time.get_unix_time_from_system())}})
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("SavedGame: cannot write %s" % path)
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


## Reads a save: {"config": RaceConfig, "state": Dictionary for GameState.from_dict}, or {}
## when there is none, it is in another format or it cannot be read.
static func read(path: String) -> Dictionary:
	if not exists(path):
		return {}
	var data := _load(path)
	if not data.has("state") or not data.has("seats"):
		push_warning("SavedGame: %s is not a saved game" % path)
		return {}
	if int(data.get("version", 0)) != VERSION:
		push_warning("SavedGame: %s is in the save format of another version of the game (%s)"
			% [path, data.get("game_version", "?")])
		return {}
	var config := RaceConfig.from_dict(data)
	var state: Dictionary = data["state"]
	if config.seats.is_empty() or (state.get("players", []) as Array).size() != config.seats.size():
		push_warning("SavedGame: %s does not match its seats" % path)
		return {}
	return {"config": config, "state": state}


## The JSON object in the file at `path`, or {} when there is none.
static func _load(path: String) -> Dictionary:
	if not exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}
