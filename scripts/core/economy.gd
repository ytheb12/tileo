class_name Economy
extends RefCounted
## Net per-day rates for a run, including neighbour effects and curses.

static func rates(state: GameState) -> Dictionary:
	var b: Dictionary = state.balance
	var out := {}
	for r in b.resources:
		out[r] = 0.0
	_add(out, b.hall_levels[state.hall_level - 1].rates, 1.0, _production_multipliers(state, "town_hall"))
	for c in state.tiles:
		var t: Tile = state.tiles[c]
		if not t.owned or t.under_construction():
			continue  # nothing is made or eaten until construction is done
		var a := _tile_amounts(state, c)
		_add(out, a.produces, 1.0, {})
		_add(out, a.upkeep, -1.0, {})
	return out

## What one tile makes in a day (curses and neighbours included), without
## its upkeep. The town hall tile reports the hall's own rates.
static func tile_output(state: GameState, c: Vector2i) -> Dictionary:
	var t: Tile = state.tiles[c]
	var out := {}
	if not t.owned or t.under_construction():
		return out
	if t.building == "town_hall":
		_add(out, state.balance.hall_levels[state.hall_level - 1].rates, 1.0, _production_multipliers(state, "town_hall"))
		return out
	_add(out, _tile_amounts(state, c).produces, 1.0, {})
	return out

## {produces, upkeep} per day for one tile as it stands, every effect applied.
static func tile_amounts(state: GameState, c: Vector2i) -> Dictionary:
	if state.tiles[c].building == "town_hall":
		return {"produces": tile_output(state, c), "upkeep": {}}
	return _tile_amounts(state, c)

## {produces, upkeep} for one owned, finished tile, with every effect applied.
static func _tile_amounts(state: GameState, c: Vector2i) -> Dictionary:
	var b: Dictionary = state.balance
	var t: Tile = state.tiles[c]
	var produces := {}
	var upkeep := {}
	var barren := _is_barren(state, t.biome)
	if t.feature != "" and t.feature_active:
		var f: Dictionary = b.features[t.feature]
		if not barren:
			_add(produces, f.produces, 1.0, _production_multipliers(state, t.feature))
		_add(upkeep, f.upkeep, 1.0, {})
	if t.building != "" and t.building != "town_hall":
		var bd: Dictionary = b.buildings[t.building]
		var p: Dictionary = bd.produces.duplicate()
		var u: Dictionary = bd.upkeep.duplicate()
		_neighbour_effects(state, c, t, p, u, {})
		if t.building == "home" and _has_curse(state, "famine"):
			u.corn = float(u.get("corn", 0)) * float(b.curses.famine.factor)
		if not barren:
			_add(produces, p, 1.0, _production_multipliers(state, t.building))
		_add(upkeep, u, 1.0, {})
	return {"produces": produces, "upkeep": upkeep}

static func _neighbour_effects(state: GameState, c: Vector2i, t: Tile, produces: Dictionary, upkeep: Dictionary, out: Dictionary) -> void:
	var b: Dictionary = state.balance
	var nb: Dictionary = b.neighbour
	var neighbours: Array[Tile] = []
	for n in Hex.neighbors(c):
		if state.tiles.has(n):
			neighbours.append(state.tiles[n])
	match t.building:
		"farm":
			for n in neighbours:
				if n.biome == "river":
					produces.corn = float(produces.corn) * (1.0 + float(nb.farm_river_bonus))
					break
		"home":
			for n in neighbours:
				if n.owned and n.feature == "mine" and n.feature_active:
					produces.people = float(produces.people) - float(nb.home_mine_penalty)
					break
		"market":
			var homes := 0
			for n in neighbours:
				if n.owned and n.building == "home":
					homes += 1
			if homes >= int(nb.market_homes_needed):
				produces.gold = float(produces.gold) + float(nb.market_homes_bonus)
		"shrine":
			if t.biome == "hollow":
				produces.wishes = float(b.hollow_shrine.wishes)
				var busy := 0
				for n in neighbours:
					if n.owned and (n.building != "" or n.feature_active):
						busy += 1
				upkeep.corn = float(upkeep.get("corn", 0)) + busy * float(b.hollow_shrine.neighbour_corn_drain)

## Curse multipliers per resource for one producer (building or feature id).
static func _production_multipliers(state: GameState, producer: String) -> Dictionary:
	var cs: Dictionary = state.balance.curses
	var m := {}
	for r in state.balance.resources:
		m[r] = 1.0
	if _has_curse(state, "sloth"):
		for r in m:
			m[r] *= float(cs.sloth.factor)
	if _has_curse(state, "blight") and producer == "farm":
		m.corn *= float(cs.blight.factor)
	if _has_curse(state, "rust") and producer in ["workshop", "mine"]:
		m.gears *= float(cs.rust.factor)
	return m

static func _has_curse(state: GameState, id: String) -> bool:
	for c in state.curses:
		if c.id == id:
			return true
	return false

static func _is_barren(state: GameState, biome: String) -> bool:
	for c in state.curses:
		if c.id == "barren" and c.get("biome", "") == biome:
			return true
	return false

static func _add(out: Dictionary, amounts: Dictionary, sign: float, mult: Dictionary) -> void:
	for r in amounts:
		out[r] = out.get(r, 0.0) + sign * float(amounts[r]) * float(mult.get(r, 1.0))
