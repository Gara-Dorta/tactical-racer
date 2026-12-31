class_name ExitMenu
extends CanvasLayer
## The in-race menu, opened with Esc (or the HUD's Menu button). It pauses the game while open.
## Emits what the player chose; the race decides what that means.
##
## It has five views: the menu itself, the tutorial (TutorialScreen) and the settings
## (SettingsMenu), both as on the title screen, the
## save slots (SaveSlots: they stay open after a save, showing it worked) and, when quitting or going back to setup from a race that is not saved,
## a prompt offering to save it first (ask_before_leaving).

signal save_requested(slot: int)
signal restart_requested
## Back to setup / Quit game was pressed: the race either does it or calls ask_before_leaving.
signal leave_requested(how: Leave)
## Leave for real: chosen in the prompt, or after saving from it.
signal leave_confirmed(how: Leave)
## The language changed in the settings: text already on screen needs writing again.
signal language_changed

enum View { MENU, SLOTS, LEAVE_PROMPT, SETTINGS, TUTORIAL }
## Ways to leave a race.
enum Leave { SETUP, QUIT }

## Only during a race; the setup screen has its own Quit button.
var enabled := false
## Set by the race: returns whether there is a race to save now. Unset means never.
var can_save: Callable
var save_button: Button
## Set by the race: returns whether the race can be restarted (not by a joined online player).
## Unset means always.
var can_restart: Callable
var restart_button: Button
## The save slots, shown in place of the menu after Save game.
var slots: SaveSlots
## The settings, shown in place of the menu after Settings.
var settings: SettingsMenu
## The tutorial, shown in place of the menu after Tutorial, on the page last read.
var tutorial: TutorialScreen
var view: View = View.MENU

## How the player is leaving, while the prompt (or the slots opened from it) is up.
var leaving: Leave = Leave.QUIT

## The tutorial was opened straight from the race's HUD.
var _tutorial_from_race := false
var _main: VBoxContainer
var _leave_prompt: VBoxContainer
var _prompt_title: Label
var _leave_button: Button


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := UiKit.screen_root()
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(Palette.INK, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	var panel := UiKit.center_panel(root)

	_main = UiKit.vbox(12)
	_main.custom_minimum_size = Vector2(320, 0)
	panel.add_child(_main)
	_main.add_child(UiKit.label("Paused", &"Title"))
	_main.add_child(UiKit.button("Resume", close, 0, &"BigButton"))
	save_button = UiKit.button("Save game", _open_slots.bind(false))
	_main.add_child(save_button)
	restart_button = UiKit.button("Restart race", func() -> void: _choose(restart_requested))
	_main.add_child(restart_button)
	_main.add_child(UiKit.button("Tutorial", _show.bind(View.TUTORIAL)))
	_main.add_child(UiKit.button("Settings", _open_settings))
	_main.add_child(UiKit.button("Back to setup", leave_requested.emit.bind(Leave.SETUP)))
	_main.add_child(UiKit.button("Quit game", leave_requested.emit.bind(Leave.QUIT)))
	_main.add_child(UiKit.label("Esc to resume", &"Small", true))

	slots = SaveSlots.new(true)
	slots.slot_chosen.connect(save_requested.emit)
	slots.back_requested.connect(_show.bind(View.MENU))
	slots.leave_requested.connect(_leave)
	panel.add_child(slots)

	settings = SettingsMenu.new()
	settings.back_requested.connect(_show.bind(View.MENU))
	panel.add_child(settings)

	tutorial = TutorialScreen.new()
	tutorial.back_requested.connect(_leave_tutorial)
	panel.add_child(tutorial)

	_leave_prompt = UiKit.vbox(12)
	_leave_prompt.custom_minimum_size = Vector2(360, 0)
	panel.add_child(_leave_prompt)
	_prompt_title = UiKit.label("", &"Title")
	_leave_prompt.add_child(_prompt_title)
	_leave_prompt.add_child(UiKit.paragraph("This race has not been saved. Save it before you leave?", &""))
	_leave_prompt.add_child(UiKit.button("Save game", _open_slots.bind(true), 0, &"BigButton"))
	_leave_button = UiKit.button("", _leave)
	_leave_prompt.add_child(_leave_button)
	_leave_prompt.add_child(UiKit.button("Cancel", _show.bind(View.MENU)))

	_show(View.MENU)
	visible = false


func open() -> void:
	if not enabled:
		return
	save_button.disabled = not (can_save.is_valid() and can_save.call())
	restart_button.visible = not can_restart.is_valid() or can_restart.call()
	_show(View.MENU)
	visible = true
	get_tree().paused = true
	Audio.muffle(true)


## Pauses the game with the tutorial open at `topic` (one of TutorialScreen.PAGE_NAMES). Going back
## from it returns to the race.
func open_tutorial(topic: String) -> void:
	open()
	if not visible:
		return
	tutorial.show_page(TutorialScreen.PAGE_NAMES.find(topic))
	_show(View.TUTORIAL)
	_tutorial_from_race = true


func _leave_tutorial() -> void:
	if _tutorial_from_race:
		close()
	else:
		_show(View.MENU)


## Opens (or switches to) the prompt offering to save before leaving the race `how`.
func ask_before_leaving(how: Leave) -> void:
	if not visible:
		open()
	leaving = how
	_prompt_title.text = tr("Quit game?") if how == Leave.QUIT else tr("Back to setup?")
	_leave_button.text = tr("Quit without saving") if how == Leave.QUIT else tr("Leave without saving")
	_show(View.LEAVE_PROMPT)


## Shows how a save went, in the slot list.
func show_save_result(saved: bool, slot: int) -> void:
	slots.show_result(saved, slot)


func close() -> void:
	visible = false
	get_tree().paused = false
	Audio.muffle(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		if visible and view == View.TUTORIAL:
			_leave_tutorial()
		elif visible and view == View.SETTINGS:
			_show(View.MENU)
		elif visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


## The slot list; `from_prompt`: reached from the leave prompt, so a save offers to go on leaving.
func _open_slots(from_prompt: bool) -> void:
	slots.leave_text = "" if not from_prompt else tr("Quit game") if leaving == Leave.QUIT else tr("Back to setup")
	slots.reset()
	_show(View.SLOTS)


func _open_settings() -> void:
	settings.refresh()
	_show(View.SETTINGS)
	Audio.muffle(false)  # To hear the music and volumes being picked.


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible:
		language_changed.emit()


func _show(to: View) -> void:
	if view == View.SETTINGS and to != View.SETTINGS and visible:
		Audio.muffle(true)
	view = to
	_tutorial_from_race = false
	tutorial.visible = to == View.TUTORIAL
	settings.visible = to == View.SETTINGS
	_main.visible = to == View.MENU
	slots.visible = to == View.SLOTS
	_leave_prompt.visible = to == View.LEAVE_PROMPT


func _leave() -> void:
	close()
	leave_confirmed.emit(leaving)


func _choose(choice: Signal) -> void:
	close()
	choice.emit()
