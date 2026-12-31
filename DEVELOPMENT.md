# Developing Tactical Racer

How to run the game from source, test it, build the downloads and find your way around the code.
How to play is in the [README](README.md).

## Run from source

The game is made with Godot 4.7.2, here run from its flatpak:

```sh
flatpak run org.godotengine.Godot --path .            # play
flatpak run org.godotengine.Godot --path . --editor   # open the editor
```

When run from the Godot flatpak, the saves and settings are in
`~/.var/app/org.godotengine.Godot/data/godot/app_userdata/Tactical Racer/`.

## Notes on the game features

- Saves: the slots are `saved_game_1.json` to `saved_game_4.json` in the user data folder, and
  the settings `settings.cfg`. Each save records its format (`version`, `SavedGame.VERSION`) and
  the game version that wrote it (`game_version`); a save in any other format, older or newer,
  is refused, so raise `VERSION` when rules, saved fields or a circuit's spaces change. The game version is `application/config/version` in `project.godot`, shown under the title screen menu.
- Pit lane: a circuit has one when its map has a `pit` entry (see `maps/*.json` under Layout).
- Short circuits: `"short": true` in a map scales its races down: `Track.SHORT_RULES` instead of
  `Track.FULL_RULES` sets the petrol choices, the top starting power and the skids that owe a
  pit stop. A race setup stores the petrol choice (easy, default or hard), not an amount.
- Card piles: the deck and discard pile go where the map's `card_piles` entry says, or else on a
  free spot in the infield.
- Keys are input actions in the project settings (the console is the `console` action).
- Cheats go through `RaceSession.cheat()`, so they are logged and animated like the rest of the
  race.

## Tests and tools

