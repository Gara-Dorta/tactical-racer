# Complete Rule Reference
---

## 1. Overview

- Players race cars along circuit boards divided into sequential spaces (50–80 spaces per circuit).
- Each space is 50 m long (changed from 75 m; older documents may still reference 75 m).
- Before the race, each player completes one practice lap that sets the starting grid.
- The race is run over a fixed number of laps chosen so the total race length is close to 250 spaces.
- **Win condition:** the first player to cross the finish line after completing the required laps wins. Remaining players are ranked by the order in which they subsequently cross the finish line. Any player who retires (DNF) is ranked last, in retirement order.

### Components

| Component | Details |
|---|---|
| Circuit boards | 7 in use (see §2), each with 4 pit spaces plus pit entry/exit spaces |
| Die | One six-sided die; face value = spaces moved |
| Fuel tracking | Per-player, measured in centilitres (cl) |
| Race-power deck | 29 cards (§10) |
| Spin deck | 25 cards (§11) |

---

## 2. Circuits in use

| Circuit | Spaces | Laps | Length (50 m/space) | Practice benchmark (time / rolls) | Yellow (0 cl) | Red (1 cl) | Blue (2 cl) | Min fuel per lap (cl) |
|---|---|---|---|---|---|---|---|---|
| A | 64 | 4 | 3200 m | 1:04:000 / 16 | 38 | 19 | 7 | 33 |
| B | 67 | 4 | 3350 m | 1:07:000 / 17 | 33 | 28 | 6 | 40 |
| C | 79 | 3 | 3950 m | 1:19:000 / 20 | 34 | 35 | 10 | 55 |
| D | 69 | 4 | 3450 m | 1:09:000 / 18 | 34 | 29 | 6 | 41 |
| E | 65 | 4 | 3250 m | 1:05:000 / 17 | 33 | 26 | 6 | 38 |
| F | 80 | 3 | 4000 m | 1:20:000 / 20 | 34 | 36 | 10 | 56 |
| G | 50 | 5 | 2500 m | 0:50:000 / 13 | 24 | 21 | 5 | 31 |

Notes:
- Yellow + Red + Blue space counts always sum to the circuit's total spaces (verified for all circuits above).
- "Min fuel per lap" = (red × 1 cl) + (blue × 2 cl).
- Source files also kept a legacy "meters × 75" column (e.g. 64 spaces = 4800 m). Current spacing is 50 m per space; the 75 m values are obsolete.

### Full practice benchmark table (45–90 spaces)

Rolls = ⌈spaces ÷ 4⌉ (round **up**). Time = spaces in seconds. Corrections applied to three anomalous source entries (46, 61, 63 — noted with *):

| Spaces | Rolls | Time | | Spaces | Rolls | Time | | Spaces | Rolls | Time |
|---|---|---|---|---|---|---|---|---|---|---|
| 45 | 12 | 0:45:000 | | 61 | 16 | 1:01:000* | | 77 | 20 | 1:17:000 |
| 46 | 12 | 0:46:000* | | 62 | 16 | 1:03:000 | | 78 | 20 | 1:18:000 |
| 47 | 12 | 0:47:000 | | 63 | 16 | 1:03:000* | | 79 | 20 | 1:19:000 |
| 48 | 12 | 0:48:000 | | 64 | 16 | 1:04:000 | | 80 | 20 | 1:20:000 |
| 49 | 13 | 0:49:000 | | 65 | 17 | 1:05:000 | | 81 | 21 | 1:21:000 |
| 50 | 13 | 0:50:000 | | 66 | 17 | 1:06:000 | | 82 | 21 | 1:22:000 |
| 51 | 13 | 0:51:000 | | 67 | 17 | 1:07:000 | | 83 | 21 | 1:23:000 |
| 52 | 13 | 0:52:000 | | 68 | 17 | 1:08:000 | | 84 | 21 | 1:24:000 |
| 53 | 14 | 0:53:000 | | 69 | 18 | 1:09:000 | | 85 | 22 | 1:25:000 |
| 54 | 14 | 0:54:000 | | 70 | 18 | 1:10:000 | | 86 | 22 | 1:26:000 |
| 55 | 14 | 0:55:000 | | 71 | 18 | 1:11:000 | | 87 | 22 | 1:27:000 |
| 56 | 14 | 0:56:000 | | 72 | 18 | 1:12:000 | | 88 | 22 | 1:28:000 |
| 57 | 15 | 0:57:000 | | 73 | 19 | 1:13:000 | | 89 | 23 | 1:29:000 |
| 58 | 15 | 0:58:000 | | 74 | 19 | 1:14:000 | | 90 | 23 | 1:30:000 |
| 59 | 15 | 0:59:000 | | 75 | 19 | 1:15:000 | | | | |
| 60 | 15 | 1:00:000 | | 76 | 19 | 1:16:000 | | | | |

