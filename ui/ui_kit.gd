class_name UiKit
extends RefCounted
## Small builders shared by the HUD and the menus, so every screen looks and behaves the same.


static func button(text: String, on_press: Callable, min_width := 44, variation := &"") -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_width, 44)
	b.pressed.connect(on_press)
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


static func label(text: String, variation := &"", centered := false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if centered:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## A label that wraps to its container's width, for sentences.
static func paragraph(text: String, variation := &"Small") -> Label:
	var l := label(text, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func option(min_width := 0) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(min_width, 44)
	return o


static func spin(lo: float, hi: float, step: float, suffix := "") -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.suffix = suffix
	s.custom_minimum_size = Vector2(160, 44)
	return s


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
