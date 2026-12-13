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


static func label(text: String, variation := &"") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	return l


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
