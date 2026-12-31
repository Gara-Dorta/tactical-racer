class_name Track
extends RefCounted
## A circuit: a closed road made of straights and curves, cut into spaces. Space 0 starts at the
## start/finish line. Each space has a cost colour and a capacity of 1, 2 or 3 cars (its lanes).
## Loaded from JSON (see maps/), the same format a future map builder will write.
##
## Map units: one unit is BoardView.TILE in the world; a space is about one unit long. The road
## starts at "start" {"x", "z", "heading"} (heading in degrees: 0 runs along +x, 90 along +z),
## then follows "pieces" in order:
##   {"straight": length, "spaces": "YYRB", "lanes": "3332"}
##   {"curve": degrees (+ turns right, - left, seen from above), "radius": r, "spaces": ..., "lanes": ...}
## Each piece is cut into as many equal spaces as its "spaces" string has letters (Y yellow,
## R red, B blue); "lanes" gives each space's capacity. The last piece must end where the first
## begins, heading the same way.
##
## An optional pit lane runs beside the road:
##   "pit": {"from": space, "spaces": "EEPPPPXX", "side": "left" | "right"}
## Its space k lies beside road space from + k: E entry, P a pit box (PIT_BOXES of them), X exit.
## The lane may have more spaces than the road beside it: "to" is then the road space it leads
## back to, and "cuts" the places where its spaces meet, all but its two ends.
## Where it joins the road in a bend, "entry" and "exit" there can shape its first and last space
## as smooth curves: {"tip", "nose", "near", "far"}, places along the lap in spaces (74.5 is halfway
## through space 74). The opening in the road's edge runs between the tip and the nose of the
## sand island; the sides near the road and far from it are the straight lane's from "near" and "far".
## "fullness" (0 to 1, 0.6 if left out) widens the curve by pushing its far side outwards.
##
## "short": true marks a circuit much shorter than the 70-80 squares the game is balanced for:
## races there are scaled down by SHORT_RULES instead of FULL_RULES.
##
## "hidden": true keeps a circuit out of the menus; races saved on it still load.

enum SquareColor { YELLOW, RED, BLUE }

const COLOR_CODES := {"Y": SquareColor.YELLOW, "R": SquareColor.RED, "B": SquareColor.BLUE}
## How far the end of the lap may miss its start, in map units / radians.
const CLOSE_DISTANCE := 0.02
const CLOSE_ANGLE := 0.01

## The ruleset's race length, in spaces: the default lap count comes closest to it.
const RACE_SPACES := 250
## Pit boxes in a pit lane, and how far the pit lane's centre is from the road's (map units).
const PIT_BOXES := 4
const PIT_OFFSET := 1.3
## The rules that scale with a circuit's length: the petrol choices, easy to hard (the middle
## one the default), the fastest qualifier's starting power and the skids that wear out a set of
## tyres. A short circuit (about 60% of the length) is cut to match: flat out, a race there uses
## about as much more petrol than the default as on a full-length one.
const FULL_RULES := {"fuel": [260, 230, 200], "top_power": 25, "skids_per_pit": 5}
const SHORT_RULES := {"fuel": [150, 135, 115], "top_power": 15, "skids_per_pit": 3}

var name: String = "Unnamed circuit"
## Laps of a race here: the map's "laps", else the count closest to RACE_SPACES.
var laps: int = 3
## A short circuit (the map's "short"): its races follow SHORT_RULES.
var short := false
## Kept out of the menus (the map's "hidden").
var hidden := false
var colors: Array[int] = []
## Cars that fit on each space (1..3).
var lanes: Array[int] = []
## The road's pieces, with where each begins: {"kind": "straight" | "curve", "origin": Vector2,
## "heading": float (radians), "length": float, "angle": float (radians, curves), "radius": float,
## "first": index of its first space, "count": its number of spaces}.
var pieces: Array[Dictionary] = []
## Scenery entries straight from the map file; only the view layer reads them.
var props: Array = []
## Where the bonus card piles sit: {"x", "z" (map units), "rot" (degrees)}. Empty: the board
## picks a free spot in the infield.
var card_piles: Dictionary = {}
## Name of the setting's look (see BoardTheme), e.g. "island" or "desert".
var theme: String = "island"
## The pit lane: {"from": road space beside its first space, "spaces": "EEPPPPXX", "side": -1
## left or 1 right}, or empty when the circuit has none.
var pit: Dictionary = {}
## The file it was loaded from ("" when built in code).
var path := ""
## Problems found while reading the pieces (validate() reports the first).
var _load_error := ""
## Where the last piece ends, to check the loop closes.
var _end := Vector2.ZERO
var _end_heading := 0.0
var _start := Vector2.ZERO
var _start_heading := 0.0
## Centre-line samples for distance_to_road(), taken on first use.
var _road_samples := PackedVector2Array()


