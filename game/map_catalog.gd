class_name MapCatalog
extends RefCounted
## The circuits the game can race on: every valid map file in res://maps, parsed once.
## Menus list those not hidden; the race and the board build from the same Track objects.

const DIR := "res://maps"

static var _tracks: Array[Track] = []


## Every valid circuit, sorted by file name. Invalid files are skipped with a warning.
static func all() -> Array[Track]:
	if _tracks.is_empty():
		for file in DirAccess.get_files_at(DIR):
			if not file.ends_with(".json"):
				continue
			var track := Track.load_json(DIR.path_join(file))
			if track == null:
				continue
			var problem := track.validate()
			if problem != "":
				push_warning("MapCatalog: skipping %s: %s" % [file, problem])
				continue
			_tracks.append(track)
	return _tracks


## The circuit loaded from `path`, or null if there is none.
static func find(path: String) -> Track:
	for track in all():
		if track.path == path:
			return track
	return null


## The circuits to choose from: all but the hidden ones.
static func listed() -> Array[Track]:
	return all().filter(func(t: Track) -> bool: return not t.hidden)


## Position of the circuit loaded from `path` in listed(), or -1.
static func index_of(path: String) -> int:
	return listed().map(func(t: Track) -> String: return t.path).find(path)
