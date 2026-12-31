extends SceneTree
## Drives the real scene (menus, board, cars, HUD, presenter), fast-forwarded, like a player:
## the setup menu, a few rounds of racing, then the exit menu.
##   flatpak run org.godotengine.Godot --headless --path . --script res://tests/smoke_test.gd

const TURNS := 24

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, what: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + what)


func _run() -> void:
	Engine.time_scale = 20.0
	TranslationServer.set_locale("en")
	# The same dice every run, so the same turns are played and the same checks counted.
	RaceSession.fixed_seed = 12345
	var race: Race = load("res://race/race.tscn").instantiate()
	root.add_child(race)
	await process_frame
	await _test_setup_menu(race)
	await _test_racing(race)
	await _test_message_fits(race)
	await _test_roll_off(race)
	await _test_cards(race)
	await _test_console(race)
	await _test_exit_menu(race)
	await _test_save_load(race)
	await _test_resume_view(race)
	await _test_bot_race(race)
	await _test_spanish(race)
	await _test_audio(race)
	print("smoke test: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## The tutorial's pages fit their room, and its worked examples cost what the game charges.
func _test_tutorial(menu: SetupMenu) -> void:
	menu.title.tutorial_requested.emit()
	var tutorial := menu.tutorial
	check(tutorial.is_visible_in_tree() and not menu.title.is_visible_in_tree(), "the tutorial has its own screen")
	check(tutorial.pages.size() == TutorialScreen.PAGE_NAMES.size() and tutorial.previous_button.disabled,
		"it opens on the first page")
	for i in range(1, tutorial.pages.size()):
		tutorial.next_button.pressed.emit()
		check(tutorial.page == i and tutorial.pages[i].visible and not tutorial.pages[i - 1].visible,
			"next shows tutorial page %d" % (i + 1))
	check(tutorial.next_button.disabled, "and stops at the last page")
	check(tutorial.page_count.text == "10 / 10", "counting the pages")
	check(tutorial.examples.size() >= 12, "the tutorial has its worked examples")
	for strip in tutorial.examples:
		var codes := ""
		for color in strip.colors:
			codes += MoveStrip.COLOR_CODES.find_key(color)
		var track := Track.ring("Y" + codes + "YYYY")
		track.laps = 3
		var game := GameState.new()
		game.setup(track, [{"name": "A", "color": Color.WHITE}, {"name": "B", "color": Color.WHITE}], 100)
		game.start()
		var steps := strip.colors.size()
		game.players[game.current].progress = 0
		game.players[1 - game.current].progress = strip.rival if strip.rival > 0 else -1
		game.phase = GameState.Phase.MOVE
		game.dice = strip.dice
		game.card_bonus = steps - strip.dice
		for k in range(1, steps + 1):
			check(game.move_cost(game.current, k) == strip.total(k),
				"the game charges %d cl for %d squares of example %s" % [strip.total(k), k, codes])
	_test_tutorial_roads(tutorial)
	await _test_tutorial_watching(tutorial)
	tutorial.show_page(3)
	for way: Array in [[KEY_RIGHT, 4], [KEY_LEFT, 3]]:
		var key := InputEventKey.new()
		key.keycode = way[0]
		key.physical_keycode = way[0]
		key.pressed = true
		Input.parse_input_event(key)
		await process_frame
		await process_frame
		check(tutorial.page == way[1], "the arrow keys turn the tutorial's pages")
		key = key.duplicate()
		key.pressed = false
		Input.parse_input_event(key)
		await process_frame
	tutorial.back_requested.emit()
	check(menu.page == SetupMenu.Page.TITLE, "back returns to the title screen")
	menu.offer_tutorial()
	check(menu._tutorial_offer.visible, "someone new is offered the tutorial")
	menu._tutorial_offer.cancel_button.pressed.emit()
	check(not menu._tutorial_offer.visible and menu.page == SetupMenu.Page.TITLE, "and can say no")
	menu.offer_tutorial()
	menu._tutorial_offer.confirm_button.pressed.emit()
	check(menu.page == SetupMenu.Page.TUTORIAL, "or yes")
	menu.go_to(SetupMenu.Page.TITLE)


## The roads to try stopping on each have one cheapest stop, and picking a square says so.
func _test_tutorial_roads(tutorial: TutorialScreen) -> void:
	for r in TutorialScreen.TRY_ROADS.size():
		tutorial.road_buttons[r].pressed.emit()
		var strip := tutorial.try_strips[r]
		check(strip.visible and tutorial.try_total.text == "?", "road %d is put up with nothing picked" % r)
		check(range(3).all(func(b: int) -> bool: return tutorial.road_buttons[b].button_pressed == (b == r)), "and its button is lit")
		var totals := range(1, strip.colors.size() + 1).map(func(k: int) -> int:
			return tutorial.try_costs(k)[0] + tutorial.try_costs(k)[1])
		# The least any string of moves to the end can cost after stopping on each square, tried out.
		var least_from := [0]
		for from in range(strip.colors.size() - 1, 0, -1):
			least_from.push_front(range(from + 1, strip.colors.size() + 1).map(func(to: int) -> int:
				return FuelRules.total(FuelRules.step_costs(strip.colors.slice(from, to))) + least_from[to - from - 1]).min())
		for k in range(1, strip.colors.size() + 1):
			check(tutorial.try_costs(k)[1] == least_from[k - 1], "road %d after square %d costs at least %d cl" % [r, k, least_from[k - 1]])
		var best := totals.rfind(totals.min()) + 1
		check(totals.back() > totals.min() and best > 1, "road %d rewards stopping, but not at once: %s" % [r, totals])
		strip.square_hovered.emit(1)
		check(tutorial.try_now.text.ends_with("%d cl" % strip.total(1)) and tutorial.try_total.text == "?",
			"pointing at a square shows only this move's cost")
		for k in range(1, strip.colors.size() + 1):
			strip.square_picked.emit(k)
			check(tutorial.try_total.text == "%d cl" % totals[k - 1], "stopping on square %d of road %d adds up" % [k, r])
			check(tutorial.try_verdict.text.begins_with("Cheapest") == (k == best), "and says if it is the best stop")
			check((tutorial.try_verdict.text == "Just as cheap, but even slower.") == (k < best and totals[k - 1] == totals.min()),
				"or as cheap as it")
			check(tutorial.try_pace.text.begins_with("%d cl" % (totals[k - 1] if totals[k - 1] == totals.min() else totals[k - 1] - totals.min()))
				and tutorial.try_pace.text.ends_with("%d of 6" % k), "with the petrol spent or wasted, and how far it got")


## Every picture that can be watched plays to its end and is put back; hiding one stops it.
func _test_tutorial_watching(tutorial: TutorialScreen) -> void:
	var watched := 0
	for i in tutorial.pages.size():
		tutorial.show_page(i)
		for strip: MoveStrip in tutorial.pages[i].find_children("*", "MoveStrip", true, false):
			if not strip.watchable:
				continue
			while strip._you == null:
				await process_frame
			var at := strip._you.position
			strip.watch_button.pressed.emit()
			check(strip.playing and not strip.watch_button.visible, "Watch plays the picture on page %d" % (i + 1))
			await strip.played
			watched += 1
			check(strip._you.position.is_equal_approx(at) and strip.watch_button.visible, "then the still picture is back")
			strip.play()
			await process_frame
			tutorial.show_page(0 if i > 0 else 1)
			check(not strip.playing, "leaving the page stops it")
			tutorial.show_page(i)
	check(watched == 5, "five pictures can be watched")
	tutorial.show_page(3)
	var road := tutorial.try_strips[tutorial.try_index]
	while road._spans.is_empty():
		await process_frame
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = road.global_position + Vector2((road._spans[2].x + road._spans[2].y) * 0.5, road.size.y * 0.5)
	press.global_position = press.position
	road.hinting = true
	root.push_input(press, true)
	check(tutorial.try_picked == 3, "clicking the third square of the road picks it")
	check(not road.hinting and tutorial.try_result.visible, "which ends the hint and shows the result")
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	root.push_input(release, true)
	# Whatever was stopped must stay quiet once its timers would have ended.
	await create_timer(1.5).timeout


func _test_setup_menu(race: Race) -> void:
	var menu := race.setup_menu
	check(menu.visible and race.session == null, "the game opens on the setup menu")
	check(not race.exit_menu.enabled, "no exit menu on the setup screen")
	check(menu.page == SetupMenu.Page.TITLE and menu.title.is_visible_in_tree(), "the menu opens on the title screen")
	var greyed := menu.title.get_children().filter(func(c: Node) -> bool: return c is Button and c.disabled)
	check(greyed.size() == 1, "only Load game (no save) is greyed out")
	menu.title.online_requested.emit()
	var connect_page := menu.online_connect
	check(menu.page == SetupMenu.Page.ONLINE_CONNECT, "Online game opens the connect page")
	connect_page.player_name.text = "Ana"
	connect_page.mode_buttons[1].pressed.emit()
	check(not connect_page.hosting and connect_page.code.is_visible_in_tree() and connect_page.mode_buttons[1].button_pressed,
		"joining asks for the room code")
	connect_page.mode_buttons[0].pressed.emit()
	check(connect_page.hosting and not connect_page.code.is_visible_in_tree() and connect_page.player_name.text == "Ana",
		"creating does not, and keeps what was typed")
	menu.go_to(SetupMenu.Page.SETTINGS)
	check(menu.settings.is_visible_in_tree() and not menu.title.is_visible_in_tree() and not menu.local.is_visible_in_tree(),
		"settings has its own screen")
	check(menu.settings.language_buttons.size() == SettingsMenu.LANGUAGES.size(), "settings offers every language")
	check(menu.settings.window_mode.item_count == 3 and menu.settings.resolution.item_count >= 1,
		"settings offers display modes and resolutions")
	await _test_tutorial(menu)
	menu.go_to(SetupMenu.Page.CREDITS)
	check(menu.credits.is_visible_in_tree() and not menu.title.is_visible_in_tree(), "credits has its own screen")
	check(menu.credits.names.map(func(l: Label) -> String: return l.text) == ["Gara Dorta", "Gustavo Dorta Dorta",
			"Roberto Padrón Velazques", "Miguel Placencia Arteaga", "Santi Izquierdo Herrera"],
		"the credits name the author, the board game's inventor and its additional designers")
	check(menu.credits.source_link.uri == CreditsScreen.SOURCE_URL, "the credits link to the source code")
	menu.go_to(SetupMenu.Page.TITLE)
	menu.open(RaceConfig.local_hot_seat(2))
	menu.go_to(SetupMenu.Page.CIRCUIT)
	var local := menu.local
	check(local.is_visible_in_tree() and not menu.title.is_visible_in_tree(), "a local game is set up in the side panel")
	check(menu.covered_width() > 0.0, "the side panel reports the space it covers")
	var on_hidden := RaceConfig.local_hot_seat(2)
	on_hidden.map_path = "res://maps/cliffside.json"
	on_hidden.laps = 9
	local.load_config(on_hidden)
	check(local.build_config().map_path == RaceConfig.DEFAULT_MAP
		and local.laps.get_selected_id() == local.maps[local.map_index].laps,
		"a setup on a hidden circuit moves to the default one and its laps")
	local.load_config(RaceConfig.local_hot_seat(2))
	var other := 1 - local.map_index
	local.select_map(other)
	check(race.track == local.maps[other], "picking a circuit shows it")
	check(local.laps.get_selected_id() == local.maps[other].laps, "picking a circuit resets the laps to its default")
	local._next()
	check(menu.page == SetupMenu.Page.DRIVERS, "next goes to the drivers")
	local._next()
	check(menu.page == SetupMenu.Page.OPTIONS, "then to the race options")
	local._back()
	local._back()
	local._back()
	check(menu.page == SetupMenu.Page.TITLE and menu.covered_width() == 0.0, "back goes step by step to the title screen")
	local.select_map(1 - other)
	local.drivers.set_count(3)
	local.laps.select(1)
	local.fuel.select(0)
	local._reset_options()
	check(local.laps.get_selected_id() == local.maps[local.map_index].laps
		and local.fuel.selected == RaceConfig.DEFAULT_FUEL_LEVEL,
		"reset restores the race option defaults")
	local.laps.select(1)
	local.fuel.select(0)
	local.drivers.seats[0]["name"] = "  "
	var free_livery := RaceConfig.free_livery(local.drivers.racing_seats().map(func(s: Dictionary) -> int: return s["livery"]))
	check(not local.drivers.pick_livery(1, local.drivers.seats[0]["livery"]),
		"a colour another driver wears cannot be picked")
	check(local.drivers.pick_livery(1, free_livery), "a free colour can be picked")
	var config := local.build_config()
	check(config.seats.size() == 3, "three drivers chosen")
	check(config.laps == 2 and config.fuel_level == 0, "laps and petrol taken from the menu")
	check(config.seats[0]["name"] == RaceConfig.DEFAULT_NAMES[0], "a blank name falls back to the default")
	var picked_map := local.map_index
	var short_map := local.maps.find_custom(func(t: Track) -> bool: return t.short)
	local.fuel.select(2)
	local.select_map(short_map)
	check(local.fuel.selected == 2 and local.fuel.text.contains("(%d cl)" % Track.SHORT_RULES["fuel"][2])
		and local._map_buttons[short_map].text.ends_with("(short)"),
		"a short circuit is marked so and keeps the petrol choice, at its own amount")
	local.select_map(picked_map)
	var worn := config.seats.map(func(s: Dictionary) -> int: return s["livery"])
	check(worn.all(func(l: int) -> bool: return worn.count(l) == 1), "no two drivers share a colour")
	check(worn[1] == free_livery, "the picked colour is kept")
	check(config.seats.all(func(s: Dictionary) -> bool: return s["controller"] == RaceConfig.CONTROLLER_LOCAL_HUMAN),
		"every seat is a local human")
	# A setup saved before liveries were numbered: its paints become liveries, a retired one the
	# seat's default, and a shared one a free livery.
	var old_paint := (RaceConfig.LIVERIES[3]["color"] as Color).to_html()
	var clashing := RaceConfig.from_dict({"seats": [{"name": "A", "color": old_paint, "helmet": "ffffff"},
		{"name": "B", "color": old_paint, "helmet": "ffffff"}, {"name": "C", "color": "ff5a4e", "helmet": "ffffff"}]})
	check(clashing.seats.map(func(s: Dictionary) -> int: return s["livery"]) == [3, 3, 2],
		"an old setup's paints become liveries")
	local.drivers.load_seats(clashing)
	var settled := local.drivers.racing_seats().map(func(s: Dictionary) -> int: return s["livery"])
	check(settled.all(func(l: int) -> bool: return settled.count(l) == 1),
		"a loaded setup with shared colours gets a free colour for each driver")
	race.start_race(config)
	check(not menu.visible and race.exit_menu.enabled, "starting hides the menu and enables the exit menu")
	check(race.session.state.laps == 2 and race.presenter.cars.size() == 3, "the race uses the menu's settings")


func _test_racing(race: Race) -> void:
	var session := race.session
	var moved := 0
	var blocked := 0
	for turn in TURNS:
		if session.state.phase == GameState.Phase.OVER:
			break
		await _settle(race)
		while session.state.phase == GameState.Phase.ROLL_OFF:
			race.input.roll()
			await _settle(race)
		var player := session.state.current
		if session.state.phase == GameState.Phase.ROLL:  # not when back on track with a held roll
			race.input.roll()
			await _settle(race)
		if session.state.phase != GameState.Phase.MOVE or session.state.current != player:
			check(session.state.current != player, "a roll with no move (blocked, off track) passes the turn")
			blocked += 1
			continue
		race.input.move(session.state.legal_steps().max())
		moved += 1
	await _settle(race)
	var moves := session.action_log.filter(func(a: Dictionary) -> bool: return a["type"] == "move").size()
	check(moved + blocked == TURNS and moves == moved, "%d turns played" % TURNS)
	# No two cars ever share a lane: every car stands on its own spot.
	var spots := race.presenter.cars.map(func(c: CarView) -> Vector3: return c.position.snapped(Vector3.ONE * 0.05))
	for i in spots.size():
		check(spots.count(spots[i]) == 1, "car %d has a spot of its own" % i)


## Every message fits between the dice and camera panels, on the screen, with its text whole.
func _test_message_fits(race: Race) -> void:
	var hud := race.hud
	hud._check_box.visible = true  # The dice panel at its widest.
	hud.show_bonus(35)
	await process_frame
	await process_frame
	var spanish: Translation = load("res://locale/es.po")
	var texts: Array[String] = ["Ok"]
	for id in spanish.get_message_list():
		if (id.contains("%s") or id.contains("(Space)") or id.contains("square")) and id.length() < 140:
			for text: String in [id, spanish.get_message(id)]:
				texts.append(text.replace("%s", "Ayoze Amortiguador"))
	var bad: Array[String] = []
	var wrapped := 0
	for text in texts:
		hud.set_message(text)
		await process_frame
		var bar := hud._message_bar.get_global_rect()
		wrapped += 1 if hud._message.get_line_count() > 1 else 0
		if bar.intersects(hud._dice_panel.get_global_rect()) or bar.intersects(hud._camera_panel.get_global_rect()) \
				or not hud._root.get_global_rect().encloses(bar) or bar.intersects(hud.hand.get_global_rect()) \
				or not bar.encloses(hud._message.get_global_rect()) \
				or hud._message.get_visible_line_count() < hud._message.get_line_count():
			bad.append(text)
	check(texts.size() > 60 and wrapped > 0 and bad.is_empty(), "every message fits between the bottom panels: %s" % [bad])
	hud._check_box.visible = false
	hud.show_bonus(0)


## Two cars level: each driver presses Roll, again after a tie, and the winner is then straight on
## to picking a square, with the card they marked.
func _test_roll_off(race: Race) -> void:
	var session := race.start_race(RaceConfig.local_hot_seat(2))
	var state := session.state
	await _settle(race)
	session.forced_dice = [4, 4, 3, 3, 2, 4]
	for i in 2:
		race.input.roll()
		await _settle(race)
		race.input.move(4)  # both onto square 3, which has two lanes
		await _settle(race)
	var first := state.current
	check(state.phase == GameState.Phase.ROLL_OFF and not race.hud._roll_button.disabled, "level cars: the first driver may roll")
	race.input.roll()
	await _settle(race)
	check(state.current != first and state.phase == GameState.Phase.ROLL_OFF and not race.hud._roll_button.disabled,
		"then it waits for the other driver to roll")
	session.cheat({"type": "give_card", "player": state.current, "value": 7})
	await _settle(race)
	race.hud.card_clicked.emit(0)
	await _settle(race)
	race.input.roll()
	await _settle(race)
	check(state.current == first and state.phase == GameState.Phase.ROLL_OFF, "a tie: the first driver rolls again")
	race.input.roll()
	await _settle(race)
	check(state.selected_card == 0 and race.hud.hand.cards.get_child_count() == 1, "the other driver's card is still marked")
	race.input.roll()
	await _settle(race)
	check(state.current != first and state.phase == GameState.Phase.MOVE and state.dice == 4 and state.card_bonus == 7,
		"the winner picks a square with no other roll, card included")
	check(race.hud.hand.cards.get_child_count() == 0 and race.hud.hand.fly_layer.get_child_count() == 0, "the card left the hand")
	race.input.move(2)  # past square 4, which has one lane, so the other car can move
	await _settle(race)
	check(state.current == first and state.phase == GameState.Phase.MOVE and state.dice == 2, "then the other car moves its own roll")


## Three sixes in a row win a card, which flies into the hand; clicking it marks it, and the
## next roll plays it onto the discard pile.
func _test_cards(race: Race) -> void:
	var config := RaceConfig.local_hot_seat(1)
	config.fuel_level = 2  # Hard: 200 cl.
	var session := race.start_race(config)
	session.roll_dice = func() -> int: return 6
	var hud := race.hud
	await _settle(race)
	var piles := race.board.card_piles
	var deck_before := piles.deck_count
	var start := session.state.players[0].progress
	for i in 3:
		race.input.roll()
		await _settle(race)
		race.input.move(1)
		await _settle(race)
	var p := session.state.players[0]
	check(p.sixes == 3 and p.cards.size() == 1, "the third six wins a card")
	check(piles.deck_count == deck_before - 1 and hud.hand.cards.get_child_count() == 1, "the card left the deck pile for the hand")
	check(piles.get_node("Deck").get_child_count() == deck_before - 1, "the 3D deck lost a card")
	check(hud.hand.fly_layer.get_child_count() == 0, "no card left flying")
	var value := p.cards[0]
	hud.card_clicked.emit(0)
	await _settle(race)
	check(session.state.selected_card == 0, "clicking the card marks it")
	check((hud.hand.cards.get_child(0).get_child(0) as CardView).glow, "the marked card glows")
	session.roll_dice = func() -> int: return 2
	race.input.roll()
	await _settle(race)
	check(session.state.roll == 2 + value and p.cards.is_empty(), "the card adds to the dice")
	check(piles.discard == [value] and piles.get_node("Discard").get_child_count() == 1, "the card is on the 3D discard pile")
	check(piles.get_node("Loose").get_child_count() == 0, "no 3D card left in the air")
	check(hud._bonus_label.visible and hud.hand.cards.get_child_count() == 0, "the bonus shows by the dice")
	race.input.move(session.state.legal_steps().max())
	await _settle(race)
	check(p.progress == start + 3 + 2 + value, "the car moves dice + card")


## Ctrl+Shift+T opens the console; commands change the race and the board follows.
func _test_console(race: Race) -> void:
	var session := race.start_race(RaceConfig.local_hot_seat(2))
	await _settle(race)
	var me := session.state.current
	var other := 1 - me
	var other_start := session.state.players[other].progress
	var console := race.console
	var key := InputEventKey.new()
	key.physical_keycode = KEY_T
	key.ctrl_pressed = true
	key.shift_pressed = true
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	await process_frame
	check(console.visible, "Ctrl+Shift+T opens the console")
	console.execute("card 10")
	console.execute("move 4 p%d" % (other + 1))
	console.execute("fuel 7")
	console.execute("skids 3")
	await _settle(race)
	check(session.state.players[me].cards.has(10) and race.hud.hand.cards.get_child_count() == 1, "the card is in my hand")
	check(session.state.players[other].progress == other_start + 4, "the other car moved")
	var car: CarView = race.presenter.cars[other]
	check(car.position.distance_to(race.presenter.car_spot(other, other_start + 4)) < 0.05,
		"and its model is on its new square")
	check(race.hud._fuel_label.text.contains("7"), "the HUD shows the new petrol")
	check(race.hud._skids_label.text.contains("3"), "and the skids")
	check(console.log_view.get_parsed_text().contains("gets a +10 card"), "the console replies")
	console.execute("bogus")
	check(console.log_view.get_parsed_text().contains("Unknown command"), "and reports errors")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await process_frame
	await process_frame
	check(not console.visible and not race.exit_menu.visible, "Esc closes the console, not into the pause menu")


func _test_exit_menu(race: Race) -> void:
	race.input.roll()
	race.exit_menu.open()
	check(paused and race.exit_menu.visible, "the exit menu pauses the game")
	race.exit_menu._open_settings()
	check(race.exit_menu.settings.is_visible_in_tree() and paused, "the settings open in the pause menu, still paused")
	race.exit_menu._show(ExitMenu.View.TUTORIAL)
	check(race.exit_menu.tutorial.is_visible_in_tree() and not race.exit_menu.settings.visible and paused,
		"so does the tutorial")
	race.exit_menu.close()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for gauge: Array in [[race.hud._fuel_bar, "Petrol"], [race.hud._skids_label, "Tyres and pits"], [race.hud.hand.meter_panel, "Sixes and ones"]]:
		(gauge[0] as Control).gui_input.emit(click)
		check(paused and race.exit_menu.tutorial.is_visible_in_tree()
			and TutorialScreen.PAGE_NAMES[race.exit_menu.tutorial.page] == gauge[1], "clicking a gauge opens the tutorial on %s" % gauge[1])
		race.exit_menu.tutorial.back_requested.emit()
		check(not paused and not race.exit_menu.visible, "and back returns to the race")
	await _settle(race)
	race.exit_menu.open()
	race.exit_menu._open_settings()
	TranslationServer.set_locale("es")
	await process_frame
	check(race.hud._turn_label.text.begins_with("Turno de"), "changing the language there changes the HUD")
	TranslationServer.set_locale("en")
	await process_frame
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await process_frame
	await process_frame
	check(race.exit_menu.visible and race.exit_menu.view == ExitMenu.View.MENU and paused, "Esc goes back to the pause menu")
	race.exit_menu.close()
	check(not paused, "resume unpauses")
	await _settle(race)
	var old_session := race.session
	race.exit_menu.open()
	race.exit_menu._choose(race.exit_menu.restart_requested)
	check(race.session != old_session and race.session.state.players.all(
		func(p: PlayerState) -> bool: return p.progress == -1), "restart puts everyone back on the grid")
	check(not paused, "restart unpauses")
	race.input.roll()
	await _settle(race)
	# No save folder here, so nothing to offer: it leaves straight away (see _test_save_load).
	race.exit_menu.leave_requested.emit(ExitMenu.Leave.SETUP)
	check(race.setup_menu.visible and race.session == null and race.presenter.cars.is_empty(),
		"back to setup ends the race")
	check(not race.presenter.busy, "nothing left playing after leaving the race")


## Save game in the pause menu picks a slot; Load game on the title screen lists the slots and
## carries on the race saved in the one picked.
func _test_save_load(race: Race) -> void:
	race.save_dir = OS.get_user_data_dir().path_join("smoke_test_saves")
	DirAccess.make_dir_recursive_absolute(race.save_dir)
	_clear_saves(race.save_dir)
	var session := race.start_race(RaceConfig.local_hot_seat(3))
	await _settle(race)
	for i in 4:
		race.input.roll()
		await _settle(race)
		if session.state.phase == GameState.Phase.MOVE:
			race.input.move(session.state.legal_steps().max())
			await _settle(race)
	race.input.roll()
	await _settle(race)
	var menu := race.exit_menu
	check(race.needs_saving(), "a race that has started needs saving")
	race.request_leave(ExitMenu.Leave.QUIT)
	check(menu.visible and menu.view == ExitMenu.View.LEAVE_PROMPT, "quitting an unsaved race offers to save it first")
	menu._show(ExitMenu.View.MENU)
	check(not menu.save_button.disabled, "a race in progress can be saved")
	menu.save_button.pressed.emit()
	check(menu.slots.visible and menu.slots.buttons.size() == SavedGame.SLOTS, "Save game lists the slots")
	check(menu.slots.buttons.all(func(b: Button) -> bool: return not b.disabled and b.text.contains("empty")),
		"every slot can be saved to, and shows it is empty")
	check(not menu.slots.stamp.visible and not menu.slots.leave_button.visible, "no stamp before saving")
	check(menu.slots.save_button.disabled, "Save waits for a slot to be picked")
	menu.slots.buttons[2].pressed.emit()
	check(not SavedGame.exists(SavedGame.slot_path(race.save_dir, 2)) and not menu.slots.save_button.disabled,
		"picking a slot only selects it")
	menu.slots.save_button.pressed.emit()
	check(SavedGame.exists(SavedGame.slot_path(race.save_dir, 2)), "Save saves to an empty slot straight away")
	check(menu.slots.visible and menu.slots.stamp.visible and menu.slots.note.text == "Saved!"
		and menu.slots.stamp.get_parent() == menu.slots.buttons[2],
		"the slot list stays open and says the game was saved")
	check(menu.slots.buttons[2].text.contains(session.track.name), "the slot shows the saved circuit")
	check(not menu.slots.leave_button.visible, "no Quit button when not quitting")
	check(not race.needs_saving(), "a saved race needs no saving")
	menu.close()
	var saved := session.state.to_dict()
	race.show_setup()
	var title := race.setup_menu.title
	check(not title.load_button.disabled, "Load game is on once a slot holds a save")
	title.load_button.pressed.emit()
	var slots := race.setup_menu.load_slots
	check(race.setup_menu.page == SetupMenu.Page.LOAD and slots.is_visible_in_tree(), "Load game shows the slots")
	check(slots.buttons[0].disabled and not slots.buttons[2].disabled, "only the full slots can be picked")
	check(slots.load_button.disabled and slots.delete_button.disabled, "Load and Delete wait for a slot to be picked")
	slots.buttons[2].pressed.emit()
	check(slots.selected == 2 and slots.buttons[2].button_pressed and not slots.load_button.disabled,
		"clicking a slot selects it")
	check(race.session == null, "selecting a slot does not load it yet")
	slots.load_button.pressed.emit()
	await _settle(race)
	var loaded := race.session
	check(loaded != null and loaded != session and not race.setup_menu.visible, "loading a slot starts its race")
	check(loaded.state.to_dict() == saved, "the loaded race is where it was saved")
	var save_path := SavedGame.slot_path(race.save_dir, 2)
	var file_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	check(int(file_data.get("version", 0)) == SavedGame.VERSION
		and file_data.get("game_version") == SavedGame.game_version() and SavedGame.game_version() != "",
		"a save records its format and the game's version")
	# Saves in another format, in the first slot: listed, to delete but not to load.
	var other_path := SavedGame.slot_path(race.save_dir, 0)
	for version in [SavedGame.VERSION - 1, SavedGame.VERSION + 1]:
		file_data["version"] = version
		var other := FileAccess.open(other_path, FileAccess.WRITE)
		other.store_string(JSON.stringify(file_data))
		other.close()
		check(SavedGame.read(other_path).is_empty(), "a save in format %d is refused" % version)
		slots.refresh()
		slots.select(0)
		check(slots.buttons[0].text.contains("another version") and slots.load_button.disabled
			and not slots.delete_button.disabled, "its slot says so, and it can only be deleted")
	SavedGame.delete(other_path)
	slots.refresh()
	slots.select(2)
	check(not slots.load_button.disabled, "a save in this format can be loaded")
	slots.select(-1)
	check(race.presenter.cars.size() == 3 and race.exit_menu.enabled, "with its cars on the board")
	for i in 3:
		var p := loaded.state.players[i]
		# A car that went off track waits on the verge for its next turn.
		var spot := race.board.verge_position(p.progress, 1.0) if p.off_track \
			else race.presenter.car_spot(i, p.progress)
		check(race.presenter.cars[i].position.distance_to(spot) < 0.05,
			"car %d stands where it was saved" % (i + 1))
	check(not race.needs_saving(), "a race just loaded needs no saving")
	if loaded.state.phase == GameState.Phase.MOVE:
		race.input.move(loaded.state.legal_steps().max())
	else:
		race.input.roll()
	await _settle(race)
	check(loaded.action_log.size() >= 1, "and play carries on")
	check(race.needs_saving(), "a move after loading needs saving again")
	race.request_leave(ExitMenu.Leave.QUIT)
	check(menu.view == ExitMenu.View.LEAVE_PROMPT, "so quitting offers to save")
	menu._open_slots(true)
	var before := FileAccess.get_file_as_string(SavedGame.slot_path(race.save_dir, 2))
	menu.slots.buttons[2].pressed.emit()
	menu.slots.save_button.pressed.emit()
	check(menu.slots.confirm.visible and menu.slots.confirm.title.text == "Overwrite save?"
		and not menu.slots.stamp.visible
		and FileAccess.get_file_as_string(SavedGame.slot_path(race.save_dir, 2)) == before,
		"saving over a full slot asks in a pop-up first")
	menu.slots.confirm.close()
	check(not menu.slots.confirm.visible and not menu.slots.stamp.visible
		and FileAccess.get_file_as_string(SavedGame.slot_path(race.save_dir, 2)) == before,
		"Cancel keeps the old save")
	menu.slots.save_button.pressed.emit()
	menu.slots.confirm.confirm_button.pressed.emit()
	check(not menu.slots.confirm.visible and menu.slots.stamp.visible
		and FileAccess.get_file_as_string(SavedGame.slot_path(race.save_dir, 2)) != before,
		"confirming overwrites it")
	check(menu.slots.leave_button.visible and menu.slots.leave_button.text == "Quit game",
		"saving from the quit prompt offers to quit")
	menu.close()
	if race.session.state.phase == GameState.Phase.MOVE:
		race.input.move(race.session.state.legal_steps().max())
	else:
		race.input.roll()
	await _settle(race)
	race.request_leave(ExitMenu.Leave.SETUP)
	check(menu.view == ExitMenu.View.LEAVE_PROMPT and menu._prompt_title.text == "Back to setup?",
		"back to setup asks too")
	menu._open_slots(true)
	menu.slots.buttons[2].pressed.emit()
	menu.slots.save_button.pressed.emit()
	menu.slots.confirm.confirm_button.pressed.emit()
	check(menu.slots.leave_button.visible and menu.slots.leave_button.text == "Back to setup",
		"and after saving offers to go on to the setup")
	menu.slots.leave_button.pressed.emit()
	check(race.session == null and race.setup_menu.visible, "which leaves the race")
	race.start_race(RaceConfig.local_hot_seat(2))
	await _settle(race)
	# Delete asks once, then deletes; the slot empties and Load game greys out.
	race.show_setup()
	title.load_button.pressed.emit()
	slots.buttons[2].pressed.emit()
	slots.delete_button.pressed.emit()
	var path := SavedGame.slot_path(race.save_dir, 2)
	check(SavedGame.exists(path) and slots.confirm.visible and slots.confirm.title.text == "Delete save?",
		"Delete asks in a pop-up first")
	slots.confirm.confirm_button.pressed.emit()
	check(not SavedGame.exists(path) and slots.buttons[2].disabled and slots.selected == -1
		and slots.load_button.disabled and not slots.confirm.visible, "confirming deletes the save")
	slots.back_requested.emit()
	check(title.load_button.disabled, "Load game is greyed out with no save")
	_clear_saves(race.save_dir)


## A loaded race shows every car where play left it. Live play builds the view event by event;
## loading rebuilds it from the state (RacePresenter.begin). One car waits in the pit lane and
## one off track, the states the rebuild has to restore beyond the plain road.
func _test_resume_view(race: Race) -> void:
	_clear_saves(race.save_dir)
	var session := race.start_race(RaceConfig.local_hot_seat(3))
	await _settle(race)
	var state := session.state
	check(race.rig.is_following() and is_equal_approx(race.rig._yaw, CameraRig.ISO_YAW),
		"a race starts with the camera following a car from the isometric angle")
	check(state.track.has_pit(), "the default circuit has a pit lane")
	# The current car drives up to the pit entry, asks to stop and turns into the pit lane.
	var pitting := state.current
	session.cheat({"type": "shift_car", "player": pitting,
		"squares": state.pit_start_of(pitting) - 1 - state.players[pitting].progress})
	await _settle(race)
	race.input.toggle_pit()
	session.forced_dice = [2]
	race.input.roll()
	await _settle(race)
	race.input.move(1)
	await _settle(race)
	check(state.players[pitting].in_pit, "a car turns into the pit lane")
	# The next car rolls a six and fails the check.
	var sliding := state.current
	session.forced_dice = [GameState.DICE_SIDES, GameState.OFF_TRACK_CHECK]
	race.input.roll()
	await _settle(race)
	check(sliding != pitting and state.players[sliding].off_track, "a car goes off track")
	var live: Array = race.presenter.cars.map(func(car: CarView) -> Vector3: return car.position)
	check(race.save_game(0), "the race saves")
	race.exit_menu.close()
	check(race.load_game(0) != null, "and loads")
	await _settle(race)
	for i in live.size():
		check(race.presenter.cars[i].position.distance_to(live[i]) < 0.05,
			"a loaded race shows car %d where play left it" % (i + 1))
	_clear_saves(race.save_dir)


func _clear_saves(dir: String) -> void:
	for slot in SavedGame.SLOTS:
		SavedGame.delete(SavedGame.slot_path(dir, slot))


## Three bots race to the end with no help: checks the bots and the pacing between them.
func _test_bot_race(race: Race) -> void:
	var config := RaceConfig.local_hot_seat(3)
	config.laps = 1
	for seat in config.seats:
		seat["controller"] = RaceConfig.CONTROLLER_BOT
	var session := race.start_race(config)
	# Rolls that make no move (blocked, off track) and moves with no roll (back on track).
	var counts := {"player_blocked": 0, "went_off_track": 0, "back_on_track": 0, "roll_off_rolled": 0}
	session.events_applied.connect(func(events: Array[Dictionary]) -> void:
		for e in events:
			if counts.has(e["type"]):
				counts[e["type"]] += 1)
	var frames := 0
	while session.state.phase != GameState.Phase.OVER and frames < 60000:
		await process_frame
		frames += 1
	check(session.state.phase == GameState.Phase.OVER, "a race of bots reaches the finish on its own")
	check(session.state.winner >= 0, "a bot wins (nobody strands themselves)")
	var rolls := session.action_log.filter(func(a: Dictionary) -> bool: return a["type"] == "roll").size()
	var moves := session.action_log.filter(func(a: Dictionary) -> bool: return a["type"] == "move").size()
	check(rolls + counts["back_on_track"] == moves + counts["roll_off_rolled"] + counts["player_blocked"] + counts["went_off_track"],
		"every bot roll is followed by a move, unless blocked or off track")
	check(session.state.players.all(func(p: PlayerState) -> bool: return p.finished or p.stranded),
		"the race ends once every car has finished or is out of petrol")


func _settle(race: Race) -> void:
	await process_frame
	while race.presenter.busy:
		await process_frame


## Switches the running game to Spanish: the menus, pause menu and HUD change language, and
## no English message id is left on screen.
func _test_spanish(race: Race) -> void:
	var english: Dictionary = {}
	var spanish: Translation = load("res://locale/es.po")
	for id in spanish.get_message_list():
		if spanish.get_message(id) != id:
			english[id] = true
	TranslationServer.set_locale("es")
	await process_frame
	race.show_setup()
	var menu := race.setup_menu
	for page in [SetupMenu.Page.TITLE, SetupMenu.Page.TUTORIAL, SetupMenu.Page.SETTINGS, SetupMenu.Page.CIRCUIT, SetupMenu.Page.DRIVERS, SetupMenu.Page.OPTIONS]:
		menu.go_to(page)
		await process_frame
		_check_translated(menu, english, "setup page %d" % page)
	# A joined player's view of a full setup, at each of the host's steps.
	var config := RaceConfig.local_hot_seat(RaceConfig.MAX_SEATS)
	config.seats[1].merge({"controller": RaceConfig.CONTROLLER_REMOTE, "peer": 2, "name": "Ana"}, true)
	menu.go_to(SetupMenu.Page.ONLINE_WAIT)
	menu.online_wait.set_note(tr("The host stopped the race."))
	for step: LocalGameSetup.Step in LocalGameSetup.STEP_NAMES:
		menu.online_wait.show_lobby("K7QM", [{"peer": 1, "name": "Gara"}, {"peer": 2, "name": "Ana"}],
			{"step": step, "config": config.to_dict()}, 2)
		await process_frame
		await process_frame
		_check_translated(menu.online_wait, english, "the joined player's step %d" % step)
		var height := menu._wait_panel.get_combined_minimum_size().y
		check(height <= 900 - 2 * SetupMenu.PANEL_MARGIN, "the joined player's step %d fits the screen (%d)" % [step, height])
	menu.go_to(SetupMenu.Page.TUTORIAL)
	for i in menu.tutorial.pages.size():
		menu.tutorial.show_page(i)
		await process_frame
		await process_frame
		_check_translated(menu.tutorial, english, "tutorial page %d" % (i + 1))
		var needed := menu.tutorial.pages[i].get_combined_minimum_size()
		check(needed.x <= TutorialScreen.PAGE_SIZE.x and needed.y <= TutorialScreen.PAGE_SIZE.y,
			"tutorial page %d fits in Spanish" % (i + 1))
	check(menu.local.laps.item_count == 5, "the laps dropdown offers five choices")
	race.start_race(RaceConfig.local_hot_seat(2))
	await _settle(race)
	_check_translated(race.hud, english, "the HUD")
	check(race.hud._message.text.begins_with("Tira el dado"), "the HUD speaks Spanish")
	var turn := race.hud._turn_label.text
	check(turn.begins_with("Turno de Paco Pistones") or turn.begins_with("Turno de Lola Llantas"),
		"default driver names are translated")
	race.exit_menu.open()
	_check_translated(race.exit_menu, english, "the pause menu")
	race.exit_menu.close()
	TranslationServer.set_locale("en")
	await process_frame
	race.show_setup()
	race.setup_menu.go_to(SetupMenu.Page.OPTIONS)
	check(race.setup_menu.local.next_button.text == "Start race", "switching back to English updates the menu")


## Fails for every visible Label or Button under `node` that still shows an English id.
func _check_translated(node: Node, english: Dictionary, where: String) -> void:
	for child in node.find_children("*", "", true, false):
		if not (child is Label or child is Button) or not (child as CanvasItem).is_visible_in_tree():
			continue
		var shown: String = child.text
		if child is Control and (child as Control).can_auto_translate():
			shown = child.tr(shown)
		if english.has(shown):
			check(false, "%s shows untranslated \"%s\"" % [where, shown])


## The help buttons can be hidden, and moving a volume slider sets its own bus and is remembered. Puts the player's settings back.
func _test_settings(race: Race) -> void:
	var had_settings := FileAccess.file_exists(UserSettings.PATH)
	var saved := FileAccess.get_file_as_bytes(UserSettings.PATH) if had_settings else PackedByteArray()
	var marks := race.hud.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.is_in_group(Hud.HELP_MARKS))
	check(marks.size() == 3, "three gauges have a help button")
	for shown: bool in [false, true]:
		race.setup_menu.settings.help_buttons[0 if shown else 1].pressed.emit()
		check(UserSettings.help_buttons() == shown and marks.all(func(m: Control) -> bool: return m.visible == shown),
			"the help buttons can be %s in the settings" % ("shown" if shown else "hidden"))
	var sliders := race.setup_menu.settings.volumes
	var levels := {&"Master": 0.25, &"Music": 0.5, &"SFX": 0.0}
	for bus: StringName in levels:
		# Away from the new level first, so that setting it always counts as a change.
		(sliders[bus] as HSlider).set_value_no_signal(1.0)
		(sliders[bus] as HSlider).value = levels[bus]
	for bus: StringName in levels:
		var index := AudioServer.get_bus_index(bus)
		check(is_equal_approx(UserSettings.volume(bus), levels[bus]), "the %s slider is remembered" % bus)
		check(is_equal_approx(AudioServer.get_bus_volume_linear(index), levels[bus]), "the %s slider sets its bus" % bus)
		check(AudioServer.is_bus_mute(index) == (levels[bus] == 0.0), "the %s bus is muted only at zero" % bus)
	race.setup_menu.settings.reset_volumes.pressed.emit()
	for bus: StringName in levels:
		var level: float = UserSettings.DEFAULT_VOLUMES[bus]
		check(is_equal_approx(UserSettings.volume(bus), level) and is_equal_approx((sliders[bus] as HSlider).value, level),
			"reset puts the %s slider back at its default" % bus)
		check(is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus)), level),
			"reset puts the %s bus back at its default" % bus)
	if had_settings:
		var file := FileAccess.open(UserSettings.PATH, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(UserSettings.PATH)
	UserSettings._cfg = null
	Audio.apply_volumes()


## Every effect the code plays exists, every music style has its tracks, and an Audio node
## follows the screens: menu music on the setup screen, the playlist in a race, muffled in the
## pause menu. (The race itself has no Audio node: app/boot.gd adds it only for the game.)
func _test_audio(race: Race) -> void:
	var effects := Audio.effect_names()
	# Audio.play(&"name") calls, and [&"name", jitter] entries of RacePresenter.EVENT_SOUNDS.
	var called := RegEx.create_from_string("(?:Audio\\.play(?:_after)?\\(|\\[(?=&\"\\w+\", [\\d.]+\\]))&\"(\\w+)\"")
	var used := 0
	for dir in ["app", "board", "cars", "race", "ui"]:
		for file in DirAccess.get_files_at("res://" + dir):
			if not file.ends_with(".gd"):
				continue
			for m in called.search_all(FileAccess.get_file_as_string("res://%s/%s" % [dir, file])):
				used += 1
				check(StringName(m.get_string(1)) in effects, "%s/%s plays an effect that exists: %s" % [dir, file, m.get_string(1)])
	check(used > 30, "the game plays sound effects (%d calls)" % used)
	check(Audio.STYLES.size() == Audio.STYLE_NAMES.size(), "every music style has a name")
	for style in Audio.STYLES:
		var tracks := Audio.tracks(style)
		check(not (tracks["menu"] as String).is_empty(), "the %s style has menu music" % style)
		check((tracks["race"] as Array).size() >= 4, "the %s style has a race playlist" % style)
	var audio := Audio.new()
	root.add_child(audio)
	race.show_setup()
	Audio.menu_music()
	check(audio._playing_path().contains("/menu_"), "the setup screen plays menu music")
	race.start_race(RaceConfig.local_hot_seat(2))
	Audio.race_music()
	check(audio._playing_path().contains("/race_01_"), "a race starts the playlist")
	race.exit_menu.open()
	check(audio._muffle_tween != null, "the pause menu muffles the music")
	race.exit_menu.close()
	check(&"dice_land" in effects and &"dice_land_1" in effects, "numbered variants play by their shared name too")
	for name in effects:
		Audio.play(name)
	check(audio._voices.any(func(v: AudioStreamPlayer) -> bool: return v.stream != null), "effects play")
	_test_settings(race)
	audio.queue_free()
	# The audio server lets go of stopped streams on its own thread.
	await create_timer(0.2, true, false, true).timeout
	check(AudioServer.get_bus_index(&"SFX") >= 0, "the effects have their own bus")
