# Tactical Racer

A turn-based, board-game style F1 racer in 3D (Godot 4.7).

The tabletop rules it is based on are in [`docs/ruleset.md`](docs/ruleset.md). The game
adapts them (lanes, a shared bonus card deck), so where they differ the README describes the game.

## Run

```sh
flatpak run org.godotengine.Godot --path .            # play
flatpak run org.godotengine.Godot --path . --editor   # open the editor
```

The game is in English and Spanish. Settings on the title screen has the language (the first
time, it follows the system language), the display mode (windowed, borderless or exclusive
fullscreen), the window resolution, the music style (synthwave, funk, jazz, rock or chiptune) and
the overall, music and effects volumes. Each style has a tune for the menus and a playlist that
plays through races, one song after another; the next race carries on with the next song. The
music is muffled while the game is paused. The game opens on a title screen. Create local game sets a race up in three steps: the circuit
(shown in full beside the menu), the drivers (name, colour, human or bot), then laps and
starting petrol. It remembers the last setup. Create online game, Join online game and Create
new circuit are greyed out for now. Esc or the Menu button pauses with Resume, Save game,
Restart race, Back to setup and Quit game.

Races can be saved part-way in one of four slots: Save game in the pause menu lists them (circuit,
lap and time of each save); pick one and press Save (over an earlier save a pop-up asks first).
Load game on the title screen lists them too, to load or delete one (deleting asks first). Back
to setup or Quit game on a race that changed since it was last saved offers to save it first, and
so does closing the window. Saves are `saved_game_1.json` to `saved_game_4.json` in Godot's user
data folder for the project, e.g. `~/.local/share/godot/app_userdata/Tactical Racer/` on Linux
(`~/.var/app/org.godotengine.Godot/data/godot/app_userdata/Tactical Racer/` when run from the
Godot flatpak) or `%APPDATA%\Godot\app_userdata\Tactical Racer\` on Windows. Each save records its
format (`version`, `SavedGame.VERSION`) and the game version that wrote it (`game_version`); a
save in a newer format than the game knows is refused. The game version is
`application/config/version` in `project.godot`, shown under the title screen menu.

Circuits are roads of straights and curves of any angle, cut into spaces. Each space has a cost
colour (a painted pad) and room for 1, 2 or 3 cars, shown by its dashed lane lines; the 2- and
3-lane spaces are the overtaking spaces. A full space can be neither entered nor passed, so a move
stops before it; a roll that leaves no move at all loses the turn. A car out of petrol, finished or
off track is moved off the road so it blocks nobody.

The rules follow [`docs/ruleset.md`](docs/ruleset.md): up to 8 drivers with 230 cl of petrol
each, and by default the lap count closest to 250 spaces. There is no practice lap: each driver
gets a random qualifying time near the circuit's benchmark (one second a space), shown on a
starting grid card. The fastest gets starting power 25, the next 24, and so on, and each car
starts on the space matching its power. Each round the race leader moves first
(level cars in the order they got there). A move pays the most expensive colour entered so far
on every square; passing a car on a red or blue square doubles it, and a move of 6 cl or more is
a skid. A car moves only as far as its petrol pays for and retires when it cannot afford the next
square. From lap 2, on the first turn of each lap, a driver's starting power is added to the
roll automatically. Every third 1 rolled spins the car back by a card from a spin deck (eight
3s, seven 2s, seven 1s, three 0s; it lies on the board beside the bonus cards). After every six a check die is rolled: on a 1 the car goes off
track, misses the turn and moves the six on its next one. The race runs until every car has
finished or retired. The house rules against the tabletop ruleset are in
[`docs/ruleset.md` §16](docs/ruleset.md#16-video-game-house-rules).

Pit stops: a circuit may have a pit lane beside the road (its map's `pit` entry), with entry
spaces, four numbered pit boxes (each with its crew's garage on the pit wall, roofed in the colour
of the car using it, half and half when two share it) and exit spaces, joined to the road at each
end by a slip road that cars drive along but that is not a space (it costs nothing and cannot be
picked). Each driver is given a box (two share one with more than four drivers). After five skids a
car must turn into the pits at the next entry, and any driver may choose to (the Pit stop button).
In the pit lane spaces cost nothing and nobody blocks; the car cannot drive past its box, waits
there one turn for new tyres (skids back to 0), then drives out. A car in the pit lane goes after a
car that has reached the space before the entry, and crosses the finish line only once it is out.
During the stop the garage's shutter rolls up and its crew runs out to change the tyres.

Bonus cards: every third six a driver rolls (the 3rd, 6th, 9th, ... with no limit) wins the top
card of a shared deck of 29 (eight 10s and seven each of 9, 8 and 7). The card goes to the
driver's hand at the bottom of the screen. Before rolling, click a card to mark it (click again
to unmark); the roll then adds its value to the dice, and the card's squares (after the dice's)
cost only their own colour instead of the usual carry-over rule. Played cards go on the discard pile,
which is shuffled back into the deck when the deck runs out. The deck and discard pile are stacks
of cards on a felt mat in the infield (where the map's `card_piles` entry says, or else a free
spot); the dice meter beside the hand counts sixes towards the next card. Bots
play their best card as soon as they have one.

Controls: Space, the Roll button or a click on the die rolls; click a card in the hand to play it with the roll, click a lit square (or press 1-6) to move. Left-drag orbits the camera,
the wheel or +/- zooms, right-drag, WASD or the arrows pan, Q/E turn 45°. In a race the camera
follows the car whose turn it is (or whichever car is acting) until you pan away, and zooms in
close for a pit stop and for a drive with overtaking tricks; R switches between following and the whole circuit. The minimap under the standings shows every car and
the patch of ground on screen; click or drag on it to look there. Keys are input actions in the
project settings.

Console: Ctrl+Shift+T (the `console` input action) drops down a terminal for cheats and fixes;
Esc or Ctrl+Shift+T again closes it, Up/Down recall earlier commands. A player is `p1`..`p8`,
`me` (whoever's turn it is, the default) or the start of a driver's name.

| Command | Does |
| --- | --- |
| `card [7-10] [player]` | gives the top card of the deck, or a card of that value |
| `move <n> [player]` | moves a car n squares, back if negative, without using petrol |
| `fuel <n\|+n\|-n> [player]` | sets petrol, or adds or takes some |
| `sixes <n> [player]` | sets how many sixes a driver has rolled |
| `ones <n> [player]` | sets how many ones (every third spins the car) |
| `skids <n> [player]` | sets how many skids (five sends the car to the pits) |
| `power <n> [player]` | sets a driver's power |
| `pit [player]` | the driver must stop at the next pit entry (five skids) |
| `dice <n> [n ...]` | the next rolls come out as these values |
| `skip` | ends the current turn |
| `players`, `piles`, `clear`, `help` | lists drivers, shows the piles, clears, lists commands |

Cheats go through `RaceSession.cheat()`, so they are logged and animated like the rest of the race.

## Tests and tools

```sh
flatpak run org.godotengine.Godot --headless --path . --import   # once, after adding scripts
flatpak run org.godotengine.Godot --headless --path . --script res://tests/run_tests.gd
flatpak run org.godotengine.Godot --headless --path . --script res://tests/smoke_test.gd
flatpak run org.godotengine.Godot --path . --script res://tools/screenshots.gd [-- board car props]
flatpak run org.godotengine.Godot --path . --script res://tools/screenshots.gd -- map:mirage_mesa board props
flatpak run org.godotengine.Godot --path . --script res://tools/animation_showcase.gd [-- shots] [-- sound]
python3 tools/design_circuit.py maps/cliffside.json             # check a circuit, draw its top view
python3 tools/design_circuit.py maps/cliffside.json --solve 10 12  # close the lap after an edit
python3 tools/gen_sfx.py [name]     # regenerate the sound effects (needs numpy)
python3 tools/fetch_sfx.py          # download and cut the recorded effects (crowd; needs ffmpeg)
python3 tools/fetch_music.py        # download and encode the music (needs ffmpeg)
```

`gen_sfx.py` synthesises every sound effect (oscillators, noise, filters) into
`assets/audio/sfx/`; edit a function there and re-run it, or pass a name prefix to rebuild only
those. It then runs Godot's import (`$GODOT`, `godot` or the flatpak; `--no-import` skips it),
since the game plays Godot's imported copies and only the editor or `--import` refreshes them.
The crowd cheers are recordings instead: `fetch_sfx.py` downloads them from OpenGameArt (cached
in `~/.cache/tactical-racer-sfx`), cuts the loudest stretch of each, imports them the same way
and rewrites `assets/audio/sfx/CREDITS.md`. `fetch_music.py` holds the music track list with each track's source and licence: it
downloads them from OpenGameArt (cached in `~/.cache/tactical-racer-music`), brings them all to the
same loudness, encodes them as Ogg Vorbis into `assets/audio/music/<style>/` and rewrites
`assets/audio/music/CREDITS.md`. It skips files that already exist, so delete one to rebuild it.

`design_circuit.py` checks a circuit file without Godot: that the road closes, how long each
piece's spaces are (suggesting a count when they are off), and that props and the card piles are
clear of the road. It draws a top view with a grid in map units, piece numbers and lane counts to
`screenshots/<map>_layout.svg`. After changing a piece, `--solve A B` recomputes straights A and
B (two that do not run parallel) so the lap closes again, and saves the map.

The screenshot tool renders fixed views (title screen, the three setup steps, board, bonus cards, a card being drawn, exit menu, orbit, car, one per prop) to
`screenshots/`, with fixed dice so images compare between runs. It needs a display. `map:<name>`
renders another map, with the map name as a prefix on the images.

The animation showcase opens a test race with a scrollable list of every animation down the left
(dice roll, sixes and ones meters, driving, the three overtake tricks, spins, going off track,
reversing, the pit lane and pit crew, card play, draw and reshuffle, results). Click one to play it, again to
replay; a caption on top names it and says what to watch for. Each starts from the same staged
scene, fed straight to the presenter, so the rules never see it. `-- shots` plays them all and
saves a picture of each to `screenshots/showcase_*.png`. It needs a display.

## Building a distributable

Godot exports by joining the game's files (a `.pck`) to a prebuilt engine, the export template.
The Linux and Windows presets in `export_presets.cfg` embed the `.pck`, so each result is one
executable that runs on 64-bit Linux or Windows without Godot installed. `tests/`, `tools/` and
`screenshots/` are left out.

The templates must match the editor version (4.7.2) and are downloaded once, separately from
Godot: in the editor, Editor > Manage Export Templates > Download and Install, or unpack
`Godot_v4.7.2-stable_export_templates.tpz` from the Godot GitHub release. The flatpak looks for
them in `~/.var/app/org.godotengine.Godot/data/godot/export_templates/4.7.2.stable/`; the Linux
preset needs `version.txt` and the `linux_*.x86_64` files, while the Windows preset also needs
the `windows_*.exe` files.

To build after any change, run `tools/export.sh` (both platforms) or `tools/export.sh linux` /
`tools/export.sh windows`. It names each build after the game version (`config/version` in
`project.godot`; raise it for each release) and packs it for sharing:

```text
build/linux/tactical-racer-<version>.x86_64    build/tactical-racer-<version>-linux.tar.gz
build/windows/tactical-racer-<version>.exe     build/tactical-racer-<version>-windows.zip
```

`build/` is not committed. Share the archives: the `tar.gz` keeps the Linux file executable, and
players run `./tactical-racer-<version>.x86_64`; on Windows they unzip and run the `.exe`.
The `.exe` is not code-signed, so Windows SmartScreen warns on first launch; players choose
More info > Run anyway.

## Layout

- `app/`: the entry point. `boot.tscn` applies the player's saved settings (`UserSettings`:
  language, display mode, resolution, music style, volumes), adds the `Audio` node and starts the
  race scene on their last setup. Tools and tests create the race scene directly, so the player's
  saved state never affects them and they make no sound. `Audio` plays the sound effects
  (`Audio.play(&"name")`, a random pick among `name_1`, `name_2`… for variants) and the music; its
  static functions do nothing without the node. The presenter, die, pit crew and `UiKit` widgets
  call it, timed to their animations.
- `game/`: rules with no visuals. `Track` (circuit loaded from JSON), `MapCatalog` (every valid
  circuit in `maps/`, parsed once), `FuelRules`, `GameState` (actions in, events out,
  save/load) with its `PlayerState`s and the console's `Cheats`, `RaceConfig` (map, fuel, seats),
  `SavedGame` (the save slots) and `RaceSession` (the authority: applies
  actions, rolls the dice, logs actions, broadcasts events, tells seats when to act).
- `players/`: seat controllers. `LocalHumanController` (mouse and keys) and `BotController`
  (weighs squares gained against petrol left and, with a pit lane, skids; plays its
  best card whenever it can; pits by choice with three skids near the entry; waits for the screen
  to catch up before acting); online peers will subclass `PlayerController` and submit the same
  actions.
- `race/`: the race scene. `race.gd` composes everything, `RacePresenter` plays events back as
  animations, `LocalInput` turns mouse and keys into actions for the local player, `ConsoleCommands` turns
  console lines into cheats (the console itself is `ui/DevConsole`).
- `board/`: the board generated from the map (a plateau whose look comes from the map's theme,
  and `CardPilesView`, the bonus card deck and discard pile),
  and `props/`, one file per prop type.
- `cars/`, `camera/`: the bobblehead car and the orbit camera (which follows the car the presenter focuses on).
- `art/`: `Palette` (every colour), `BoardTheme` (a setting's ground, cliffs, sky and sun),
  `MeshKit` (primitive mesh helpers), `Motion` (idle animation).
- `ui/`: the in-race HUD (with `HandView`, the bonus card hand and its card animations; `CardView` and
  `CardFx` draw the cards and the effects; `DieView`, the 3D die that tumbles and can be clicked to roll), the menus and `UiKit` (shared widget builders), styled by
  `theme.tres`. `SetupMenu` switches between `TitleScreen`, `SettingsMenu`, the load slots and
  `LocalGameSetup` (circuit, `DriversStep`, race options); `ExitMenu` is the pause menu, with the
  save slots and the save-before-leaving prompt. `SaveSlots` is the slot list (saving or loading)
  and `ConfirmPopup` the pop-up that asks before overwriting or deleting a save; the save files
  themselves are `game/SavedGame` (setup plus `GameState.to_dict()`, as JSON). `world/`: sky, ambient light and sun, recoloured per theme.
- `locale/`: translations (gettext). `messages.pot` is the template of every English string,
  `es.po` the Spanish. Fixed captions are English message ids that controls translate
  themselves; text built from values goes through `tr()`. After changing text, run
  `python3 tools/update_translations.py` to refresh the template and the `.po` files, then fill
  in any new `msgstr`. To add a language, copy `messages.pot` to `<code>.po`, translate it, and
  add it under Project Settings > Localization > Translations and to `SettingsMenu.LANGUAGES`.
  Strings that disappear from the code are kept as obsolete (`#~`) entries rather than deleted.
  The chosen language is kept in `user://settings.cfg` (`UserSettings`).
