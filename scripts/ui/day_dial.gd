class_name DayDial
extends Control
## A small sun dial: the coloured wedge fills as the day passes and turns
## orange towards dusk, so you can see when the day is about to end.

var fraction := 0.0:
	set(v):
		fraction = clampf(v, 0.0, 1.0)
		queue_redraw()

func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 2.0
	draw_circle(c, r, Color("2f3f6b"))                       # night side
	var col := Color("ffd34d").lerp(Color("ff8a4a"), smoothstep(0.7, 1.0, fraction))
	var pts := PackedVector2Array([c])
	var steps := 32
	for i in steps + 1:
		var a := -PI / 2.0 + TAU * fraction * i / steps
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	if fraction > 0.01:
		draw_colored_polygon(pts, col)
	# the sun riding the edge
	var a := -PI / 2.0 + TAU * fraction
	draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.62, r * 0.28, Color("fff4c2"))
	draw_arc(c, r, 0, TAU, 32, Color("4a3222"), 2.0, true)
