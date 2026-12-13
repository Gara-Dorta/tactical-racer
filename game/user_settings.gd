class_name UserSettings
extends RefCounted
## Preferences that belong to the player rather than to a race, kept in user://settings.cfg.
## For now only the language: with none saved, Godot picks the system language if the game
## has a translation for it, and English otherwise.

const PATH := "user://settings.cfg"


## Applies the saved preferences. Call once at startup.
static func apply() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK and cfg.has_section_key("general", "locale"):
		TranslationServer.set_locale(cfg.get_value("general", "locale"))


## Switches the game's language now and remembers it for next time.
static func set_locale(locale: String) -> void:
	TranslationServer.set_locale(locale)
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	cfg.set_value("general", "locale", locale)
	cfg.save(PATH)
