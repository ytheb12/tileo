extends SceneTree
## Plays whole runs with a simple bot to check the balance numbers.
## Usage: godot --headless --path . -s res://tools/sim_run.gd -- gold=60 corn=30 runs=40
## `hut_gold=3` overrides the starting town hall's gold per day; any
## `b.<path>=<n>` overrides a number in balance.json, e.g. b.tile_price.growth=1.2.
## `seed0=<n>` sets the first map seed, so parallel runs can each take their own.
## Prints, per run, the day the run ended and how each tribute went, then a summary.
## The bot is greedy, not clever: a careful player should do better than it.

var start := {}
var runs := 40
var max_days := 120.0
var verbose := false
const CHECKPOINTS := [5, 15, 30]
var hut_gold := -1.0
var overrides := {}
var seed0 := 1000   ## first map seed; give each parallel process its own

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			match kv[0]:
				"runs": runs = int(kv[1])
				"days": max_days = float(kv[1])
				"verbose": verbose = kv[1] == "1"
				"hut_gold": hut_gold = float(kv[1])
				"seed0": seed0 = int(kv[1])
				_:
					if kv[0].begins_with("b."):
						overrides[kv[0].substr(2)] = float(kv[1])
					else:
						start[kv[0]] = float(kv[1])
	var ends: Array[float] = []
	var first_paid := 0
	var paid_total := 0
	var tributes_total := 0
	var first_buy_days: Array[float] = []
	var halls: Array[int] = []
	var snaps := {}   ## checkpoint -> Array of snapshots (runs still alive then)
	var hall_days := {2: [], 3: [], 4: []}
	for i in runs:
		var res := _run(seed0 + i)
		ends.append(res.end_day)
		if res.first == "paid":
			first_paid += 1
		paid_total += res.paid
		tributes_total += res.tributes
		first_buy_days.append(res.fifth_tile_day)
		halls.append(res.hall)
		for cp in res.snap:
			if not snaps.has(cp):
				snaps[cp] = []
			snaps[cp].append(res.snap[cp])
		for h in [2, 3, 4]:
			hall_days[h].append(res.hall_days.get(h, max_days))
	ends.sort()
	first_buy_days.sort()
	halls.sort()
	print("start=%s hut_gold=%s %s runs=%d  median end day %.0f (p25 %.0f, p75 %.0f)  first tribute paid %d%%  tributes paid %d%%  5th tile by day %.1f (median)  hall level reached (median) %d" % [
		start, hut_gold, overrides, runs, ends[runs / 2], ends[runs / 4], ends[3 * runs / 4],
		100 * first_paid / runs, 100 * paid_total / maxi(1, tributes_total), first_buy_days[runs / 2], halls[runs / 2]])
	for cp in CHECKPOINTS:
		if not snaps.has(cp):
			continue
		var line := "  day %2d (%d alive): tiles %d" % [cp, snaps[cp].size(), _med(snaps[cp].map(func(x): return x.tiles))]
		for r in ["gold", "people", "corn", "gears", "wishes"]:
			line += "  %s %+.1f/d (%d)" % [r, _med(snaps[cp].map(func(x): return x.rates.get(r, 0.0))), _med(snaps[cp].map(func(x): return x.stock[r]))]
		print(line)
	print("  hall reached by day (median): Hall %.0f  Keep %.0f  Citadel %.0f" % [_med(hall_days[2]), _med(hall_days[3]), _med(hall_days[4])])
	quit()

