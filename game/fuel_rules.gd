class_name FuelRules
extends RefCounted
## Petrol consumption. Within one move, each square costs the most expensive colour entered
## so far in that move (the cost carries over the previous maximum):
## yellow, red, yellow, blue, yellow -> 0 + 1 + 1 + 2 + 2 = 6 cl.
## A move made with a bonus card costs the plain sum instead: 0 + 1 + 0 + 2 + 0 = 3 cl.


## Cost of each square of a move, in order. The squares from `plain_from` on (a bonus card's)
## pay only their own colour; `free` marks squares that cost nothing (the pit lane) and do not
## raise the running maximum.
static func step_costs(colors: Array, plain_from := -1, free: Array[bool] = []) -> Array[int]:
	if plain_from < 0:
		plain_from = colors.size()
	var out: Array[int] = []
	var running := 0
	for i in colors.size():
		var cost := Track.cost_of(colors[i])
		if i < free.size() and free[i]:
			cost = 0
		elif i < plain_from:
			running = maxi(running, cost)
			cost = running
		out.append(cost)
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
