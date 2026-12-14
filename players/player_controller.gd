class_name PlayerController
extends RefCounted
## Decides the actions for one seat in the race.
##
## The session tells the controller of the current player when its turn starts and after it
## rolls. Local humans act through the HUD and the board, so their controller does nothing
## here. A bot would subclass this and call submit({"type": "move", "player": p, ...}) itself;
## a network seat would forward the actions its remote peer sends.

## Set by the session: call it with an action Dictionary (see GameState.apply_action).
var submit: Callable
## Set by the screen, if any: awaiting it returns once the screen has caught up with the race
## (finished showing the last move). Controllers that act on their own, like bots, wait on it
## so people can follow them. Unset means there is nothing to wait for.
var wait_for_view: Callable


## True when this seat is played with the mouse and keyboard on this machine.
func is_local_human() -> bool:
	return false


## True when the computer drives this seat.
func is_bot() -> bool:
	return false


func on_turn_started(_state: GameState, _player: int) -> void:
	pass


func on_dice_rolled(_state: GameState, _player: int, _value: int) -> void:
	pass
