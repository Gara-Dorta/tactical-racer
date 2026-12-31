extends SceneTree
## Renders fixed views of the game to PNG files, to check art changes without playing.
## Needs a display (it renders a real window), so do not pass --headless:
##   flatpak run org.godotengine.Godot --path . --script res://tools/screenshots.gd
##   flatpak run org.godotengine.Godot --path . --script res://tools/screenshots.gd -- board car
##   ... -- map:mirage_mesa board props     (another map; images get the map name as a prefix)
##   ... -- lang:es setup circuit           (another language; images get it as a prefix)
## Views: setup (title screen), tutorial (one image per page), settings, credits, circuit, drivers, options (the local game steps),
##   picker (the drivers step with a colour picker open), online_connect, online_setup (the
##   host's drivers step with two players in the room), online_wait (a joined player's screen at each step), grid
## (the starting grid card), board, tooltip (the HUD with a help tooltip showing),
## markers (close-up of the move markers), cards (a hand with a card marked) and card_draw
## (a bonus card being revealed), piles (close-up of the deck and discard pile on the board), console, exit,
## orbit, car, props (one image per prop type). No names = all views.
## Images go to res://screenshots/ (ignored by git).

const OUT_DIR := "res://screenshots"
const ALL_VIEWS := ["setup", "tutorial", "settings", "credits", "circuit", "drivers", "picker", "options",
	"online_connect", "online_setup", "online_wait", "grid", "board", "tooltip", "markers", "cards", "card_draw", "piles", "console", "exit", "orbit", "spin", "results", "car", "props"]
## The same dice every time, so images are comparable between runs.
const DICE := [4, 2, 4, 5, 3, 6, 1, 4]

