class_name OnlineWait
extends VBoxContainer
## A joined player's screen between races: the room, who is in it and the circuit the host has
## picked, until the host starts the race.

signal leave_requested

var heading: Label
var info: Label
var note: Label


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(460, 0)
	heading = UiKit.label("", &"Title")
	heading.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(heading)
	add_child(UiKit.paragraph("Waiting for the host to start the race. The host sets the circuit and who drives which car.", &""))
	info = UiKit.paragraph("")
	add_child(info)
	note = UiKit.paragraph("")
	add_child(note)
	var actions := UiKit.hbox(12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_child(UiKit.button("Leave game", func() -> void: leave_requested.emit(), 180))
	add_child(actions)


## Shows room `code`, its `players` ([{"peer", "name"}], the host first; `me` is this
## computer's peer) and circuit `map_path`.
func show_lobby(code: String, players: Array, map_path: String, me: int) -> void:
	heading.text = tr("Online game %s") % code
	var names := []
	for i in players.size():
		var player: Dictionary = players[i]
		var text := str(player.get("name", ""))
		if i == 0:
			text = tr("%s (host)") % text
		elif int(player.get("peer", 0)) == me:
			text = tr("%s (you)") % text
		names.append(text)
	var track := MapCatalog.find(map_path) if not map_path.is_empty() else null
	info.text = tr("In the room: %s.") % ", ".join(names)
	if track:
		info.text += "\n" + tr("Circuit: %s.") % tr(track.name)