---

## 3. Race length and lap count

- Laps = round(250 ÷ spaces per circuit) to the nearest whole number.
- Equivalently, choose the lap count whose total (laps × spaces) is closest to 250 spaces.
- Valid for circuits of 45–90 spaces, giving 3–6 laps.

---

## 4. Turns, dice and movement

- Each player rolls one six-sided die on their turn and advances a number of spaces equal to the face value.
- Certain die results trigger extra procedures that do **not** replace normal movement:
  - Roll of 6 → going-off-track check (§12) *and* counts toward race power (§10).
  - Roll of 1 → counts toward spins (§11).
- Roll order each round: current race leader first, then in race-position order down to last place (see §8).

---

## 5. Spaces and terrain

Each circuit space is one of the following:

| Space type | Fuel cost | Notes |
|---|---|---|
| Yellow | 0 cl | — |
| Red | 1 cl | — |
| Blue | 2 cl | — |
| Overtaking space | per its colour | Any space with 2 or 3 lanes; overtaking is permitted **only** here (§13). A 1-lane space holds one car and cannot be passed |
| Pit-entry / pit-exit | 0 cl | Provide access from the track to the pit spaces and back (§14) |
| Pit space | 0 cl | 4 per circuit; players stop here to change tyres (§14) |
| Finish line | — | Lap marker; see §6, §7 and §1 (win condition) |

---

## 6. Fuel

- Total fuel allowance per race: **230 cl (2.3 L)**.
- Fuel is consumed per space traversed, based on the colour of the spaces crossed during each roll (or extra move).
- A player moves only as far as their fuel pays for: a roll may be cut short where the next space would cost more fuel than is left.
- **Running out of fuel:** a player who cannot afford the next space **retires (DNF)** and is removed from the race, ranked last among retirees. A player on 0 cl can still move over yellow (0 cl) spaces. There is no refuelling.

### Consumption within a single roll (running maximum)

For any roll or extra move, resolve fuel as follows:

1. The first space entered sets the current consumption rate.
2. Keep that rate for subsequent spaces as long as their rate is equal or lower.
3. When a space with a **higher** rate is entered, the rate rises to that value and applies to that space and all following spaces, until an even higher rate is encountered (repeat).
4. In short: **the fuel cost per space during a roll equals the running maximum of the space costs crossed in that roll.**

Special cases:
- **Race-power extra moves (§10):** each space consumes only its own minimum printed cost — the running-maximum rule is not applied.
- **Pit spaces and all pit-entry/exit spaces:** always 0 cl.
- **Overtaking on a red or blue overtaking-permitted space (§13):** the entire roll's fuel consumption is doubled.

---

## 7. Practice / qualifying

Practice determines the starting grid. Fuel consumption is ignored; every roll moves its full value.

### 7.1 Assigning starting power

- Each player receives a **starting power** before the race; it never changes during the game.
- Values run 25, 24, 23, 22, … down to 1 (one per player).
- Assignment: all players roll the die. Highest roll takes 25, next highest 24, and so on. Only ties are rerolled.
- In practice, a player's starting power is also their starting space number (power 25 starts on space 25, 24 on space 24, etc.).

### 7.2 Procedure

1. Players start on the circuit space matching their starting power.
2. The player starting furthest back rolls first; then proceed in order.
3. Count every roll until the player crosses the finish line.
4. After crossing the line, the player makes **one additional roll**. This roll moves the car but is not counted.
5. Convert the result to a time (see 7.3).
6. Grid order: fastest practice time starts first.

### 7.3 Qualifying time formula

**Time = benchmark time − 4 s per roll under benchmark (or + 4 s per roll over benchmark) + thousandths from final position − 1 s per complete .900–.000 cycle passed.**

In detail:

