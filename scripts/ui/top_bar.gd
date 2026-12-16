extends VBoxContainer
## Resources with their rates as chips, then one ribbon with the day clock,
## the Reckoning countdown, curse badges and speed buttons.

var state: GameState
var amounts := {}   ## resource -> Label
var rate_labels := {}
var dial: DayDial
var tribute_label: Label
var curse_label: Label
var curse_badges: Array[CurseBadge] = []
var speed_buttons := {}

## "pause", "play" or "fast" from the speed buttons.
signal speed_picked(mode: String)

func _ready() -> void:
	position = Vector2(12, 10)
	add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for r in UiKit.ORDER:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PAPER, UiKit.WOOD, 12, 6))
		chip.tooltip_text = UiKit.name_of(r)
		row.add_child(chip)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		chip.add_child(h)
		var icon := ResIcon.new()
		icon.resource = r
		icon.custom_minimum_size = Vector2(30, 30)
		h.add_child(icon)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		v.custom_minimum_size = Vector2(62, 0)
		h.add_child(v)
		var amt := Label.new()
		amt.add_theme_font_size_override("font_size", 19)
		v.add_child(amt)
		var rate := Label.new()
		rate.add_theme_font_size_override("font_size", 13)
		v.add_child(rate)
		amounts[r] = amt
		rate_labels[r] = rate
	_build_status(self)

## One slim ribbon under the resources: the day clock with its number, the
## Reckoning countdown, the curse slots, and the speed buttons.
func _build_status(parent: Control) -> void:
	var holder := HBoxContainer.new()
	parent.add_child(holder)
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PAPER, UiKit.WOOD, 14, 6))
	holder.add_child(ribbon)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	ribbon.add_child(h)
	dial = DayDial.new()
	dial.custom_minimum_size = Vector2(50, 50)
	h.add_child(dial)
	h.add_child(_divider())
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.add_theme_constant_override("separation", -6)
	tv.custom_minimum_size = Vector2(92, 0)
	h.add_child(tv)
	var head := Label.new()
	head.text = "Reckoning"
	head.add_theme_font_size_override("font_size", 14)
	tv.add_child(head)
	tribute_label = Label.new()
	tribute_label.add_theme_font_size_override("font_size", 24)
	tv.add_child(tribute_label)
	h.add_child(_divider())
	var cv := VBoxContainer.new()
	cv.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_theme_constant_override("separation", 0)
	h.add_child(cv)
	curse_label = Label.new()
	curse_label.add_theme_font_size_override("font_size", 12)
	curse_label.add_theme_color_override("font_color", UiKit.INK_SOFT)
	curse_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(curse_label)
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 6)
	cv.add_child(slots)
	for i in 2:
		var b := CurseBadge.new()
		b.custom_minimum_size = Vector2(38, 38)
		slots.add_child(b)
		curse_badges.append(b)
	h.add_child(_divider())
	for mode in ["pause", "play", "fast"]:
		var btn := Button.new()
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.custom_minimum_size = Vector2(38, 34)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.tooltip_text = {"pause": "Pause  [Space]", "play": "Normal speed", "fast": "Fast x4  [F]"}[mode]
		var g := SpeedGlyph.new()
		g.mode = mode
		g.set_anchors_preset(Control.PRESET_FULL_RECT)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(g)
		btn.pressed.connect(func(): speed_picked.emit(mode))
		h.add_child(btn)
		speed_buttons[mode] = btn

func _divider() -> Control:
	var d := ColorRect.new()
	d.color = Color("e2cba3")
	d.custom_minimum_size = Vector2(2, 0)
	return d

func setup(s: GameState) -> void:
	state = s

func refresh(paused: bool, fast: bool) -> void:
	if state == null:
		return
	var rates := state.rates()
	for r in amounts:
		var rate: float = rates.get(r, 0.0)
		amounts[r].text = str(int(state.resources[r]))
		var rl: Label = rate_labels[r]
		rl.text = "%s%.1f / day" % ["+" if rate >= 0 else "", rate]
		rl.add_theme_color_override("font_color", UiKit.BAD if rate < 0 else (UiKit.GOOD if rate > 0 else UiKit.INK_SOFT))
	var day := int(floor(state.day))
	dial.day = day
	dial.fraction = state.day - floorf(state.day)
	dial.tooltip_text = "Days survived %d" % day
	var left := state.days_until_tribute()
	tribute_label.text = "today" if left <= 0 else "%d day%s" % [left, "" if left == 1 else "s"]
	tribute_label.add_theme_color_override("font_color", UiKit.BAD if left <= 2 else UiKit.INK)
	var max_curses := int(state.balance.tribute.max_curses)
	curse_label.text = "Curses %d/%d" % [state.curses.size(), max_curses]
	for i in curse_badges.size():
		var b: CurseBadge = curse_badges[i]
		if i < state.curses.size():
			var c: Dictionary = state.curses[i]
			b.id = c.id
			var n: String = state.balance.curses[c.id].name
			var text: String = CurseBadge.TEXT.get(c.id, "")
			if c.id == "barren":
				n += " (%s)" % state.balance.biomes[c.biome].name
				text = "%s land makes nothing." % state.balance.biomes[c.biome].name
			var oldest := " This is your oldest curse: paying the next Reckoning in full lifts it." if i == 0 else ""
			b.tooltip_text = "%s\n%s%s" % [n, text, oldest]
		else:
			b.id = ""
			b.tooltip_text = "Empty curse slot. Refusing a Reckoning fills one; with every slot full, refusing ends the run."
	var mode := "pause" if paused else ("fast" if fast else "play")
	for m in speed_buttons:
		speed_buttons[m].set_pressed_no_signal(m == mode)

## Pause bars, a play triangle or a double triangle, drawn on a speed button.
class SpeedGlyph extends Control:
	var mode := "play"
	func _draw() -> void:
		var c := size / 2.0
		var col := UiKit.INK
		match mode:
			"pause":
				draw_rect(Rect2(c + Vector2(-6, -7), Vector2(4, 14)), col)
				draw_rect(Rect2(c + Vector2(2, -7), Vector2(4, 14)), col)
			"play":
				draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -8), c + Vector2(7, 0), c + Vector2(-5, 8)]), col)
			"fast":
				for dx in [-8.0, 1.0]:
					draw_colored_polygon(PackedVector2Array([c + Vector2(dx, -7), c + Vector2(dx + 9, 0), c + Vector2(dx, 7)]), col)
