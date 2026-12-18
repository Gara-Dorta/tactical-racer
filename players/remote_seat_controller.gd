class_name RemoteSeatController
extends PlayerController
## A seat this computer only watches in an online race. On the host it is a player at another
## computer, whose actions arrive over the network (OnlineHost submits them). On a client it is
## anyone else's seat, a bot included: the host decides their moves.

## Shown as a bot (a computer driver run by the host).
var bot := false


func _init(p_bot := false) -> void:
	bot = p_bot


func is_bot() -> bool:
	return bot