1. Take the practice-roll benchmark for the circuit (⌈spaces ÷ 4⌉; see table in §2). Each counted roll is worth **4 seconds** relative to the benchmark, because each space equals one second and one benchmark roll covers four spaces on average.
   - Player beats the benchmark by N rolls → subtract 4·N seconds from the benchmark time.
   - Player needs N rolls more than the benchmark → add 4·N seconds.
2. **Thousandths:** map the space reached by the extra (uncounted) roll past the finish line: 1st space past the line → .900, 2nd → .800, 3rd → .700, … 10th → .000; after .000 the sequence restarts at .900, .800, …
3. **Full-cycle subtraction:** every time the player's final position passes a .000 space, subtract one additional second from the total time (one second per complete .900→.000 cycle).
4. Fastest resulting time takes pole position.

*Worked example (64-space circuit, benchmark 16 rolls / 1:04:000):* a player crosses the line on their 15th counted roll and the extra roll lands 4 spaces past the line. Time = 1:04:000 − 4 s + .600 = **0:59:600**.

---

## 8. Turn order

- **During the race:** at the start of each round of turns, order players by current race position (distance covered). The race leader moves first, then second place, and so on to last place.
- **Two standing exceptions favour the trailing player** (they override the order above):
  1. **Off-track recovery (§12):** a player who caught up while another was off track moves first.
  2. **Pit access (§14):** a trailing player who reaches the space adjacent to pit entry while another player is in the pit-access area is considered to have overtaken and rolls first.
- **During practice:** the player starting furthest back goes first, then in starting-space order (§7.2).

---

## 9. Race start

- The grid is set by practice times (§7).
- Each player begins the race with 230 cl of fuel.
- **Starting spaces:** each player starts lap 1 on the space matching their starting power (power 25 on the 25th space past the finish line, 24 on the 24th, and so on).
- **Power boost:** from lap 2 on, on the first turn of each lap, a player may add their full starting power to the die roll. The whole move pays the normal (running-maximum) fuel cost. If it is not used on that turn, it is lost for that lap.

---

## 10. Race power (rolls of 6)

- Record every roll of 6 made during the race.
- Every **three** recorded 6s earn the player one draw from the shuffled **race-power deck**, placed on the circuit board before the race.
- A race-power card is an additional move of a fixed number of spaces (its card value), usable whenever the player wants.
- To use one: announce it **before** the regular roll; apply the extra move immediately after that regular roll.
- During the extra move, each space consumes only its minimum printed fuel cost (running-maximum rule not applied — see §6).
- Deck composition: eight cards worth 10, seven worth 9, seven worth 8, seven worth 7 (29 cards total).

---

## 11. Spins (rolls of 1)

- Record every roll of 1 made during the race.
- Every **three** recorded 1s (the 3rd, 6th, 9th, …), the player must spin:
  1. Move forward one space (for the roll of 1 that completed the trio), then
  2. Immediately move backward by the number shown on a card drawn from the shuffled **spin deck**.
- The backward move consumes no fuel.
- If another player occupies (blocks) a non-overtaking space during the backward move, stop on the space immediately before the blocked space.
- Deck composition: eight cards worth 3, seven worth 2, seven worth 1, three worth 0 (25 cards total).

---

## 12. Going off track

- Whenever a player rolls a 6, they immediately make one **extra check roll** that does not count for forward movement.
- If the check roll is a 1, the player goes off track:
  - The player cannot advance this turn.
  - The car is moved to the side of the current space.
  - Other players behind may catch up to or pass them, even on spaces where overtaking is normally forbidden.
- On the player's next turn, they advance normally using the earlier roll of 6.
- If a player from behind catches up at that moment, that player has priority to move first (exception 1 of §8).

---

## 13. Overtaking and blocking

- Overtaking is permitted **only** on overtaking spaces: spaces with 2 or 3 lanes, each lane holding one car.
- If a player overtakes another on an overtaking-permitted **red or blue** space, the fuel consumption for that roll is doubled.
- Non-overtaking spaces have 1 lane and hold one car. On them, players block: a following player cannot pass and (during spins) must stop before the blocked space.
- Cars that are off track (§12) do not block and may be passed anywhere. Passing an off-track car is not an overtake: it never doubles the fuel consumption.
- **Pit spaces and pit-entry/exit spaces are exempt from blocking:** with more than four players, two players may share a pit space without conflict; each simply serves their one-turn stop there.

