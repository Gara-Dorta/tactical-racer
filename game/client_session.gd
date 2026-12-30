class_name ClientSession
extends RaceSession
## A client's copy of an online race. The host's RaceSession is the authority: this one never
## rolls dice or decides anything. It starts from the host's snapshot (GameState.to_dict) and
## applies each action the host accepted, dice values included, so its state and events match
## the host's and the presenter plays them as in a local race. Actions from this computer's
## seats go to the host instead of being applied (see submit).

## This computer's number on the server: its seats are the remote seats with this "peer".
var peer := 0
## Sends an action to the host: send_action.call(action).
var send_action: Callable
## The action_log index the next action from the host must have.
var next_seq := 0
## An action was sent and the host has not answered yet: further ones wait.
var pending := false


## `snapshot` is the host's GameState.to_dict(), taken after `seq` actions.
func _init(p_config: RaceConfig, p_track: Track, snapshot: Dictionary, p_peer: int,
		p_send_action: Callable, seq := 0) -> void:
	super(p_config, p_track, snapshot)
	peer = p_peer
	send_action = p_send_action
	next_seq = seq
	_create_controllers()  # Again, now that the peer is known.


## True when seat `seat` (a RaceConfig seat) is played at this computer.
func owns(seat: Dictionary) -> bool:
	return str(seat.get("controller", "")) == RaceConfig.CONTROLLER_REMOTE and int(seat.get("peer", 0)) == peer


func _make_controller(seat: Dictionary) -> PlayerController:
	if owns(seat):
		return LocalHumanController.new()
	return RemoteSeatController.new(str(seat.get("controller", "")) == RaceConfig.CONTROLLER_BOT)


## Sends the action to the host. It shows once the host sends it back (receive_action).
## Returns false while an earlier action is still waiting for the host.
func submit(action: Dictionary) -> bool:
	if pending:
		return false
	pending = true
	send_action.call(action)
	return true


## The host does this (see RaceSession).
func _use_roll_off_roll(_player: int) -> void:
	pass


## The host refused the last action sent: the seat may try again.
func action_refused() -> void:
	pending = false


## Cheats are the host's (see OnlineHost); a client's console cannot change the race.
func cheat(_command: Dictionary) -> bool:
	return false


## Applies action number `seq` from the host and shows its events. `expected_hash` is the
## host's state_hash() after it. Returns false when this copy is out of step with the host
## (a missed action or a different result): the client then asks for a fresh snapshot.
func receive_action(seq: int, action: Dictionary, expected_hash: int) -> bool:
	if seq != next_seq:
		return false
	next_seq += 1
	pending = false
	var events: Array[Dictionary]
	if str(action.get("type", "")) == "cheat":
		var command := action.duplicate()
		command["type"] = command["cheat"]
		command.erase("cheat")
		events = state.apply_cheat(command)
		for event in events:
			event["cheat"] = true
	else:
		events = state.apply_action(action)
	if events.is_empty():
		return false
	action_log.append(action)
	_broadcast(events)
	return state_hash() == expected_hash
