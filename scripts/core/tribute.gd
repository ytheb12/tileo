class_name Tribute
extends RefCounted
## Tribute timing and demand generation.

## Days until the next tribute, after `n` tributes have already landed.
static func interval_after(n: int, t: Dictionary) -> float:
	return maxf(float(t.min_interval), float(t.first_day) - float(t.interval_step) * n)

## Demand for tribute number `n` (1-based): 2-3 distinct resources.
static func make_demand(n: int, t: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array = t.base.keys()
	pool.sort()
	var picks := rng.randi_range(int(t.picks_min), int(t.picks_max))
	var out := {}
	for i in picks:
		var r: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		out[r] = int(ceil(float(t.base[r]) * (1.0 + float(t.growth_per_tribute) * (n - 1)) - 0.000001))
	return out
