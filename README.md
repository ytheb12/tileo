# Tileo

A proof-of-concept hex-tile survival game: grow your settlement ring by ring and survive the kingdom's blind, escalating tributes.

## Play

1. Install Godot 4.6 or newer (standard build, not .NET).
2. Open Godot, choose **Import**, and pick `project.godot` in this folder.
3. Press **F5** to run.

## How to play

- Click a tile to select it. The panel on the right shows what you can do there.
- Yellow-outlined tiles can be bought. Dark tiles are locked until you upgrade the town hall (the centre tile).
- Every few days the Reckoning comes: the crown's collectors demand resources. You won't know what they want until they arrive. Pay in full (3 settlers arrive and your oldest curse lifts), or refuse and take the curse on offer, which is sometimes the smarter play. Refuse while holding two curses and the run is over.
- Select a building and press Demolish twice to tear it down; you get half its cost back.
- **Space** pauses, **F** toggles fast-forward (x4), **M** mutes the sound, or use the pause, play and fast buttons on the status ribbon. The ribbon also shows the day on its clock, days left until the Reckoning, and your curses as badges (hover one to see what it does).
- Every number in the game lives in `data/balance.json`. Edit it and press F5 again to try new balance.
- A day lasts a minute. The sun crosses the sky, the light turns golden at dusk and windows and lanterns light up. The dial in the top bar fills as the day goes. At dawn a "Day N" banner shows and every tile pops up what it made that day.
- Bigger buildings unlock with the town hall: Craft guild and Lighthouse at Hall, Cathedral and Mint at Keep, Monument at Citadel. They make more but need more settlers to run.
- Buildings take a few seconds to build (scaffolding goes up and the building rises). They make and use nothing until they're finished.
- Camera: **left-drag** to move around the map (a click without dragging selects a tile), **right-drag** (or middle-drag) to orbit, **wheel** to zoom, **WASD** / arrows to pan, **Q / E** to turn. **G** turns shadows, ambient occlusion and glow off and on, to compare speed on a weaker laptop.

## Web build (play in a browser)

`export_presets.cfg` has a **Web** preset, so a browser build is a few clicks:

1. In Godot, open **Editor > Manage Export Templates** and press **Download and Install** (once per Godot version).
2. **Project > Export**, pick **Web**, press **Export Project** and save as `build/web/index.html` (`build/` is ignored by git).
3. Zip the *contents* of `build/web/` (so `index.html` sits at the top of the zip) and upload it to itch.io as an HTML game.

From the command line: `godot --headless --path . --export-release "Web" build/web/index.html`.

To try it locally, serve the folder (opening `index.html` straight from disk won't work): `cd build/web && python3 -m http.server 8000`, then open http://localhost:8000.

The web build uses Godot's Compatibility renderer (WebGL 2), which lights scenes brighter than the desktop one, so the map turns down its ambient light there (`_web_compat()` in `scripts/view3d/hex_map_3d.gd`). Shadows still work; ambient occlusion is desktop only. The preset also packs `data/balance.json`, which Godot would otherwise leave out.

## 3D look

The map is drawn in low-poly 3D (`scripts/view3d/`). Every tile, prop and building is built from simple shapes in code (`tile_art.gd`), so there are no art files to manage. To see a grown town with every biome and building, open `scenes/showcase_3d.tscn` and press **F6**. To go back to the flat 2D map, set `USE_3D := false` in `scripts/ui/main.gd`.

## Sound

Music and sound effects are synthesised by `tools/make_audio.py` (numpy + ffmpeg, no samples) into `assets/audio/*.ogg`; `scripts/audio/game_audio.gd` plays them. Re-run the script after changing a sound:

```
python3 tools/make_audio.py
```

| Sound | When |
|---|---|
| `music_loop` | always, quietly; dips while the Reckoning screen is up |
| `build` | hammer on metal when you place a building or open a feature |
| `built` | a building finishes |
| `collect` | dawn harvest, as the resource pop-ups float up |
| `buy_tile`, `upgrade`, `demolish` | buying land, upgrading the town hall, knocking something down |
| `select`, `click` | clicking a tile, pressing a button |
| `reckoning`, `paid`, `cursed`, `death` | the Reckoning lands, you pay, you take a curse, the run ends |

## Balance simulator

`tools/sim_run.gd` plays whole runs with a simple bot and reports how long it survived and how many tributes it paid. Use it to check a balance change before playing:

```
godot --headless --path . -s res://tools/sim_run.gd -- runs=60
godot --headless --path . -s res://tools/sim_run.gd -- runs=60 gold=60 b.tile_price.growth=1.2
```

The bot is greedy, not clever, so a careful player should beat its numbers.

## Tests

```
./tests/run.sh            # uses `godot` on your PATH
GODOT=/path/to/godot ./tests/run.sh
```
