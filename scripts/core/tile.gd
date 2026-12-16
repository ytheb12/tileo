class_name Tile
extends RefCounted
## One hex tile's data.

var coord: Vector2i
var biome: String = "grass"
var feature: String = ""        ## "" or a key of balance.features, e.g. "mine"
var feature_active: bool = false
var building: String = ""       ## "" or a key of balance.buildings, or "town_hall"
var owned: bool = false

func _init(c: Vector2i = Vector2i.ZERO, b: String = "grass") -> void:
	coord = c
	biome = b