---

## 14. Tyres, skidding and pit stops

- Before the race, each player selects **one of the four pit spaces** on the circuit. With more than four players, two players may share a pit space (no conflict — see §13).
- Every roll that consumes **6 cl or more** counts as one **skid** (excessive tyre wear).
- After **five skids**, the player must enter the pits upon reaching the next pit-entry space.
- A player may also choose to enter the pits at any pit-entry space, with fewer than five skids.
- A pit stop (tyre change) resets the player's skid count to zero.
- Pit procedure:
  1. Advance through pit-entry and pit-exit spaces **one roll at a time** until reaching the assigned pit space.
  2. Remain in the pit space for **one full turn without playing** (tyre change).
  3. Rejoin the race through the pit-entry/exit spaces.
- Fuel consumption is always 0 cl in pit spaces and in all pit-entry/exit spaces. Pit stops change tyres only; there is **no refuelling** (— see §6).
- A player in the pits is considered to have crossed the finish line after passing the last pit-entry/exit space.
- **Priority rule (exception 2 of §8):** if a trailing player reaches the space adjacent to pit entry to continue toward the finish while another player is in the pit-access area, the trailing player is considered to have overtaken and rolls first.

---

## 15. Card deck summary

| Deck | Cards | Values |
|---|---|---|
| Race power | 8 + 7 + 7 + 7 = 29 | 10×8, 9×7, 8×7, 7×7 |
| Spin | 8 + 7 + 7 + 3 = 25 | 3×8, 2×7, 1×7, 0×3 |

Both decks are shuffled and placed on the circuit board before the race.

---

## 16. Video game house rules

The video game follows this reference with these changes:

- **No practice lap.** Each car's qualifying time is drawn at random (within 8 seconds either
  side of one second per space). The fastest time gets power 25, the next 24, and so on.
- **Starting grid.** The cars start behind the start line, two per space, the fastest in front
  (instead of on the space matching their power, §7 and §9). Lap 1 has no power boost and is
  longer by those few spaces.
- **Catching up.** When a car catches another and stays on its space, all the cars level there
  roll the die when their turn comes (ties roll again) and the highest goes first. That roll is the
  one each car moves, not an extra one; only the roll it moves counts as a 6 or a 1. A car off track or
  in the pits goes behind without a roll (§8), and a car that spins back level goes behind too.
- **Race-power cards** must be spent before the last move: a move with a card cannot cross the
  finish line at the end of the race, so it stops on the space before it at most.
- **Finishing round.** When the first car finishes, the cars still to move in that round have their
  turn, and the cars that finish in it are placed by distance, so the furthest one wins (level, the
  first there). In later rounds cars are placed in the order they cross the line (§1). The spaces
  after the line cost fuel as usual, and full ones block as usual, so traffic right
  after the line can keep a car from finishing. A car that goes off track in that round moves in the next one.
- **Lapped cars.** A car that would still have to cross the finish line twice when the first car
  finishes ends its race the next time it crosses it, ranked behind every car that was not lapped
  (more laps done first, then as above) and ahead of those that retired.
- **Up to 8 players.**
- **Power** is added to the roll automatically on the first turn of each lap from lap 2 (no
  choice); the extra spaces pay the normal fuel cost.
- **Circuits.** The game ships two full-length circuits (Volcano Bay, the default: 80 spaces, 3
  laps, based on circuit F; Glacier Gap: 69 spaces, 4 laps, based on circuit D) and two short
  ones (Cliffside Circuit: 41 spaces; Mirage Mesa: 50; 3 laps each), all four with a pit lane.
  Glacier Gap and Cliffside Circuit are hidden for now: the menus do not offer them.
  Volcano Bay and Mirage Mesa follow the layouts of two of the hand-drawn boards. Glacier Gap has
  three red spaces fewer than circuit D (yellow instead), so that 230 cl still lasts with the
  longer first lap.
- **Short circuits** are scaled down to their length: petrol 150, 135 (default) or 115 cl
  instead of 260, 230 or 200; the fastest qualifier gets power 15 instead of 25; and 3 skids
  instead of 5 owe a pit stop. Driving flat out uses about as much more than the default petrol
  as on a full-length circuit.
