extends VBoxContainer
## Resources with rates, day, tribute countdown, curses.

var state: GameState
var res_labels := {}
var status: Label

func _ready() -> void:
	position = Vector2(12, 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	add_child(row)
	for r in ["people", "corn", "gears", "wishes", "gold"]:
		var l := Label.new()
		l.add_theme_font_size_override("font_size", 18)
		row.add_child(l)
		res_labels[r] = l
	status = Label.new()
	status.add_theme_font_size_override("font_size", 16)
	add_child(status)

func setup(s: GameState) -> void:
	state = s

func refresh(paused: bool, fast: bool) -> void:
	if state == null:
		return
	var rates := state.rates()
	for r in res_labels:
		var rate: float = rates.get(r, 0.0)
		var l: Label = res_labels[r]
		l.text = "%s %d (%s%.1f)" % [r.capitalize(), int(state.resources[r]), "+" if rate >= 0 else "", rate]
		l.add_theme_color_override("font_color", Color("ff6b6b") if rate < 0 else Color.WHITE)
	var curse_names: Array[String] = []
	for c in state.curses:
		var n: String = state.balance.curses[c.id].name
		if c.id == "barren":
			n += " (%s)" % state.balance.biomes[c.biome].name
		curse_names.append(n)
	var curse_text := ", ".join(curse_names) if not curse_names.is_empty() else "none"
	var mode := "PAUSED" if paused else ("x4" if fast else "x1")
	status.text = "Days survived %d    Tribute in %d days    Curses (%d/%d): %s    Speed %s    [Space] pause  [F] fast" % [
		int(floor(state.day)), state.days_until_tribute(), state.curses.size(),
		int(state.balance.tribute.max_curses), curse_text, mode]
