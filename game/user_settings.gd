class_name UserSettings
extends RefCounted
## Preferences that belong to the player rather than to a race, kept in user://settings.cfg:
## language, display mode and window resolution. With no language saved, Godot picks the
## system language if the game has a translation for it, and English otherwise.

const PATH := "user://settings.cfg"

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

## Off in tools and tests, so a player's saved window settings do not change their output.
static var display_enabled := true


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
	_save("locale", locale)


static func window_mode() -> WindowMode:
	return _load().get_value("display", "window_mode", WindowMode.WINDOWED)


static func set_window_mode(mode: WindowMode) -> void:
	_save("window_mode", mode, "display")
	_apply_display()


## The saved window size, or the project's default size.
static func resolution() -> Vector2i:
	var fallback := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	return _load().get_value("display", "resolution", fallback)


static func set_resolution(size: Vector2i) -> void:
	_save("resolution", size, "display")
	_apply_display()


## The resolutions that fit on the screen the window is on (always at least the smallest).
static func available_resolutions() -> Array[Vector2i]:
	var screen := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	var fits: Array[Vector2i] = []
	fits.assign(RESOLUTIONS.filter(func(r: Vector2i) -> bool: return r.x <= screen.x and r.y <= screen.y))
	if fits.is_empty():
		fits.append(RESOLUTIONS[0])
	return fits


static func _apply_display() -> void:
	if not display_enabled or DisplayServer.get_name() == "headless":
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


static func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	return cfg


static func _save(key: String, value: Variant, section := "general") -> void:
	var cfg := _load()
	cfg.set_value(section, key, value)
	cfg.save(PATH)
