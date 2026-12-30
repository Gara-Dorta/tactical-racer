class_name SaveSlots
extends VBoxContainer
## The list of save slots (SavedGame.SLOTS), for saving (pause menu) or loading (title screen).
## Each slot shows what it holds: circuit, lap and when it was saved. Clicking a slot selects it.
## When saving, Save saves there (over a full slot a pop-up asks first) and the list stays open,
## a stamp thumping onto the slot saying it worked (show_result). When loading, Load loads the selected slot and
## Delete deletes it (a pop-up asks first); empty slots are greyed out.

## The selected slot, once Save (confirmed) or Load is pressed.
signal slot_chosen(slot: int)
signal back_requested
## Saving, with leave_text set: the button shown after a save (e.g. Quit game) was pressed.
signal leave_requested

## The folder the slots are in (see SavedGame.slot_path); "" greys them all out.
var dir := ""
var saving := false
var buttons: Array[Button] = []
## The selected slot (-1 none). Saving: the Save button. Loading: the Load and Delete buttons.
var selected := -1
var save_button: Button
var load_button: Button
var delete_button: Button
## Saving: the stamp on the slot after a save (show_result), its text, and a button to go on
## leaving the race, shown after a save when leave_text is set (the player was leaving: it is
## that button's caption, e.g. "Quit game").
var stamp: PanelContainer
var note: Label
var _stamp_tween: Tween
var leave_button: Button
var leave_text := ""
## Asks before overwriting or deleting a save (ConfirmPopup).
var confirm: ConfirmPopup


func _init(p_saving: bool) -> void:
	saving = p_saving


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	custom_minimum_size = Vector2(420, 0)
	add_child(UiKit.label("Save game" if saving else "Load game", &"Title", true))
	confirm = ConfirmPopup.new()
	confirm.confirmed.connect(_confirmed)
	add_child(confirm)
	for slot in SavedGame.SLOTS:
		var b := UiKit.toggle("", select.bind(slot))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		buttons.append(b)
		add_child(b)
	if saving:
		# Moved onto the slot just saved; drawn over it, outside the list's layout.
		stamp = PanelContainer.new()
		stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stamp.rotation = deg_to_rad(-7.0)
		note = UiKit.label("", &"Heading", true)
		note.add_theme_color_override("font_color", Palette.PAPER)
		note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		stamp.add_child(note)
		stamp.visible = false
		add_child(stamp)
		var actions := UiKit.hbox(10)
		actions.add_child(UiKit.button("Back", back_requested.emit, 110))
		save_button = UiKit.expand(UiKit.button("Save", _save_pressed, 0, &"BigButton"))
		actions.add_child(save_button)
		leave_button = UiKit.expand(UiKit.button("", leave_requested.emit, 0, &"BigButton"))
		leave_button.visible = false
		actions.add_child(leave_button)
		add_child(actions)
	else:
		var actions := UiKit.hbox(10)
		actions.add_child(UiKit.button("Back", back_requested.emit, 110))
		delete_button = UiKit.expand(UiKit.button("Delete", _delete_pressed))
		actions.add_child(delete_button)
		load_button = UiKit.expand(UiKit.button("Load", _load_pressed, 0, &"BigButton"))
		actions.add_child(load_button)
		add_child(actions)
	refresh()


## Clears the selection (and, saving, the stamp and the leave button), for a fresh visit.
func reset() -> void:
	selected = -1
	if stamp:
		if _stamp_tween:
			_stamp_tween.kill()
		stamp.visible = false
		for b in buttons:
			b.modulate = Color.WHITE
		leave_button.visible = false
		leave_button.text = leave_text
		save_button.theme_type_variation = &"BigButton"
	refresh()


