class_name ResIcon
extends Control
## Draws a resource's icon from simple shapes, so it scales cleanly:
## settler (little figure), grain (wheat ear), gears (cog), wishes (star), gold (coin).

var resource := "gold":
	set(v):
		resource = v
		queue_redraw()

const OUTLINE := Color("4a3222")

func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size / 2.0
	match resource:
		"people": _settler(c, s)
		"corn": _grain(c, s)
		"gears": _cog(c, s)
		"wishes": _star(c, s)
		"gold": _coin(c, s)

func _settler(c: Vector2, s: float) -> void:
	var body := PackedVector2Array([c + Vector2(-0.34, 0.46) * s, c + Vector2(0.34, 0.46) * s,
			c + Vector2(0.26, 0.02) * s, c + Vector2(0, -0.06) * s, c + Vector2(-0.26, 0.02) * s])
	draw_colored_polygon(body, Color("4f7fc9"))
	draw_polyline(_closed(body), OUTLINE, maxf(1.0, s * 0.07), true)
	draw_circle(c + Vector2(0, -0.26) * s, s * 0.2, Color("f3c9a0"))
	draw_arc(c + Vector2(0, -0.26) * s, s * 0.2, 0, TAU, 16, OUTLINE, maxf(1.0, s * 0.07), true)

func _grain(c: Vector2, s: float) -> void:
	draw_line(c + Vector2(0, 0.48) * s, c + Vector2(0, -0.3) * s, Color("7a9a3c"), maxf(1.5, s * 0.08), true)
	for i in 4:
		var y := (-0.36 + i * 0.17) * s
		for side in [-1.0, 1.0]:
			var p := c + Vector2(side * 0.12 * s, y)
			draw_set_transform(p, side * 0.5, Vector2(1, 1.7))
			draw_circle(Vector2.ZERO, s * 0.1, Color("f2c94c"))
			draw_arc(Vector2.ZERO, s * 0.1, 0, TAU, 12, Color("b8862a"), maxf(1.0, s * 0.05), true)
			draw_set_transform(Vector2.ZERO)
	draw_set_transform(c + Vector2(0, -0.44) * s, 0.0, Vector2(1, 1.6))
	draw_circle(Vector2.ZERO, s * 0.08, Color("f2c94c"))
	draw_set_transform(Vector2.ZERO)

func _cog(c: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	var teeth := 8
	for i in teeth * 4:
		var a := TAU * i / (teeth * 4.0)
		var r := 0.46 if (i % 4) in [0, 1] else 0.34
		pts.append(c + Vector2(cos(a), sin(a)) * r * s)
	draw_colored_polygon(pts, Color("a9aeb8"))
	draw_polyline(_closed(pts), OUTLINE, maxf(1.0, s * 0.06), true)
	draw_circle(c, s * 0.13, Color("6b6f78"))

func _star(c: Vector2, s: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + TAU * i / 10.0
		var r := 0.48 if i % 2 == 0 else 0.2
		pts.append(c + Vector2(cos(a), sin(a)) * r * s)
	draw_colored_polygon(pts, Color("c48bff"))
	draw_polyline(_closed(pts), OUTLINE, maxf(1.0, s * 0.06), true)
	draw_circle(c + Vector2(-0.06, -0.06) * s, s * 0.06, Color(1, 1, 1, 0.8))

func _coin(c: Vector2, s: float) -> void:
	draw_circle(c, s * 0.44, Color("f2c230"))
	draw_circle(c, s * 0.3, Color("ffd95a"))
	draw_arc(c, s * 0.44, 0, TAU, 24, OUTLINE, maxf(1.0, s * 0.07), true)
	draw_arc(c, s * 0.3, 0, TAU, 20, Color("c8962a"), maxf(1.0, s * 0.05), true)
	draw_line(c + Vector2(-0.1, -0.16) * s, c + Vector2(-0.16, 0.0) * s, Color(1, 1, 1, 0.9), maxf(1.0, s * 0.06), true)

func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out
