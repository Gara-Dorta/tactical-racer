class_name UiKit
extends RefCounted
## Small builders shared by the HUD and the menus, so every screen looks and behaves the same.


static func button(text: String, on_press: Callable, min_width := 44, variation := &"") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_width, 44)
	# The click first: on_press may close the screen the button is on.
	b.pressed.connect(func() -> void: Audio.play(&"ui_toggle" if b.toggle_mode else &"ui_click"))
	b.pressed.connect(on_press)
	_hover_sound(b)
	return b


## A button that stays pressed, for picking one of several (see select_only).
static func toggle(text: String, on_press: Callable, min_width := 0, expand := true) -> Button:
	var b := button(text, on_press, min_width)
	b.toggle_mode = true
	if expand:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b


## Presses the toggle at `index` and releases the others.
static func select_only(toggles: Array[Button], index: int) -> void:
	for i in toggles.size():
		toggles[i].button_pressed = i == index


## Turns `button` into a plain display of what someone else chose: no frame, no clicks, faded
## unless it is the pressed one of several (or a dropdown, which shows its value).
static func view_only(button_: Button) -> void:
	button_.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plain := StyleBoxFlat.new()
	plain.bg_color = Color(Palette.INK, 0.0)
	plain.set_corner_radius_all(10)
	plain.set_content_margin_all(8)
	var chosen: StyleBoxFlat = plain.duplicate()
	chosen.bg_color = Color(Palette.INK, 0.14)
	button_.add_theme_stylebox_override("normal", plain)
	button_.add_theme_stylebox_override("pressed", chosen)
	if button_ is OptionButton:
		button_.add_theme_icon_override("arrow", ImageTexture.new())
	else:
		button_.add_theme_color_override("font_color", Color(Palette.INK, 0.5))


static func label(text: String, variation := &"", centered := false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A label that wraps to its container's width, for sentences.
static func paragraph(text: String, variation := &"Small", centered := false) -> Label:
	var l := label(text, variation, centered)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func option(min_width := 0) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(min_width, 44)
	o.pressed.connect(Audio.play.bind(&"ui_click"))
	o.item_selected.connect(func(_i: int) -> void: Audio.play(&"ui_click"))
	_hover_sound(o)
	return o


## A slider from 0 to 1 that calls `on_change` with its value as it moves.
static func slider(value: float, on_change: Callable, min_width := 0) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(min_width, 44)
	s.value_changed.connect(on_change)
	return s


## A soft tick when the mouse comes onto `control`, unless it is greyed out.
static func _hover_sound(control: BaseButton) -> void:
	control.mouse_entered.connect(func() -> void:
		if not control.disabled:
			Audio.play(&"ui_hover", -8.0))


## Makes `control` take the free width of its row. Returns it, for chaining.
static func expand(control: Control) -> Control:
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return control


## A control that takes up the free space in a row, pushing what follows to the end.
static func spacer() -> Control:
	return expand(Control.new())


static func vbox(separation := 12) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box


static func hbox(separation := 10) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box


## A themed panel added to `parent`, anchored to `preset` with a 24 px margin.
static func panel(parent: Control, preset: Control.LayoutPreset, grow_h: Control.GrowDirection,
		grow_v: Control.GrowDirection, variation := &"") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	p.grow_horizontal = grow_h
	p.grow_vertical = grow_v
	parent.add_child(p)
	p.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 24)
	return p


## A panel in the middle of `parent`.
static func center_panel(parent: Control) -> PanelContainer:
	return panel(parent, Control.PRESET_CENTER, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BOTH)


## A full-screen root Control with the game theme that lets clicks through to the 3D view.
static func screen_root() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.THEME
	root.tree_entered.connect(func() -> void: UiTheme.wrap_tooltips(root.get_tree()))
	return root


## A label and a control side by side, for forms.
static func field(caption: String, control: Control) -> HBoxContainer:
	var row := hbox(12)
	var l := label(caption)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row
