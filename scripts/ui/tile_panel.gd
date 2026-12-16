extends PanelContainer
## Selected tile: what it is, what it makes, and the actions you can take.

signal acted

const BIOME_TINT := {
	"grass": Color("72c450"), "desert": Color("e8c27a"), "snow": Color("c9d6e3"),
	"river": Color("5fb8e8"), "hollow": Color("7a4f9e"),
}

var state: GameState
var coord := Vector2i.ZERO
var title: Label
var swatch: ColorRect
var info: Label
var progress: ProgressBar
var buttons: VBoxContainer
var checks: Array = []  ## [Button, Callable that says if it's allowed]
var _confirm_demolish := false  ## first click on Demolish asks for a second

func _ready() -> void:
	position = Vector2(950, 112)
	custom_minimum_size = Vector2(310, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	swatch = ColorRect.new()
	swatch.custom_minimum_size = Vector2(14, 14)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(swatch)
	title = Label.new()
	title.add_theme_font_size_override("font_size", 22)
	head.add_child(title)
	info = Label.new()
	info.add_theme_font_size_override("font_size", 15)
	info.add_theme_color_override("font_color", UiKit.INK_SOFT)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(info)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = UiKit.PAPER_DARK
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.ACCENT
	fill.set_corner_radius_all(6)
	progress.add_theme_stylebox_override("background", bg)
	progress.add_theme_stylebox_override("fill", fill)
	box.add_child(progress)
	buttons = VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	box.add_child(buttons)

func setup(s: GameState) -> void:
	state = s

func select(c: Vector2i) -> void:
	coord = c
	_confirm_demolish = false
	_rebuild()

## A button whose text names the action, with its cost as icons on the right
## (or, when `note` is set, that note instead, e.g. "Needs Keep").
func _add(text: String, cost: Dictionary, allowed: Callable, action: Callable, note := "") -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	var row := UiKit.cost_row(cost)
	if note != "":
		row = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := Label.new()
		l.text = note
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", UiKit.WOOD_DARK)
		row.add_child(l)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	row.offset_left = -150
	row.offset_right = -10
	row.offset_top = -11
	row.offset_bottom = 11
	row.alignment = BoxContainer.ALIGNMENT_END
	b.add_child(row)
	b.pressed.connect(func():
		if action.call():
			_rebuild()
			acted.emit())
	buttons.add_child(b)
	checks.append([b, allowed])

func _rebuild() -> void:
	for child in buttons.get_children():
		buttons.remove_child(child)  # may be the button being pressed: free later
		child.queue_free()
	checks.clear()
	if state == null or not state.tiles.has(coord):
		return
	var b := state.balance
	var t: Tile = state.tiles[coord]
	var c := coord
	if not t.owned:
		_add("Buy tile", {"gold": state.tile_price()}, func(): return state.can_buy(c), func(): return state.buy(c))
	if t.building == "town_hall":
		if state.hall_level < b.hall_levels.size():
			var nxt: Dictionary = b.hall_levels[state.hall_level]
			_add("Upgrade to %s" % nxt.name, nxt.cost, state.can_upgrade_hall, state.upgrade_hall)
	elif t.owned and t.feature != "":
		var f: Dictionary = b.features[t.feature]
		if not t.feature_active:
			_add("Open %s" % f.name, f.activate_cost, func(): return not t.feature_active and state.can_afford(f.activate_cost), func(): return state.activate_feature(c))
		_add("Demolish %s" % f.name, f.demolish_cost, func(): return state.can_afford(f.demolish_cost), func(): return state.demolish_feature(c))
	elif t.owned and t.building != "":
		var bd: Dictionary = b.buildings[t.building]
		var back := state.demolish_refund(t.building)
		var back_text := "get back " + ", ".join(back.keys().map(func(r): return "%d %s" % [back[r], UiKit.name_of(r).to_lower()])) if not back.is_empty() else "no refund"
		if not _confirm_demolish:
			_add("Demolish %s" % bd.name, {}, func(): return true, func():
				_confirm_demolish = true
				_rebuild()
				return false, back_text)
		else:
			_add("Click again to demolish", {}, func(): return true, func():
				_confirm_demolish = false
				return state.demolish_building(c), back_text)
	elif t.owned and t.building == "":
		for id in b.biomes[t.biome].allowed:
			var bd: Dictionary = b.buildings[id]
			var note := ""
			if not state.hall_allows(id):
				note = "Needs %s" % b.hall_levels[int(bd.requires_hall) - 1].name
			_add("Build %s" % bd.name, bd.cost, func(): return state.can_build(c, id), func(): return state.build(c, id), note)

func _rates_text(produces: Dictionary, upkeep: Dictionary) -> String:
	var parts: Array[String] = []
	for r in produces:
		parts.append("+%s %s" % [str(produces[r]), UiKit.name_of(r)])
	for r in upkeep:
		parts.append("-%s %s" % [str(upkeep[r]), UiKit.name_of(r)])
	return ", ".join(parts) + " a day"

func refresh() -> void:
	if state == null or not state.tiles.has(coord):
		return
	var b := state.balance
	var t: Tile = state.tiles[coord]
	var ring := Hex.ring_of(coord)
	swatch.color = BIOME_TINT.get(t.biome, Color.GRAY)
	var lines: Array[String] = []
	if t.building == "town_hall":
		title.text = "Town hall: %s" % b.hall_levels[state.hall_level - 1].name
		lines.append("Level %d. Each upgrade opens the next ring of land." % state.hall_level)
	elif t.building != "":
		var bd: Dictionary = b.buildings[t.building]
		title.text = bd.name
		lines.append("%s, ring %d" % [b.biomes[t.biome].name, ring])
		lines.append(_rates_text(bd.produces, bd.upkeep))
	elif t.feature != "":
		var f: Dictionary = b.features[t.feature]
		title.text = f.name
		lines.append("%s, ring %d. %s" % [b.biomes[t.biome].name, ring, "Working" if t.feature_active else "Boarded up"])
		lines.append(_rates_text(f.produces, f.upkeep))
	else:
		title.text = b.biomes[t.biome].name
		lines.append("Ring %d" % ring)
	if ring > state.hall_level:
		lines.append("Locked: upgrade the town hall to reach ring %d." % ring)
	elif not t.owned:
		lines.append("Not yours yet.")
	progress.visible = t.under_construction()
	if t.under_construction():
		progress.value = t.build_progress() * 100.0
		var secs := int(ceil(t.build_left * float(b.day_seconds)))
		lines.append("Under construction: %d%%, %ds left. It works once it's finished." % [int(t.build_progress() * 100.0), secs])
	info.text = "\n".join(lines)
	for pair in checks:
		pair[0].disabled = not state.alive or not pair[1].call()
