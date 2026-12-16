extends "res://tests/test_case.gd"
## Buildings and mine openings take a short time before they work.

var b: Dictionary
var s: GameState
const A := Vector2i(1, 0)

func before_each() -> void:
	b = Balance.load_default()
	s = GameState.new(b, 1)
	s.tiles[A].biome = "grass"
	s.tiles[A].feature = ""
	s.resources.gold = 100.0
	s.resources.corn = 100.0
	s.buy(A)

func _rate(r: String) -> float:
	return s.rates().get(r, 0.0)

func test_new_building_waits() -> void:
	var base_corn := _rate("corn")
	assert_true(s.build(A, "farm"))
	assert_true(s.tiles[A].under_construction())
	assert_eq(s.tiles[A].build_progress(), 0.0)
	assert_eq(_rate("corn"), base_corn, "no corn while building")
	assert_eq(_rate("people"), float(b.hall_levels[0].rates.people), "no staff while building")

func test_building_finishes_and_produces() -> void:
	s.build(A, "farm")
	var days: float = b.buildings.farm.build_days
	var corn: float = s.resources.corn
	s.advance(60.0)  # one day: farm finishes part way through
	assert_false(s.tiles[A].under_construction())
	assert_eq(s.tiles[A].build_progress(), 1.0)
	# hall corn all day, farm corn only after it finished
	var want := corn + 1.0 + 4.0 * (1.0 - days)
	assert_true(absf(s.resources.corn - want) < 0.001, "corn %s want %s" % [s.resources.corn, want])

func test_progress_half_way() -> void:
	s.build(A, "home")
	var days: float = b.buildings.home.build_days
	s.advance(60.0 * days / 2.0)
	assert_true(absf(s.tiles[A].build_progress() - 0.5) < 0.001)

func test_mine_opening_takes_time() -> void:
	s.tiles[A].feature = "mine"
	assert_true(s.activate_feature(A))
	assert_true(s.tiles[A].under_construction())
	assert_eq(_rate("gears"), 0.0)
	s.advance(60.0)
	assert_true(_rate("gears") > 0.0)

func test_demolish_clears_construction() -> void:
	s.tiles[A].feature = "mine"
	s.activate_feature(A)
	assert_true(s.demolish_feature(A))
	assert_false(s.tiles[A].under_construction())
