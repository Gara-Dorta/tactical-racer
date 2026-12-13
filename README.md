# Tactical Racer

A turn-based, board-game style F1 racer in 3D (Godot 4.7). Rules so far: see `Instructions.md`.

## Run

```sh
flatpak run org.godotengine.Godot --path .            # play
flatpak run org.godotengine.Godot --path . --editor   # open the editor
```

Controls: Space rolls, click a lit square (or press 1-6) to move. Left-drag orbits the camera,
the wheel zooms, right-drag or WASD pans, Q/E turn 45°, R snaps back to the isometric view.

## Tests

```sh
flatpak run org.godotengine.Godot --headless --path . --import   # once, after adding scripts
flatpak run org.godotengine.Godot --headless --path . --script res://tests/run_tests.gd
flatpak run org.godotengine.Godot --headless --path . --script res://tests/smoke_test.gd
```

## Layout

- `scripts/core/`: rules with no visuals. `Track` (circuit loaded from JSON), `FuelRules`,
  `GameState` (turns, dice, moves, laps; every change is an action Dictionary).
- `scripts/players/`: `PlayerController` seats. Only `LocalHumanController` exists; bots and
  online peers subclass it and submit the same actions.
- `scripts/view/`: the island board, scenery props, cars and the camera rig.
- `scripts/ui/hud.gd`: setup, turn, fuel, dice, camera buttons, finish screen.
- `scripts/main.gd`: wires it together and plays state changes back as animations in order.
- `maps/*.json`: circuits (squares with grid position and colour, plus props), the format a map
  builder will write.
