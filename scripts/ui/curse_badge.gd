class_name CurseBadge
extends Control
## A round badge for one curse (or an empty dashed slot when id is ""),
## drawn in code like the other HUD icons. Hover shows what it does.

const NAMES_FALLBACK := {"sloth": "Sloth", "blight": "Blight", "rust": "Rust", "famine": "Famine", "barren": "Barren land"}
const TEXT := {
	"sloth": "Everything you make is halved.",
	"blight": "Farms grow half as much grain.",
	"rust": "Workshops and mines make half the gears.",
	"famine": "Homes eat twice the grain.",
	"barren": "One kind of land makes nothing.",
}

var id := "":
	set(v):
		if v != id:
			id = v
			queue_redraw()

var _t := 0.0

func _init() -> void:
	custom_minimum_size = Vector2(42, 42)
	mouse_filter = Control.MOUSE_FILTER_STOP

func _process(delta: float) -> void:
	# a slow breathing glow so a held curse catches the eye
	if id != "":
		_t += delta
		queue_redraw()

func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 2.0
	if id == "":
		draw_circle(c, r, Color(UiKit.PAPER_DARK, 0.7))
		var n := 14
		for i in n:
			var a0 := TAU * i / n
			draw_arc(c, r, a0, a0 + TAU / n * 0.55, 6, Color("b99a74"), 2.5, true)
		return
	var glow := 0.25 + 0.15 * sin(_t * 2.4)
	draw_circle(c, r + 1.5, Color(UiKit.BAD, glow))
	draw_circle(c, r - 1.0, Color("f3e2c4"))
	draw_arc(c, r - 1.0, 0, TAU, 40, Color("7a2e24"), 3.0, true)
	# icons are drawn on a 40x40 grid, scaled to fit inside the ring
	var k := (r - 3.0) * 2.0 / 40.0
	draw_set_transform(c - Vector2(20, 20) * k, 0.0, Vector2(k, k))
	match id:
		"sloth": _sloth()
		"blight": _blight()
		"rust": _rust()
		"famine": _famine()
		"barren": _barren()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _ellipse(c: Vector2, rx: float, ry: float, fill: Color, line := UiKit.INK, rot := 0.0, w := 2.0) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	draw_polyline(pts, line, w, true)

func _curve(a: Vector2, ctrl: Vector2, b: Vector2, col: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		pts.append(a.lerp(ctrl, t).lerp(ctrl.lerp(b, t), t))
	draw_polyline(pts, col, w, true)

func _sloth() -> void:
	_ellipse(Vector2(22, 24), 12, 9, Color("a7825a"))
	_ellipse(Vector2(14, 18), 8, 8, Color("c9a77e"))
	_ellipse(Vector2(11, 17), 3, 2, UiKit.INK, UiKit.INK, 0.0, 1.0)
	_ellipse(Vector2(17, 17), 3, 2, UiKit.INK, UiKit.INK, 0.0, 1.0)
	_curve(Vector2(11, 22), Vector2(14, 24), Vector2(17, 22), UiKit.INK, 1.5)
	# a drifting z
	var z := Vector2(29, 6 + 2.0 * sin(_t * 1.5))
	draw_polyline(PackedVector2Array([z, z + Vector2(5, 0), z + Vector2(0, 5), z + Vector2(5, 5)]), UiKit.INK, 1.6, true)

func _blight() -> void:
	_curve(Vector2(20, 36), Vector2(19, 22), Vector2(12, 12), Color("7a6a3c"), 2.5)
	_ellipse(Vector2(11, 11), 4, 7, Color("9a8a4c"), Color("5a4a22"), deg_to_rad(50), 1.5)
	_ellipse(Vector2(16, 20), 3, 6, Color("8a7a3c"), Color("5a4a22"), deg_to_rad(70), 1.5)
	draw_circle(Vector2(27, 14), 3, Color("6b8f3a", 0.8))
	draw_circle(Vector2(31, 20), 2, Color("6b8f3a", 0.8))

func _rust() -> void:
	var c := Vector2(20, 20)
	# gear teeth
	for i in 8:
		var a := TAU * i / 8.0
		var d := Vector2(cos(a), sin(a))
		var p := d.orthogonal() * 2.6
		draw_colored_polygon(PackedVector2Array([c + d * 12 - p, c + d * 17 - p, c + d * 17 + p, c + d * 12 + p]), Color("8f4f2c"))
	draw_circle(c, 13, Color("b0643a"))
	draw_arc(c, 13, 0, TAU, 32, UiKit.INK, 2.0, true)
	draw_circle(c, 5, Color("6b3a22"))
	draw_polyline(PackedVector2Array([Vector2(20, 6), Vector2(23, 16), Vector2(18, 22), Vector2(22, 34)]), Color("2a1a10"), 2.0, true)

func _famine() -> void:
	var bowl := PackedVector2Array([Vector2(6, 18)])
	for i in 13:
		var t := i / 12.0
		bowl.append(Vector2(34, 18).lerp(Vector2(32, 32), t).lerp(Vector2(32, 32).lerp(Vector2(20, 32), t), t))
	for i in 13:
		var t := i / 12.0
		bowl.append(Vector2(20, 32).lerp(Vector2(8, 32), t).lerp(Vector2(8, 32).lerp(Vector2(6, 18), t), t))
	draw_colored_polygon(bowl, Color("d9b48a"))
	bowl.append(bowl[0])
	draw_polyline(bowl, UiKit.INK, 2.0, true)
	_ellipse(Vector2(20, 18), 14, 3, Color("8a6a4e"), Color("8a6a4e"), 0.0, 1.0)
	draw_line(Vector2(28, 6), Vector2(26, 14), UiKit.INK, 2.0, true)
	draw_line(Vector2(32, 7), Vector2(29, 14), UiKit.INK, 2.0, true)

func _barren() -> void:
	var box := Rect2(5, 18, 30, 14)
	draw_rect(box, Color("c98f5a"))
	draw_rect(box, UiKit.INK, false, 2.0)
	draw_polyline(PackedVector2Array([Vector2(12, 18), Vector2(15, 25), Vector2(11, 32)]), UiKit.INK, 1.8, true)
	draw_polyline(PackedVector2Array([Vector2(24, 18), Vector2(21, 24), Vector2(26, 28), Vector2(24, 32)]), UiKit.INK, 1.8, true)
	draw_circle(Vector2(29, 11), 5, Color("f2c230", 0.7))
