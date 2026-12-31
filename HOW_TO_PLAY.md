# How to play Tactical Racer

The tabletop rules the game is based on are in [`docs/ruleset.md`](docs/ruleset.md). The game
adapts them (lanes, a shared bonus card deck), so where they differ this page describes the game.

Tutorial, on the title screen and in the pause menu, explains the rules inside the game, with worked
examples of what a move costs in petrol, roads to try choosing a stop on, and pictures that move
(the ▶ Watch button). The first five topics are enough to start playing. The left and right arrow keys
change page. In a race, click the fuel gauge, the skids or the sixes and ones (marked with a ?) to open it on that
topic. The first time you start the game it asks if you want to see it.

## Starting a race

The game opens on a title screen. Local game sets a race up in three steps: the circuit
(shown in full beside the menu), the drivers (name, colour, human or bot), then laps and
starting petrol. It remembers the last setup. Esc or the Menu button pauses with Resume, Save
game, Restart race, Tutorial, Settings, Back to setup and Quit game.

## Playing online

Online games go through a small server that passes the game between the players (see
[DEVELOPMENT.md](DEVELOPMENT.md#online-play) to run one). Everyone needs the same version of
the game and the server's address, `IP:port`, which the game asks for the first time and then
remembers (you can change it on the Online game page). The connection is encrypted. If the game says the
server is not the one it connected to before, it refuses it: if you know its owner set it up
again, choose Forget server and connect again.

- The host chooses Online game, then Create room, and gets a four-letter room code to send to their friends.
  They set up the race as for a local game; each player who joins gets a car, and in the drivers
  step any car can be given to a player in the room, a human at the host's computer or a bot.
- The others choose Online game, then Join room, type the code and wait for the host to start the race.
  Meanwhile they follow the host's setup screen, step by step, and can change their own name and colour.
  On your turn you play as in a local game; the rest of the time you watch the others.
- Only the host can restart or save the race, and use the cheat console (all but forced dice,
  which the others would not see). A saved online race loads as a local one.
- A player who leaves mid-race hands their car to a bot; joining again with the code gives it
  back. If the host leaves, the game ends for everyone.

## Saving

Races can be saved part-way in one of four slots: Save game in the pause menu lists them (circuit,
lap and time of each save); pick one and press Save (over an earlier save a pop-up asks first).
Load game on the title screen lists them too, to load or delete one (deleting asks first). Back
to setup or Quit game on a race that changed since it was last saved offers to save it first, and
so does closing the window. Saves and settings are kept in
`~/.local/share/godot/app_userdata/Tactical Racer/` on Linux and
`%APPDATA%\Godot\app_userdata\Tactical Racer\` on Windows. The game version is shown under the
title screen menu. A save from a version with other rules or circuits cannot be loaded, only deleted
or saved over; its slot says so.

## The board

Circuits are roads of straights and curves of any angle, cut into spaces. Each space has a cost
colour (a painted pad) and room for 1, 2 or 3 cars, shown by its dashed lane lines; the 2- and
3-lane spaces are the overtaking spaces. A full space can be neither entered nor passed, so a move
stops before it; a roll that leaves no move at all loses the turn. A car out of petrol, finished or
off track is moved off the road so it blocks nobody.

## Turns and petrol

The rules follow [`docs/ruleset.md`](docs/ruleset.md): up to 8 drivers with 230 cl of petrol
each, and by default the lap count closest to 250 spaces. There is no practice lap: each driver
gets a random qualifying time near the circuit's benchmark (one second a space), shown on a
starting grid card. The fastest gets starting power 25, the next 24, and so on, and the cars line
up in that order behind the start line, two to a square. Each round the race leader moves first.
When a car catches others up and stays on their square, they roll off when their
turn comes: each driver presses Roll in turn (marking a card or a pit stop first, as for any roll;
ties roll again), the highest goes first, and each car moves the number it rolled, with no other
roll. A car off track goes behind without this. A move pays the most expensive colour entered so far
on every square; passing a car on a red or blue square doubles it, and a move of 6 cl or more is
a skid. A car moves only as far as its petrol pays for and retires when it cannot afford the next
square. From lap 2, on the first turn of each lap, a driver's starting power is added to the
roll automatically; lap 1 has no power, and is a little longer as it starts behind the line. Every third 1 rolled spins the car back by a card from a spin deck (eight
3s, seven 2s, seven 1s, three 0s; it lies on the board beside the bonus cards). After every six a check die is rolled: on a 1 the car goes off
track, misses the turn and moves the six on its next one.

## Finishing

The first car over the finish line has not won yet: the cars still to move in that round have their
turn, and those that cross the line too are placed by how far they got (level, the first there is
ahead). So go as far as you can; the squares after the line cost petrol as usual, and a full space
there stops you as anywhere else, even right after the line, where it keeps you from finishing. From the next
round on cars are placed in the order they cross the line, however far they go. A car that goes off
track in that round moves in the next one, too late to win.

A car that would still have to cross the line twice when the first one finishes is lapped. It races
on, but finishes the next time it crosses the line, behind every car that was not lapped. The race
runs until every car has finished or run out of petrol.

Mirage Mesa is a short circuit, marked "(short)" when you pick it. A race
there is scaled down to match: 135 cl of petrol by default (150 easy, 115 hard), starting power
from 15 down, and three skids instead of five send a car to the pits. The house rules against the tabletop ruleset are in
[`docs/ruleset.md` §16](docs/ruleset.md#16-video-game-house-rules).

## Pit stops

Pit stops: a circuit may have a pit lane beside the road, with entry
spaces, four numbered pit boxes (each with its crew's garage on the pit wall, roofed in the colour
of the car using it, half and half when two share it) and exit spaces, joined to the road at each
end by a slip road that is part of the first or last space. Each driver is given a box (two share one with more than four drivers). After five skids
(three on a short circuit) a car must turn into the pits at the next entry, and any driver may choose to (the Pit stop button).
The lane can have more spaces than the road beside it (two more on Volcano Bay), so a stop costs
that much ground too. In the pit lane spaces are yellow: they cost nothing, and nobody blocks; the car cannot drive past its box, waits
there one turn for new tyres (skids back to 0), then drives out. A car in the pit lane goes after a
car that has reached the space before the entry, and crosses the finish line only once it is out.
During the stop the garage's shutter rolls up and its crew runs out to change the tyres.

## Bonus cards

Bonus cards: every third six a driver rolls (the 3rd, 6th, 9th, ... with no limit) wins the top
card of a shared deck of 29 (eight 10s and seven each of 9, 8 and 7). The card goes to the
driver's hand at the bottom of the screen. Before rolling, click a card to mark it (click again
to unmark); the roll then adds its value to the dice, and the card's squares (after the dice's)
cost only their own colour instead of the usual carry-over rule. A move with a card cannot cross
the finish line at the end of the race: it stops before it, so spend your cards before your last move. Played cards go on the discard pile,
which is shuffled back into the deck when the deck runs out. The deck and discard pile are stacks
of cards on a felt mat in the infield; the dice meter beside the hand counts sixes towards the next card. Bots
play their best card as soon as they have one, unless the roll alone could finish the race.

## Controls

Controls: Space, the Roll button or a click on the die rolls; click a card in the hand to play it with the roll, click a lit square (or press 1-6) to move. Left-drag orbits the camera,
the wheel or +/- zooms, right-drag, WASD or the arrows pan, Q/E turn 45°. In a race the camera
follows the car whose turn it is (or whichever car is acting) until you pan away, and zooms in
close for a pit stop and for a drive with overtaking tricks; R switches between following and the whole circuit. The minimap under the standings shows every car and
the patch of ground on screen; click or drag on it to look there.

## Cheat console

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
| `skids <n> [player]` | sets how many skids (five, or three on a short circuit, sends the car to the pits) |
| `power <n> [player]` | sets a driver's power |
| `pit [player]` | the driver must stop at the next pit entry (worn tyres) |
| `dice <n> [n ...]` | the next rolls come out as these values |
| `skip` | ends the current turn |
| `players`, `piles`, `clear`, `help` | lists drivers, shows the piles, clears, lists commands |

## Settings

Settings, on the title screen and in the pause menu, has the language (the first time, it follows the system language), the display mode (windowed, borderless or exclusive
fullscreen), the window resolution, whether races show the ? help buttons, the music style (synthwave, funk, jazz, rock or chiptune) and
the overall, music and effects volumes, with a button to reset the volumes. Each style has a tune for the menus and a playlist that
plays through races, one song after another; the next race carries on with the next song. The
music is muffled while the game is paused, except in its Settings.
