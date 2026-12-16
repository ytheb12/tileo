extends Node3D
## Look-and-feel showcase: a grown town on a fixed map, with every biome,
## building and the mine. Run this scene (F6) to judge the art. Not the game.
##
## Command-line extras after `--`: `orbit` (or `orbit=<rad/s>`) turns the camera,
## `shot=<path.png>` saves a screenshot and quits, `yaw=<deg>`, `dist=<n>`,
## `time=<0..1>` fixes the time of day, `daycycle=<days per second>` runs the clock.

const SEED := 7

var map: HexMap3D
var state: GameState
var day_speed := 0.0   ## days per second when `daycycle=<n>` is given

func _ready() -> void:
	var balance := Balance.load_default()
	state = GameState.new(balance, _pick_seed(balance))
	state.day = 0.5
	state.hall_level = 4
	_grow_town(state)
	map = HexMap3D.new()
	add_child(map)
	map.setup(state)
	map.selected = Vector2i(1, 0)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "orbit":
			map.auto_orbit = 0.25
		elif a.begins_with("orbit="):
			map.auto_orbit = float(a.substr(6))
		elif a.begins_with("yaw="):
			map._yaw_t = deg_to_rad(float(a.substr(4)))
			map._yaw = map._yaw_t
		elif a.begins_with("dist="):
			map._dist_t = float(a.substr(5))
			map._dist = map._dist_t
		elif a.begins_with("pitch="):
			map._pitch = deg_to_rad(float(a.substr(6)))
		elif a.begins_with("time="):
			map.time_of_day_override = float(a.substr(5))
		elif a.begins_with("daycycle="):
			day_speed = float(a.substr(9))
		elif a.begins_with("shot="):
			_shoot(a.substr(5))
	var hint := Label.new()
	hint.text = "Left-drag: pan   Right-drag: orbit   Wheel: zoom   WASD: pan   Q/E: turn   G: effects on/off"
	hint.position = Vector2(12, 8)
	hint.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	add_child(hint)

func _process(delta: float) -> void:
	state.day += delta * day_speed
	map.queue_redraw()

func _shoot(path: String) -> void:
	await get_tree().create_timer(1.5).timeout
	get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit()

## First seed (from SEED up) whose inner three rings hold every biome.
func _pick_seed(balance: Dictionary) -> int:
	for s in range(SEED, SEED + 500):
		var tiles := MapGen.generate(balance, s)
		var seen := {}
		var mines := 0
		for c in tiles:
			if Hex.ring_of(c) <= 3:
				seen[tiles[c].biome] = true
				if tiles[c].feature == "mine":
					mines += 1
		if seen.size() == 5 and mines >= 2:
			return s
	return SEED

## Owns rings 0-2 and part of ring 3, with a building on most tiles.
func _grow_town(state: GameState) -> void:
	var picks := {
		"grass": ["home", "farm", "cathedral", "market", "guild", "shrine", "farm", "home", "monument"],
		"desert": ["mint", "market", "home", "guild"],
		"snow": ["workshop", "cathedral", "mint"],
		"river": ["dock", "lighthouse"],
		"hollow": ["cathedral", "shrine"],
	}
	var used := {}
	var i := 0
	for c in Hex.all_within(3):
		var t: Tile = state.tiles[c]
		var ring := Hex.ring_of(c)
		if ring == 0:
			continue
		if ring == 3 and (i % 3) == 0:
			i += 1
			continue
		i += 1
		t.owned = true
		if t.feature == "mine":
			t.feature_active = (i % 2) == 0
			continue
		var list: Array = picks[t.biome]
		var n: int = used.get(t.biome, 0)
		t.building = list[n % list.size()]
		used[t.biome] = n + 1
