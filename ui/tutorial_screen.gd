class_name TutorialScreen
extends VBoxContainer
## The tutorial: the rules a topic at a time, the petrol ones with worked examples (MoveStrip).
## Opened from the title screen and the pause menu. The topics down the left jump to any page;
## Previous and Next (or the left and right arrow keys) walk through them.

signal back_requested

const PAGE_NAMES := ["Turns", "Petrol", "Petrol examples", "Saving petrol", "Traffic", "Sixes and ones", "Cards",
	"Power", "Tyres and pits", "Finishing"]
## The topics' headings, and the page each one starts at.
const GROUP_NAMES := ["The basics", "Good to know"]
const GROUP_STARTS := [0, 5]
## Roads to try stopping on: a roll of six, so any square can be picked. On each, going all the way
## costs more than it has to, and stopping at the right square loses nothing.
const TRY_ROADS := ["YYBYYY", "YRYYYB", "RBYYYY"]
const ROAD_NAMES := ["Example 1", "Example 2", "Example 3"]
## Every page gets the same room, so the buttons stay put.
const PAGE_SIZE := Vector2(830, 620)
## Widths of the examples' pictures: with the text beside them, and across the page.
const PICTURE := 500.0
const WIDE_PICTURE := 830.0
const HALF_PICTURE := 405.0

var page := 0
var pages: Array[VBoxContainer] = []
var topic_buttons: Array[Button] = []
## Every worked example, on all the pages.
var examples: Array[MoveStrip] = []
var previous_button: Button
var next_button: Button
## The roads of the page to try stopping on (TRY_ROADS); one shows at a time.
var try_strips: Array[MoveStrip] = []
var try_index := 0
## A button per road.
var road_buttons: Array[Button] = []
## The square picked on it; 0 while the player is still choosing.
var try_picked := 0
var try_now: Label
var try_next: Label
var try_total: Label
var try_verdict: Label
## Its panel, green for the cheapest stop and orange for a dearer one, with a tick or an arrow.
var try_result: PanelContainer
var try_mark: Label
## Under the verdict: the petrol spent (or wasted) and how far the move got.
var try_pace: Label
var page_count: Label

