# Tribute

A proof-of-concept hex-tile survival game: grow your settlement ring by ring and survive the kingdom's blind, escalating tributes.

## Play

1. Install Godot 4.6 or newer (standard build, not .NET).
2. Open Godot, choose **Import**, and pick `project.godot` in this folder.
3. Press **F5** to run.

## How to play

- Click a tile to select it. The panel on the right shows what you can do there.
- Yellow-outlined tiles can be bought. Dark tiles are locked until you upgrade the town hall (the centre tile).
- Every few days the kingdom demands tribute. You won't know what it wants until it lands. Pay in full, or take a curse. Miss a tribute while holding two curses and the run is over.
- **Space** pauses, **F** toggles fast-forward (x4).
- Every number in the game lives in `data/balance.json`. Edit it and press F5 again to try new balance.

## Tests

```
./tests/run.sh            # uses `godot` on your PATH
GODOT=/path/to/godot ./tests/run.sh
```
