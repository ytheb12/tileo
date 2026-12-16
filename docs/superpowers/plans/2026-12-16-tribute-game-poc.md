# Tribute Game Proof of Concept Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A playable endless run on a hex map: buy land, place buildings, survive blind escalating tributes with stacking curses, until death.

**Architecture:** All game rules live in plain GDScript classes (`RefCounted`, no nodes) under `scripts/core/`, driven by one data file `data/balance.json`. Screens under `scripts/ui/` only read `GameState` and call its action methods. Rules are tested headless with a tiny in-repo test runner, so no plugin is needed.

**Tech Stack:** Godot 4.6 or newer (stable), GDScript, 2D only. No add-ons.

**Spec:** [Tribute game design (proof of concept)](https://claude.ai/artifact/1iWQaETvHBsC3qHhX9wmz4), approved 2026-12-16. Read it beside this plan.

## Global Constraints

- 2D only; flat coloured hexes and simple shapes or letters as icons. No art pipeline, no Blender.
- Every number in the spec lives in `data/balance.json`; no gameplay number is hard-coded in a script.
- One day = 60 real seconds. Rates are per day and applied continuously (per frame, scaled by delta).
- Map: hex radius 4 around the town hall (rings of 6, 12, 18, 24; 61 tiles). Fresh random map per run from a seed.
- Resources: `people`, `corn`, `gears`, `wishes`, `gold`. Start: 30 gold, 20 corn, 10 people, 0 gears, 0 wishes. Only the centre tile owned, town hall level 1.
- Tile price: `ceil(10 * 1.25 ^ tiles_bought)` gold, where `tiles_bought` excludes the centre.
- A tile can be bought only if its ring <= town hall level, it touches an owned tile, and it is not owned.
- Tribute: first lands at day 10; each later interval is 1 day shorter, floor 5 days. Demand hidden until it lands. No partial payment: short on anything = nothing taken, gain a curse. Paying in full lifts the oldest curse and gives +3 people. Holding 2 curses and missing = death.
- Wishes peek (25 wishes reveals next demand) exists but is OFF by default (`peek_enabled: false`).
- Code lives in a new private GitHub repo in the designer's account (`Yazish1`), created at execution start.
- Tests run with: `godot --headless --path . -s tests/run_tests.gd` and exit non-zero on any failure.

## Review Focus

1. **A resource rate goes negative and the stockpile hits zero** (corn with many homes). Expect the stockpile to clamp at 0, never go negative, and the game to keep running. Test in Task 5.
2. **An unlucky map with no buildable land in ring 1** (all desert/snow/river). Expect ring 1 to always contain at least 2 grassland tiles. Test in Task 3.
3. **Tribute lands during a long frame or at fast-forward** (delta spans the tribute moment). Expect time to stop exactly at the tribute day and the tribute to resolve once, not be skipped or doubled. Test in Task 6.
4. **Clicking actions the player can't afford or isn't allowed** (build on River, upgrade past level 4, buy a tile two rings out). Expect the action to return false and change nothing. Tests in Tasks 4 and 5.
5. **Barren curse picks a biome the player owns none of**, making it toothless. Expect Barren to pick among biomes of owned tiles with a building or active feature, falling back to any biome. Test in Task 6.

---

## File Structure

```
project.godot
data/balance.json                 every number from the spec
scripts/core/hex.gd               axial hex math (class_name Hex)
scripts/core/tile.gd              one tile's data (class_name Tile)
scripts/core/balance.gd           loads balance.json (class_name Balance)
scripts/core/map_gen.gd           seeded map generation (class_name MapGen)
scripts/core/economy.gd           per-day rates incl. neighbours + curses (class_name Economy)
scripts/core/tribute.gd           schedule + demand generation (class_name Tribute)
scripts/core/game_state.gd        the run: resources, tiles, actions, clock (class_name GameState)
scripts/ui/main.gd + scenes/main.tscn        wires everything, owns GameState, input
scripts/ui/hex_map_view.gd        draws map, click -> tile coord
scripts/ui/top_bar.gd             resources, rates, day, countdown, curses
scripts/ui/tile_panel.gd          selected tile info + action buttons
scripts/ui/tribute_popup.gd       demand + result panel
scripts/ui/game_over.gd           days survived, best, seed, restart
tests/test_case.gd                assert helpers (class_name TestCase)
tests/run_tests.gd                finds tests/test_*.gd, runs test_* methods, exits 0/1
tests/test_hex.gd, test_balance.gd, test_map_gen.gd, test_actions.gd, test_economy.gd, test_tribute.gd, test_smoke.gd
README.md                         how to open and run, how to run tests
```

---

### Task 1: Project, test runner and hex math

**Files:**
- Create: `project.godot`, `.gitignore` (Godot template: `.godot/`), `README.md`, `tests/test_case.gd`, `tests/run_tests.gd`, `scripts/core/hex.gd`
- Test: `tests/test_hex.gd`

**Interfaces:**
- Produces: `TestCase` with `assert_eq(a, b, msg := "")`, `assert_true(c, msg := "")`, `assert_false(c, msg := "")`; failures recorded, not thrown.
- Produces: `Hex` static funcs on `Vector2i` axial coords (q, r):
  - `Hex.distance(a: Vector2i, b: Vector2i) -> int`
  - `Hex.ring_of(h: Vector2i) -> int` (distance from (0,0))
  - `Hex.neighbors(h: Vector2i) -> Array[Vector2i]` (6, fixed order: E, NE, NW, W, SW, SE)
  - `Hex.all_within(radius: int) -> Array[Vector2i]`
  - `Hex.to_pixel(h: Vector2i, size: float) -> Vector2` (pointy-top)
  - `Hex.from_pixel(p: Vector2, size: float) -> Vector2i` (cube rounding)

- [ ] **Step 1: Set up machine.** Create the private repo (`gh api user/repos -f name=tribute-game -F private=true`), attach it, clone. Download the Godot 4.6+ Linux headless binary into `~/bin` (not the repo) and confirm `godot --version`.
- [ ] **Step 2: Write `tests/test_hex.gd`:**
  - `test_ring_counts`: `Hex.all_within(4).size() == 61`; count of `ring_of == n` is 6, 12, 18, 24 for n = 1..4.
  - `test_neighbors_distance`: every neighbour of (2,-1) has `distance == 1`; there are 6, all distinct.
  - `test_pixel_round_trip`: for every h in `all_within(4)`, `from_pixel(to_pixel(h, 32.0), 32.0) == h`.
- [ ] **Step 3: Write `run_tests.gd`** (`extends SceneTree`): in `_init`, list `res://tests/test_*.gd`, instantiate each, call every method starting `test_`, print `PASS file::name` / `FAIL file::name: msg`, print totals, `quit(1)` if any failure else `quit(0)`.
- [ ] **Step 4: Run** `godot --headless --path . -s tests/run_tests.gd`. Expected: FAIL (Hex not defined).
- [ ] **Step 5: Implement `scripts/core/hex.gd`.**
- [ ] **Step 6: Run tests.** Expected: 3 passed, exit 0.
- [ ] **Step 7: README** with "open `project.godot` in Godot 4.6+, press F5" and the test command. Commit: `set up Godot project, test runner and hex math`.

### Task 2: Balance data

**Files:**
- Create: `data/balance.json`, `scripts/core/balance.gd`
- Test: `tests/test_balance.gd`

**Interfaces:**
- Produces: `Balance.load_default() -> Dictionary` (reads `res://data/balance.json`). Keys (all used by later tasks):
  - `day_seconds`: 60, `map_radius`: 4
  - `start_resources`: {gold 30, corn 20, people 10, gears 0, wishes 0}
  - `tile_price`: {base 10, growth 1.25}
  - `hall_levels`: array of 4 `{name, cost: {res: n}, rates: {res: n}}`: Hut (cost {}), Hall {gold 40, gears 20}, Keep {gold 120, gears 60, wishes 20, corn 40, people 10}, Citadel {gold 300, gears 150, wishes 60, corn 100, people 25}. Hall base rates (Claude's call, tunable): L1 {gold 1, corn 1}, L2 {gold 2, corn 2, people 1}, L3 {gold 3, corn 3, people 1, gears 1}, L4 {gold 5, corn 4, people 2, gears 2}.
  - `biomes`: {grass, desert, snow, river, hollow} -> `{allowed: [building ids]}` per the spec's biome table (river: [`dock`], hollow: [`shrine`]).
  - `buildings`: {home, farm, workshop, market, shrine, dock} -> `{cost, produces, upkeep}` per the spec's building table; dock = cost {gold 20, gears 8}, produces {gold 4, wishes 1}, upkeep {people 1, corn 1}.
  - `hollow_shrine`: {wishes 6, neighbour_corn_drain 1}
  - `features`: {mine: {activate_cost {gold 15, corn 10}, produces {gears 5}, upkeep {people 2}, demolish_cost {gold 10}}}
  - `neighbour`: {farm_river_bonus 0.5, home_mine_penalty 1, market_homes_needed 2, market_homes_bonus 1}
  - `map_gen`: per-ring biome weights (ring 1: grass 6, desert 2, river 1; outer rings add snow and more desert; hollow weight 0 in rings 1-2, 0.5 in rings 3-4), `mine_chance` per ring [0, 0.05, 0.1, 0.15, 0.2], `min_grass_ring1` 2
  - `tribute`: {first_day 10, interval_step 1, min_interval 5, picks_min 2, picks_max 3, base {gold 20, corn 20, gears 10, wishes 5, people 5}, growth_per_tribute 0.5, settlers 3, max_curses 2, peek_enabled false, peek_cost 25}
  - `curses`: [sloth, blight, rust, famine, barren] with factor 0.5 (famine 2.0)
- [ ] **Step 1: Write tests:** `test_loads`: dict not empty; `test_spec_values`: `start_resources.gold == 30`, `tile_price.growth == 1.25`, `hall_levels.size() == 4`, `hall_levels[3].cost.people == 25`, `tribute.first_day == 10`, `tribute.min_interval == 5`, `tribute.peek_enabled == false`, `buildings.dock.produces.gold == 4`; `test_every_allowed_building_exists`: each id in every `biomes[*].allowed` is a key of `buildings`.
- [ ] **Step 2: Run, expect FAIL. Step 3: Implement. Step 4: Run, expect PASS. Step 5: Commit** `add balance data`.

### Task 3: Map generation

**Files:**
- Create: `scripts/core/tile.gd`, `scripts/core/map_gen.gd`
- Test: `tests/test_map_gen.gd`

**Interfaces:**
- Produces: `Tile` (RefCounted) fields: `coord: Vector2i`, `biome: String`, `feature: String` ("" or "mine"), `feature_active: bool`, `building: String` ("" or building id), `owned: bool`.
- Produces: `MapGen.generate(balance: Dictionary, seed: int) -> Dictionary` (Vector2i -> Tile). Centre is grass, owned, building `"town_hall"`. Mines only on grass/desert/snow. Uses its own `RandomNumberGenerator` seeded with `seed`.
- [ ] **Step 1: Tests:** `test_size` (61), `test_centre` (grass, owned, town_hall), `test_deterministic` (same seed -> same biome+feature per coord; two different seeds differ somewhere), `test_hollow_outer_only` (over seeds 1..50, no hollow with ring < 3), `test_ring1_grass` (Review Focus 2: over seeds 1..200, ring 1 has >= 2 grass), `test_no_mine_on_river_or_hollow`.
- [ ] **Step 2: FAIL. Step 3: Implement** weighted pick per ring from `map_gen`; then if ring 1 has fewer than `min_grass_ring1` grass, convert random non-grass ring-1 tiles to grass until it does. **Step 4: PASS. Step 5: Commit** `add seeded map generation`.

### Task 4: GameState and player actions

**Files:**
- Create: `scripts/core/game_state.gd`
- Test: `tests/test_actions.gd`

**Interfaces:**
- Consumes: `Balance`, `MapGen.generate`, `Hex`.
- Produces: `GameState.new(balance: Dictionary, seed: int)`; fields `resources: Dictionary` (String -> float), `tiles: Dictionary`, `hall_level: int` (1..4), `tiles_bought: int`, `day: float`, `curses: Array[Dictionary]`, `alive: bool`, `seed: int`. Methods (each returns false and changes nothing when not allowed):
  - `tile_price() -> int`
  - `can_buy(c: Vector2i) -> bool`, `buy(c: Vector2i) -> bool`
  - `can_build(c: Vector2i, id: String) -> bool`, `build(c: Vector2i, id: String) -> bool` (owned, empty, no un-demolished feature, biome allows, affordable)
  - `activate_feature(c: Vector2i) -> bool`, `demolish_feature(c: Vector2i) -> bool`
  - `can_upgrade_hall() -> bool`, `upgrade_hall() -> bool`
  - `can_afford(cost: Dictionary) -> bool`
- [ ] **Step 1: Tests** (use a fixed seed and set `tiles[c].biome` directly where a test needs a biome):
  - `test_start`: resources equal `start_resources`; only centre owned; `tile_price() == 10`.
  - `test_buy_rules`: a ring-1 tile buyable; a ring-2 tile not (hall 1); after buy, gold == 20, `tile_price() == 13`.
  - `test_buy_needs_neighbour`: with hall at 2, a ring-2 tile touching no owned tile -> `buy` false, gold unchanged.
  - `test_build_rules` (Review Focus 4): farm on owned grass true and gold -6; farm on desert false; anything but dock on river false; build on unowned false; second building on same tile false.
  - `test_feature`: activate mine costs 15 gold + 10 corn; demolish costs 10 gold and then a building is allowed there.
  - `test_hall_upgrade`: not affordable at start -> false; after setting resources, level 2 costs 40 gold + 20 gears; at level 4 `upgrade_hall()` false (Review Focus 4).
- [ ] **Step 2: FAIL. Step 3: Implement. Step 4: PASS. Step 5: Commit** `add game state and player actions`.

### Task 5: Economy and time

**Files:**
- Create: `scripts/core/economy.gd`
- Modify: `scripts/core/game_state.gd` (add `rates()` and `advance()`)
- Test: `tests/test_economy.gd`

**Interfaces:**
- Produces: `Economy.rates(state: GameState) -> Dictionary` (resource -> net per day). Sum of hall rates for `hall_level`, each owned building's produces minus upkeep, each active feature, plus neighbour effects; curses applied (production multipliers on positive outputs only; famine multiplies home corn upkeep).
- Produces: `GameState.rates() -> Dictionary` (calls Economy) and `GameState.advance(seconds: float) -> void`: adds `rate * seconds / day_seconds` per resource, clamps each at 0, advances `day` by `seconds / day_seconds`. (Task 6 adds the tribute stop.)
- [ ] **Step 1: Tests:**
  - `test_base_rates`: fresh state rates == hall L1 {gold 1, corn 1}, others 0.
  - `test_farm_river_bonus`: farm on grass next to a river tile: corn +6 instead of +4 (plus hall).
  - `test_home_next_to_mine`: home next to an active mine gives +1 people, not +2.
  - `test_market_homes`: market with 2 neighbouring homes gives +4 gold.
  - `test_hollow_drain`: shrine on hollow gives +6 wishes and -1 corn per neighbouring tile with a building or active feature.
  - `test_advance_one_day`: `advance(60)` adds exactly one day of rates; `day == 1.0`.
  - `test_clamp_zero` (Review Focus 1): corn 0 with negative corn rate, `advance(600)` -> corn == 0, game still alive.
- [ ] **Step 2: FAIL. Step 3: Implement. Step 4: PASS. Step 5: Commit** `add economy rates and time`.

### Task 6: Tribute and curses

**Files:**
- Create: `scripts/core/tribute.gd`
- Modify: `scripts/core/game_state.gd`, `scripts/core/economy.gd` (curse multipliers)
- Test: `tests/test_tribute.gd`

**Interfaces:**
- Produces: `Tribute.interval_after(n: int, t: Dictionary) -> float` (n = tributes already landed; 10, 9, 8, 7, 6, 5, 5 …), `Tribute.make_demand(n: int, t: Dictionary, rng: RandomNumberGenerator) -> Dictionary` (2–3 distinct resources, amount `ceil(base * (1 + growth * (n-1)))`).
- Produces on `GameState`: `next_tribute_day: float`, `tribute_number: int`, `pending_demand: Dictionary` (generated when scheduled, never shown), `pending_result: Dictionary` (set when tribute lands: `{demand, outcome: "paid"|"cursed"|"dead", curse: Dictionary}`; UI clears it via `acknowledge_tribute()`), `peek() -> Dictionary` (empty unless `peek_enabled` and 25 wishes paid), `days_until_tribute() -> int`.
- `advance()` now stops exactly at `next_tribute_day` if the step crosses it, resolves once, sets `pending_result`, and does nothing further while `pending_result` is set or `alive` is false.
- Curse dict: `{id: String, biome: String}` (biome only for barren).
- [ ] **Step 1: Tests:**
  - `test_schedule`: first tribute day 10; days of first 7 tributes are 10, 19, 27, 34, 40, 45, 50.
  - `test_demand_shape`: 2–3 distinct valid resources; tribute 3 amounts == `ceil(base * 2.0)`.
  - `test_pay_in_full`: with enough resources, outcome "paid", demand subtracted, +3 people, oldest curse removed.
  - `test_short_takes_nothing`: short on one resource -> outcome "cursed", resources unchanged, curses.size() == 1.
  - `test_death`: with 2 curses, a missed tribute -> outcome "dead", `alive == false`.
  - `test_cross_tribute_in_one_step` (Review Focus 3): from day 9.5, `advance(600)` -> `day == 10.0`, one result; another `advance` without acknowledge changes nothing.
  - `test_sloth_halves_production`: with sloth, farm gives +2 corn, upkeep unchanged.
  - `test_barren_targets_owned` (Review Focus 5): owning only grass buildings, barren picks "grass".
  - `test_peek_off_by_default`: `peek()` returns {} and wishes unchanged.
- [ ] **Step 2: FAIL. Step 3: Implement. Step 4: PASS. Step 5: Commit** `add tribute and curses`.

### Task 7: Main screen: map, top bar, tile panel

**Files:**
- Create: `scenes/main.tscn`, `scripts/ui/main.gd`, `scripts/ui/hex_map_view.gd`, `scripts/ui/top_bar.gd`, `scripts/ui/tile_panel.gd`
- Modify: `project.godot` (main scene, window 1280x720)
- Test: `tests/test_smoke.gd`

**Interfaces:**
- Consumes: everything on `GameState`.
- `main.gd` owns `state: GameState`, calls `state.advance(delta * speed)` in `_process`; `speed` 0 (paused, Space toggles), 1, or 4 (F toggles). Emits nothing; children get `state` via `setup(state)` and redraw each frame.
- `hex_map_view.gd` (Node2D): `signal tile_clicked(c: Vector2i)`; fill = biome colour, owned outline bright, buyable outline dashed or yellow, locked ring dark; building/feature as a letter (H F W M S D, mine "⛏" or "X").
- `top_bar.gd`: each resource as `Name value (+rate)`, rate red when negative; `Day N`, `Tribute in N days`, curse names.
- `tile_panel.gd`: biome, ring, buy button with price, one button per allowed building with cost (disabled if `can_build` false), activate/demolish for features, hall upgrade on the centre.
- [ ] **Step 1: Test** `test_main_scene_runs`: instantiate `scenes/main.tscn`, call its `_process(0.5)` 120 times, assert `state.alive` and `state.day > 0`.
- [ ] **Step 2: FAIL. Step 3: Implement. Step 4: PASS.** Also launch windowed locally if a display exists; otherwise note that the designer does the first visual check.
- [ ] **Step 5: Commit** `add main screen`.

### Task 8: Tribute popup, game over and best score

**Files:**
- Create: `scripts/ui/tribute_popup.gd`, `scripts/ui/game_over.gd`
- Modify: `scripts/ui/main.gd`, `scenes/main.tscn`, `README.md` (controls)
- Test: extend `tests/test_smoke.gd`

**Interfaces:**
- When `state.pending_result` is non-empty, main pauses and shows the popup: demand list, outcome text, curse name; "Continue" calls `state.acknowledge_tribute()`.
- On `alive == false`: game-over panel with days survived (floor of `day`), best score, seed, "New run" (new random seed). Best stored at `user://best.json` as `{"best_days": int}`.
- [ ] **Step 1: Tests:** `test_game_over_saves_best`: force death via the tribute path, check `user://best.json` best_days == floor(day); `test_new_run_resets`: after new run, `state.day == 0`, `alive`.
- [ ] **Step 2: FAIL. Step 3: Implement. Step 4: run the full suite, expect all PASS.**
- [ ] **Step 5: Commit** `add tribute popup and game over`; push; open a PR to `main` for the designer to review and play.
