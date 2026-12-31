class_name TutorialScreen
extends VBoxContainer
## The tutorial: the rules a topic at a time, the petrol ones with worked examples (MoveStrip).
## Opened from the title screen and the pause menu. The topics down the left jump to any page;
## Previous and Next walk through them.

signal back_requested

const PAGE_NAMES := ["Turns", "Petrol", "Petrol examples", "Saving petrol", "Traffic", "Sixes and ones", "Cards",
	"Power", "Tyres and pits", "Finishing"]
## Every page gets the same room, so the buttons stay put.
const PAGE_SIZE := Vector2(830, 610)
## Widths of the examples' pictures: with the text beside them, and across the page.
const PICTURE := 500.0
const WIDE_PICTURE := 830.0

var page := 0
var pages: Array[VBoxContainer] = []
var topic_buttons: Array[Button] = []
## Every worked example, on all the pages.
var examples: Array[MoveStrip] = []
var previous_button: Button
var next_button: Button

## The page being filled in by the _add_ functions.
var _filling: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	add_child(UiKit.label("Tutorial", &"Title", true))
	var body := UiKit.hbox(24)
	add_child(body)
	var topics := UiKit.vbox(8)
	body.add_child(topics)
	var holder := Control.new()
	holder.custom_minimum_size = PAGE_SIZE
	body.add_child(holder)
	for fill: Callable in [_add_turns, _add_petrol, _add_petrol_examples, _add_saving, _add_traffic,
			_add_sixes_and_ones, _add_cards, _add_power, _add_tyres, _add_finishing]:
		var index := pages.size()
		var topic := UiKit.toggle(PAGE_NAMES[index], show_page.bind(index), 190)
		topic_buttons.append(topic)
		topics.add_child(topic)
		_filling = UiKit.vbox(12)
		_filling.set_anchors_preset(Control.PRESET_FULL_RECT)
		_filling.add_child(UiKit.label(PAGE_NAMES[index], &"Heading"))
		holder.add_child(_filling)
		pages.append(_filling)
		fill.call()
	var actions := UiKit.hbox(12)
	actions.add_child(UiKit.button("Back", func() -> void: back_requested.emit(), 150))
	actions.add_child(UiKit.spacer())
	previous_button = UiKit.button("Previous", func() -> void: show_page(page - 1), 150)
	actions.add_child(previous_button)
	next_button = UiKit.button("Next", func() -> void: show_page(page + 1), 150)
	actions.add_child(next_button)
	add_child(actions)
	show_page(0)


func show_page(index: int) -> void:
	page = clampi(index, 0, pages.size() - 1)
	for i in pages.size():
		pages[i].visible = i == page
	UiKit.select_only(topic_buttons, page)
	previous_button.disabled = page == 0
	next_button.disabled = page == pages.size() - 1


func _add_turns() -> void:
	_add(UiKit.paragraph("Finish first, without running out of petrol.", &""))
	_add(UiKit.paragraph("Roll, then click a lit square. You can stop short of your roll.", &""))
	_example("YYRY", UiKit.paragraph("A roll of 4. Over each square: what it costs to stop there."))
	_add(UiKit.paragraph("The leader moves first in each round.", &""))
	_add(UiKit.paragraph("Catch a car and stop on its square, and you roll to see who goes first.", &""))


## One move worked through square by square.
func _add_petrol() -> void:
	_add(UiKit.paragraph("Yellow squares cost 0 cl, red 1 cl and blue 2 cl. Say you roll a 5 and go all the way:", &""))
	var strip := MoveStrip.new("YRYBY", WIDE_PICTURE)
	strip.numbered = true
	examples.append(strip)
	_add(strip)
	var notes: Array[Label] = [
		UiKit.paragraph("Yellow: free.", &""),
		UiKit.paragraph("Red: 1 cl.", &""),
		UiKit.paragraph("Yellow, but you have been on red: you go on paying 1 cl.", &""),
		UiKit.paragraph("Blue: the price goes up to 2 cl.", &""),
		UiKit.paragraph("Yellow, but you have been on blue: you go on paying 2 cl.", &"")]
	var costs := strip.costs(notes.size())
	var steps := UiKit.vbox(8)
	for i in notes.size():
		var row := UiKit.hbox(14)
		row.add_child(_step_chip(i + 1, BoardView.SQUARE_COLORS[strip.colors[i]]))
		row.add_child(UiKit.expand(notes[i]))
		row.add_child(_plain_label("+%d cl" % costs[i]))
		steps.add_child(row)
	steps.add_child(HSeparator.new())
	var total := UiKit.hbox(14)
	total.add_child(UiKit.expand(UiKit.label("The whole move", &"Heading")))
	total.add_child(_plain_label("%d cl" % strip.total(notes.size())))
	steps.add_child(total)
	_add(steps)
	_add(UiKit.paragraph("The price can go up during a move, but never down. Your next move starts again from zero.", &""))


