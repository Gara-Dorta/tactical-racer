extends SceneTree
## Opens a test race with a scrollable list of every animation in the game on the left. Click
## one to play it (click again to replay); a caption on top says what it is and what to watch.
## Needs a display:
##   flatpak run org.godotengine.Godot --path . --script res://tools/animation_showcase.gd
##   ... -- shots     (plays them all in turn, saves a PNG of each to res://screenshots/showcase_*.png, quits)
##   ... -- sound     (with the game's sound effects, at the volumes set in Settings; no music)
## The race is only a stage: events are fed straight to the presenter, so the rules never see
## them, and every animation starts from the same staged scene.

const BASE := 30  # the stretch of road the cars drive on
const PAUSE := 1.0

## [title, what to watch, method that plays it]
const DEMOS := [
	["Starting grid card", "Shown when the race begins: qualifying times and power", "_demo_grid"],
	["Dice roll", "The 3D die drops in from the side, tumbling and bouncing, and settles with the roll on top", "_demo_dice"],
	["Six rolled", "A die on the sixes meter lights up with a bounce (3 sixes = bonus card)", "_demo_six"],
	["One rolled", "A die on the ones meter lights up (3 ones = a spin)", "_demo_one"],
	["Power bonus", "The +N squares from the driver's power appear by the dice", "_demo_power"],
	["Drive", "Rev-up shake and backfire, wheelie as it bites, a smoke puff per cl burned, tyre smoke on braking, squash on landing", "_demo_drive"],
	["Audience cheer", "The grandstand fans bounce in a staggered rhythm, then go completely bananas for a lap crossing", "_demo_audience"],
	["Overtake: barrel roll", "The camera zooms in as the passing car nears; in slow motion it hops and rolls with nitro flames, the passed car rocks and complains; then the camera zooms back out", "_demo_barrel_roll"],
	["Overtake: spin", "A pirouette while it keeps rolling forward", "_demo_trick_spin"],
	["Overtake: wheelie", "Front wheels up, then a bouncy landing", "_demo_wheelie"],
	["Spin (spin card)", "A card hops from the spin deck to its discard pile, then the car fishtails forward, overcorrects into a spin that carries it on, and slides back three squares still spinning", "_demo_spin_card"],
	["Roll-off", "Level cars: each driver rolls, the number pops up over their car, and the highest goes first", "_demo_roll_off"],
	["Off-track check: safe", "After a six a second, smaller die is tossed beside the first and turns green: \"Safe\"", "_demo_check_safe"],
	["Off track", "The check die lands on 1, turns red and shakes; the car loses control, skids off into the grass (\"Crash!\") and slowly backs up onto the verge", "_demo_off_track"],
	["Back on track", "\"Back on track!\" over the car; the die hops in place, showing the held six", "_demo_back_on_track"],
	["Reverse drive", "A console move back: the car reverses the whole way, tail tipping up as it pulls away", "_demo_reverse"],
	["Pit lane + pit stop", "Takes the slip road into the pit lane and stops in a box; the garage shutter rolls up and the crew swaps the tyres, flinging the old ones away; then drives out up the exit's slip road", "_demo_pit"],
	["Spin in the pit lane", "A spin card in the pit lane: the car fishtails and spins along the lane, short of its end, and slides back", "_demo_pit_spin"],
	["Mark a card", "The marked bonus card rises out of the hand", "_demo_mark_card"],
	["Play a card", "The marked card spins out of the hand and drops onto the discard pile with a bounce", "_demo_play_card"],
	["Draw a bonus card", "The top card lifts off the deck, flies to the middle, flips in a burst of light, joins the hand", "_demo_draw_card"],
	["Deck reshuffle", "Discards hop back onto the deck one by one, flipping face down; the deck shakes", "_demo_reshuffle"],
	["Being overtaken (close-up)", "The helmet whips round, the car rocks, the driver complains", "_demo_overtaken"],
	["Race results", "The game-over table", "_demo_results"],
]

