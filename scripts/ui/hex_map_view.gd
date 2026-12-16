extends Node2D
## Draws the hex map and turns clicks into tile coordinates.

signal tile_clicked(c: Vector2i)

const SIZE := 34.0
const BIOME_COLOURS := {
	"grass": Color("6aa84f"), "desert": Color("e0c27a"), "snow": Color("e8eef2"),
	"river": Color("4a90d9"), "hollow": Color("6b2d80"),
}
const LETTERS := {
	"town_hall": "TH", "home": "H", "farm": "F", "workshop": "W",
	"market": "M", "shrine": "S", "dock": "D",
}

var state: GameState
var selected := Vector2i.ZERO

func setup(s: GameState) -> void:
	state = s
	queue_redraw()

func _corners(centre: Vector2, size: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 6:
		var a := deg_to_rad(60.0 * i - 30.0)
		pts.append(centre + Vector2(cos(a), sin(a)) * size)
	return pts

func _draw() -> void:
	if state == null:
		return
	var font := ThemeDB.fallback_font
	for c in state.tiles:
		var t: Tile = state.tiles[c]
		var p := Hex.to_pixel(c, SIZE)
		var col: Color = BIOME_COLOURS.get(t.biome, Color.GRAY)
		var locked := Hex.ring_of(c) > state.hall_level
		if locked:
			col = col.darkened(0.75)
		elif not t.owned:
			col = col.darkened(0.4)
		var pts := _corners(p, SIZE - 1.5)
		draw_colored_polygon(pts, col)
		var outline := Color(0, 0, 0, 0.5)
		var width := 1.0
		if t.owned:
			outline = Color.WHITE
			width = 2.0
		elif state.can_buy(c):
			outline = Color("ffd34d")
			width = 2.0
		if c == selected:
			outline = Color("ff4d4d")
			width = 3.5
		pts.append(pts[0])
		draw_polyline(pts, outline, width)
		var label := ""
		if t.building != "":
			label = LETTERS.get(t.building, "?")
		elif t.feature == "mine":
			label = "⛏" if t.feature_active else "m"
		if label != "":
			var text_col := Color.BLACK if t.biome in ["desert", "snow"] else Color.WHITE
			draw_string(font, p + Vector2(-SIZE, 6), label, HORIZONTAL_ALIGNMENT_CENTER, SIZE * 2, 18, text_col)

## Where tile `c`'s centre is on screen (used by tests to click it).
func screen_point(c: Vector2i) -> Vector2:
	return get_global_transform() * Hex.to_pixel(c, SIZE)

func _unhandled_input(event: InputEvent) -> void:
	if state == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var c := Hex.from_pixel(to_local(event.position), SIZE)
		if state.tiles.has(c):
			tile_clicked.emit(c)
			get_viewport().set_input_as_handled()
