extends "res://tests/test_case.gd"

var b: Dictionary

func before_each() -> void:
	b = Balance.load_default()

func test_loads() -> void:
	assert_false(b.is_empty())

func test_spec_values() -> void:
	assert_eq(b.start_resources.gold, 100)
	assert_eq(b.hall_levels[0].rates.gold, 4)
	assert_eq(b.tile_price.growth, 1.15)
	assert_eq(b.hall_levels.size(), 4)
	assert_eq(b.hall_levels[3].cost.people, 25)
	assert_eq(b.tribute.first_day, 10)
	assert_eq(b.tribute.min_interval, 5)
	assert_eq(b.tribute.peek_enabled, false)
	assert_eq(b.buildings.dock.produces.gold, 4)

func test_every_allowed_building_exists() -> void:
	for biome in b.biomes:
		for id in b.biomes[biome].allowed:
			assert_true(b.buildings.has(id), "%s allows unknown %s" % [biome, id])