## Petrol cost of a single square colour: yellow 0, red 1, blue 2 cl.
static func cost_of(color: int) -> int:
	match color:
		SquareColor.RED:
			return 1
		SquareColor.BLUE:
			return 2
	return 0


static func load_json(file: String) -> Track:
	var data = JSON.parse_string(FileAccess.get_file_as_string(file))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Track: cannot parse %s" % file)
		return null
	var track := from_dict(data)
	track.path = file
	return track


static func from_dict(data: Dictionary) -> Track:
	var track := Track.new()
	track.name = str(data.get("name", track.name))
	track.props = data.get("props", [])
	track.card_piles = data.get("card_piles", {})
	track.theme = str(data.get("theme", track.theme))
	var start: Dictionary = data.get("start", {})
	track._start = Vector2(float(start.get("x", 0.0)), float(start.get("z", 0.0)))
	track._start_heading = deg_to_rad(float(start.get("heading", 0.0)))
	track._build_pieces(data.get("pieces", []))
	track.laps = int(data.get("laps", ruleset_laps(track.size())))
	track.short = bool(data.get("short", false))
	track.hidden = bool(data.get("hidden", false))
	var pit_data: Dictionary = data.get("pit", {})
	if not pit_data.is_empty():
		track.pit = {"from": int(pit_data.get("from", 0)), "spaces": str(pit_data.get("spaces", "")),
			"side": -1 if str(pit_data.get("side", "right")) == "left" else 1,
			"entry": pit_data.get("entry", {}), "exit": pit_data.get("exit", {}), "cuts": pit_data.get("cuts", [])}
		track.pit["to"] = int(pit_data.get("to", track.pit["from"] + track.pit_length()))
	return track


## The petrol choices here, easy to hard, in cl.
func fuel_options() -> Array:
	return _rules()["fuel"]


## The fastest qualifier's starting power here.
func top_power() -> int:
	return _rules()["top_power"]


## Skids that wear out a set of tyres here.
func skids_per_pit() -> int:
	return _rules()["skids_per_pit"]


func _rules() -> Dictionary:
	return SHORT_RULES if short else FULL_RULES


func has_pit() -> bool:
	return not pit.is_empty()


## Spaces in the pit lane (0 without one).
func pit_length() -> int:
	return str(pit.get("spaces", "")).length()


## The road space beside the pit lane's entry slip road (`into_pit`: the one before the pit lane)
## or its exit slip road (the one after it).
func slip_space(into_pit: bool) -> int:
	return int(pit["from"]) - 1 if into_pit else int(pit["to"])


## How many more spaces the pit lane has than the road beside it.
func pit_extra() -> int:
	return int(pit["from"]) + pit_length() - int(pit["to"]) if has_pit() else 0


## The place along the lap, in spaces (74.5 is halfway through space 74), beside the pit lane's
## space `k`, `t` of the way through it.
func pit_place(k: int, t := 0.5) -> float:
	var cuts: Array = pit["cuts"]
	if cuts.is_empty():
		return pit["from"] + k + t
	if k >= pit_length():
		return pit["to"] + k - pit_length() + t  # past its end: the road it leads back to
	var start: float = pit["from"] if k == 0 else cuts[k - 1]
	var end: float = pit["to"] if k == pit_length() - 1 else cuts[k]
	return lerpf(start, end, t)


