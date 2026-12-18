class_name ConsoleCommands
extends RefCounted
## The developer console's commands: cheats and fixes typed as text, turned into
## RaceSession.cheat() calls (or forced dice). run() returns the reply to print.
##
## A player is named by p1..p8 (seat number), "me" (whoever's turn it is) or the start of a
## driver's name ("rusty", "penny"). Leaving the player out means "me".
## The console is a developer tool, so its text is English only.

const HELP := """Commands (player: p1..p8, me, or the start of a name; default me):
  card [7-10] [player]    give a card: the top of the deck, or one of that value
  move <n> [player]       move a car n squares (negative goes back), no petrol used
  fuel <n|+n|-n> [player] set petrol, or add / take some
  sixes <n> [player]      set how many sixes a driver has rolled
  ones <n> [player]       set how many ones (every third spins the car)
  skids <n> [player]      set how many skids (five sends the car to the pits)
  power <n> [player]      set a driver's power (added on the first turn of laps 2+)
  pit [player]            send a driver into the pits at the next entry
  dice <n> [n ...]        the next rolls come out as these values
  skip                    end the current turn
  players                 list drivers: square, lap, petrol, sixes, cards
  piles                   show the deck and the discard pile
  clear                   clear this console
  help                    this list"""

## The last command asked for the console to be cleared.
var wants_clear := false


## Runs one line. Returns what to print (lines starting with "!" are errors).
func run(line: String, session: RaceSession) -> String:
	wants_clear = false
	var words := line.strip_edges().split(" ", false)
	if words.is_empty():
		return ""
	var command := words[0].to_lower()
	var args := Array(words.slice(1))
	match command:
		"help", "?":
			return HELP
		"clear", "cls":
			wants_clear = true
			return ""
	if session == null:
		return "! No race is running."
	if session is ClientSession and not command in ["players", "piles"]:
		return "! Only the host can use cheats in an online race."
	match command:
		"players":
			return _players(session)
		"piles":
			var state := session.state
			return "Deck: %d cards (%s)\nDiscard: %d cards (%s)" % [state.draw_pile.size(),
				_values(state.draw_pile), state.discard_pile.size(), _values(state.discard_pile)]
		"card":
			return _card(args, session)
		"move":
			return _with_number(args, session, "move", func(n: int, p: int) -> Dictionary:
				return {"type": "shift_car", "player": p, "squares": n})
		"fuel":
			var first := str(args[0]) if not args.is_empty() else ""
			var relative := first.begins_with("+") or first.begins_with("-")
			return _with_number(args, session, "fuel", func(n: int, p: int) -> Dictionary:
				return {"type": "set_fuel", "player": p,
					"fuel": session.state.players[p].fuel + n if relative else n})
		"sixes", "ones", "skids", "power":
			return _with_number(args, session, command, func(n: int, p: int) -> Dictionary:
				return {"type": "set_counter", "player": p, "counter": command, "value": n})
		"pit":
			return _pit(args, session)
		"dice":
			return _dice(args, session)
		"skip":
			if not session.cheat({"type": "skip_turn"}):
				return "! Cannot skip now."
			return "Turn skipped."
	return "! Unknown command \"%s\". Type help for the list." % command


## Seat index for a player word, or -1. "me" is whoever's turn it is.
static func find_player(word: String, session: RaceSession) -> int:
	var w := word.to_lower()
	if w == "me":
		return session.state.current
	if w.begins_with("p") and w.substr(1).is_valid_int():
		var seat := w.substr(1).to_int() - 1
		return seat if seat >= 0 and seat < session.state.players.size() else -1
	for i in session.state.players.size():
		var name := session.driver_name(i).to_lower()
		if name.begins_with(w):
			return i
		for part in name.split(" ", false):
			if part.begins_with(w):
				return i
	return -1


func _card(args: Array, session: RaceSession) -> String:
	var value := 0
	var player := session.state.current
	for arg: String in args:
		if arg.is_valid_int():
			value = arg.to_int()
			if not GameState.DECK.has(value):
				return "! Cards are worth 7, 8, 9 or 10."
		else:
			player = find_player(arg, session)
			if player < 0:
				return "! No driver \"%s\"." % arg
	if not session.cheat({"type": "give_card", "player": player, "value": value}):
		return "! No card left to give." if value == 0 else "! Cannot give a card now."
	var p := session.state.players[player]
	return "%s gets a +%d card (now holds %s)." % [session.driver_name(player), p.cards.back(), _values(p.cards)]


## For commands of the form "<name> <n> [player]": parses them and applies make.call(n, player).
func _with_number(args: Array, session: RaceSession, command: String, make: Callable) -> String:
	if args.is_empty() or not str(args[0]).trim_prefix("+").is_valid_int():
		return "! Usage: %s <number> [player]" % command
	var n := str(args[0]).trim_prefix("+").to_int()
	var player := session.state.current
	if args.size() > 1:
		player = find_player(" ".join(args.slice(1)), session)
		if player < 0:
			return "! No driver \"%s\"." % " ".join(args.slice(1))
	if not session.cheat(make.call(n, player)):
		return "! Nothing changed (or the race is over)."
	var p := session.state.players[player]
	return "%s: square %d, lap %d, %d cl, %d sixes, %d ones, %d skids, power %d." % [
		session.driver_name(player), p.progress, session.state.lap_of(player), p.fuel, p.sixes, p.ones,
		p.skids, p.power]


## "pit [player]": five skids, so the car must stop at the next pit entry.
func _pit(args: Array, session: RaceSession) -> String:
	if not session.track.has_pit():
		return "! This circuit has no pit lane."
	var player := session.state.current
	if not args.is_empty():
		player = find_player(" ".join(args), session)
		if player < 0:
			return "! No driver \"%s\"." % " ".join(args)
	if not session.cheat({"type": "set_counter", "player": player, "counter": "skids", "value": session.state.track.skids_per_pit()}):
		return "! Nothing changed (or the race is over)."
	return "%s must pit at the next entry." % session.driver_name(player)


func _dice(args: Array, session: RaceSession) -> String:
	if session.online:
		return "! No forced dice in an online race: the other players would not see them."
	if args.is_empty():
		return "! Usage: dice <1-6> [more values...]"
	var values: Array[int] = []
	for arg: String in args:
		if not arg.is_valid_int() or arg.to_int() < 1 or arg.to_int() > GameState.DICE_SIDES:
			return "! Dice values go from 1 to %d." % GameState.DICE_SIDES
		values.append(arg.to_int())
	session.forced_dice = values
	return "The next %s: %s." % ["roll is" if values.size() == 1 else "%d rolls are" % values.size(), _values(values)]


func _players(session: RaceSession) -> String:
	var state := session.state
	var lines: PackedStringArray = []
	for i in state.players.size():
		var p := state.players[i]
		lines.append("%s p%d %s%s: square %d, lap %d/%d, %d cl, %d sixes, cards %s%s" % [
			">" if i == state.current else " ", i + 1, session.driver_name(i),
			" (bot)" if session.is_bot(i) else "", p.progress, state.lap_of(i), state.laps, p.fuel,
			p.sixes, _values(p.cards), ", out of petrol" if p.stranded else ""])
	return "\n".join(lines)


static func _values(values: Array) -> String:
	if values.is_empty():
		return "none"
	return ", ".join(values.map(func(v: int) -> String: return str(v)))
