extends "res://tests/test_case.gd"

func test_ring_counts() -> void:
	var all := Hex.all_within(4)
	assert_eq(all.size(), 61)
	var counts := [0, 0, 0, 0, 0]
	for h in all:
		counts[Hex.ring_of(h)] += 1
	assert_eq(counts, [1, 6, 12, 18, 24])

func test_neighbors_distance() -> void:
	var c := Vector2i(2, -1)
	var ns := Hex.neighbors(c)
	assert_eq(ns.size(), 6)
	var seen := {}
	for n in ns:
		assert_eq(Hex.distance(c, n), 1)
		seen[n] = true
	assert_eq(seen.size(), 6)

func test_pixel_round_trip() -> void:
	for h in Hex.all_within(4):
		assert_eq(Hex.from_pixel(Hex.to_pixel(h, 32.0), 32.0), h)