var race: Race
var _prefix := ""
var _map_path := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var views: Array = []
	var map := ""
	var lang := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("map:"):
			map = arg.trim_prefix("map:")
		elif arg.begins_with("lang:"):
			lang = arg.trim_prefix("lang:")
		else:
			views.append(arg)
	if views.is_empty():
		views = ALL_VIEWS
	_prefix = (lang + "_" if lang != "" else "") + (map + "_" if map != "" else "")
	_map_path = "res://maps/%s.json" % map if map != "" else ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	race = load("res://race/race.tscn").instantiate()
	root.add_child(race)
	# English unless asked, whatever the system language.
	TranslationServer.set_locale(lang if lang != "" else "en")
	await _frames(20)
	if views.has("setup"):
		await _save("setup")
	if views.has("tutorial"):
		race.setup_menu.go_to(SetupMenu.Page.TUTORIAL)
		for i in TutorialScreen.PAGE_NAMES.size():
			race.setup_menu.tutorial.show_page(i)
			await _frames(10)
			await _save("tutorial_%d" % (i + 1))
			if i == 3:
				race.setup_menu.tutorial.show_road(1)
				race.setup_menu.tutorial.try_strips[1].square_picked.emit(6)
				await _frames(5)
				await _save("tutorial_%d_picked" % (i + 1))
	for step in ["settings", "credits", "circuit", "drivers", "options"]:
		if views.has(step):
			race.setup_menu.go_to(SetupMenu.Page[step.to_upper()])
			if step == "circuit" and _map_path != "":
				var index := MapCatalog.index_of(_map_path)
				if index >= 0:
					race.setup_menu.local.select_map(index)
				else:
					push_warning("screenshots: %s is hidden, so the circuit step cannot show it" % _map_path)
			await _frames(30)
			await _save(step)
		if step == "drivers" and views.has("picker"):
			race.setup_menu.go_to(SetupMenu.Page.DRIVERS)
			race.setup_menu.local.drivers.set_count(4)
			await _frames(10)
			race.setup_menu.local.drivers._open_picker(1)
			await _frames(10)
			await _save("picker")
			race.setup_menu.local.drivers._close_picker()
	await _online_pages(views)
	await _play_scripted_race(views.has("grid"))
	if views.has("board"):
		await _frames(40)
		await _save("board")
	if views.has("tooltip"):
		await _show_tooltip(race.hud._skids_label)
		await _save("tooltip")
		var meter: Control = race.hud.find_children("*", "PanelContainer", true, false).filter(
			func(c: Control) -> bool: return c.tooltip_text.begins_with("Every third"))[0]
		await _show_tooltip(meter)
		await _save("tooltip_long")
		var away := InputEventMouseMotion.new()
		root.push_input(away)
		await _frames(5)
		root.gui_embed_subwindows = false
	if views.has("markers"):
		var squares := race.board.square_position(posmod(race.session.state.current_player().progress + 3, race.track.size()))
		race.rig.frame(squares, 7.0, CameraRig.ISO_YAW, CameraRig.ISO_PITCH, true)
		await _frames(10)
		await _save("markers")
		race.rig.reset_view()
		await _frames(10)
	if views.has("cards") or views.has("card_draw") or views.has("piles"):
		await _show_cards(views)
	if views.has("console"):
		race.console.open()
		for line in ["players", "card 9 p2", "move 3 penny", "fuel +20", "teleport"]:
			race.console.execute(line)
		await _settle()
		await _frames(20)
		await _save("console")
		race.console.close()
	if views.has("exit"):
		race.exit_menu.open()
		await _frames(5)
		await _save("exit")
		race.exit_menu.close()
	if views.has("orbit"):
		race.rig.frame(Vector3(4, 0, 2), 18.0, CameraRig.ISO_YAW + PI * 0.5, -0.45, true)
		await _frames(10)
		await _save("orbit")
	if views.has("spin"):
		race.board.clear_options()
		var spinner := race.presenter.cars[race.session.state.current]
		race.rig.frame(spinner.global_position, 5.0, CameraRig.ISO_YAW, CameraRig.ISO_PITCH, true)
		spinner.spin_out()
		await _frames(18)
		await _save("spin")
		race.rig.reset_view()
		await _frames(60)
	if views.has("results"):
		var players := race.session.state.players
		for i in players.size():
			players[i].finished = i < 2
		race.presenter.show_results(0, range(players.size()))
		await _frames(20)
		await _save("results")
	race.hud.visible = false
	race.board.clear_options()
	if views.has("car"):
		var car := race.presenter.cars[0]
		race.rig.frame(car.global_position, 3.0, CameraRig.ISO_YAW, CameraRig.ISO_PITCH, true)
		await _frames(30)
		await _save("car")
	if views.has("props"):
		for type in race.board.props_by_type:
			var prop: Node3D = race.board.props_by_type[type][0]
			var box := _visual_bounds(prop)
			race.rig.frame(box.get_center(), maxf(box.size.length() * 1.3, 3.0), CameraRig.ISO_YAW, CameraRig.ISO_PITCH, true)
			await _frames(10)
			await _save("props_" + type)
	print("screenshots saved to " + ProjectSettings.globalize_path(OUT_DIR))
	quit()


## Three players take a few turns with fixed dice; leaves player 1 choosing a move of 5,
## with a 3-square path previewed.
func _play_scripted_race(save_grid: bool) -> void:
	var config := RaceConfig.local_hot_seat(3)
	if _map_path != "":
		config.map_path = _map_path
	var session := race.start_race(config)
	await _frames(30)
	if save_grid:
		await _save("grid")
	race.hud.close_grid()
	var dice := DICE.duplicate()
	session.roll_dice = func() -> int: return dice.pop_front()
	for i in 3:
		await _settle()
		race.input.roll()
		await _settle()
		race.input.move(session.state.legal_steps().max())
	await _settle()
	race.input.roll()
	await _settle()
	race.board.set_preview(3)


