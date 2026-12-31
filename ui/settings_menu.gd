class_name SettingsMenu
extends VBoxContainer
## The settings screen's content: language, display mode, resolution, the race's help
## buttons, music style and volumes.
## Changes apply at once and are saved by UserSettings. The resolution can only be picked in windowed mode; in
## the fullscreen modes it shows the size the window has there.

signal back_requested

## Languages offered, each named in itself.
const LANGUAGES := [{"locale": "en", "name": "English"}, {"locale": "es", "name": "Español"}]
const WINDOW_MODE_NAMES := {
	UserSettings.WindowMode.WINDOWED: "Windowed",
	UserSettings.WindowMode.BORDERLESS: "Borderless fullscreen",
	UserSettings.WindowMode.FULLSCREEN: "Exclusive fullscreen",
}
## Captions of the volume sliders, one per Audio.BUSES.
const VOLUME_NAMES := ["Volume", "Music", "Effects"]

var language_buttons: Array[Button] = []
var window_mode: OptionButton
var resolution: OptionButton
## Show and hide the "?" buttons in races, in that order.
var help_buttons: Array[Button] = []
var music_style: OptionButton
## A slider per Audio bus (Audio.BUSES).
var volumes := {}
var reset_volumes: Button
var _resolutions: Array[Vector2i] = []


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	custom_minimum_size = Vector2(520, 0)
	add_child(UiKit.label("Settings", &"Title"))

	var languages := UiKit.hbox(8)
	for language in LANGUAGES:
		var b := UiKit.toggle(language["name"], _set_language.bind(language["locale"]))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Always in its own language.
		language_buttons.append(b)
		languages.add_child(b)
	add_child(UiKit.field("Language", languages))

	window_mode = UiKit.option()
	for mode in WINDOW_MODE_NAMES:
		window_mode.add_item(WINDOW_MODE_NAMES[mode], mode)
	window_mode.item_selected.connect(func(i: int) -> void:
		UserSettings.set_window_mode(window_mode.get_item_id(i) as UserSettings.WindowMode)
		refresh())
	add_child(UiKit.field("Display", window_mode))

	resolution = UiKit.option()
	resolution.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # Just numbers.
	resolution.item_selected.connect(func(i: int) -> void: UserSettings.set_resolution(_resolutions[i]))
	add_child(UiKit.field("Resolution", resolution))

	var help := UiKit.hbox(8)
	help_buttons = [UiKit.toggle("Shown", _set_help.bind(true)), UiKit.toggle("Hidden", _set_help.bind(false))]
	for b in help_buttons:
		b.tooltip_text = "The ? buttons in races, which open the tutorial"
		help.add_child(b)
	add_child(UiKit.field("Help buttons", help))

	music_style = UiKit.option()
	for style_name: String in Audio.STYLE_NAMES:
		music_style.add_item(style_name)
	music_style.item_selected.connect(func(i: int) -> void: UserSettings.set_music_style(Audio.STYLES[i]))
	add_child(UiKit.field("Music style", music_style))
	for i in Audio.BUSES.size():
		var bus := Audio.BUSES[i]
		var slider := UiKit.slider(UserSettings.volume(bus),
				func(value: float) -> void: UserSettings.set_volume(bus, value))
		if bus == &"SFX":
			# A sample of the new level once the slider is let go.
			slider.drag_ended.connect(func(_changed: bool) -> void: Audio.play(&"dice_land"))
		volumes[bus] = slider
		add_child(UiKit.field(VOLUME_NAMES[i], slider))
	reset_volumes = UiKit.button("Reset volumes", func() -> void:
		UserSettings.reset_volumes()
		_show_volumes(), 150)
	reset_volumes.size_flags_horizontal = Control.SIZE_SHRINK_END
	add_child(reset_volumes)

	var actions := UiKit.hbox(12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_child(UiKit.button("Back", func() -> void: back_requested.emit(), 150))
	add_child(actions)
	# Entering fullscreen resizes the window a moment later; show the new size when it lands.
	get_window().size_changed.connect(func() -> void:
		if is_visible_in_tree() and UserSettings.window_mode() != UserSettings.WindowMode.WINDOWED:
			refresh())
	refresh()


## Shows the current values (call when the screen opens).
func refresh() -> void:
	var current := TranslationServer.get_locale().substr(0, 2)
	UiKit.select_only(language_buttons, LANGUAGES.map(func(l: Dictionary) -> String: return l["locale"]).find(current))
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
	UiKit.select_only(help_buttons, 0 if UserSettings.help_buttons() else 1)
	music_style.select(Audio.STYLES.find(UserSettings.music_style()))
	_show_volumes()


func _show_volumes() -> void:
	for bus: StringName in volumes:
		(volumes[bus] as HSlider).set_value_no_signal(UserSettings.volume(bus))


func _set_help(on: bool) -> void:
	UserSettings.set_help_buttons(on)
	refresh()


func _set_language(locale: String) -> void:
	UserSettings.set_locale(locale)
	refresh()  # Also re-presses the right language button if this one was already on.