func _med(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return float(b[b.size() / 2]) if not b.is_empty() else 0.0

func _run(seed: int) -> Dictionary:
	var b := Balance.load_default()
	for k in start:
		b.start_resources[k] = start[k]
	if hut_gold >= 0.0:
		b.hall_levels[0].rates.gold = hut_gold
	for path in overrides:
		var parts: PackedStringArray = path.split(".")
		var d = b
		for i in parts.size() - 1:
			d = d[int(parts[i])] if d is Array else d[parts[i]]
		d[parts[-1]] = overrides[path]
	var s := GameState.new(b, seed)
	var out := {"end_day": max_days, "first": "", "paid": 0, "tributes": 0, "fifth_tile_day": max_days, "snap": {}, "hall_days": {}}
	var dt := 0.05 * float(b.day_seconds)
	while s.alive and s.day < max_days:
		if s.tribute_due():
			if not s.pay_tribute():
				s.refuse_tribute()
		if not s.pending_result.is_empty():
			var o: String = s.pending_result.outcome
			out.tributes += 1
			if o == "paid":
				out.paid += 1
			if out.first == "":
				out.first = o
			if verbose:
				print("day %.1f tribute %s %s res=%s" % [s.day, s.pending_result.demand, o, _round(s.resources)])
			s.acknowledge_tribute()
		_act(s)
		if verbose and absf(s.day - roundf(s.day)) < 0.001 and int(roundf(s.day)) % 2 == 0:
			print("  day %d hall %d tiles %d res=%s rates=%s" % [int(roundf(s.day)), s.hall_level, s.tiles_bought, _round(s.resources), _round(s.rates())])
		for cp in CHECKPOINTS:
			if not out.snap.has(cp) and s.day >= cp:
				out.snap[cp] = {"rates": s.rates(), "stock": s.resources.duplicate(), "tiles": s.tiles_bought}
		if not out.hall_days.has(s.hall_level):
			out.hall_days[s.hall_level] = s.day
		if s.tiles_bought >= 4 and out.fifth_tile_day == max_days:
			out.fifth_tile_day = s.day
		s.advance(dt)
	if not s.alive:
		out.end_day = s.day
	out.hall = s.hall_level
	return out

func _round(d: Dictionary) -> Dictionary:
	var o := {}
	for k in d:
		o[k] = int(d[k])
	return o

const TARGETS := {"corn": 2.0, "people": 1.0, "gold": 3.0, "gears": 2.0, "wishes": 1.0}
const OPTIONS := {"corn": ["farm"], "people": ["home"], "gold": ["market", "dock", "mint", "lighthouse"], "gears": ["mine", "workshop", "guild"], "wishes": ["shrine", "lighthouse", "cathedral"]}

## Greedy turn: raise the weakest rate, saving up when the right move costs
## more than we have, and keeping a reserve when a tribute is close.
func _act(s: GameState) -> void:
	for _i in 6:
		if s.can_upgrade_hall() and _keeps_reserve(s, s.balance.hall_levels[s.hall_level].cost):
			s.upgrade_hall()
			continue
		# once half the reachable land is ours, save up for the next hall level
		var reachable := 3 * s.hall_level * (s.hall_level + 1)
		if s.hall_level < s.balance.hall_levels.size() and s.tiles_bought >= reachable / 2:
			var r0 := _planned_rates(s)
			var short := false
			for k in s.balance.hall_levels[s.hall_level].cost:
				if s.resources[k] < float(s.balance.hall_levels[s.hall_level].cost[k]) and r0.get(k, 0.0) <= 0.0:
					short = true  # can never save up this one: fix its rate first
			if not short:
				return
		var r := _planned_rates(s)
		var tg := _targets(s)
		var needs: Array = tg.keys()
		needs.sort_custom(func(a, b): return (r.get(a, 0.0) - tg[a]) / tg[a] < (r.get(b, 0.0) - tg[b]) / tg[b])
		var acted := false
		for need in needs:
			var res := _try(s, OPTIONS[need])
			if res == DONE:
				acted = true
				break
			if res == SAVING:
				return  # save up for the weakest thing we can fix
		if not acted:
			return

## Daily rates the bot aims for: enough to cover the next tribute in full by the
## time it lands (any resource may be picked), never below the fixed floor.
## Gold gets extra for buying land.
func _targets(s: GameState) -> Dictionary:
	var t: Dictionary = s.balance.tribute
	var n := s.tribute_number + 1
	var interval := Tribute.interval_after(s.tribute_number, t)
	var out := {}
	for k in TARGETS:
		var demand := float(t.base.get(k, 0)) * (1.0 + float(t.growth_per_tribute) * (n - 1))
		out[k] = maxf(TARGETS[k], demand / interval)
	out.gold += s.tile_price() / 4.0  # a tile every few days
	return out

## Rates once everything being built is finished, so the bot doesn't queue
## five homes while the first is still going up.
func _planned_rates(s: GameState) -> Dictionary:
	var saved := {}
	for c in s.tiles:
		if s.tiles[c].build_left > 0.0:
			saved[c] = s.tiles[c].build_left
			s.tiles[c].build_left = 0.0
	var r := s.rates()
	for c in saved:
		s.tiles[c].build_left = saved[c]
	return r

## Expected demand for the next tribute, per resource, held back near it.
func _keeps_reserve(s: GameState, cost: Dictionary) -> bool:
	if s.days_until_tribute() > RESERVE_DAYS:
		return s.can_afford(cost)
	var t: Dictionary = s.balance.tribute
	var n := s.tribute_number + 1
	for k in cost:
		var reserve: float = float(t.base.get(k, 0)) * (1.0 + float(t.growth_per_tribute) * (n - 1))
		if s.resources.get(k, 0.0) - float(cost[k]) < reserve:
			return false
	return true

enum { DONE, SAVING, IMPOSSIBLE }
const RESERVE_DAYS := 4

func _do(ok_reserve: bool, action: Callable) -> int:
	if not ok_reserve:
		return SAVING
	return DONE if action.call() else SAVING

func _try(s: GameState, ids: Array) -> int:
	for id in ids:
		if id == "mine":
			for c in s.tiles:
				var t: Tile = s.tiles[c]
				if t.owned and t.feature == "mine" and not t.feature_active:
					var cost: Dictionary = s.balance.features.mine.activate_cost
					return _do(_keeps_reserve(s, cost), func(): return s.activate_feature(c))
			continue
		if not s.hall_allows(id):
			continue
		var cost: Dictionary = s.balance.buildings[id].cost
		for c in s.tiles:
			var t: Tile = s.tiles[c]
			if t.owned and t.building == "" and t.feature == "" and id in s.balance.biomes[t.biome].allowed:
				return _do(_keeps_reserve(s, cost), func(): return s.build(c, id))
	# no free slot: buy land that can take the first option (or has a mine)
	for id in ids:
		for c in s.tiles:
			var t: Tile = s.tiles[c]
			if t.owned or Hex.ring_of(c) > s.hall_level:
				continue
			var touches := false
			for n in Hex.neighbors(c):
				if s.tiles.has(n) and s.tiles[n].owned:
					touches = true
			var fits: bool = (id == "mine" and t.feature == "mine") or (id != "mine" and t.feature == "" and s.hall_allows(id) and id in s.balance.biomes[t.biome].allowed)
			if fits and touches:
				return _do(_keeps_reserve(s, {"gold": s.tile_price()}), func(): return s.buy(c))
	return IMPOSSIBLE
