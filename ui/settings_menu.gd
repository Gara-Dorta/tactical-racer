class_name SettingsMenu
extends VBoxContainer
## The settings screen's content: language, display mode and resolution. Changes apply at
## once and are saved by UserSettings. The resolution can only be picked in windowed mode; in
## the fullscreen modes it shows the size the window has there.

signal back_requested

## Languages offered, each named in itself.
const LANGUAGES := [{"locale": "en", "name": "English"}, {"locale": "es", "name": "Español"}]
const WINDOW_MODE_NAMES := {
	UserSettings.WindowMode.WINDOWED: "Windowed",
	UserSettings.WindowMode.BORDERLESS: "Borderless fullscreen",
	UserSettings.WindowMode.FULLSCREEN: "Exclusive fullscreen",
}

var language_buttons: Array[Button] = []
var window_mode: OptionButton
var resolution: OptionButton
var _resolutions: Array[Vector2i] = []


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(520, 0)
	add_child(UiKit.label("Settings", &"Title"))

	var languages := UiKit.hbox(8)
	for language in LANGUAGES:
		var b := UiKit.button(language["name"], _set_language.bind(language["locale"]), 0)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Always in its own language.
		language_buttons.append(b)
		languages.add_child(b)
	add_child(UiKit.field("Language", languages))

	window_mode = _option()
	for mode in WINDOW_MODE_NAMES:
		window_mode.add_item(WINDOW_MODE_NAMES[mode], mode)
	window_mode.item_selected.connect(func(i: int) -> void:
		UserSettings.set_window_mode(window_mode.get_item_id(i) as UserSettings.WindowMode)
		refresh())
	add_child(UiKit.field("Display", window_mode))

	resolution = _option()
	resolution.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Just numbers.
	resolution.item_selected.connect(func(i: int) -> void: UserSettings.set_resolution(_resolutions[i]))
	add_child(UiKit.field("Resolution", resolution))

	var actions := UiKit.hbox(12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_child(UiKit.button("Back", func() -> void: back_requested.emit(), 150))
	add_child(actions)
	# A mode change resizes the window a moment later; show the new size when it lands.
	get_window().size_changed.connect(func() -> void:
		if is_visible_in_tree():
			refresh())
	refresh()


## Shows the current values (call when the screen opens).
func refresh() -> void:
	var current := TranslationServer.get_locale().substr(0, 2)
	for i in language_buttons.size():
		language_buttons[i].button_pressed = LANGUAGES[i]["locale"] == current
	var mode := UserSettings.window_mode()
	window_mode.select(window_mode.get_item_index(mode))
	var shown := UserSettings.resolution()
	if mode == UserSettings.WindowMode.WINDOWED:
		_resolutions = UserSettings.available_resolutions()
		if not _resolutions.has(shown):
			_resolutions.append(shown)
	else:
		# Fullscreen: the size is the screen's, not a choice.
		shown = DisplayServer.window_get_size()
		_resolutions = [shown]
	resolution.clear()
	for r in _resolutions:
		resolution.add_item("%d × %d" % [r.x, r.y])
	resolution.select(_resolutions.find(shown))
	resolution.disabled = mode != UserSettings.WindowMode.WINDOWED
	resolution.tooltip_text = "Only used in windowed mode"
	if not resolution.disabled:
		resolution.tooltip_text = ""


func _set_language(locale: String) -> void:
	UserSettings.set_locale(locale)
	refresh()  # Also re-presses the right language button if this one was already on.


func _option() -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.custom_minimum_size = Vector2(0, 44)
	return option
