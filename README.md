# <img src="icon.svg" width="56" align="center" alt="Tactical Racer icon"> Tactical Racer

A turn-based, board-game style F1 racer in 3D. Roll the dice, pick a square, and make your petrol
last: up to 8 drivers, human or bot, race on a circuit laid out like a board game.

<p align="center"><img src="docs/images/screenshot.png" width="60%" alt="A race on Volcano Bay: the purple car's move choices are lit up on the track"></p>

The tabletop rules it is based on are in [`docs/ruleset.md`](docs/ruleset.md). The game
adapts them (lanes, a shared bonus card deck), so where they differ the README describes the game.

## Download

Download the latest build for your system from the
[releases page](https://github.com/Gara-Dorta/tactical-racer/releases). Nothing else needs
installing; it runs on 64-bit Linux and Windows.

- Linux: unpack `tactical-racer-<version>-linux.tar.gz` and run `./tactical-racer-<version>.x86_64`.
- Windows: unzip `tactical-racer-<version>-windows.zip` and run the `.exe`. It is not code-signed,
  so Windows SmartScreen warns the first time; choose More info > Run anyway.

To run it from source, test it or build it yourself, see [DEVELOPMENT.md](DEVELOPMENT.md).

## Settings

The game is in English and Spanish. Settings on the title screen has the language (the first
time, it follows the system language), the display mode (windowed, borderless or exclusive
fullscreen), the window resolution, the music style (synthwave, funk, jazz, rock or chiptune) and
the overall, music and effects volumes. Each style has a tune for the menus and a playlist that
plays through races, one song after another; the next race carries on with the next song. The
music is muffled while the game is paused.

## Playing

The game opens on a title screen. Create local game sets a race up in three steps: the circuit
(shown in full beside the menu), the drivers (name, colour, human or bot), then laps and
starting petrol. It remembers the last setup. Create online game, Join online game and Create
new circuit are greyed out for now. Esc or the Menu button pauses with Resume, Save game,
Restart race, Back to setup and Quit game.

Races can be saved part-way in one of four slots: Save game in the pause menu lists them (circuit,
lap and time of each save); pick one and press Save (over an earlier save a pop-up asks first).
Load game on the title screen lists them too, to load or delete one (deleting asks first). Back
to setup or Quit game on a race that changed since it was last saved offers to save it first, and
so does closing the window. Saves and settings are kept in
`~/.local/share/godot/app_userdata/Tactical Racer/` on Linux and
`%APPDATA%\Godot\app_userdata\Tactical Racer\` on Windows. The game version is shown under the
title screen menu.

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

Pit stops: a circuit may have a pit lane beside the road, with entry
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
of cards on a felt mat in the infield; the dice meter beside the hand counts sixes towards the next card. Bots
play their best card as soon as they have one.

Controls: Space, the Roll button or a click on the die rolls; click a card in the hand to play it with the roll, click a lit square (or press 1-6) to move. Left-drag orbits the camera,
the wheel or +/- zooms, right-drag, WASD or the arrows pan, Q/E turn 45°. In a race the camera
follows the car whose turn it is (or whichever car is acting) until you pan away, and zooms in
close for a pit stop and for a drive with overtaking tricks; R switches between following and the whole circuit. The minimap under the standings shows every car and
the patch of ground on screen; click or drag on it to look there.

Console: Ctrl+Shift+T drops down a terminal for cheats and fixes;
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

The source is released under the terms in [LICENSE](LICENSE); the music credits are in
[`assets/audio/music/CREDITS.md`](assets/audio/music/CREDITS.md) and those of the recorded sound
effects in [`assets/audio/sfx/CREDITS.md`](assets/audio/sfx/CREDITS.md).