## The stretch of road beside the pit lane's space `k`, as space_span() (the part on the piece it
## begins on).
func pit_span(k: int) -> Dictionary:
	var start := pit_place(k, 0.0)
	var span := space_span(floori(start))
	var step: float = span["to"] - span["from"]
	var from: float = span["from"] + (start - floorf(start)) * step
	return {"piece": span["piece"], "from": from,
		"to": minf(from + (pit_place(k, 1.0) - start) * step, span["piece"]["length"])}


## Where pit box `box` (0..PIT_BOXES - 1) is along the pit lane (its space index).
func pit_box_space(box: int) -> int:
	var codes: String = pit["spaces"]
	var seen := 0
	for k in codes.length():
		if codes[k] == "P":
			if seen == box:
				return k
			seen += 1
	return -1


## Laps whose total is closest to RACE_SPACES (at least 1).
static func ruleset_laps(spaces: int) -> int:
	return maxi(1, roundi(float(RACE_SPACES) / maxi(spaces, 1)))


## A circle of `colors.length()` equal curves, one space each, for tests and quick setups.
static func ring(color_codes: String, lane_counts := "", radius := 2.0) -> Track:
	var pieces := []
	for i in color_codes.length():
		pieces.append({"curve": 360.0 / color_codes.length(), "radius": radius,
			"spaces": color_codes[i], "lanes": lane_counts[i] if lane_counts != "" else "3"})
	return from_dict({"pieces": pieces})


func size() -> int:
	return colors.size()


## Colour of the space reached after `progress` spaces (it wraps around the loop).
func color_at(progress: int) -> int:
	return colors[posmod(progress, colors.size())]


## Cars that fit on the space reached after `progress` spaces.
func lanes_at(progress: int) -> int:
	return lanes[posmod(progress, lanes.size())]


## The piece holding space `index` and where along it (map units) the space begins and ends.
func space_span(index: int) -> Dictionary:
	index = posmod(index, size())
	for piece in pieces:
		if index < piece["first"] + piece["count"]:
			var step: float = piece["length"] / piece["count"]
			var k: int = index - piece["first"]
			return {"piece": piece, "from": step * k, "to": step * (k + 1)}
	return {}


## The point `along` a piece (map units from its start), moved `offset` map units to the right
## of the centre line.
static func point_on(piece: Dictionary, along: float, offset := 0.0) -> Vector2:
	var h := heading_on(piece, along)
	var p: Vector2
	if piece["kind"] == "straight":
		p = piece["origin"] + Vector2.from_angle(piece["heading"]) * along
	else:
		var side := signf(piece["angle"])
		var r: float = piece["radius"]
		var centre: Vector2 = piece["origin"] + side * r * _right_of(piece["heading"])
		p = centre - side * r * _right_of(h)
	return p + _right_of(h) * offset


## Direction of travel (radians) `along` a piece.
static func heading_on(piece: Dictionary, along: float) -> float:
	if piece["kind"] == "straight":
		return piece["heading"]
	return piece["heading"] + signf(piece["angle"]) * along / piece["radius"]


## The point `t` of the way through space `progress` (0 its start line, 1 its end), `offset` map
## units right of the centre.
func space_point(progress: int, t := 0.5, offset := 0.0) -> Vector2:
	var span := space_span(progress)
	return point_on(span["piece"], lerpf(span["from"], span["to"], t), offset)


func space_heading(progress: int, t := 0.5) -> float:
	var span := space_span(progress)
	return heading_on(span["piece"], lerpf(span["from"], span["to"], t))


## Points along the centre line every `step` map units, for distance checks and bounds.
func centre_samples(step := 0.25) -> PackedVector2Array:
	var out := PackedVector2Array()
	for piece in pieces:
		var n := maxi(1, ceili(piece["length"] / step))
		for i in n:
			out.append(point_on(piece, piece["length"] * i / n))
	return out


