extends Control
## The Reckoning board: when the kingdom's due lands, show what it wants next to
## what you have, and let the player pay or take the curse on offer instead.
## (The rules call it a tribute; players see "the Reckoning".)

signal paid
signal refused
signal continued

const CURSE_TEXT := {
	"sloth": "Everything you make is halved.",
	"blight": "Farms grow half as much grain.",
	"rust": "Workshops and mines make half the gears.",
	"famine": "Homes eat twice the grain.",
	"barren": "One kind of land makes nothing.",
}

var card: PanelContainer
var box: VBoxContainer
var button: Button   ## Continue, shown after a choice

func _ready() -> void:
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # nothing behind it can be clicked
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.06, 0.04, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PAPER, UiKit.ACCENT, 18, 24))
	card.custom_minimum_size = Vector2(560, 0)
	add_child(card)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

func _clear() -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _label(text: String, font := 16, col := UiKit.INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.custom_minimum_size = Vector2(500, 0)
	box.add_child(l)
	return l

## Puts the curse's badge in front of a label already in the box.
func _with_badge(l: Label, id: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	box.move_child(row, l.get_index())
	box.remove_child(l)
	var badge := CurseBadge.new()
	badge.id = id
	badge.custom_minimum_size = Vector2(44, 44)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	l.custom_minimum_size = Vector2(450, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)

func _centre() -> void:
	card.reset_size()
	card.position = (get_viewport_rect().size - card.size) / 2.0 - Vector2(0, 30)

func _curse_name(curse: Dictionary, balance: Dictionary) -> String:
	var n: String = balance.curses[curse.id].name
	if curse.id == "barren":
		n += " (%s)" % balance.biomes[curse.biome].name
	return n

func _curse_text(curse: Dictionary, balance: Dictionary) -> String:
	if curse.id == "barren":
		return "%s tiles make nothing." % balance.biomes[curse.biome].name
	return CURSE_TEXT.get(curse.id, "")

## The choice: what is demanded, what you have, pay or take the curse.
func show_due(state: GameState) -> void:
	_clear()
	var b := state.balance
	var result := state.pending_result
	_label("The Reckoning", 30)
	_label("Day %d. The crown's collectors are at the gate." % int(floor(state.day)), 15, UiKit.INK_SOFT)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for h in ["", "They want", "You have", ""]:
		var l := Label.new()
		l.text = h
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", UiKit.INK_SOFT)
		grid.add_child(l)
	for r in UiKit.ORDER:
		if not result.demand.has(r):
			continue
		var need := int(result.demand[r])
		var have := int(floor(state.resources[r]))
		var name_row := HBoxContainer.new()
		var icon := ResIcon.new()
		icon.resource = r
		icon.custom_minimum_size = Vector2(24, 24)
		name_row.add_child(icon)
		var nl := Label.new()
		nl.text = UiKit.name_of(r)
		nl.add_theme_font_size_override("font_size", 17)
		name_row.add_child(nl)
		grid.add_child(name_row)
		for v in [str(need), str(have)]:
			var l := Label.new()
			l.text = v
			l.add_theme_font_size_override("font_size", 17)
			grid.add_child(l)
		var ok := have >= need
		var mark := Label.new()
		mark.text = "enough" if ok else "short %d" % (need - have)
		mark.add_theme_font_size_override("font_size", 15)
		mark.add_theme_color_override("font_color", UiKit.GOOD if ok else UiKit.BAD)
		grid.add_child(mark)
	_label("Paying in full brings %d settlers and lifts your oldest curse." % int(b.tribute.settlers), 14, UiKit.INK_SOFT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var pay := Button.new()
	pay.text = "Pay"
	pay.focus_mode = Control.FOCUS_NONE
	pay.custom_minimum_size = Vector2(150, 54)
	pay.disabled = not state.can_pay_tribute()
	pay.pressed.connect(func(): paid.emit())
	row.add_child(pay)
	var refuse := Button.new()
	refuse.focus_mode = Control.FOCUS_NONE
	refuse.custom_minimum_size = Vector2(340, 54)
	refuse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var at_max := state.curses.size() >= int(b.tribute.max_curses)
	if at_max:
		refuse.text = "Refuse, and your settlement falls"
		refuse.add_theme_color_override("font_color", UiKit.BAD)
	else:
		refuse.text = "Refuse: take %s" % _curse_name(result.curse, b)
	refuse.pressed.connect(func(): refused.emit())
	row.add_child(refuse)
	if not at_max:
		var l := _label("%s  You can hold %d curses; you have %d." % [_curse_text(result.curse, b), int(b.tribute.max_curses), state.curses.size()], 14, UiKit.WOOD_DARK)
		_with_badge(l, result.curse.id)
	else:
		_label("You already hold %d curses. One more and it's over." % state.curses.size(), 14, UiKit.BAD)
	button = null
	visible = true
	_centre()

## After the choice: what happened, and Continue.
func show_result(result: Dictionary, balance: Dictionary) -> void:
	_clear()
	match result.outcome:
		"paid":
			_label("Paid in full", 26)
			_label("%d settlers arrive, and your oldest curse lifts." % int(balance.tribute.settlers), 16)
		"cursed":
			_label("Cursed with %s" % _curse_name(result.curse, balance), 26)
			_with_badge(_label(_curse_text(result.curse, balance), 16), result.curse.id)
		"dead":
			_label("The crown's patience is spent", 26)
	button = Button.new()
	button.text = "Continue"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 46)
	button.pressed.connect(continue_pressed)
	box.add_child(button)
	button.visible = result.outcome != "dead"
	visible = result.outcome != "dead"
	_centre()

func continue_pressed() -> void:
	visible = false
	continued.emit()
