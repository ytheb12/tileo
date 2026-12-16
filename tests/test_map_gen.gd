extends "res://tests/test_case.gd"

var b: Dictionary

func before_each() -> void:
	b = Balance.load_default()

func test_size() -> void:
	assert_eq(MapGen.generate(b, 1).size(), 61)

func test_centre() -> void:
	var t: Tile = MapGen.generate(b, 1)[Vector2i.ZERO]
	assert_eq(t.biome, "grass")
	assert_true(t.owned)
	assert_eq(t.building, "town_hall")

func test_deterministic() -> void:
	var a := MapGen.generate(b, 42)
	var a2 := MapGen.generate(b, 42)
	var c := MapGen.generate(b, 43)
	var differs := false
	for k in a:
		assert_eq(a[k].biome, a2[k].biome)
		assert_eq(a[k].feature, a2[k].feature)
		if a[k].biome != c[k].biome or a[k].feature != c[k].feature:
			differs = true
	assert_true(differs, "different seeds should differ")

func test_hollow_outer_only() -> void:
	for seed in range(1, 51):
		var m := MapGen.generate(b, seed)
		for k in m:
			if m[k].biome == "hollow":
				assert_true(Hex.ring_of(k) >= 3, "hollow in ring %d seed %d" % [Hex.ring_of(k), seed])

func test_ring1_grass() -> void:
	for seed in range(1, 201):
		var m := MapGen.generate(b, seed)
		var n := 0
		for k in m:
			if Hex.ring_of(k) == 1 and m[k].biome == "grass":
				n += 1
		assert_true(n >= 2, "seed %d ring1 grass %d" % [seed, n])

func test_no_mine_on_river_or_hollow() -> void:
	for seed in range(1, 51):
		var m := MapGen.generate(b, seed)
		for k in m:
			if m[k].feature == "mine":
				assert_true(m[k].biome in ["grass", "desert", "snow"])