## Points along the pit lane's centre every `step` map units (none without a pit lane).
func pit_samples(step := 0.25) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in pit_length():
		var span := pit_span(k)
		var length: float = span["to"] - span["from"]
		var n := maxi(1, ceili(length / step))
		for i in n:
			out.append(point_on(span["piece"], lerpf(span["from"], span["to"], float(i) / n), pit["side"] * PIT_OFFSET))
	return out


## Distance (map units) from `p` to the centre line of the road or of the pit lane.
func distance_to_road(p: Vector2) -> float:
	if _road_samples.is_empty():
		_road_samples = centre_samples(0.2)
		_road_samples.append_array(pit_samples(0.2))
	var best := INF
	for q in _road_samples:
		best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


## The rectangle the centre line spans, in map units.
func bounds() -> Rect2:
	var samples := centre_samples()
	var box := Rect2(samples[0], Vector2.ZERO)
	for p in samples:
		box = box.expand(p)
	return box


## Empty string when the circuit is a valid closed loop, otherwise the problem.
func validate() -> String:
	if _load_error != "":
		return _load_error
	if size() < 4:
		return "a circuit needs at least 4 spaces"
	if _end.distance_to(_start) > CLOSE_DISTANCE:
		return "the road ends at %s, not back at its start %s" % [_end, _start]
	if absf(angle_difference(_end_heading, _start_heading)) > CLOSE_ANGLE:
		return "the road ends heading %.1f°, not %.1f° as it starts" % [rad_to_deg(_end_heading), rad_to_deg(_start_heading)]
	if has_pit():
		var codes: String = pit["spaces"]
		if not RegEx.create_from_string("^E+P+X+$").search(codes) or codes.count("P") != PIT_BOXES:
			return "the pit lane needs entry spaces, %d pit boxes and exit spaces (E...P...X...)" % PIT_BOXES
		if pit["from"] < 0 or pit["from"] >= size() or codes.length() >= size():
			return "the pit lane must start on a road space and be shorter than the lap"
		if pit_extra() < 0 or int(pit["to"]) <= pit["from"]:
			return "the pit lane must lead back to a road space after its entry, at most as many on as it is long"
		if (pit_extra() > 0 or not pit["cuts"].is_empty()) and pit["cuts"].size() != codes.length() - 1:
			return "a pit lane of %d spaces needs %d cuts between them" % [codes.length(), codes.length() - 1]
	return ""


func _build_pieces(entries: Array) -> void:
	var at := _start
	var heading := _start_heading
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var codes := str(entry.get("spaces", ""))
		var counts := str(entry.get("lanes", ""))
		if codes.is_empty() or counts.length() != codes.length():
			_load_error = "piece %d: \"spaces\" and \"lanes\" must list the same, non-zero number of spaces" % i
			return
		var piece := {"origin": at, "heading": heading, "first": colors.size(), "count": codes.length()}
		if entry.has("curve"):
			piece["kind"] = "curve"
			piece["angle"] = deg_to_rad(float(entry["curve"]))
			piece["radius"] = float(entry.get("radius", 0.0))
			piece["length"] = absf(piece["angle"]) * piece["radius"]
		else:
			piece["kind"] = "straight"
			piece["length"] = float(entry.get("straight", 0.0))
		if piece["length"] <= 0.0 or (piece["kind"] == "curve" and piece["radius"] <= 0.0):
			_load_error = "piece %d has no length" % i
			return
		for k in codes.length():
			if not COLOR_CODES.has(codes[k]) or not counts[k] in ["1", "2", "3"]:
				_load_error = "piece %d: space %d needs a colour Y, R or B and 1, 2 or 3 lanes" % [i, k]
				return
			colors.append(COLOR_CODES[codes[k]])
			lanes.append(counts[k].to_int())
		pieces.append(piece)
		at = point_on(piece, piece["length"])
		heading = heading_on(piece, piece["length"])
	_end = at
	_end_heading = heading


## The direction to the right of travel when heading `h` (seen from above, +z down).
static func _right_of(h: float) -> Vector2:
	return Vector2(-sin(h), cos(h))
