class_name UiTheme
extends RefCounted
## Shared UI resources. The look itself lives in ui/theme.tres (open it in the editor to tweak);
## Labels and Buttons pick a style with theme_type_variation: "Title", "Heading", "Small",
## "Message", "BigButton".
## Tooltips use the theme's TooltipPanel and TooltipLabel; wrap_tooltips() keeps them narrow.

const THEME := preload("res://ui/theme.tres")
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
## TITLE_FONT for text in the 3D world, drawn as a signed distance field so it stays crisp however
## much the camera shrinks it (plain glyphs alias when shrunk, and mipmaps blur them).
static var LABEL_FONT: FontFile = _distance_field(TITLE_FONT)
## Widest a tooltip grows before its text wraps.
const TOOLTIP_MAX_WIDTH := 360.0


## Godot builds each tooltip itself, as a Label on one line however long the text; from now on
## long ones wrap at TOOLTIP_MAX_WIDTH. Safe to call more than once.
static func wrap_tooltips(tree: SceneTree) -> void:
	if not tree.node_added.is_connected(_wrap_tooltip):
		tree.node_added.connect(_wrap_tooltip)


static func _wrap_tooltip(node: Node) -> void:
	var label := node as Label
	if label == null or label.theme_type_variation != &"TooltipLabel":
		return
	var width := label.get_minimum_size().x
	if width > TOOLTIP_MAX_WIDTH:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = TOOLTIP_MAX_WIDTH


static func _distance_field(font: FontFile) -> FontFile:
	var copy: FontFile = font.duplicate()
	copy.multichannel_signed_distance_field = true
	# The field has to reach past the widest outline (labels use up to a fifth of their font size),
	# or the outline is cut off.
	copy.msdf_size = 48
	copy.msdf_pixel_range = 24
	return copy