```sh
flatpak run org.godotengine.Godot --headless --path . --import   # once, after adding scripts
flatpak run org.godotengine.Godot --headless --path . --script res://tests/run_tests.gd
flatpak run org.godotengine.Godot --headless --path . --script res://tests/smoke_test.gd
tools/test_online.sh                # online play: the server and the game's online tests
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

The screenshot tool renders fixed views (title screen, the tutorial pages, the three setup steps, the online pages, board, bonus cards, a card being drawn, exit menu, orbit, car, one per prop) to
`screenshots/`, with fixed dice so images compare between runs. It needs a display. `map:<name>`
renders another map, with the map name as a prefix on the images.

The animation showcase opens a test race with a scrollable list of every animation down the left
(dice roll, sixes and ones meters, driving, the three overtake tricks, spins, going off track,
reversing, the pit lane and pit crew, card play, draw and reshuffle, results). Click one to play it, again to
replay; a caption on top names it and says what to watch for. Each starts from the same staged
scene, fed straight to the presenter, so the rules never see it. `-- shots` plays them all and
saves a picture of each to `screenshots/showcase_*.png`. It needs a display.

## Online play

The host's computer runs the race (`RaceSession`, the only one that rolls dice). It sends each
joined player a snapshot of the race (`GameState.to_dict()` and the setup) when it starts, then
every action it accepts, dice values included. Each joined player's `ClientSession` applies
those actions to its copy, so it gets the same events and the presenter shows them as in a local
race. A hash of the state comes with each action; a copy that differs asks for a fresh snapshot.
A joined player's own actions go to the host, which checks the seat is theirs and it is their
turn before submitting them. The messages are listed in `net/online_host.gd`.

Between races the host also sends its setup screen (the step showing and the `RaceConfig` so far)
whenever it changes, and each joined player's `OnlineWait` shows it. Joined players can change
only their own name and livery: they ask the host, which owns the setup and refuses a taken livery.

Messages travel through the server, `server/server.py`: rooms with four-letter codes, the
host as peer 1, the others 2, 3… It only forwards messages (the protocol is at the top of the
file), stores nothing and logs no names or game data. It limits connections per address, rooms,
message size and rate, and wrong room codes per minute, and closes a room after an hour without
messages or 12 hours in all.

### Running the server

On the machine that runs it, with Docker, in a folder with a copy of `server/compose.yaml`:

```sh
docker compose up -d                          # starts it, and again after every reboot
docker compose logs -f                        # rooms opening and closing
docker compose pull && docker compose up -d   # updates it (races being played end)
docker compose down                           # stops it
```

The image, `ghcr.io/gara-dorta/tactical-racer-server` (64-bit PC and ARM), is built by
`.github/workflows/server-image.yml` when `server/` changes on `main`, and monthly for security
updates, after the server's tests pass. Besides `latest`, each build has a `<date>-<commit>` tag:
put one in `compose.yaml` to go back to it. To try your own changes, build it from the repository
with `docker build -t ghcr.io/gara-dorta/tactical-racer-server:latest server`.

It listens on TCP port 8765 (change the left side of `ports` in `compose.yaml` for another). On
a home server, forward that port on the router to that machine; players then enter the router's
public IP and the port, e.g. `203.0.113.7:8765`. Without Docker: `pip install websockets` and
`python3 server/server.py --port 8765 --data <folder>` (needs `openssl`).

The connection is encrypted (`wss://`). With no domain name there is no certificate from an
authority, so on its first start the server makes a self-signed one (`cert.pem` and `key.pem`,
kept in the compose file's `data` volume) and sends it to each game that connects. A game
trusts the certificate it gets on its first connection to an address, keeps it in
`known_servers.cfg` in the user data folder, and from then on accepts only that one, checking
the name `tactical-racer-server` rather than the address (`ServerLink`). Players never see this
unless the certificate changes: the game then refuses the server and offers Forget server. So
keep the `data` volume: `docker compose down -v`, or setting the server up again elsewhere
without copying `cert.pem` and `key.pem`, gives it a new certificate that every player must
forget the old one for.

### Testing

```sh
tools/test_online.sh   # the server's tests, then the game's online tests through a local server
```

It runs `server/test_server.py` (the server alone), `tests/online_test.gd` (a host and two
clients without a network, checking every copy matches the host), `tests/server_test.gd` (a race
through a server) and `tests/online_play_test.gd` (two race scenes in one process: menus, a turn
played from the joined screen, leaving and rejoining). To try it by hand, run the server and
start the game twice: one creates a game, the other joins with the code. Use `127.0.0.1:8765`
as the address on one computer.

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

### Flatpak

`flatpak/` holds the Flatpak build: the manifest, the desktop entry and the AppStream metainfo,
for the app ID `io.github.Gara_Dorta.tactical-racer`. It builds on Flathub's Godot base app
(`org.godotengine.godot.BaseApp`, branch `4.7`), which ships only Godot's release runner, so the
game's files go in as a `.pck` that must come from the same Godot version as the base app. A local
build needs `org.flatpak.Builder` and the base app from Flathub
(`flatpak install --user flathub org.flatpak.Builder org.godotengine.godot.BaseApp//4.7`); then,
from the project root:

```sh
tools/export.sh pck     # build/tactical-racer-<version>.pck
flatpak run org.flatpak.Builder --user --install --force-clean --disable-rofiles-fuse \
    .flatpak-builder/build flatpak/io.github.Gara_Dorta.tactical-racer.yml
flatpak run io.github.Gara_Dorta.tactical-racer
```

The build goes in `.flatpak-builder/`, which is not committed: Godot skips folders whose names
start with a dot, so it does not scan the Flatpak's files when exporting.

Until the game is on Flathub, each release also carries a single-file bundle that players install
with `flatpak install --user tactical-racer-<version>.flatpak`. To make it, build into a local
repo on the `stable` branch, as Flathub does, and export the bundle with a link to Flathub for the
runtime:

```sh
flatpak run org.flatpak.Builder --user --force-clean --disable-rofiles-fuse --default-branch=stable \
    --repo=.flatpak-builder/repo .flatpak-builder/build flatpak/io.github.Gara_Dorta.tactical-racer.yml
flatpak build-bundle --runtime-repo=https://dl.flathub.org/repo/flathub.flatpakrepo \
    .flatpak-builder/repo build/tactical-racer-<version>.flatpak io.github.Gara_Dorta.tactical-racer stable
```

The manifest reads the `.pck` by version, so update its path, and the `<releases>` in the metainfo,
when `config/version` changes. For Flathub, the comments in the manifest give the released sources
to use instead: the `.pck` attached to a GitHub release and the repo at its tag.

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
- `net/`: online play (see Online play below). `ServerLink` (the connection to the server),
  `OnlineHost` and `OnlineClient` (the messages, either side), `OnlineGame` (the node the race
  scene and menus use). `game/ClientSession` is a joined player's copy of the host's race.
- `server/`: the online server (Python), with its Docker files. Not part of the game.
- `players/`: seat controllers. `LocalHumanController` (mouse and keys), `RemoteSeatController`
  (a seat played at another computer online) and `BotController`
  (weighs squares gained against petrol left and, with a pit lane, skids; plays its
  best card whenever it can; pits by choice near the entry once its tyres are 60% worn (three skids, two on a short circuit); waits for the screen
  to catch up before acting).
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
  `theme.tres`. `SetupMenu` switches between `TitleScreen`, `TutorialScreen` (the rules by topic; its worked petrol
  examples are `MoveStrip`s: pictures of the real board and cars, priced by `FuelRules`, drawn once and live only
  while Watch plays the car's own animation; `HUD` gauges open it through `ExitMenu.open_tutorial`), `SettingsMenu`, the load slots and
  `LocalGameSetup` (circuit, `DriversStep`, race options); `ExitMenu` is the pause menu, with the
  save slots, the tutorial, the settings and the save-before-leaving prompt. `SaveSlots` is the slot list (saving or loading)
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
- Licences: code GPL v3 (`LICENSE`); the assets made for the game, such as the 3D models,
  the synthesised sound effects, the circuits and the icon, CC BY-NC-SA 4.0 (`LICENSE-ASSETS.md`). List a new asset
  there, or in a `CREDITS.md` if it comes from elsewhere.
- `assets/fonts/`: Lilita One (SIL Open Font License, see `OFL.txt`).
- `assets/audio/`: `sfx/*.wav` (made by `tools/gen_sfx.py`, apart from the crowd cheers, cut
  from CC-BY recordings by `tools/fetch_sfx.py`; see `sfx/CREDITS.md`) and `music/<style>/`: `menu_*.ogg`
  (looped on the menus) and `race_NN_*.ogg` (the race playlist, in order). The music is from
  OpenGameArt, CC0 apart from one CC-BY track; see `music/CREDITS.md`. A new style needs a folder
  and an entry in `Audio.STYLES` and `Audio.STYLE_NAMES`.
- `maps/*.json`: circuits: name, theme, laps, the start point and heading, then the road as
  pieces in order, `{"straight": length}` or `{"curve": degrees, "radius": r}` (positive turns
  right), each with `"spaces"` (one letter per space: Y, R, B) and `"lanes"` (1 to 3 per space).
  The last four spaces are the starting grid (two cars each), so they need at least 2 lanes
  (exactly 2 looks best); the board paints a line in front of each starting position.
  Lengths are in map units (one is `BoardView.TILE`, a space is about one long); the last piece
  must end where the first begins. An optional `"pit": {"from": space, "spaces": "EEPPPPXX",
  "side": "left"}` puts a pit lane beside road spaces from.. (E entry, P box, X exit; where
  it joins the road in a bend, `"entry"` and `"exit"` can shape that end as a smooth curve: see
  `game/track.gd`), and
  `"short": true` marks a short circuit. `"hidden": true` keeps a circuit out of the menus, though
  races saved on it still load. Plus props
  and where the card piles go,
  the format a map builder will write. Volcano Bay (volcanic beach, the default: 80 squares, 3
  laps, the layout and colours of the hand-drawn board of the ruleset's circuit F) and Glacier Gap
  (alpine: 69 squares, 4 laps, as circuit D with three reds made yellow) are full-length circuits;
  Cliffside Circuit (island: 41 squares) and Mirage Mesa (desert: 50 squares, the layout of another
  hand-drawn board), 3 laps each, are short ones. All four have a pit lane.
  Glacier Gap and Cliffside Circuit are hidden for now.