var race: Race
var session: RaceSession
var presenter: RacePresenter
var cars: Array[CarView]
var _title: Label
var _detail: Label
var _list: ItemList
var _playing := false
var _deck: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().has("sound"):
		var audio := Audio.new()
		root.add_child(audio)
		# Effects only: the race playlist would start over at every replay.
		AudioServer.set_bus_mute(AudioServer.get_bus_index(&"Music"), true)
	race = load("res://race/race.tscn").instantiate()
	root.add_child(race)
	TranslationServer.set_locale("en")
	await _frames(20)
	session = race.start_race(RaceConfig.local_hot_seat(3))
	presenter = race.presenter
	cars = presenter.cars
	race.hud.grid_card_seconds = 99.0
	_deck = session.state.draw_pile.duplicate()
	_build_ui()
	await _frames(5)
	await _reset()
	if OS.get_cmdline_user_args().has("shots"):
		await _save_all()
		quit()


## Plays demo `index` from the staged scene. Ignored while another one is playing.
func _play(index: int) -> void:
	if _playing:
		return
	_playing = true
	_list.select(index)
	var demo: Array = DEMOS[index]
	_title.text = "%d. %s" % [index + 1, demo[0]]
	_detail.text = demo[1]
	await _reset()
	await call(demo[2])
	_playing = false


## Puts everything back: cars lined up on the road, no hand, full piles, nothing on screen.
func _reset() -> void:
	race.hud.close_grid()
	race.hud.show_game()
	for child in race.hud.hand.fly_layer.get_children():
		child.queue_free()
	race.hud.show_bonus(0)
	var state := session.state
	for p in state.players:
		p.cards.clear()
		p.sixes = 0
		p.ones = 0
	state.selected_card = -1
	state.phase = GameState.Phase.ROLL
	state.draw_pile.assign(_deck.slice(0, _deck.size() - 5))
	state.discard_pile.assign(_deck.slice(_deck.size() - 5))
	race.board.card_piles.reset()
	race.board.clear_options()
	for i in cars.size():
		cars[i].next_trick = -1
		_put(i, BASE - i)
	presenter.refresh_view(false)
	_look_at(BASE, 10.0)
	await _frames(25)


# --- The demos ---------------------------------------------------------------------------

func _demo_grid() -> void:
	race.rig.reset_view()
	var rows: Array[Dictionary] = []
	for i in cars.size():
		rows.append({"player": i, "time": 63250 + 870 * i, "power": 25 - i})
	presenter.present([{"type": "grid_formed", "grid": rows}])
	await _frames(int(3.0 * 60))
	race.hud.close_grid()
	await _settle()


func _demo_dice() -> void:
	await _present([{"type": "dice_rolled", "player": 0, "value": 4}])


func _demo_six() -> void:
	await _present([{"type": "six_rolled", "player": 0, "count": 1}])
	await _present([{"type": "six_rolled", "player": 0, "count": 2}])
	await _present([{"type": "six_rolled", "player": 0, "count": 3}])


func _demo_one() -> void:
	await _present([{"type": "one_rolled", "player": 0, "count": 1}])
	await _present([{"type": "one_rolled", "player": 0, "count": 2}])


func _demo_power() -> void:
	await _present([{"type": "power_used", "player": 0, "value": 3}])


func _demo_drive() -> void:
	_look_at(BASE + 3, 10.0)
	await _present([{"type": "car_moved", "player": 0, "from": BASE, "to": BASE + 5, "costs": [1, 2, 1, 2, 3]}])


func _demo_audience() -> void:
	var stands: Array = race.board.props_by_type.get("grandstand", [])
	if stands.is_empty():
		return
	var stand: Node3D = stands[0]
	race.rig.frame(stand.global_position + Vector3.UP * 0.8, 7.0,
		CameraRig.ISO_YAW + PI, CameraRig.ISO_PITCH)
	await _frames(45)
	race.board.audience_cheer(0.9)
	await _frames(90)
	race.board.audience_cheer(1.35, 2.5)
	await _frames(90)


func _demo_barrel_roll() -> void:
	await _overtake_demo(CarView.Trick.BARREL_ROLL)


func _demo_trick_spin() -> void:
	await _overtake_demo(CarView.Trick.SPIN)


func _demo_wheelie() -> void:
	await _overtake_demo(CarView.Trick.WHEELIE)


