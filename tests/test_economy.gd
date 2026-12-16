extends "res://tests/test_case.gd"

var b: Dictionary
var s: GameState
const A := Vector2i(1, 0)
const B := Vector2i(2, 0)     # neighbour of A
const C := Vector2i(1, 1)     # neighbour of A and B

func before_each() -> void:
	b = Balance.load_default()
	s = GameState.new(b, 1)
	for c in s.tiles:
		if c != Vector2i.ZERO:
			s.tiles[c].biome = "grass"
			s.tiles[c].feature = ""

func _place(c: Vector2i, building: String, biome := "grass") -> void:
	s.tiles[c].biome = biome
	s.tiles[c].owned = true
	s.tiles[c].building = building

func _rate(r: String) -> float:
	return s.rates().get(r, 0.0)

func test_base_rates() -> void:
	assert_eq(_rate("gold"), 4)
	assert_eq(_rate("corn"), 1)
	assert_eq(_rate("people"), 1)
	for r in ["gears", "wishes"]:
		assert_eq(_rate(r), 0, r)

func test_farm_plain() -> void:
	_place(A, "farm")
	assert_eq(_rate("corn"), 1 + 4)
	assert_eq(_rate("people"), 1 - 1)

func test_farm_river_bonus() -> void:
	_place(A, "farm")
	s.tiles[B].biome = "river"
	assert_eq(_rate("corn"), 1 + 6)

func test_home_next_to_mine() -> void:
	_place(A, "home")
	s.tiles[B].owned = true
	s.tiles[B].feature = "mine"
	s.tiles[B].feature_active = true
	# hall +1, home +3-1 people, mine -2 people
	assert_eq(_rate("people"), 1 + 2 - 2)
	assert_eq(_rate("gears"), 5)

func test_inactive_mine_does_nothing() -> void:
	_place(A, "home")
	s.tiles[B].owned = true
	s.tiles[B].feature = "mine"
	assert_eq(_rate("people"), 1 + 3)
	assert_eq(_rate("gears"), 0)

func test_market_homes() -> void:
	_place(A, "market")
	_place(B, "home")
	_place(C, "home")
	# hall 4 + market 5 + bonus 1
	assert_eq(_rate("gold"), 4 + 5 + 1)

func test_hollow_drain() -> void:
	_place(A, "shrine", "hollow")
	_place(B, "home")
	_place(C, "farm")
	# neighbours of A with buildings: centre (town hall), B, C -> 3
	assert_eq(_rate("wishes"), 6)
	assert_eq(_rate("corn"), 1 - 1 + 4 - 3)

func test_advance_one_day() -> void:
	_place(A, "farm")
	var corn: float = s.resources.corn
	s.advance(60.0)
	assert_eq(s.day, 1.0)
	assert_true(absf(s.resources.corn - (corn + 5)) < 0.001, "corn %s" % s.resources.corn)

func test_clamp_zero() -> void:
	for c in [A, B, C]:
		_place(c, "home")
	s.resources.corn = 0.0
	assert_true(_rate("corn") < 0)
	s.advance(600.0)
	assert_eq(s.resources.corn, 0.0)
	assert_true(s.alive)

func test_tile_output_matches_rates() -> void:
	_place(A, "farm")
	_place(B, "home")
	var total := {}
	for c in s.tiles:
		var o := Economy.tile_output(s, c)
		for r in o:
			total[r] = total.get(r, 0.0) + o[r]
	assert_eq(Economy.tile_output(s, A).get("corn", 0.0), 4.0)
	assert_eq(total.get("people", 0.0), 1.0 + 3.0, "hall 1 + home 3 settlers")
	assert_eq(Economy.tile_output(s, Vector2i.ZERO).get("gold", 0.0), float(b.hall_levels[0].rates.gold))
