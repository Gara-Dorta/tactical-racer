class_name SetupMenu
extends CanvasLayer
## The screens before a race, one at a time: the title screen (TitleScreen), settings
## (SettingsMenu), the credits (CreditsScreen), the save slots to load from (SaveSlots) and setting up a local game (LocalGameSetup, in a side panel beside the
## circuit). This class only switches between them and passes their requests on.

signal start_requested(config: RaceConfig)
signal quit_requested
signal load_requested(slot: int)
## The circuit picked while setting up, for the scene to show.
signal map_selected(path: String)
## A different page is showing; the scene moves the camera clear of the panel (covered_width).
signal page_changed(page: Page)

enum Page { TITLE, SETTINGS, CREDITS, LOAD, CIRCUIT, DRIVERS, OPTIONS }
const STEP_PAGES := {
	LocalGameSetup.Step.CIRCUIT: Page.CIRCUIT,
	LocalGameSetup.Step.DRIVERS: Page.DRIVERS,
	LocalGameSetup.Step.OPTIONS: Page.OPTIONS,
}
## Gap kept between the side panel and the screen edge (UiKit.panel's margin).
const PANEL_MARGIN := 24.0

var page: Page = Page.TITLE
var title: TitleScreen
var settings: SettingsMenu
var credits: CreditsScreen
var local: LocalGameSetup
var load_slots: SaveSlots

var _title_panel: PanelContainer
var _settings_panel: PanelContainer
var _credits_panel: PanelContainer
var _load_panel: PanelContainer
var _side_panel: PanelContainer


func _ready() -> void:
	var root := UiKit.screen_root()
	add_child(root)
	_title_panel = UiKit.center_panel(root)
	title = TitleScreen.new()
	title.local_requested.connect(go_to.bind(Page.CIRCUIT))
	title.settings_requested.connect(go_to.bind(Page.SETTINGS))
	title.credits_requested.connect(go_to.bind(Page.CREDITS))
	title.quit_requested.connect(quit_requested.emit)
	title.load_requested.connect(go_to.bind(Page.LOAD))
	_title_panel.add_child(title)

	_settings_panel = UiKit.center_panel(root)
	settings = SettingsMenu.new()
	settings.back_requested.connect(go_to.bind(Page.TITLE))
	_settings_panel.add_child(settings)

	_credits_panel = UiKit.center_panel(root)
	credits = CreditsScreen.new()
	credits.back_requested.connect(go_to.bind(Page.TITLE))
	_credits_panel.add_child(credits)

	_load_panel = UiKit.center_panel(root)
	load_slots = SaveSlots.new(false)
	load_slots.slot_chosen.connect(load_requested.emit)
	load_slots.back_requested.connect(go_to.bind(Page.TITLE))
	_load_panel.add_child(load_slots)

	_side_panel = UiKit.panel(root, Control.PRESET_LEFT_WIDE, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
	local = LocalGameSetup.new()
	local.start_requested.connect(start_requested.emit)
	local.title_requested.connect(go_to.bind(Page.TITLE))
	local.map_selected.connect(map_selected.emit)
	local.step_changed.connect(func() -> void: _show(STEP_PAGES[local.step]))
	_side_panel.add_child(local)
	_show(Page.TITLE)


## Shows the title screen, with the local game filled in from `config`.
func open(config: RaceConfig) -> void:
	local.load_config(config)
	title.note.text = ""
	_show(Page.TITLE)
	visible = true


func go_to(to: Page) -> void:
	var step: Variant = STEP_PAGES.find_key(to)
	if step != null:
		local.show_step(step)  # Calls back into _show through step_changed.
	else:
		_show(to)


## Screen width (in canvas units) the current page's panel covers on the left; 0 when the
## page is centred.
func covered_width() -> float:
	if not _side_panel.visible:
		return 0.0
	return PANEL_MARGIN * 2.0 + maxf(_side_panel.size.x, _side_panel.get_combined_minimum_size().x)


func _show(to: Page) -> void:
	var changed := to != page
	page = to
	_title_panel.visible = to == Page.TITLE
	_settings_panel.visible = to == Page.SETTINGS
	_credits_panel.visible = to == Page.CREDITS
	_load_panel.visible = to == Page.LOAD
	_side_panel.visible = STEP_PAGES.find_key(to) != null
	if to == Page.SETTINGS:
		settings.refresh()
	if to == Page.LOAD:
		load_slots.refresh()
	if to == Page.TITLE:
		title.set_can_load(SavedGame.any(load_slots.dir))
	if changed:
		page_changed.emit(to)
