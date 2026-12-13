class_name LocalHumanController
extends PlayerController
## A player at this computer (hot seat). Their actions come from the HUD and the board.


func is_local_human() -> bool:
	return true
