class_name CreditsScreen
extends VBoxContainer
## The credits screen's content: who made the game, whose board game it is based on and who added to its design,
## the licences and a link to the source code.

signal back_requested

const SOURCE_URL := "https://github.com/Gara-Dorta/tactical-racer"

const ADDITIONAL_DESIGNERS: Array[String] = ["Roberto Padrón Velazques", "Miguel Placencia Arteaga", "Santi Izquierdo Herrera"]

## The people credited: each role (translated) above its names (never translated).
var names: Array[Label] = []
## Opens the game's source code, where the music and sound credits are too.
var source_link: LinkButton


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(460, 0)
	add_child(UiKit.label("Credits", &"Title", true))
	_credit(UiKit.label("Created by", &"Small", true), ["Gara Dorta"])
	_credit(UiKit.label("Based on the racing board game by", &"Small", true), ["Gustavo Dorta Dorta"])
	_credit(UiKit.label("Additional design of the board game", &"Small", true), ADDITIONAL_DESIGNERS)
	var gap := Control.new()  # Sets the people apart from the licence and source lines.
	gap.custom_minimum_size.y = 12
	add_child(gap)
	add_child(UiKit.paragraph("© 2026 Gara Dorta. The code is under the GNU GPL v3 and the assets made for the game under CC BY-NC-SA 4.0.", &"Small", true))
	add_child(UiKit.paragraph("The music and sound effects credits are listed with the game's source:", &"Small", true))
	source_link = LinkButton.new()
	source_link.text = SOURCE_URL
	source_link.uri = SOURCE_URL  # Opens in the browser.
	source_link.underline = LinkButton.UNDERLINE_MODE_ALWAYS  # Same colour as the text, so the line marks it.
	source_link.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	source_link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(source_link)
	var actions := UiKit.hbox(12)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_child(UiKit.button("Back", func() -> void: back_requested.emit(), 150))
	add_child(actions)


func _credit(role: Label, people: Array[String]) -> void:
	var block := UiKit.vbox(2)
	block.add_child(role)
	for person in people:
		var name_label := UiKit.label(person, &"Heading", true)
		name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		names.append(name_label)
		block.add_child(name_label)
	add_child(block)
