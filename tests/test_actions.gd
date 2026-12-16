extends "res://tests/test_case.gd"

var b: Dictionary
var s: GameState
const R1 := Vector2i(1, 0)        # ring 1
const R2_TOUCH := Vector2i(2, 0)  # ring 2, touches R1
const R2_FAR := Vector2i(-2, 0)   # ring 2, far from R1

func before_each() -> void:
	b = Balance.load_default()
	s = GameState.new(b, 1)
	s.tiles[R1].biome = "grass"
	s.tiles[R1].feature = ""

func test_start() -> void:
	for r in b.start_resources:
		assert_eq(s.resources[r], b.start_resources[r], r)
	var owned := 0
	for c in s.tiles:
		if s.tiles[c].owned:
			owned += 1
	assert_eq(owned, 1)
	assert_eq(s.tile_price(), 10)
	assert_eq(s.hall_level, 1)

func test_buy_rules() -> void:
	assert_true(s.can_buy(R1))
	assert_false(s.can_buy(R2_TOUCH), "ring 2 locked at hall 1")
	assert_true(s.buy(R1))
	assert_eq(s.resources.gold, float(b.start_resources.gold) - 10)
	assert_eq(s.tile_price(), 12)  # 10 * 1.15, rounded up
	assert_false(s.buy(R1), "already owned")

func test_buy_needs_neighbour() -> void:
	s.hall_level = 2
	s.resources.gold = 1000
	assert_false(s.buy(R2_FAR))
	assert_eq(s.resources.gold, 1000)
	assert_true(s.buy(R1))
	assert_true(s.buy(R2_TOUCH))

func test_build_rules() -> void:
	s.resources.gold = 1000
	s.resources.gears = 1000
	s.buy(R1)
	var gold_before: float = s.resources.gold
	assert_true(s.build(R1, "farm"))
	assert_eq(s.resources.gold, gold_before - 6)
	assert_false(s.build(R1, "home"), "tile already has a building")
	var d := Vector2i(0, -1)
	s.tiles[d].biome = "desert"
	s.tiles[d].feature = ""
	s.buy(d)
	assert_false(s.build(d, "farm"), "no farms on desert")
	var rv := Vector2i(-1, 0)
	s.tiles[rv].biome = "river"
	s.tiles[rv].feature = ""
	s.buy(rv)
	assert_false(s.build(rv, "home"))
	assert_true(s.build(rv, "dock"))
	assert_false(s.build(Vector2i(0, 1), "home"), "not owned")
	assert_false(s.build(Vector2i.ZERO, "home"), "town hall tile")

func test_feature() -> void:
	s.tiles[R1].feature = "mine"
	s.resources.gold = 100
	s.buy(R1)
	assert_false(s.build(R1, "farm"), "feature blocks building")
	var g: float = s.resources.gold
	var c: float = s.resources.corn
	assert_true(s.activate_feature(R1))
	assert_eq(s.resources.gold, g - 15)
	assert_eq(s.resources.corn, c - 10)
	assert_true(s.tiles[R1].feature_active)
	assert_false(s.activate_feature(R1), "already active")
	g = s.resources.gold
	assert_true(s.demolish_feature(R1))
	assert_eq(s.resources.gold, g - 10)
	assert_eq(s.tiles[R1].feature, "")
	assert_true(s.build(R1, "farm"))

func test_hall_upgrade() -> void:
	assert_false(s.upgrade_hall(), "can't afford at start")
	assert_eq(s.hall_level, 1)
	s.resources.gold = 1000
	s.resources.gears = 1000
	s.resources.corn = 1000
	s.resources.wishes = 1000
	s.resources.people = 1000
	assert_true(s.upgrade_hall())
	assert_eq(s.hall_level, 2)
	assert_eq(s.resources.gold, 960)
	assert_eq(s.resources.gears, 980)
	assert_eq(s.resources.corn, 1000)
	assert_true(s.upgrade_hall())
	assert_eq(s.resources.people, 990)
	assert_true(s.upgrade_hall())
	assert_eq(s.hall_level, 4)
	assert_false(s.upgrade_hall(), "max level")
	assert_eq(s.hall_level, 4)

func test_hall_level_gates_buildings() -> void:
	s.resources.gold = 1000.0
	s.resources.gears = 1000.0
	s.resources.wishes = 1000.0
	s.buy(R1)
	assert_false(s.can_build(R1, "guild"), "guild needs a Hall")
	s.hall_level = 2
	assert_true(s.can_build(R1, "guild"))
	assert_false(s.can_build(R1, "cathedral"), "cathedral needs a Keep")
	s.hall_level = 3
	assert_true(s.build(R1, "cathedral"))

func test_each_hall_level_pays_more_gold() -> void:
	var last := -1.0
	for lvl in b.hall_levels:
		assert_true(float(lvl.rates.gold) > last, "%s" % lvl.name)
		last = float(lvl.rates.gold)

func test_demolish_building_refunds_half() -> void:
	s.buy(R1)
	assert_true(s.build(R1, "farm"))
	var gold: float = s.resources.gold
	assert_true(s.demolish_building(R1))
	assert_eq(s.tiles[R1].building, "")
	assert_false(s.tiles[R1].under_construction())
	assert_eq(s.resources.gold, gold + 3.0, "half of 6 gold back")
	assert_true(s.build(R1, "home"), "tile is free again")

func test_cannot_demolish_town_hall_or_empty() -> void:
	assert_false(s.demolish_building(Vector2i.ZERO))
	s.buy(R1)
	assert_false(s.demolish_building(R1))
