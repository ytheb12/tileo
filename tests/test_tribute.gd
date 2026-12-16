extends "res://tests/test_case.gd"

var b: Dictionary
var s: GameState
const A := Vector2i(1, 0)

func before_each() -> void:
	b = Balance.load_default()
	s = GameState.new(b, 1)
	for c in s.tiles:
		if c != Vector2i.ZERO:
			s.tiles[c].biome = "grass"
			s.tiles[c].feature = ""

func _rich() -> void:
	for r in b.resources:
		s.resources[r] = 100000.0

func _land_tribute() -> void:
	s.day = s.next_tribute_day - 0.01
	s.advance(60.0)

func test_schedule() -> void:
	assert_eq(s.next_tribute_day, 10.0)
	_rich()
	var days := []
	for i in 7:
		days.append(s.next_tribute_day)
		_land_tribute()
		assert_true(s.pay_tribute())
		assert_eq(s.pending_result.outcome, "paid")
		s.acknowledge_tribute()
	assert_eq(days, [10.0, 19.0, 27.0, 34.0, 40.0, 45.0, 50.0])

func test_interval_after() -> void:
	assert_eq(Tribute.interval_after(0, b.tribute), 10.0)
	assert_eq(Tribute.interval_after(1, b.tribute), 9.0)
	assert_eq(Tribute.interval_after(9, b.tribute), 5.0)

func test_demand_shape() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 20:
		var d := Tribute.make_demand(3, b.tribute, rng)
		assert_true(d.size() >= 2 and d.size() <= 3, "size %d" % d.size())
		for r in d:
			assert_true(r in b.resources)
			assert_eq(d[r], int(ceil(float(b.tribute.base[r]) * 2.0)))

func test_pay_in_full() -> void:
	_rich()
	s.curses.append(s.make_curse("sloth"))
	s.curses.append(s.make_curse("blight"))
	var demand := s.pending_demand.duplicate()
	var before := s.resources.duplicate()
	_land_tribute()
	assert_eq(s.pending_result.outcome, "due")
	assert_true(s.pay_tribute())
	assert_eq(s.pending_result.outcome, "paid")
	for r in b.resources:
		var expect: float = before[r] - float(demand.get(r, 0)) + (3.0 if r == "people" else 0.0)
		var drift: float = s.rates()[r] * 1.0  # one day of production also happened
		assert_true(absf(s.resources[r] - expect) <= absf(drift) + 0.01, "%s %s vs %s" % [r, s.resources[r], expect])
	assert_eq(s.curses.size(), 1)
	assert_eq(s.curses[0].id, "blight", "oldest lifted")

func test_short_takes_nothing() -> void:
	for r in b.resources:
		s.resources[r] = 0.0
	s.tiles[Vector2i.ZERO].building = ""  # no hall income, so nothing changes
	s.hall_level = 1
	b.hall_levels[0].rates = {}
	_land_tribute()
	assert_false(s.pay_tribute(), "can't pay")
	assert_true(s.refuse_tribute())
	assert_eq(s.pending_result.outcome, "cursed")
	for r in b.resources:
		assert_eq(s.resources[r], 0.0, r)
	assert_eq(s.curses.size(), 1)
	assert_true(s.alive)

func test_death() -> void:
	for r in b.resources:
		s.resources[r] = 0.0
	s.curses.append(s.make_curse("sloth"))
	s.curses.append(s.make_curse("blight"))
	_land_tribute()
	assert_true(s.refuse_tribute())
	assert_eq(s.pending_result.outcome, "dead")
	assert_false(s.alive)

func test_cross_tribute_in_one_step() -> void:
	s.day = 9.5
	s.advance(600.0)
	assert_eq(s.day, 10.0)
	assert_false(s.pending_result.is_empty())
	var snapshot := s.resources.duplicate()
	s.advance(600.0)
	assert_eq(s.day, 10.0, "frozen until answered")
	assert_eq(s.resources, snapshot)
	s.acknowledge_tribute()
	assert_true(s.tribute_due(), "can't skip the choice")

func test_choose_curse_while_rich() -> void:
	_rich()
	_land_tribute()
	var offered: Dictionary = s.pending_result.curse
	var before := s.resources.duplicate()
	assert_true(s.can_pay_tribute())
	assert_true(s.refuse_tribute())
	assert_eq(s.pending_result.outcome, "cursed")
	assert_eq(s.resources, before, "refusing takes nothing")
	assert_eq(s.curses.size(), 1)
	assert_eq(s.curses[0].id, offered.id, "the curse shown is the one you get")
	s.acknowledge_tribute()
	assert_true(s.pending_result.is_empty())
	assert_eq(s.next_tribute_day, 19.0)

func test_days_until() -> void:
	s.day = 3.2
	assert_eq(s.days_until_tribute(), 7)

func test_sloth_halves_production() -> void:
	s.tiles[A].owned = true
	s.tiles[A].building = "farm"
	s.curses.append(s.make_curse("sloth"))
	# hall corn 1 and farm 4, both halved
	assert_eq(s.rates().corn, 2.5)
	assert_eq(s.rates().people, 0.5 - 1)  # hall settlers halved, farm staff not

func test_blight_only_farms() -> void:
	s.tiles[A].owned = true
	s.tiles[A].building = "farm"
	s.curses.append(s.make_curse("blight"))
	assert_eq(s.rates().corn, 1 + 2)

func test_famine_doubles_home_corn() -> void:
	s.tiles[A].owned = true
	s.tiles[A].building = "home"
	s.curses.append(s.make_curse("famine"))
	assert_eq(s.rates().corn, 1 - 2)

func test_barren_targets_owned() -> void:
	s.tiles[A].owned = true
	s.tiles[A].building = "farm"
	var c := s.make_curse("barren")
	assert_eq(c.biome, "grass")
	s.curses.append(c)
	assert_eq(s.rates().corn, 1)

func test_peek_off_by_default() -> void:
	s.resources.wishes = 100.0
	assert_eq(s.peek(), {})
	assert_eq(s.resources.wishes, 100.0)

func test_peek_when_enabled() -> void:
	b.tribute.peek_enabled = true
	s.resources.wishes = 100.0
	assert_eq(s.peek(), s.pending_demand)
	assert_eq(s.resources.wishes, 75.0)