## The page being filled in by the _add_ functions.
var _filling: VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	# The way out is up here, apart from the topics and the buttons that turn pages.
	var header := UiKit.hbox(0)
	var balance := Control.new()  # As wide as the button, so the title stays in the middle.
	header.add_child(balance)
	header.add_child(UiKit.expand(UiKit.label("Tutorial", &"Title", true)))
	var leave := UiKit.button("✕ Leave tutorial", func() -> void: back_requested.emit())
	leave.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	leave.resized.connect(func() -> void: balance.custom_minimum_size.x = leave.size.x)
	header.add_child(leave)
	add_child(header)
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
		if GROUP_STARTS.has(index):
			topics.add_child(UiKit.label(GROUP_NAMES[GROUP_STARTS.find(index)], &"Small"))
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
	actions.add_child(UiKit.spacer())
	previous_button = UiKit.button("Previous", func() -> void: show_page(page - 1), 150)
	actions.add_child(previous_button)
	page_count = _plain_label("")
	page_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page_count.custom_minimum_size.x = 80
	actions.add_child(page_count)
	next_button = UiKit.button("Next", func() -> void: show_page(page + 1), 150)
	actions.add_child(next_button)
	add_child(actions)
	show_page(0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var ways := {&"ui_left": -1, &"ui_right": 1}
	for action: StringName in ways:
		if event.is_action_pressed(action):
			show_page(page + ways[action])
			get_viewport().set_input_as_handled()


func show_page(index: int) -> void:
	page = clampi(index, 0, pages.size() - 1)
	for i in pages.size():
		pages[i].visible = i == page
	UiKit.select_only(topic_buttons, page)
	page_count.text = "%d / %d" % [page + 1, pages.size()]
	previous_button.disabled = page == 0
	next_button.disabled = page == pages.size() - 1


func _add_turns() -> void:
	_add(UiKit.paragraph("Finish first, without running out of petrol.", &""))
	_add(UiKit.paragraph("Roll, then click a lit square. You can stop short of your roll.", &""))
	_example("YYRY", UiKit.paragraph("A roll of 4. Over each square: what it costs to stop there."))
	_add(UiKit.paragraph("The leader moves first in each round.", &""))
	var level := MoveStrip.new("YY", PICTURE, 1)
	level.pose = MoveStrip.Pose.LEVEL
	level.min_spaces = 5
	var rolls := UiKit.hbox(10)
	rolls.add_child(_car_die(MoveStrip.YOU, 6))
	rolls.add_child(_car_die(MoveStrip.RIVAL, 1))
	_add_beside(level, UiKit.paragraph("Catch a car and stop on its square, and you roll to see who goes first."), rolls)


## One move worked through square by square.
func _add_petrol() -> void:
	_add(UiKit.paragraph("Yellow squares cost 0 cl, red 1 cl and blue 2 cl. Say you roll a 5 and go all the way:", &""))
	var strip := MoveStrip.new("YRYBY", WIDE_PICTURE)
	strip.numbered = true
	strip.watchable = true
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
	_add(UiKit.paragraph("Try it: you rolled a 6. Click where you would stop to reach the end for the least petrol.", &""))
	var roads := UiKit.hbox(8)
	for i in TRY_ROADS.size():
		var road := UiKit.toggle(ROAD_NAMES[i], show_road.bind(i), 150, false)
		road_buttons.append(road)
		roads.add_child(road)
	_add(roads)
	for codes: String in TRY_ROADS:
		var strip := MoveStrip.new(codes, WIDE_PICTURE)
		strip.pickable = true
		strip.hinting = true
		strip.square_hovered.connect(_try_hover)
		strip.square_picked.connect(_try_pick)
		try_strips.append(strip)
		examples.append(strip)
		_add(strip)
	var sums := UiKit.vbox(8)
	try_now = _sum_row(sums, "This move")
	try_next = _sum_row(sums, "Next moves, at least")
	sums.add_child(HSeparator.new())
	try_total = _sum_row(sums, "Total to the end")
	_add(sums)
	_add_try_result()
	show_road(0)
	_add(UiKit.paragraph("If you cannot pay for the next square, you are out. There is no refuelling.", &""))


## Puts road `index` of TRY_ROADS up, with no square picked yet.
func show_road(index: int) -> void:
	try_index = index
	UiKit.select_only(road_buttons, index)
	for i in try_strips.size():
		try_strips[i].visible = i == try_index
	_try_hover(0)


## What the move to square `steps` costs, and the least the squares after it can: each its own
## colour, by stopping again before a dear one's price is carried on.
func try_costs(steps: int) -> Array[int]:
	var colors := try_strips[try_index].colors
	var out: Array[int] = [_price(colors.slice(0, steps)), FuelRules.total(FuelRules.step_costs(colors.slice(steps), 0))]
	return out


## Pointing at a square: what the move there costs.
func _try_hover(steps: int) -> void:
	if steps > 0 and steps == try_picked:
		return
	try_picked = 0
	try_strips[try_index].show_way(steps)
	try_now.text = _sum_of(try_strips[try_index].colors.slice(0, steps)) if steps > 0 else "?"
	try_next.text = "?"
	try_total.text = "?"
	try_result.visible = false


## The panel that says how good the stop was, in room kept for it so the page does not jump.
func _add_try_result() -> void:
	var room := Control.new()
	room.custom_minimum_size.y = 72
	_add(room)
	try_result = PanelContainer.new()
	try_result.set_anchors_preset(Control.PRESET_FULL_RECT)
	room.add_child(try_result)
	var row := UiKit.hbox(12)
	try_result.add_child(row)
	try_mark = _plain_label("")
	row.add_child(try_mark)
	try_verdict = UiKit.label("", &"Heading")
	try_verdict.add_theme_font_size_override("font_size", 20)
	var lines := UiKit.vbox(0)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_child(try_verdict)
	try_pace = UiKit.label("")
	try_pace.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lines.add_child(try_pace)
	row.add_child(UiKit.expand(lines))


## A square was clicked: what getting to the end costs from there, and whether another stop is better:
## cheaper, or further on for the same petrol.
func _try_pick(steps: int) -> void:
	try_picked = 0
	_try_hover(steps)
	try_picked = steps
	for strip in try_strips:
		strip.hinting = false
	var colors := try_strips[try_index].colors
	var costs := try_costs(steps)
	var total := costs[0] + costs[1]
	try_next.text = "%d cl" % costs[1]
	try_total.text = "%d cl" % total
	var totals := range(1, colors.size() + 1).map(func(k: int) -> int: return try_costs(k)[0] + try_costs(k)[1])
	var least: int = totals.min()
	var best := totals.rfind(least) + 1  # The furthest of the cheapest stops.
	var color := Palette.CARROT
	if steps == best:
		color = Palette.LEAF_LIGHT
		try_verdict.text = "Cheapest, but slower."
	elif total == least:
		color = Palette.SUN
		try_verdict.text = "Just as cheap, but even slower."
	elif steps == colors.size():
		try_verdict.text = "Fastest, but it costs more."
	else:
		try_verdict.text = "You can spend less."
	try_pace.text = tr("%d cl · you move %d of 6") % [total, steps] if total == least \
		else tr("%d cl too much · you move %d of 6") % [total - least, steps]
	try_mark.text = "✓" if steps == best else "↺"
	var box := MoveStrip._box(color.lightened(0.25), 10)
	box.content_margin_left = 14
	box.content_margin_right = 14
	try_result.add_theme_stylebox_override("panel", box)
	try_result.visible = true


static func _price(colors: Array[int]) -> int:
	return 0 if colors.is_empty() else FuelRules.total(FuelRules.step_costs(colors, colors.size()))


## The sum for entering squares of `colors`: "0 + 1 + 1 = 2 cl".
static func _sum_of(colors: Array[int]) -> String:
	if colors.size() < 2:
		return "%d cl" % _price(colors)
	var costs := FuelRules.step_costs(colors, colors.size())
	return "%s = %d cl" % [" + ".join(costs.map(func(c: int) -> String: return str(c))), _price(colors)]


## A row of a sum added to `box`: `caption` and, at its end, the figure. Returns the figure's label.
func _sum_row(box: VBoxContainer, caption: String) -> Label:
	var row := UiKit.hbox(14)
	row.add_child(UiKit.expand(UiKit.label(caption)))
	var figure := _plain_label("?")
	row.add_child(figure)
	box.add_child(row)
	return figure


func _add_traffic() -> void:
	_add(UiKit.paragraph("Each lane holds one car, and a full square blocks the way.", &""))
	_add(UiKit.paragraph("Passing a car on red or blue doubles the whole move.", &""))
	_traffic_example("YRY", UiKit.paragraph("You pass the green car on red: the whole move costs double.")).watchable = true
	_traffic_example("YR", UiKit.paragraph("You stop beside it, so you do not pass it: the usual price."))
	_traffic_example("YYR", UiKit.paragraph("You pass it on yellow: the usual price."))
	_add(UiKit.paragraph("That is enough to start playing. The rest can wait.", &""))


func _add_sixes_and_ones() -> void:
	var off := MoveStrip.new("YRY", PICTURE, 3)
	off.pose = MoveStrip.Pose.OFF_TRACK
	off.min_spaces = 5
	off.watchable = true
	_add_dice_rule(off, [_dice(6), _dice(1)], UiKit.paragraph("Every 6: a check die is rolled. On a 1 you go off the track, and move the 6 next turn instead."))
	var spin := MoveStrip.new("YRY", PICTURE)
	spin.pose = MoveStrip.Pose.SPUN
	spin.labels = ["-2", "-1", "0"]
	spin.min_spaces = 6
	spin.watchable = true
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
	var skids := UiKit.hbox(20)
	skids.add_child(_half_example("RYYYY", UiKit.paragraph("Not a skid.")))
	skids.add_child(_half_example("RYYYYY", UiKit.paragraph("One square more: a skid.")))
	_add(skids)
	_add(UiKit.paragraph("After five skids (three on a short circuit) you must stop in the pits. Press Pit stop to go sooner.", &""))
	var pits := MoveStrip.new("YRYBYY", 740, 5)
	pits.pose = MoveStrip.Pose.IN_PIT
	_add(pits)
	_add(UiKit.paragraph("The pit lane is free. Wait one turn in your box for new tyres.", &""))


func _add_finishing() -> void:
	_add(UiKit.paragraph("When the first car finishes, the cars still to move that round get their turn. The furthest past the line wins.", &""))
	var strip := MoveStrip.new("YYYYY", WIDE_PICTURE, 3)
	strip.line_after = 1
	strip.labels = ["", "", "P2", "", "P1"]
	strip.ghost = true
	strip.watchable = true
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


## A die showing `face` (1 or 6) on the colour of the car (RaceConfig.LIVERIES) that rolled it.
func _car_die(livery: int, face: int) -> PanelContainer:
	var badge := _badge("", RaceConfig.LIVERIES[livery]["color"], 56, 18)
	badge.get_child(0).queue_free()
	var middle := CenterContainer.new()
	middle.add_child(_dice(face))
	badge.add_child(middle)
	return badge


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
func _traffic_example(codes: String, note: Label) -> MoveStrip:
	var strip := _example(codes, note, 2)
	strip.min_spaces = 5
	return strip


## An example half the page wide: the sum and `note` go below it.
func _half_example(codes: String, note: Label) -> VBoxContainer:
	var strip := MoveStrip.new(codes, HALF_PICTURE)
	examples.append(strip)
	var block := UiKit.vbox(4)
	block.add_child(strip)
	block.add_child(_plain_label(strip.sum_text()))
	note.theme_type_variation = &""
	block.add_child(note)
	return block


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
