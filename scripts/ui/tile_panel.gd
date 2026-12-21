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
var rates_card: PanelContainer
var rates_box: VBoxContainer
var _rates_sig := ""
var buttons: VBoxContainer
var checks: Array = []  ## [Button, Callable that says if it's allowed]
var _confirm_demolish := false  ## first click on Demolish asks for a second

func _ready() -> void:
	position = Vector2(915, 112)
	custom_minimum_size = Vector2(350, 0)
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
	rates_card = PanelContainer.new()
	var rs := StyleBoxFlat.new()
	rs.bg_color = UiKit.PAPER_DARK
	rs.set_corner_radius_all(10)
	rs.set_content_margin_all(8)
	rates_card.add_theme_stylebox_override("panel", rs)
	box.add_child(rates_card)
	rates_box = VBoxContainer.new()
	rates_box.add_theme_constant_override("separation", 4)
	rates_card.add_child(rates_box)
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
func _add(text: String, cost: Dictionary, allowed: Callable, action: Callable, note := "", refund := false, sound := "click") -> void:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	var row := UiKit.cost_row(cost, 18, 15, "+" if refund else "", UiKit.GOOD if refund else UiKit.INK)
	if note != "":
		row = HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := Label.new()
		l.text = note
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", UiKit.WOOD_DARK)
		row.add_child(l)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	row.offset_left = -170
	row.offset_right = -10
	row.offset_top = -11
	row.offset_bottom = 11
	row.alignment = BoxContainer.ALIGNMENT_END
	b.add_child(row)
	b.pressed.connect(func():
		if action.call():
			GameAudio.play(sound)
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
		_add("Buy tile", {"gold": state.tile_price()}, func(): return state.can_buy(c), func(): return state.buy(c), "", false, "buy_tile")
	if t.building == "town_hall":
		if state.hall_level < b.hall_levels.size():
			var nxt: Dictionary = b.hall_levels[state.hall_level]
			_add("Upgrade to %s" % nxt.name, nxt.cost, state.can_upgrade_hall, state.upgrade_hall, "", false, "upgrade")
	elif t.owned and t.feature != "":
		var f: Dictionary = b.features[t.feature]
		if not t.feature_active:
			_add("Open %s" % f.name, f.activate_cost, func(): return not t.feature_active and state.can_afford(f.activate_cost), func(): return state.activate_feature(c), "", false, "build")
		_add("Demolish %s" % f.name, f.demolish_cost, func(): return state.can_afford(f.demolish_cost), func(): return state.demolish_feature(c), "", false, "demolish")
	elif t.owned and t.building != "":
		var bd: Dictionary = b.buildings[t.building]
		var back := state.demolish_refund(t.building)
		if not _confirm_demolish:
			_add("Demolish", back, func(): return true, func():
				_confirm_demolish = true
				GameAudio.play("click")
				_rebuild()
				return false, "", true)
		else:
			_add("Click again to demolish", back, func(): return true, func():
				_confirm_demolish = false
				return state.demolish_building(c), "", true, "demolish")
	elif t.owned and t.building == "":
		for id in b.biomes[t.biome].allowed:
			var bd: Dictionary = b.buildings[id]
			var note := ""
			if not state.hall_allows(id):
				note = "Needs town hall lv %d" % int(bd.requires_hall)
			_add("Build %s" % bd.name, bd.cost, func(): return state.can_build(c, id), func(): return state.build(c, id), note, false, "build")

## Fills the rates card: what this tile makes and uses each day, as icon chips.
func _show_rates(produces: Dictionary, upkeep: Dictionary, heading: String) -> void:
	var sig := "%s|%s|%s" % [produces, upkeep, heading]
	if sig == _rates_sig:
		return
	_rates_sig = sig
	for c in rates_box.get_children():
		rates_box.remove_child(c)
		c.queue_free()
	rates_card.visible = not (produces.is_empty() and upkeep.is_empty())
	if not rates_card.visible:
		return
	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 13)
	h.add_theme_color_override("font_color", UiKit.INK_SOFT)
	rates_box.add_child(h)
	for pair in [["Makes", produces, "+", UiKit.GOOD], ["Uses", upkeep, "-", UiKit.BAD]]:
		var amounts: Dictionary = pair[1]
		if amounts.is_empty():
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var l := Label.new()
		l.text = pair[0]
		l.custom_minimum_size = Vector2(52, 0)
		l.add_theme_font_size_override("font_size", 15)
		row.add_child(l)
		row.add_child(UiKit.cost_row(amounts, 20, 16, pair[2], pair[3]))
		rates_box.add_child(row)

func refresh() -> void:
	if state == null or not state.tiles.has(coord):
		return
	var b := state.balance
	var t: Tile = state.tiles[coord]
	var ring := Hex.ring_of(coord)
	swatch.color = BIOME_TINT.get(t.biome, Color.GRAY)
	var lines: Array[String] = []
	var produces := {}
	var upkeep := {}
	var heading := "Per day"
	if t.building == "town_hall":
		title.text = b.hall_levels[state.hall_level - 1].name
		lines.append("Your town hall, level %d of %d. Each upgrade opens the next ring of land." % [state.hall_level, b.hall_levels.size()])
		produces = Economy.tile_output(state, coord)
	elif t.building != "":
		var bd: Dictionary = b.buildings[t.building]
		title.text = bd.name
		lines.append(b.biomes[t.biome].name)
		if t.under_construction():
			produces = bd.produces
			upkeep = bd.upkeep
			heading = "Per day, once built"
		else:
			var a := Economy.tile_amounts(state, coord)
			produces = a.produces
			upkeep = a.upkeep
	elif t.feature != "":
		var f: Dictionary = b.features[t.feature]
		title.text = f.name
		lines.append("%s. %s" % [b.biomes[t.biome].name, "Working" if t.feature_active and not t.under_construction() else ("Opening" if t.feature_active else "Boarded up")])
		if t.feature_active and not t.under_construction():
			var a := Economy.tile_amounts(state, coord)
			produces = a.produces
			upkeep = a.upkeep
		else:
			produces = f.produces
			upkeep = f.upkeep
			heading = "Per day, once open"
	else:
		title.text = b.biomes[t.biome].name
	if ring > state.hall_level:
		lines.append("Locked until %s." % UiKit.hall_need(ring))
	elif not t.owned:
		lines.append("Not yours yet.")
	_show_rates(produces, upkeep, heading)
	progress.visible = t.under_construction()
	if t.under_construction():
		progress.value = t.build_progress() * 100.0
		var secs := int(ceil(t.build_left * float(b.day_seconds)))
		lines.append("Under construction, %ds left." % secs)
	info.text = "\n".join(lines)
	info.visible = not lines.is_empty()
	for pair in checks:
		pair[0].disabled = not state.alive or not pair[1].call()