- `assets/fonts/`: Lilita One (SIL Open Font License, see `OFL.txt`).
- `assets/audio/`: `sfx/*.wav` (made by `tools/gen_sfx.py`, apart from the crowd cheers, cut
  from CC-BY recordings by `tools/fetch_sfx.py`; see `sfx/CREDITS.md`) and `music/<style>/`: `menu_*.ogg`
  (looped on the menus) and `race_NN_*.ogg` (the race playlist, in order). The music is from
  OpenGameArt, CC0 apart from one CC-BY track; see `music/CREDITS.md`. A new style needs a folder
  and an entry in `Audio.STYLES` and `Audio.STYLE_NAMES`.
- `maps/*.json`: circuits: name, theme, laps, the start point and heading, then the road as
  pieces in order, `{"straight": length}` or `{"curve": degrees, "radius": r}` (positive turns
  right), each with `"spaces"` (one letter per space: Y, R, B) and `"lanes"` (1 to 3 per space).
  Lengths are in map units (one is `BoardView.TILE`, a space is about one long); the last piece
  must end where the first begins. An optional `"pit": {"from": space, "spaces": "EEPPPPXX",
  "side": "left"}` puts a pit lane beside road spaces from.. (E entry, P box, X exit). Plus props
  and where the card piles go,
  the format a map builder will write. Volcano Bay (volcanic beach, the default: 80 squares, 3
  laps, colours as the ruleset's circuit F) and Glacier Gap (alpine: 69 squares, 4 laps, as
  circuit D) are full-length circuits with a pit lane; Cliffside Circuit (island) and Mirage Mesa
  (desert) are short ones for testing.