func _add_petrol_examples() -> void:
	_example("YYYR", UiKit.paragraph("Red last: you pay for it once."))
	_example("RYYY", UiKit.paragraph("Red first: you pay for it on every square."))
	_example("YRYBY", UiKit.paragraph("Up at red, up again at blue, never down."))
	_example("BRY", UiKit.paragraph("After blue, every square costs 2 cl."))


func _add_saving() -> void:
	_add(UiKit.paragraph("Every move starts again from zero, so choose where you stop.", &""))
	_example("YYBYYY", UiKit.paragraph("All the way: four squares at the blue price."))
	_example("YYB", UiKit.paragraph("Stop on blue: the yellows after it are free next turn."))
	_example("BYYY", UiKit.paragraph("Stop just before blue: next turn you pay for it all the way."))
	_add(UiKit.paragraph("If you cannot pay for the next square, you are out. There is no refuelling.", &""))


func _add_traffic() -> void:
	_add(UiKit.paragraph("Each lane holds one car, and a full square blocks the way.", &""))
	_add(UiKit.paragraph("Passing a car on red or blue doubles the whole move.", &""))
	_traffic_example("YRY", UiKit.paragraph("You pass the green car on red: the whole move costs double."))
	_traffic_example("YR", UiKit.paragraph("You stop beside it, so you do not pass it: the usual price."))
	_traffic_example("YYR", UiKit.paragraph("You pass it on yellow: the usual price."))


func _add_sixes_and_ones() -> void:
	var off := MoveStrip.new("YRY", PICTURE, 3)
	off.pose = MoveStrip.Pose.OFF_TRACK
	off.min_spaces = 5
	_add_dice_rule(off, [_dice(6), _dice(1)], UiKit.paragraph("Every 6: a check die is rolled. On a 1 you go off the track, and move the 6 next turn instead."))
	var spin := MoveStrip.new("YRY", PICTURE)
	spin.pose = MoveStrip.Pose.SPUN
	spin.labels = ["-2", "-1", "0"]
	spin.min_spaces = 5
	_add_dice_rule(spin, [_dice(1, 3)], UiKit.paragraph("Every third 1: you spin back 0 to 3 squares."))
	var cards := UiKit.hbox(12)
	cards.custom_minimum_size.x = PICTURE
	for value in [7, 8, 9, 10]:
		cards.add_child(CardView.new(value))
	_add_dice_rule(cards, [_dice(6, 3)], UiKit.paragraph("Every third 6: you win a bonus card."))


func _add_cards() -> void:
	_add(UiKit.paragraph("Click a card before you roll to add it to the die.", &""))
	_add_sum(1, CardView.new(7), UiKit.label("up to 8 squares", &"Heading"))
	var strip := _wide_example("RYBYYRYY", UiKit.paragraph("The card's squares cost only their own colour. Otherwise this would be 14 cl."), 1)
	strip.parts = [{"text": "Roll %d", "count": 1, "color": Palette.WHITE},
		{"text": "Card +%d", "count": 7, "color": CardView.accent_of(7).lightened(0.4)}]
	_add(UiKit.paragraph("A card cannot take you over the line at the end of the race.", &""))


func _add_power() -> void:
	_add(UiKit.paragraph("The faster you qualify, the more power you have. From lap 2, it is added to your first roll of each lap.", &""))
	_add_sum(1, _power_badge(9), UiKit.label("up to 10 squares", &"Heading"))
	var strip := _wide_example("YYYRYYBYYY", UiKit.paragraph("Power squares cost the same as the die's, so going all the way is dear."))
	strip.parts = [{"text": "Roll %d", "count": 1, "color": Palette.WHITE},
		{"text": "Power +%d", "count": 9, "color": Palette.SUN}]
	var short := _wide_example("YYYRYYB", UiKit.paragraph("You can stop sooner: three squares less, for less than half the petrol."))
	short.after = "YYY"


func _add_tyres() -> void:
	_add(UiKit.paragraph("A move of 6 cl or more is a skid.", &""))
	_example("RYYYY", UiKit.paragraph("Not a skid."))
	_example("RYYYYY", UiKit.paragraph("One square more: a skid."))
	_add(UiKit.paragraph("After five skids (three on a short circuit) you must stop in the pits. Press Pit stop to go sooner.", &""))
	var pits := MoveStrip.new("YRYBYY", PICTURE, 5)
	pits.pose = MoveStrip.Pose.IN_PIT
	_add_beside(pits, UiKit.paragraph("The pit lane is free. Wait one turn in your box for new tyres."))


