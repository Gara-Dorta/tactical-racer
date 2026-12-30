class_name PlayerState
extends RefCounted
## One driver in a GameState.

## Saved as they are (ints and bools); the other fields are converted by hand in to_dict().
const PLAIN := ["power", "progress", "fuel", "stranded", "finished", "place", "finish_at", "sixes", "ones",
	"skids", "off_track", "arrived", "precedence", "caught_up", "next_roll", "next_card", "last_turn_lap", "pit_box", "in_pit", "pit_start",
	"pit_served", "pit_wanted"]

var name: String = ""
var color: Color = Color.WHITE
## Starting power: an extra move of this many squares once a lap from lap 2.
var power: int = 0
## Qualifying time in milliseconds (0: none), which decided the power.
var qualifying_ms: int = 0
## Squares travelled since the start line; lap = progress / track size + 1. 0 is the first square
## past the line; the starting grid is behind it, on -1, -2...
var progress: int = 0
var fuel: int = 0
## Out of petrol: cannot afford the next square, so out of the race.
var stranded: bool = false
## Crossed the line after the last lap (or lapped, the next time); place 1 won, once the race is over.
var finished: bool = false
var place: int = 0
## The progress at which they finish, set when the first car does; 0 is the race length.
var finish_at: int = 0
## Sixes and ones rolled so far, skids made, and the bonus cards held (their values).
var sixes: int = 0
var ones: int = 0
var skids: int = 0
var cards: Array[int] = []
## Off track: the roll is held ({"dice", "power", "card"}) and moved on the next turn.
var off_track: bool = false
var held: Dictionary = {}
## When the car reached the square it is on (a counter).
var arrived: int = 0
## Ranks level cars, lowest first: when they got there, until a roll-off reorders them.
var precedence: int = 0
## Caught another car up on its last move and stayed on its square: a roll-off is due.
var caught_up: bool = false
## The rolls made in the roll-off going on (more than one after a tie).
var off_rolls: Array[int] = []
## The last roll made in a roll-off, which this turn's move uses instead of rolling (0: none), and
## the card marked with it (index in hand, -1 none).
var next_roll: int = 0
var next_card: int = -1
## The lap the player's last turn started in: power is ready on the first turn of a lap.
var last_turn_lap: int = 1
## Pit lane: the player's pit box, whether they are in the pit lane (and the progress where
## it began), have had their stop on this visit, or chose to stop at the next entry.
var pit_box: int = 0
var in_pit: bool = false
var pit_start: int = 0
var pit_served: bool = false
var pit_wanted: bool = false


## Still racing: neither finished nor out of petrol.
func is_racing() -> bool:
	return not finished and not stranded


## Back on the road after the pit lane: ready for the next stop.
func leave_pit() -> void:
	in_pit = false
	pit_served = false
	pit_wanted = false


func to_dict() -> Dictionary:
	var out := {"name": name, "color": color.to_html(), "time": qualifying_ms,
		"cards": cards.duplicate(), "off_rolls": off_rolls.duplicate(), "held": held.duplicate()}
	for key in PLAIN:
		out[key] = get(key)
	return out


static func from_dict(data: Dictionary) -> PlayerState:
	var p := PlayerState.new()
	p.name = data["name"]
	p.color = Color.html(data["color"])
	p.qualifying_ms = int(data.get("time", 0))
	p.cards = ints(data.get("cards", []))
	p.off_rolls = ints(data.get("off_rolls", []))
	var held_data: Dictionary = data.get("held", {})
	for key in held_data:
		p.held[key] = int(held_data[key])
	for key in PLAIN:
		if data.has(key):
			# JSON gives every number back as a float.
			p.set(key, bool(data[key]) if p.get(key) is bool else int(data[key]))
	if not data.has("precedence"):  # saved before there were roll-offs
		p.precedence = p.arrived
	return p


## JSON gives numbers back as floats.
static func ints(values: Array) -> Array[int]:
	var out: Array[int] = []
	for v in values:
		out.append(int(v))
	return out