## Car 2 drives past car 1, showing `trick` as it goes by: the camera follows it, zooming in
## for the trick.
func _overtake_demo(trick: int) -> void:
	_look_at(BASE - 1, CameraRig.FOLLOW_ZOOM)
	race.rig.follow(cars[1], true)
	cars[1].next_trick = trick
	await _present([{"type": "car_moved", "player": 1, "from": BASE - 1, "to": BASE + 3, "costs": [1, 1, 1, 1]}])


func _demo_roll_off() -> void:
	_put(1, BASE)
	await _present([{"type": "roll_off_started", "players": [0, 1]},
		{"type": "roll_off_rolled", "player": 0, "value": 2}, {"type": "roll_off_rolled", "player": 1, "value": 5},
		{"type": "rolled_off", "player": 1, "rolls": [{"player": 1, "values": [5]}, {"player": 0, "values": [2]}]}])


func _demo_spin_card() -> void:
	# The same as a "spun" event, split in two so the camera can watch the deck, then the car.
	_look_at_point(race.board.card_piles.global_position, 8.0)
	await _frames(40)
	await race.board.card_piles.draw_spin(3)
	await _frames(30)
	_look_at(BASE, 10.0)
	await _frames(40)
	await presenter._animate_spin(0, BASE, BASE - 3)
	await _frames(int(PAUSE * 60))


func _demo_check_safe() -> void:
	await _present([{"type": "dice_rolled", "player": 0, "value": 6},
		{"type": "check_rolled", "player": 0, "value": 4, "off_track": false}])


func _demo_off_track() -> void:
	_look_at(BASE, 7.0)
	await _frames(20)
	await _present([{"type": "dice_rolled", "player": 0, "value": 6},
		{"type": "check_rolled", "player": 0, "value": 1, "off_track": true},
		{"type": "went_off_track", "player": 0, "check": 1}])


func _demo_back_on_track() -> void:
	_look_at(BASE, 7.0)
	await _frames(20)
	await _present([{"type": "back_on_track", "player": 0, "value": 9, "dice": 6}])


func _demo_reverse() -> void:
	_look_at(BASE - 4, 10.0)
	await _frames(20)
	await _present([{"type": "car_shifted", "player": 2, "from": BASE - 2, "to": BASE - 6}])


func _demo_pit() -> void:
	# Two spaces before the pit lane, so the car takes the entry's slip road; out again after the
	# stop, up the exit's slip road and onto the road.
	var entry: int = race.track.pit["from"]
	var box := entry + race.track.pit_box_space(1)
	var exit := entry + race.track.pit_length()
	_put(2, entry - 2)
	_look_at(entry + 1, 10.0)
	await _frames(40)
	var into: Array = [false]
	for _space in range(entry, box + 1):
		into.append(true)
	await _present([{"type": "car_moved", "player": 2, "from": entry - 2, "to": box,
		"costs": into.map(func(p: bool) -> int: return 0 if p else 1), "pit": into}])
	await _present([{"type": "pit_stop", "player": 2}])
	var out: Array = []
	for progress in range(box + 1, exit + 2):
		out.append(progress < exit)
	await _present([{"type": "car_moved", "player": 2, "from": box, "to": exit + 1 - race.track.pit_extra(),
		"costs": out.map(func(p: bool) -> int: return 0 if p else 1), "pit": out}])


func _demo_pit_spin() -> void:
	var entry: int = race.track.pit["from"]
	var at := entry + race.track.pit_length() - 2
	presenter._verge[2] = 0
	presenter._in_pit[2] = true
	presenter._arrive(2, at)
	cars[2].place(presenter.car_spot(2, at), race.board.travel_direction(at))
	_look_at(at, 8.0)
	await _frames(40)
	await presenter._animate_spin(2, at, at - 2)
	await _frames(int(PAUSE * 60))


func _demo_mark_card() -> void:
	await _give_hand([9, 7, 10])
	await _present([{"type": "card_selected", "player": session.state.current, "card": 2}])


func _demo_play_card() -> void:
	await _give_hand([9, 7, 10])
	var me := session.state.current
	await _present([{"type": "card_selected", "player": me, "card": 2}])
	await _present([{"type": "card_played", "player": me, "card": 2, "value": 10}])


