class_name FuelRules
extends RefCounted
## Petrol consumption. Within one move, each square costs the most expensive colour entered
## so far in that move (the cost carries over the previous maximum):
## yellow, red, yellow, blue, yellow -> 0 + 1 + 1 + 2 + 2 = 6 cl.
## A move made with a bonus card costs the plain sum instead: 0 + 1 + 0 + 2 + 0 = 3 cl.


## Cost of each square of a move, in order.
static func step_costs(colors: Array) -> Array[int]:
	var out: Array[int] = []
	var running := 0
	for color in colors:
		running = maxi(running, Track.cost_of(color))
		out.append(running)
	return out


## Cost of each square of a move made with a bonus card: just its own colour.
static func plain_step_costs(colors: Array) -> Array[int]:
	var out: Array[int] = []
	for color in colors:
		out.append(Track.cost_of(color))
	return out


## Total of a move's per-square costs.
static func total(costs: Array[int]) -> int:
	var sum := 0
	for cost in costs:
		sum += cost
	return sum


## Total cost of a move over the given square colours.
static func path_cost(colors: Array) -> int:
	return total(step_costs(colors))