## Player 1 holds three cards with one marked, a few are on the discard pile; then (for
## card_draw) rolls a third six and the image is taken while the new card is revealed.
func _show_cards(views: Array) -> void:
	var session := race.session
	var state := session.state
	await _settle()
	race.board.clear_options()
	state.players[0].cards.assign([10, 8])
	state.players[2].cards.assign([9])
	var p := state.current_player()
	p.cards.assign([9, 7, 10])
	p.sixes = 2
	for i in 5:
		state.discard_pile.append(state.draw_pile.pop_back())
	# Back to the roll, as if the move had not been rolled yet.
	state.phase = GameState.Phase.ROLL
	state.dice = 0
	race.presenter.refresh_view(true)
	race.input.toggle_card(2)
	await _settle()
	if views.has("cards"):
		await _frames(10)
		await _save("cards")
	if views.has("card_draw"):
		session.roll_dice = func() -> int: return 6
		race.input.roll()
		for i in 400:
			await process_frame
			if race.hud.hand.fly_layer.get_children().any(func(c: Node) -> bool: return c is CardView and c.face_up and c.scale.x > 2.1):
				break
		await _frames(6)
		await _save("card_draw")
		await _settle()
		await _frames(10)
		await _save("card_drawn")
	if views.has("piles"):
		race.board.card_piles.show_spin_piles(state.spin_pile.size() - 3, [2, 0, 3] as Array[int])
		race.rig.frame(race.board.card_piles.global_position, 7.0, CameraRig.ISO_YAW, CameraRig.ISO_PITCH, true)
		await _frames(10)
		await _save("piles")
		race.rig.reset_view()
		await _frames(10)


## Hovers `control` until its tooltip shows. Tooltips are windows of their own, so they are
## embedded in the main one for the image to catch them.
func _show_tooltip(control: Control) -> void:
	root.gui_embed_subwindows = true
	var motion := InputEventMouseMotion.new()
	motion.position = control.get_global_rect().get_center() * root.get_final_transform()
	motion.global_position = motion.position
	root.push_input(motion)
	await create_timer(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5) + 0.3).timeout
	await _frames(5)


func _visual_bounds(node: Node3D) -> AABB:
	var box := AABB(node.global_position, Vector3.ZERO)
	for mesh in node.find_children("*", "MeshInstance3D", true, false):
		box = box.merge((mesh as MeshInstance3D).global_transform * (mesh as MeshInstance3D).get_aabb())
	return box


func _settle() -> void:
	await process_frame
	while race.presenter.busy:
		await process_frame


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _save(view: String) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s/%s%s.png" % [OUT_DIR, _prefix, view]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("  " + path)


## The online pages, staged without a server: made-up players in room K7QM.
func _online_pages(views: Array) -> void:
	var menu := race.setup_menu
	var players := [{"peer": 1, "name": "Gara"}, {"peer": 2, "name": "Ana"}, {"peer": 3, "name": "Bea"}]
	if views.has("online_connect"):
		menu.open_connect(false)
		menu.online_connect.address.text = "203.0.113.7:8765"
		menu.online_connect.player_name.text = "Ana"
		menu.online_connect.code.text = "K7QM"
		await _frames(20)
		await _save("online_connect")
	if views.has("online_setup"):
		menu.open_online_setup("K7QM", RaceConfig.local_hot_seat(2), players)
		menu.go_to(SetupMenu.Page.DRIVERS)
		await _frames(30)
		await _save("online_setup")
	if views.has("online_wait"):
		menu.local.set_offline()
		var config := RaceConfig.local_hot_seat(RaceConfig.MAX_SEATS)
		for i in range(1, config.seats.size()):
			config.seats[i]["controller"] = RaceConfig.CONTROLLER_REMOTE if i < 3 else RaceConfig.CONTROLLER_BOT
			if i < 3:
				config.seats[i].merge({"peer": i + 1, "name": players[i]["name"]}, true)
		menu.open_wait()
		for step: LocalGameSetup.Step in LocalGameSetup.STEP_NAMES:
			menu.online_wait.show_lobby("K7QM", players, {"step": step, "config": config.to_dict()}, 2)
			race._frame_menu_view()
			await _frames(20)
			await _save("online_wait_%s" % LocalGameSetup.STEP_NAMES[step].to_lower())
		menu.online_wait._open_own_picker()
		await _frames(20)
		await _save("online_wait_picker")
		menu.online_wait.drivers._close_picker()
	menu.local.set_offline()
	menu.go_to(SetupMenu.Page.TITLE)