## Saving: shows the slot's new contents and stamps it: a green "Saved!" that thumps down onto
## its corner as the slot flashes green, holds, then fades; or a red "Not saved" when it failed.
func show_result(saved: bool, slot: int) -> void:
	refresh()
	leave_button.visible = saved and not leave_text.is_empty()
	# Once saved, leaving is the next step: it alone keeps the bold style.
	save_button.theme_type_variation = &"" if leave_button.visible else &"BigButton"
	var button := buttons[slot]
	note.text = tr("Saved!") if saved else tr("Not saved")
	var style := StyleBoxFlat.new()
	style.bg_color = Palette.CARD_7 if saved else Palette.SQUARE_RED
	style.border_color = Palette.PAPER
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	style.shadow_color = Color(Palette.INK, 0.35)
	style.shadow_size = 6
	stamp.add_theme_stylebox_override("panel", style)
	stamp.reparent(button, false)
	stamp.size = stamp.get_combined_minimum_size()
	# On the top-right corner, sticking out, so the slot's new text stays readable.
	stamp.position = Vector2(button.size.x - stamp.size.x * 0.8, -stamp.size.y * 0.55)
	stamp.pivot_offset = stamp.size * 0.5
	stamp.visible = true
	stamp.scale = Vector2(2.2, 2.2)
	stamp.modulate.a = 0.0
	button.modulate = Color(0.7, 1.35, 0.7) if saved else Color(1.4, 0.7, 0.7)
	# This runs while the game is paused, like the menu.
	if _stamp_tween:
		_stamp_tween.kill()
	_stamp_tween = create_tween()
	_stamp_tween.set_parallel()
	_stamp_tween.tween_property(stamp, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_stamp_tween.tween_property(stamp, "modulate:a", 1.0, 0.12)
	_stamp_tween.tween_property(button, "modulate", Color.WHITE, 0.9).set_delay(0.15)
	_stamp_tween.chain().tween_property(stamp, "modulate:a", 0.0, 0.4).set_delay(1.4)
	_stamp_tween.chain().tween_callback(stamp.hide)


## Selects slot `slot` (-1 for none) for Save, or Load and Delete.
func select(slot: int) -> void:
	selected = slot
	UiKit.select_only(buttons, slot)
	_update_actions()


## Saves to the selected slot; over a save already there, once the pop-up is confirmed.
func _save_pressed() -> void:
	if selected < 0:
		return
	if not SavedGame.exists(SavedGame.slot_path(dir, selected)):
		slot_chosen.emit(selected)
		return
	confirm.ask(tr("Overwrite save?"),
		tr("Slot %d already holds a saved race. Replace it with this one?") % (selected + 1),
		tr("Overwrite"))


func _load_pressed() -> void:
	if selected >= 0:
		slot_chosen.emit(selected)


## Asks in a pop-up, then deletes the selected save.
func _delete_pressed() -> void:
	if selected < 0:
		return
	confirm.ask(tr("Delete save?"),
		tr("Delete the race saved in slot %d? This cannot be undone.") % (selected + 1), tr("Delete"))


## The pop-up was confirmed: overwrite (saving) or delete (loading) the selected slot.
func _confirmed() -> void:
	if selected < 0:
		return
	if saving:
		slot_chosen.emit(selected)
	else:
		SavedGame.delete(SavedGame.slot_path(dir, selected))
		refresh()


func _update_actions() -> void:
	if saving:
		save_button.disabled = selected < 0
		return
	var has_save := selected >= 0 and SavedGame.exists(SavedGame.slot_path(dir, selected))
	load_button.disabled = not has_save or not SavedGame.is_current(SavedGame.slot_path(dir, selected))
	delete_button.disabled = not has_save


## Rereads the slots and relabels the buttons (and translates them again).
func refresh() -> void:
	for slot in buttons.size():
		var b := buttons[slot]
		var path := SavedGame.slot_path(dir, slot)
		var info := SavedGame.summary(path)
		if info.is_empty():
			b.text = tr("Slot %d: empty") % (slot + 1)
		elif not SavedGame.is_current(path):
			b.text = tr("Slot %d: saved by another version of the game") % (slot + 1)
		else:
			var when := Time.get_datetime_string_from_unix_time(
				int(info.get("saved_at", 0)) + _utc_offset_seconds(), true).substr(0, 16)
			b.text = tr("Slot %d: %s, lap %d of %d, %s") % [slot + 1, tr(str(info.get("circuit", ""))),
				int(info.get("lap", 1)), int(info.get("laps", 1)), when]
		b.disabled = path.is_empty() or (not saving and not SavedGame.exists(path))
	# Keeps the selection while that slot can still be picked.
	select(selected if selected >= 0 and not buttons[selected].disabled else -1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not buttons.is_empty():
		refresh()


static func _utc_offset_seconds() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60
