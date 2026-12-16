class_name GameState
extends RefCounted
## One run: resources, map, town hall, clock, and every player action.
## Every action returns false and changes nothing when it isn't allowed.

var balance: Dictionary
var seed: int
var resources: Dictionary = {}      ## String -> float
var tiles: Dictionary = {}          ## Vector2i -> Tile
var hall_level: int = 1             ## 1..4
var tiles_bought: int = 0           ## excludes the centre
var day: float = 0.0
var curses: Array[Dictionary] = []  ## {id: String, biome: String}
var alive: bool = true
var rng := RandomNumberGenerator.new()
var tribute_number: int = 0          ## tributes already landed
var next_tribute_day: float = 0.0
var pending_demand: Dictionary = {}  ## hidden from the player
## While a tribute is waiting on the player: {demand, outcome: "due", curse: the curse
## refusing would bring}. After pay_tribute() / refuse_tribute(): outcome is "paid",
## "cursed" or "dead". Cleared by acknowledge_tribute().
var pending_result: Dictionary = {}

func _init(b: Dictionary, s: int) -> void:
	balance = b
	seed = s
	tiles = MapGen.generate(b, s)
	for r in b.resources:
		resources[r] = float(b.start_resources.get(r, 0))
	rng.seed = s + 1
	_schedule_next_tribute()

# --- costs -----------------------------------------------------------------

func can_afford(cost: Dictionary) -> bool:
	for r in cost:
		if resources.get(r, 0.0) < float(cost[r]):
			return false
	return true

func _pay(cost: Dictionary) -> void:
	for r in cost:
		resources[r] -= float(cost[r])

# --- land ------------------------------------------------------------------

func tile_price() -> int:
	var p: Dictionary = balance.tile_price
	return int(ceil(float(p.base) * pow(float(p.growth), tiles_bought) - 0.000001))

func can_buy(c: Vector2i) -> bool:
	if not alive or not tiles.has(c) or tiles[c].owned:
		return false
	if Hex.ring_of(c) > hall_level:
		return false
	var touches := false
	for n in Hex.neighbors(c):
		if tiles.has(n) and tiles[n].owned:
			touches = true
			break
	return touches and resources.gold >= tile_price()

func buy(c: Vector2i) -> bool:
	if not can_buy(c):
		return false
	resources.gold -= tile_price()
	tiles[c].owned = true
	tiles_bought += 1
	return true

# --- buildings and features --------------------------------------------------

func can_build(c: Vector2i, id: String) -> bool:
	if not alive or not tiles.has(c) or not balance.buildings.has(id):
		return false
	var t: Tile = tiles[c]
	if not t.owned or t.building != "" or t.feature != "":
		return false
	if not id in balance.biomes[t.biome].allowed:
		return false
	if not hall_allows(id):
		return false
	return can_afford(balance.buildings[id].cost)

## Some buildings need the town hall at a certain level.
func hall_allows(id: String) -> bool:
	return hall_level >= int(balance.buildings[id].get("requires_hall", 1))

func build(c: Vector2i, id: String) -> bool:
	if not can_build(c, id):
		return false
	_pay(balance.buildings[id].cost)
	tiles[c].building = id
	_start_construction(tiles[c], float(balance.buildings[id].get("build_days", 0)))
	return true

func _start_construction(t: Tile, days: float) -> void:
	t.build_total = days
	t.build_left = days

func activate_feature(c: Vector2i) -> bool:
	if not alive or not tiles.has(c):
		return false
	var t: Tile = tiles[c]
	if not t.owned or t.feature == "" or t.feature_active:
		return false
	var cost: Dictionary = balance.features[t.feature].activate_cost
	if not can_afford(cost):
		return false
	_pay(cost)
	t.feature_active = true
	_start_construction(t, float(balance.features[t.feature].get("open_days", 0)))
	return true

func demolish_feature(c: Vector2i) -> bool:
	if not alive or not tiles.has(c):
		return false
	var t: Tile = tiles[c]
	if not t.owned or t.feature == "":
		return false
	var cost: Dictionary = balance.features[t.feature].demolish_cost
	if not can_afford(cost):
		return false
	_pay(cost)
	t.feature = ""
	t.feature_active = false
	t.build_left = 0.0
	t.build_total = 0.0
	return true

# --- town hall ---------------------------------------------------------------

func can_upgrade_hall() -> bool:
	if not alive or hall_level >= balance.hall_levels.size():
		return false
	return can_afford(balance.hall_levels[hall_level].cost)

func upgrade_hall() -> bool:
	if not can_upgrade_hall():
		return false
	_pay(balance.hall_levels[hall_level].cost)
	hall_level += 1
	return true

# --- economy and time ----------------------------------------------------------

func rates() -> Dictionary:
	return Economy.rates(self)

