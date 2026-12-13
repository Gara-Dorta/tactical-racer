extends SceneTree
## Renders fixed views of the game to PNG files, to check art changes without playing.
## Needs a display (it renders a real window), so do not pass --headless:
##   flatpak run org.godotengine.Godot --path . --script res://tools/screenshots.gd
##   flatpak run org.godotengine.Godot --path . --script res://tools/screenshots.gd -- board car
##   ... -- map:mirage_mesa board props     (another map; images get the map name as a prefix)
##   ... -- lang:es setup circuit           (another language; images get it as a prefix)
## Views: setup (title screen), settings, circuit, drivers, options (the local game steps), board,
## markers (close-up of the move markers), exit,
## orbit, car, props (one image per prop type). No names = all views.
## Images go to res://screenshots/ (ignored by git).

const OUT_DIR := "res://screenshots"
const ALL_VIEWS := ["setup", "settings", "circuit", "drivers", "options", "board", "markers", "exit", "orbit", "car", "props"]
## The same dice every time, so images are comparable between runs.
const DICE := [4, 2, 5, 5, 3, 6, 1, 4]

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
	UserSettings.display_enabled = false  # Images at the default window size, whatever the player saved.
	race = load("res://race/race.tscn").instantiate()
	root.add_child(race)
	# After the race applies the saved language, so the images do not depend on it.
	TranslationServer.set_locale(lang if lang != "" else "en")
	await _frames(20)
	if views.has("setup"):
		await _save("setup")
	for step in ["settings", "circuit", "drivers", "options"]:
		if views.has(step):
			race.setup_menu.go_to(SetupMenu.Page[step.to_upper()])
			if step == "circuit" and _map_path != "":
				race.setup_menu.select_map(race.setup_menu.maps.map(func(m: Dictionary) -> String: return m["path"]).find(_map_path))
			await _frames(30)
			await _save(step)
	await _play_scripted_race()
	if views.has("board"):
		await _frames(40)
		await _save("board")
	if views.has("markers"):
		var squares := race.board.square_position(posmod(race.session.state.current_player().progress + 3, race.track.size()))
		race.rig.frame(squares, 7.0, CameraRig.ISO_YAW, CameraRig.ISO_PITCH, true)
		await _frames(10)
		await _save("markers")
		race.rig.reset_view()
		await _frames(10)
	if views.has("exit"):
		race.exit_menu.open()
		await _frames(5)
		await _save("exit")
		race.exit_menu.close()
	if views.has("orbit"):
		race.rig.frame(Vector3(4, 0, 2), 18.0, CameraRig.ISO_YAW + PI * 0.5, -0.45, true)
		await _frames(10)
		await _save("orbit")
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
func _play_scripted_race() -> void:
	var config := RaceConfig.local_hot_seat(3)
	if _map_path != "":
		config.map_path = _map_path
	var session := race.start_race(config)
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
