class_name UiKit
extends RefCounted
## Shared look for the HUD: warm parchment panels and wooden buttons that sit
## well over the low-poly map, plus resource names, colours and icons.

## Names shown to the player. Keys stay the same in balance.json and the rules.
const NAMES := {"people": "Settlers", "corn": "Grain", "gears": "Gears", "wishes": "Wishes", "gold": "Gold"}
const ORDER := ["people", "corn", "gears", "wishes", "gold"]

const PAPER := Color("fbf1dc")
const PAPER_DARK := Color("efdcb8")
const INK := Color("4a3222")
const INK_SOFT := Color("8a6a4e")
const WOOD := Color("9a6a3f")
const WOOD_DARK := Color("6e4527")
const GOOD := Color("3f8f3a")
const BAD := Color("c8463a")
const ACCENT := Color("e9a93a")

## How a town hall level is named where something needs it, e.g. "Town hall lv 3".
static func hall_need(level: int) -> String:
	return "town hall level %d" % level

static func name_of(r: String) -> String:
	return NAMES.get(r, r.capitalize())

static func panel_style(bg := PAPER, border := WOOD, radius := 14, margin := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(3)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	s.shadow_color = Color(0.15, 0.08, 0.02, 0.35)
	s.shadow_size = 6
	s.shadow_offset = Vector2(0, 3)
	return s

static func _button_style(bg: Color, border: Color, sink := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.border_width_bottom = 5 - int(sink * 3)
	s.set_corner_radius_all(10)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 7 + sink * 2
	s.content_margin_bottom = 7 - sink * 2
	return s

## Theme for the whole HUD; set it on the root Control and children inherit it.
static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 16
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("normal", "Button", _button_style(Color("f6c768"), WOOD_DARK))
	t.set_stylebox("hover", "Button", _button_style(Color("ffd884"), WOOD_DARK))
	t.set_stylebox("pressed", "Button", _button_style(Color("e9b04f"), WOOD_DARK, 1.0))
	t.set_stylebox("disabled", "Button", _button_style(Color("e6dccb"), Color("c2b39b")))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", INK)
	t.set_color("font_hover_color", "Button", INK)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color("a8977d"))
	t.set_stylebox("hover_pressed", "Button", _button_style(Color("e9b04f"), WOOD_DARK, 1.0))
	t.set_stylebox("panel", "TooltipPanel", panel_style(PAPER, BAD, 10, 10))
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font_size("font_size", "TooltipLabel", 15)
	return t

## A small row of [icon amount] pairs for a cost.
static func cost_row(cost: Dictionary, size := 18, font := 15, prefix := "", colour := INK) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if cost.is_empty():
		var l := Label.new()
		l.text = "free"
		l.add_theme_font_size_override("font_size", font)
		row.add_child(l)
	for r in ORDER:
		if not cost.has(r):
			continue
		var icon := ResIcon.new()
		icon.resource = r
		icon.custom_minimum_size = Vector2(size, size)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var l := Label.new()
		var v: float = cost[r]
		l.text = prefix + (str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v)
		l.add_theme_font_size_override("font_size", font)
		l.add_theme_color_override("font_color", colour)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(l)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(4, 0)
		row.add_child(gap)
	return row
