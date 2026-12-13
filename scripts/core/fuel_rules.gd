class_name FuelRules
extends RefCounted
## Petrol consumption. Within one move, each square costs the most expensive colour entered
## so far in that move (the cost carries over the previous maximum):
## yellow, red, yellow, blue, yellow -> 0 + 1 + 1 + 2 + 2 = 6 cl.


## Cost of each square of a move, in order.
static func step_costs(colors: Array) -> Array[int]:
	var out: Array[int] = []
	var running := 0
	for color in colors:
		running = maxi(running, Track.cost_of(color))
		out.append(running)
	return out


## Total cost of a move over the given square colours.
static func path_cost(colors: Array) -> int:
	var total := 0
	for cost in step_costs(colors):
		total += cost
	return total
