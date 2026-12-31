class_name SetupMenu
extends CanvasLayer
## The screens before a race, one at a time: the title screen (TitleScreen), settings
## (SettingsMenu), the tutorial (TutorialScreen), the credits (CreditsScreen), the save slots to load from (SaveSlots), setting up a local game (LocalGameSetup, in a side panel beside the
## circuit), and online: connecting (OnlineConnect), the host's setup (LocalGameSetup again,
## online) and a joined player's view of it while they wait for the race (OnlineWait). This class only switches
## between them and passes their requests on.

signal start_requested(config: RaceConfig)
signal quit_requested
signal load_requested(slot: int)
## The circuit picked while setting up, for the scene to show.
signal map_selected(path: String)
## A different page is showing; the scene moves the camera clear of the panel (covered_width).
signal page_changed(page: Page)
## Online: open a room (`code` empty) or join room `code`, through the server at `address`.
signal online_requested(address: String, code: String, player_name: String)
## Online: leave the room (closing it, for the host).
signal online_left

enum Page { TITLE, TUTORIAL, SETTINGS, CREDITS, LOAD, CIRCUIT, DRIVERS, OPTIONS, ONLINE_CONNECT, ONLINE_WAIT }
const STEP_PAGES := {
	LocalGameSetup.Step.CIRCUIT: Page.CIRCUIT,
	LocalGameSetup.Step.DRIVERS: Page.DRIVERS,
	LocalGameSetup.Step.OPTIONS: Page.OPTIONS,
}
## Gap kept between the side panel and the screen edge (UiKit.panel's margin).
const PANEL_MARGIN := 24.0

var page: Page = Page.TITLE
var title: TitleScreen
var tutorial: TutorialScreen
var settings: SettingsMenu
var credits: CreditsScreen
var local: LocalGameSetup
var load_slots: SaveSlots
var online_connect: OnlineConnect
var online_wait: OnlineWait

var _title_panel: PanelContainer
var _tutorial_panel: PanelContainer
var _tutorial_offer: ConfirmPopup
var _settings_panel: PanelContainer
var _credits_panel: PanelContainer
var _load_panel: PanelContainer
var _connect_panel: PanelContainer
var _wait_panel: PanelContainer
var _side_panel: PanelContainer


func _ready() -> void:
	var root := UiKit.screen_root()
	add_child(root)
	_title_panel = UiKit.center_panel(root)
	title = TitleScreen.new()
	title.local_requested.connect(go_to.bind(Page.CIRCUIT))
	title.tutorial_requested.connect(go_to.bind(Page.TUTORIAL))
	title.settings_requested.connect(go_to.bind(Page.SETTINGS))
	title.credits_requested.connect(go_to.bind(Page.CREDITS))
	title.quit_requested.connect(quit_requested.emit)
	title.load_requested.connect(go_to.bind(Page.LOAD))
	title.online_requested.connect(func() -> void: open_connect(UserSettings.online_hosting()))
	_title_panel.add_child(title)

	_tutorial_panel = UiKit.center_panel(root)
	tutorial = TutorialScreen.new()
	tutorial.back_requested.connect(go_to.bind(Page.TITLE))
	_tutorial_panel.add_child(tutorial)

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

	_connect_panel = UiKit.center_panel(root)
	online_connect = OnlineConnect.new()
	online_connect.connect_requested.connect(online_requested.emit)
	online_connect.back_requested.connect(func() -> void:
		online_left.emit()
		go_to(Page.TITLE))
	_connect_panel.add_child(online_connect)

	_wait_panel = UiKit.panel(root, Control.PRESET_LEFT_WIDE, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
	online_wait = OnlineWait.new()
	online_wait.leave_requested.connect(func() -> void:
		online_left.emit()
		go_to(Page.TITLE))
	_wait_panel.add_child(online_wait)

	_side_panel = UiKit.panel(root, Control.PRESET_LEFT_WIDE, Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH)
	local = LocalGameSetup.new()
	local.start_requested.connect(start_requested.emit)
	local.title_requested.connect(func() -> void:
		if local.is_online():
			online_left.emit()
			local.set_offline()
		go_to(Page.TITLE))
	local.map_selected.connect(map_selected.emit)
	local.step_changed.connect(func() -> void: _show(STEP_PAGES[local.step]))
	_side_panel.add_child(local)
	_show(Page.TITLE)


## Shows the title screen, with the local game filled in from `config`.
func open(config: RaceConfig) -> void:
	local.set_offline()
	local.load_config(config)
	title.note.text = ""
	_show(Page.TITLE)
	visible = true


## The title screen with `note` under the menu (e.g. why an online game ended).
func open_title(note: String) -> void:
	local.set_offline()
	_show(Page.TITLE)
	title.note.text = note
	visible = true


## Connecting to an online game, starting on creating one (`hosting`) or joining one.
func open_connect(hosting: bool) -> void:
	online_connect.open(hosting)
	_show(Page.ONLINE_CONNECT)


## The host's room is open: set up its race, starting from `config`.
func open_online_setup(code: String, config: RaceConfig, players: Array) -> void:
	local.set_online(code)
	local.load_config(config)
	local.set_players(players)
	visible = true
	go_to(Page.CIRCUIT)


## A joined player waits for the host's race.
func open_wait() -> void:
	visible = true
	_show(Page.ONLINE_WAIT)


## Asks someone new to the game whether to start with the tutorial.
func offer_tutorial() -> void:
	if _tutorial_offer == null:
		_tutorial_offer = ConfirmPopup.new()
		add_child(_tutorial_offer)
		_tutorial_offer.cancel_button.text = "Not now"
		_tutorial_offer.confirmed.connect(go_to.bind(Page.TUTORIAL))
	_tutorial_offer.ask(tr("First time playing?"), tr("The tutorial explains the rules with pictures. You can also open it later from this menu."),
		tr("Tutorial"))


func go_to(to: Page) -> void:
	var step: Variant = STEP_PAGES.find_key(to)
	if step != null:
		local.show_step(step)  # Calls back into _show through step_changed.
	else:
		_show(to)


## Screen width (in canvas units) the current page's panel covers on the left; 0 when the
## page is centred.
func covered_width() -> float:
	for panel: PanelContainer in [_side_panel, _wait_panel]:
		if panel.visible:
			return PANEL_MARGIN * 2.0 + maxf(panel.size.x, panel.get_combined_minimum_size().x)
	return 0.0


func _show(to: Page) -> void:
	var changed := to != page
	page = to
	_title_panel.visible = to == Page.TITLE
	_tutorial_panel.visible = to == Page.TUTORIAL
	_settings_panel.visible = to == Page.SETTINGS
	_credits_panel.visible = to == Page.CREDITS
	_load_panel.visible = to == Page.LOAD
	_connect_panel.visible = to == Page.ONLINE_CONNECT
	_wait_panel.visible = to == Page.ONLINE_WAIT
	_side_panel.visible = STEP_PAGES.find_key(to) != null
	if to == Page.TUTORIAL:
		tutorial.show_page(0)
	if to == Page.SETTINGS:
		settings.refresh()
	if to == Page.LOAD:
		load_slots.refresh()
	if to == Page.TITLE:
		title.set_can_load(SavedGame.any(load_slots.dir))
	if changed:
		page_changed.emit(to)
