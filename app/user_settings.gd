class_name UserSettings
extends RefCounted
## Preferences that belong to the player rather than to a race, kept in user://settings.cfg:
## language, display mode, window resolution, music style and volumes. With no language saved,
## Godot picks the system language if the game has a translation for it, and English otherwise.

const PATH := "user://settings.cfg"

static var _cfg: ConfigFile

enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }
const WINDOW_MODES := {
	WindowMode.WINDOWED: DisplayServer.WINDOW_MODE_WINDOWED,
	## Godot's "fullscreen" is a borderless window covering the screen.
	WindowMode.BORDERLESS: DisplayServer.WINDOW_MODE_FULLSCREEN,
	WindowMode.FULLSCREEN: DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
}
## Window sizes offered in windowed mode (16:9, like the game's 1600x900 base size).
const RESOLUTIONS: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]

## Volumes before the player sets any: music sits under the effects.
const DEFAULT_VOLUMES := {&"Master": 1.0, &"Music": 0.6, &"SFX": 0.8}


## Applies the saved preferences. Call once at startup.
static func apply() -> void:
	var cfg := _load()
	if cfg.has_section_key("general", "locale"):
		TranslationServer.set_locale(cfg.get_value("general", "locale"))
	_update_window_title()
	_apply_display()


## Switches the game's language now and remembers it for next time.
static func set_locale(locale: String) -> void:
	TranslationServer.set_locale(locale)
	_update_window_title()
	_save("general", "locale", locale)


static func window_mode() -> WindowMode:
	return _load().get_value("display", "window_mode", WindowMode.WINDOWED)


static func set_window_mode(mode: WindowMode) -> void:
	_save("display", "window_mode", mode)
	_apply_display()


## The saved window size, or the project's default size.
static func resolution() -> Vector2i:
	var fallback := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	return _load().get_value("display", "resolution", fallback)


static func set_resolution(size: Vector2i) -> void:
	_save("display", "resolution", size)
	_apply_display()


## The music style (one of Audio.STYLES).
static func music_style() -> String:
	var style: String = _load().get_value("audio", "music_style", Audio.DEFAULT_STYLE)
	return style if style in Audio.STYLES else Audio.DEFAULT_STYLE


static func set_music_style(style: String) -> void:
	_save("audio", "music_style", style)
	Audio.style_changed()


## A bus's volume (one of Audio.BUSES), from 0 (silent) to 1.
static func volume(bus: StringName) -> float:
	return _load().get_value("audio", "volume_" + String(bus).to_lower(), DEFAULT_VOLUMES.get(bus, 1.0))


static func set_volume(bus: StringName, value: float) -> void:
	_save("audio", "volume_" + String(bus).to_lower(), clampf(value, 0.0, 1.0))
	Audio.apply_volumes()


## Forgets the player's volumes, so every bus is back at DEFAULT_VOLUMES.
static func reset_volumes() -> void:
	for bus in Audio.BUSES:
		var key := "volume_" + String(bus).to_lower()
		if _load().has_section_key("audio", key):
			_cfg.erase_section_key("audio", key)
	_cfg.save(PATH)
	Audio.apply_volumes()


## Whether the race's HUD shows its "?" buttons (Hud.HELP_MARKS).
static func help_buttons() -> bool:
	return _load().get_value("general", "help_buttons", true)


static func set_help_buttons(on: bool) -> void:
	_save("general", "help_buttons", on)
	apply_help_buttons()


## Shows or hides them. Call once the race is there.
static func apply_help_buttons() -> void:
	(Engine.get_main_loop() as SceneTree).call_group(Hud.HELP_MARKS, &"set_visible", help_buttons())


## Whether the game has already asked this player if they want the tutorial.
static func tutorial_offered() -> bool:
	return _load().get_value("general", "tutorial_offered", false)


static func set_tutorial_offered() -> void:
	_save("general", "tutorial_offered", true)


## The online server's address as the player typed it ("ip:port"), or "" before the first
## online game.
static func server_address() -> String:
	return str(_load().get_value("online", "server_address", ""))


static func set_server_address(address: String) -> void:
	_save("online", "server_address", address.strip_edges())


## The name this player last joined an online game under.
static func online_name() -> String:
	return str(_load().get_value("online", "name", ""))


static func set_online_name(player_name: String) -> void:
	_save("online", "name", player_name.strip_edges())


## Whether the player last created an online game (true, also before the first one) or joined one.
static func online_hosting() -> bool:
	return bool(_load().get_value("online", "hosting", true))


static func set_online_hosting(hosting: bool) -> void:
	_save("online", "hosting", hosting)


## The resolutions that fit on the screen the window is on (always at least the smallest).
static func available_resolutions() -> Array[Vector2i]:
	var screen := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var fits: Array[Vector2i] = []
	fits.assign(RESOLUTIONS.filter(func(r: Vector2i) -> bool: return r.x <= screen.x and r.y <= screen.y))
	if fits.is_empty():
		fits.append(RESOLUTIONS[0])
	return fits


static func _apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode := window_mode()
	DisplayServer.window_set_mode(WINDOW_MODES[mode])
	if mode == WindowMode.WINDOWED:
		var size := resolution()
		DisplayServer.window_set_size(size)
		# Keep the window centred on its screen after a resize.
		var screen := DisplayServer.window_get_current_screen()
		var origin := DisplayServer.screen_get_position(screen)
		var free := DisplayServer.screen_get_usable_rect(screen).size - size
		DisplayServer.window_set_position(origin + Vector2i(maxi(free.x, 0), maxi(free.y, 0)) / 2)


## The window title is the game's name in the current language.
static func _update_window_title() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree:
		tree.root.title = TranslationServer.translate("Tactical Racer")


## The settings file, read once and kept in step with every save.
static func _load() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)
	return _cfg


static func _save(section: String, key: String, value: Variant) -> void:
	_load().set_value(section, key, value)
	_cfg.save(PATH)
