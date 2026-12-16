class_name Tile
extends RefCounted
## One hex tile's data.

var coord: Vector2i
var biome: String = "grass"
var feature: String = ""        ## "" or a key of balance.features, e.g. "mine"
var feature_active: bool = false
var building: String = ""       ## "" or a key of balance.buildings, or "town_hall"
var owned: bool = false
var build_left: float = 0.0     ## days until the building (or mine opening) is done
var build_total: float = 0.0    ## days the current construction takes in all

func under_construction() -> bool:
	return build_left > 0.0

## 0..1, how far construction has got (1 when nothing is being built).
func build_progress() -> float:
	return 1.0 if build_total <= 0.0 else clampf(1.0 - build_left / build_total, 0.0, 1.0)

func _init(c: Vector2i = Vector2i.ZERO, b: String = "grass") -> void:
	coord = c
	biome = b