func _demo_draw_card() -> void:
	await _give_hand([9, 7])
	await _present([{"type": "card_drawn", "player": session.state.current, "value": 8, "source": "deck"}])
	session.state.current_player().cards.assign([9, 7, 8])


func _demo_reshuffle() -> void:
	_look_at_point(race.board.card_piles.global_position, 8.0)
	await _frames(40)
	await _present([{"type": "deck_reshuffled", "player": 0, "count": _deck.size()}])


func _demo_overtaken() -> void:
	_look_at_point(cars[0].global_position, 4.0)
	await _frames(40)
	cars[0].get_overtaken(cars[1])
	await _frames(int(1.8 * 60))


func _demo_results() -> void:
	race.rig.reset_view()
	var state := session.state
	for i in state.players.size():
		state.players[i].finished = i < 2
	presenter.show_results(0, range(state.players.size()))
	await _frames(30)


# --- Helpers -----------------------------------------------------------------------------

## Gives the driver whose hand is on screen the cards `values`, with the whole board in view.
func _give_hand(values: Array[int]) -> void:
	race.rig.reset_view()
	session.state.current_player().cards.assign(values)
	presenter.refresh_view(true)
	await _frames(40)


## Puts car `i` on space `progress` at once, on the road.
func _put(i: int, progress: int) -> void:
	presenter._verge[i] = 0
	presenter._in_pit[i] = false
	presenter._arrive(i, progress)
	cars[i].place(presenter.car_spot(i, progress), race.board.travel_direction(progress))


func _look_at(progress: int, zoom: float) -> void:
	_look_at_point(race.board.square_position(progress), zoom)


func _look_at_point(at: Vector3, zoom: float) -> void:
	race.rig.frame(at, zoom, CameraRig.ISO_YAW, CameraRig.ISO_PITCH)


func _present(events: Array[Dictionary]) -> void:
	presenter.present(events)
	await _settle()
	await _frames(int(PAUSE * 60))


func _settle() -> void:
	await process_frame
	while presenter.busy:
		await process_frame


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## The caption on top and the list of animations down the left.
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	root.add_child(layer)
	var font: Font = load("res://assets/fonts/LilitaOne-Regular.ttf")

	var caption := _panel()
	caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 70)
	caption.grow_horizontal = Control.GROW_DIRECTION_BOTH
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	caption.add_child(box)
	_title = Label.new()
	_title.add_theme_font_override("font", font)
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.text = "Pick an animation"
	_detail = Label.new()
	_detail.add_theme_font_size_override("font_size", 20)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.text = "Click one in the list on the left (click again to replay)"
	box.add_child(_title)
	box.add_child(_detail)
	layer.add_child(caption)
	caption.resized.connect(func() -> void:
		caption.position.x = (caption.get_viewport_rect().size.x - caption.size.x) * 0.5)

	var side := _panel()
	side.anchor_top = 0.0
	side.anchor_bottom = 1.0
	side.offset_left = 12
	side.offset_top = 70
	side.offset_bottom = -110
	side.custom_minimum_size = Vector2(300, 0)
	var column := VBoxContainer.new()
	side.add_child(column)
	var heading := Label.new()
	heading.add_theme_font_override("font", font)
	heading.add_theme_font_size_override("font_size", 26)
	heading.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	heading.text = "Animations"
	column.add_child(heading)
	_list = ItemList.new()
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_font_size_override("font_size", 18)
	_list.add_theme_constant_override("v_separation", 8)
	for i in DEMOS.size():
		_list.add_item("%d. %s" % [i + 1, DEMOS[i][0]])
	_list.item_clicked.connect(func(index: int, _at: Vector2, _button: int) -> void: _play(index))
	column.add_child(_list)
	layer.add_child(side)


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.1, 0.82)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	return panel


## Plays every demo in turn and saves a picture of each one partway through.
func _save_all() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	for i in DEMOS.size():
		_play(i)
		await _frames(70)
		await RenderingServer.frame_post_draw
		var path := "res://screenshots/showcase_%02d_%s.png" % [i + 1, String(DEMOS[i][0]).to_snake_case().validate_filename()]
		root.get_viewport().get_texture().get_image().save_png(path)
		while _playing:
			await process_frame
