class_name DayDial
extends Control
## A sun dial: the coloured wedge fills as the day passes and turns orange
## towards dusk, and the day number sits in the middle.

var fraction := 0.0:
	set(v):
		fraction = clampf(v, 0.0, 1.0)
		queue_redraw()

## Shown in the centre; 0 or less hides it.
var day := 0:
	set(v):
		if v != day:
			day = v
			queue_redraw()

func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - 2.0
	draw_circle(c, r, Color("2f3f6b"))                       # night side
	var col := Color("ffd34d").lerp(Color("ff8a4a"), smoothstep(0.7, 1.0, fraction))
	var pts := PackedVector2Array([c])
	var steps := 48
	for i in steps + 1:
		var a := -PI / 2.0 + TAU * fraction * i / steps
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	if fraction > 0.01:
		draw_colored_polygon(pts, col)
	var a := -PI / 2.0 + TAU * fraction
	if day > 0:
		# the sun rides the rim; the number sits on a paper disc in the middle
		draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.8, r * 0.16, Color("fff4c2"))
		draw_circle(c, r * 0.58, UiKit.PAPER)
		draw_arc(c, r * 0.58, 0, TAU, 32, UiKit.INK, 1.5, true)
		var font := get_theme_default_font()
		var text := str(day)
		var fs := int(r * (0.62 if text.length() < 3 else 0.5))
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var asc := font.get_ascent(fs)
		var desc := font.get_descent(fs)
		draw_string(font, c + Vector2(-w / 2.0, (asc - desc) / 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.INK)
	else:
		draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.62, r * 0.28, Color("fff4c2"))
	draw_arc(c, r, 0, TAU, 48, Color("4a3222"), 2.0, true)
