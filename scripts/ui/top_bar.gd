extends VBoxContainer
## Resources with their rates as chips, then the day, tribute countdown,
## curses and speed.

var state: GameState
var amounts := {}   ## resource -> Label
var rate_labels := {}
var day_label: Label
var dial: DayDial
var tribute_label: Label
var tribute_chip: PanelContainer
var curse_label: Label
var speed_label: Label
var _tribute_style: StyleBoxFlat
var _tribute_soon_style: StyleBoxFlat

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
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	add_child(row2)
	day_label = _chip(row2)
	# a sun dial in front of the day count
	var day_box := HBoxContainer.new()
	day_box.add_theme_constant_override("separation", 6)
	var chip: PanelContainer = day_label.get_parent()
	chip.remove_child(day_label)
	chip.add_child(day_box)
	dial = DayDial.new()
	dial.custom_minimum_size = Vector2(20, 20)
	day_box.add_child(dial)
	day_box.add_child(day_label)
	_tribute_style = UiKit.panel_style(UiKit.PAPER, UiKit.WOOD, 12, 6)
	_tribute_soon_style = UiKit.panel_style(Color("ffe1d6"), UiKit.BAD, 12, 6)
	tribute_label = _chip(row2)
	tribute_chip = tribute_label.get_parent()
	curse_label = _chip(row2)
	speed_label = _chip(row2)

func _chip(parent: Control) -> Label:
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PAPER, UiKit.WOOD, 12, 6))
	parent.add_child(chip)
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 14)
	chip.add_child(l)
	return l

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
	var curse_names: Array[String] = []
	for c in state.curses:
		var n: String = state.balance.curses[c.id].name
		if c.id == "barren":
			n += " (%s)" % state.balance.biomes[c.biome].name
		curse_names.append(n)
	var curse_text := ", ".join(curse_names) if not curse_names.is_empty() else "none"
	day_label.text = "Days survived %d" % int(floor(state.day))
	dial.fraction = state.day - floorf(state.day)
	var left := state.days_until_tribute()
	tribute_label.text = "Reckoning in %d day%s" % [left, "" if left == 1 else "s"]
	tribute_chip.add_theme_stylebox_override("panel", _tribute_soon_style if left <= 2 else _tribute_style)
	curse_label.text = "Curses %d/%d: %s" % [state.curses.size(), int(state.balance.tribute.max_curses), curse_text]
	var mode := "Paused" if paused else ("Speed x4" if fast else "Speed x1")
	speed_label.text = "%s   [Space] pause  [F] fast" % mode