func _add_finishing() -> void:
	_add(UiKit.paragraph("When the first car finishes, the cars still to move that round get their turn. The furthest past the line wins.", &""))
	var strip := MoveStrip.new("YYYYY", WIDE_PICTURE, 3)
	strip.line_after = 1
	strip.labels = ["", "", "P2", "", "P1"]
	_add(strip)
	_add(UiKit.paragraph("The green car crossed the line first, but you get further in the same round: you win.", &""))
	_add(UiKit.paragraph("After that round, cars are placed in the order they finish.", &""))
	_add(UiKit.paragraph("Lapped cars finish the next time they cross the line, behind the others.", &""))


func _add(control: Control) -> void:
	_filling.add_child(control)


## A label that is the same in every language.
func _plain_label(text: String) -> Label:
	var label := UiKit.label(text, &"Heading")
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return label


## A square's number on its colour, as a list marker.
func _step_chip(number: int, color: Color) -> PanelContainer:
	var chip := _badge(str(number), color, 30, 18)
	(chip.get_child(0) as Label).add_theme_color_override("font_color", Palette.WHITE)
	(chip.get_child(0) as Label).add_theme_color_override("font_outline_color", Palette.INK)
	(chip.get_child(0) as Label).add_theme_constant_override("outline_size", 6)
	return chip


func _power_badge(power: int) -> PanelContainer:
	return _badge("+%d" % power, Palette.SUN, 56, 30)


func _badge(text: String, color: Color, side: float, font_size: int) -> PanelContainer:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = Palette.INK
	box.set_border_width_all(2)
	box.set_corner_radius_all(8)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", box)
	badge.custom_minimum_size = Vector2(side, side)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var label := _plain_label(text)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	badge.add_child(label)
	return badge


## A row showing a die (a 1 or a 6: the faces DiceMeter draws) plus `bonus` (a card or power) making `result`.
func _add_sum(die: int, bonus: Control, result: Label) -> void:
	var row := UiKit.hbox(16)
	row.add_child(_dice(die, 1, 2.0))
	row.add_child(_plain_label("+"))
	row.add_child(bonus)
	row.add_child(_plain_label("="))
	row.add_child(result)
	_add(row)


## `count` dice showing `face` (1 or 6), `zoom` times the size of the ones in the race.
func _dice(face: int, count := 1, zoom := 1.4) -> Control:
	var meter := CardFx.DiceMeter.new(face, count)
	meter.lit = count
	meter.scale = Vector2.ONE * zoom
	var holder := Control.new()
	holder.custom_minimum_size = meter.custom_minimum_size * zoom
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.add_child(meter)
	return holder


## `picture` with the dice that bring it about and the rule beside it.
func _add_dice_rule(picture: Control, dice: Array[Control], rule: Label) -> void:
	var rolls := UiKit.hbox(10)
	for die in dice:
		rolls.add_child(die)
	_add_beside(picture, rule, rolls)


## `picture` with `note` beside it, under `heading` if there is one.
func _add_beside(picture: Control, note: Label, heading: Control = null) -> void:
	var row := UiKit.hbox(20)
	row.add_child(picture)
	var text := UiKit.vbox(6)
	text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if heading:
		text.add_child(heading)
	note.theme_type_variation = &""
	text.add_child(note)
	row.add_child(UiKit.expand(text))
	_add(row)


## A worked example: the picture of the move, with the sum and `note` beside it.
func _example(codes: String, note: Label, rival := 0) -> MoveStrip:
	var strip := MoveStrip.new(codes, PICTURE, rival)
	examples.append(strip)
	_add_beside(strip, note, _plain_label(strip.sum_text()))
	return strip


## An example with another car on the second square, seen from closer.
func _traffic_example(codes: String, note: Label) -> void:
	_example(codes, note, 2).min_spaces = 5


## An example of a move too long to share its row: the total and `note` go below it.
func _wide_example(codes: String, note: Label, dice := 0) -> MoveStrip:
	var strip := MoveStrip.new(codes, WIDE_PICTURE, 0, dice)
	examples.append(strip)
	var block := UiKit.vbox(4)
	block.add_child(strip)
	var row := UiKit.hbox(16)
	row.add_child(_plain_label("%d cl" % strip.total(codes.length())))
	note.theme_type_variation = &""
	row.add_child(UiKit.expand(note))
	block.add_child(row)
	_add(block)
	return strip
