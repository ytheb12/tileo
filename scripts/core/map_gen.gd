class_name MapGen
extends RefCounted
## Seeded hex map generation.

static func generate(balance: Dictionary, seed: int) -> Dictionary:
	var cfg: Dictionary = balance.map_gen
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var tiles := {}
	for c in Hex.all_within(int(balance.map_radius)):
		var ring := Hex.ring_of(c)
		var t := Tile.new(c, _weighted_pick(cfg.ring_weights[ring], rng))
		if rng.randf() < float(cfg.mine_chance[ring]) and t.biome in cfg.mine_biomes:
			t.feature = "mine"
		tiles[c] = t
	var centre: Tile = tiles[Vector2i.ZERO]
	centre.biome = "grass"
	centre.feature = ""
	centre.owned = true
	centre.building = "town_hall"
	_ensure_ring1_grass(tiles, int(cfg.min_grass_ring1), rng)
	return tiles

static func _weighted_pick(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var keys := weights.keys()
	keys.sort()  # stable order so a seed always gives the same map
	var total := 0.0
	for k in keys:
		total += float(weights[k])
	var roll := rng.randf() * total
	for k in keys:
		roll -= float(weights[k])
		if roll < 0.0:
			return k
	return keys[-1]

static func _ensure_ring1_grass(tiles: Dictionary, minimum: int, rng: RandomNumberGenerator) -> void:
	var others: Array[Vector2i] = []
	var grass := 0
	for c in Hex.neighbors(Vector2i.ZERO):
		if tiles[c].biome == "grass":
			grass += 1
		else:
			others.append(c)
	while grass < minimum and not others.is_empty():
		var c: Vector2i = others.pop_at(rng.randi_range(0, others.size() - 1))
		tiles[c].biome = "grass"
		grass += 1