## Advance the clock by real seconds; stockpiles never go below zero.
## Stops exactly at a tribute and does nothing more until it is acknowledged.
func advance(seconds: float) -> void:
	if not alive or seconds <= 0.0 or not pending_result.is_empty():
		return
	var to_tribute := (next_tribute_day - day) * float(balance.day_seconds)
	if seconds < to_tribute:
		_apply(seconds)
		return
	_apply(to_tribute)
	day = next_tribute_day
	_resolve_tribute()

## Runs the economy for `seconds`, in pieces that end when a construction
## finishes, so a new building produces from the moment it is done.
func _apply(seconds: float) -> void:
	var day_seconds := float(balance.day_seconds)
	var days_left := seconds / day_seconds
	while days_left > 0.0:
		var step := days_left
		for c in tiles:
			var t: Tile = tiles[c]
			if t.build_left > 0.0:
				step = minf(step, t.build_left)
		var r := rates()
		for k in r:
			resources[k] = maxf(0.0, resources.get(k, 0.0) + r[k] * step)
		for c in tiles:
			var t: Tile = tiles[c]
			if t.build_left > 0.0:
				t.build_left = maxf(0.0, t.build_left - step)
				if t.build_left < 0.000001:
					t.build_left = 0.0
		day += step
		days_left -= step

# --- tribute and curses --------------------------------------------------------

func days_until_tribute() -> int:
	return int(ceil(next_tribute_day - day - 0.000001))

func acknowledge_tribute() -> void:
	if tribute_due():
		return  # the player has to choose first
	pending_result = {}

## True while a tribute has landed and the player hasn't chosen yet.
func tribute_due() -> bool:
	return pending_result.get("outcome", "") == "due"

func can_pay_tribute() -> bool:
	return tribute_due() and can_afford(pending_result.demand)

## Pays in full: three settlers arrive and the oldest curse lifts.
func pay_tribute() -> bool:
	if not can_pay_tribute():
		return false
	_pay(pending_result.demand)
	resources.people += float(balance.tribute.settlers)
	if not curses.is_empty():
		curses.pop_front()
	_finish_tribute("paid")
	return true

## Refuses: take the offered curse, or fall if already holding the most.
func refuse_tribute() -> bool:
	if not tribute_due():
		return false
	if curses.size() >= int(balance.tribute.max_curses):
		alive = false
		_finish_tribute("dead")
	else:
		curses.append(pending_result.curse)
		_finish_tribute("cursed")
	return true

## Demolishes a finished or half-built building; you get part of its cost back.
func demolish_building(c: Vector2i) -> bool:
	if not alive or not tiles.has(c):
		return false
	var t: Tile = tiles[c]
	if not t.owned or t.building == "" or t.building == "town_hall":
		return false
	var refund := demolish_refund(t.building)
	for r in refund:
		resources[r] = resources.get(r, 0.0) + float(refund[r])
	t.building = ""
	t.build_left = 0.0
	t.build_total = 0.0
	return true

## What demolishing a building gives back (a share of its cost, rounded down).
func demolish_refund(id: String) -> Dictionary:
	var share := float(balance.get("demolish_refund", 0.5))
	var out := {}
	for r in balance.buildings[id].cost:
		var v := int(floor(float(balance.buildings[id].cost[r]) * share))
		if v > 0:
			out[r] = v
	return out

func _finish_tribute(outcome: String) -> void:
	pending_result.outcome = outcome
	if outcome != "cursed":
		pending_result.curse = {}
	tribute_number += 1
	if alive:
		_schedule_next_tribute()

## Pays the peek cost and returns the hidden demand, or {} if not allowed.
func peek() -> Dictionary:
	var t: Dictionary = balance.tribute
	if not t.peek_enabled or resources.wishes < float(t.peek_cost):
		return {}
	resources.wishes -= float(t.peek_cost)
	return pending_demand

func make_curse(id: String) -> Dictionary:
	var c := {"id": id, "biome": ""}
	if id == "barren":
		var biomes: Array = []
		for k in tiles:
			var t: Tile = tiles[k]
			if t.owned and ((t.building != "" and t.building != "town_hall") or t.feature_active):
				if not t.biome in biomes:
					biomes.append(t.biome)
		if biomes.is_empty():
			biomes = balance.biomes.keys()
		biomes.sort()
		c.biome = biomes[rng.randi_range(0, biomes.size() - 1)]
	return c

func _random_curse() -> Dictionary:
	var ids: Array = balance.curses.keys()
	ids.sort()
	for c in curses:
		ids.erase(c.id)
	if ids.is_empty():
		ids = balance.curses.keys()
	return make_curse(ids[rng.randi_range(0, ids.size() - 1)])

func _schedule_next_tribute() -> void:
	next_tribute_day += Tribute.interval_after(tribute_number, balance.tribute)
	pending_demand = Tribute.make_demand(tribute_number + 1, balance.tribute, rng)

## A tribute lands: the clock stops until the player pays or refuses.
func _resolve_tribute() -> void:
	pending_result = {"demand": pending_demand, "outcome": "due", "curse": _random_curse()}
