class_name PlayerController
extends RefCounted
## Decides the actions for one seat in the race.
##
## The game asks the controller of the current player to act when its turn starts and after
## it rolls. Local humans act through the HUD, so their controller does nothing here. A bot
## would subclass this and call submit({"type": ...}) itself; a network seat would forward the
## actions its remote peer sends.

## Set by the game: call it with an action Dictionary (see GameState.apply_action).
var submit: Callable


## True when this seat is played with the mouse and keyboard on this machine.
func is_local_human() -> bool:
	return false


func on_turn_started(_state: GameState, _player: int) -> void:
	pass


func on_dice_rolled(_state: GameState, _player: int, _value: int) -> void:
	pass
