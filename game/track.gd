class_name Track
extends RefCounted
## A circuit: an ordered loop of squares on a grid. Square 0 is the start/finish line.
## Loaded from JSON (see maps/), the same format a future map builder will write.

enum SquareColor { YELLOW, RED, BLUE }

const COLOR_CODES := {"Y": SquareColor.YELLOW, "R": SquareColor.RED, "B": SquareColor.BLUE}

var name: String = "Unnamed circuit"
var laps: int = 3
var colors: Array[int] = []
## Grid cell of each square; x is the grid column, y is the grid row (world z).
var cells: Array[Vector2i] = []
## Scenery entries straight from the map file; only the view layer reads them.
var props: Array = []
## Where the bonus card piles sit: {"x", "z" (grid, fractions allowed), "rot" (degrees)}.
## Empty: the board picks a free spot in the infield.
var card_piles: Dictionary = {}
## Name of the setting's look (see BoardTheme), e.g. "island" or "desert".
var theme: String = "island"
## The file it was loaded from ("" when built in code).
var path := ""


## Petrol cost of a single square colour: yellow 0, red 1, blue 2 cl.
static func cost_of(color: int) -> int:
	match color:
		SquareColor.RED:
			return 1
		SquareColor.BLUE:
			return 2
	return 0


static func load_json(path: String) -> Track:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Track: cannot parse %s" % path)
		return null
	var track := from_dict(data)
	track.path = path
	return track


static func from_dict(data: Dictionary) -> Track:
	var track := Track.new()
	track.name = str(data.get("name", track.name))
	track.laps = int(data.get("laps", track.laps))
	for entry in data.get("squares", []):
		track.cells.append(Vector2i(int(entry["x"]), int(entry["z"])))
		track.colors.append(int(COLOR_CODES.get(str(entry["color"]), SquareColor.YELLOW)))
	track.props = data.get("props", [])
	track.card_piles = data.get("card_piles", {})
	track.theme = str(data.get("theme", track.theme))
	return track


func size() -> int:
	return colors.size()


## Colour of the square reached after `progress` squares (it wraps around the loop).
func color_at(progress: int) -> int:
	return colors[posmod(progress, colors.size())]


func cell_at(progress: int) -> Vector2i:
	return cells[posmod(progress, cells.size())]


## Empty string when the circuit is a valid closed loop, otherwise the problem.
func validate() -> String:
	if size() < 4:
		return "a circuit needs at least 4 squares"
	if cells.size() != colors.size():
		return "cells and colours differ in length"
	var seen := {}
	for i in size():
		var cell := cells[i]
		if seen.has(cell):
			return "square %d repeats cell %s" % [i, cell]
		seen[cell] = true
		var next := cells[(i + 1) % size()]
		if absi(cell.x - next.x) + absi(cell.y - next.y) != 1:
			return "squares %d and %d are not neighbours" % [i, (i + 1) % size()]
	return ""
