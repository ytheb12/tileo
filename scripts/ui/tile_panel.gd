extends PanelContainer
## Selected tile info and the actions you can take on it.

signal acted

var state: GameState
var coord := Vector2i.ZERO
var info: Label
var buttons: VBoxContainer
var checks: Array = []  ## [Button, Callable that says if it's allowed]

func _ready() -> void:
	position = Vector2(960, 80)
	custom_minimum_size = Vector2(300, 0)
	var box := VBoxContainer.new()
	add_child(box)
	info = Label.new()
	box.add_child(info)
	buttons = VBoxContainer.new()
	box.add_child(buttons)

func setup(s: GameState) -> void:
	state = s

func select(c: Vector2i) -> void:
	coord = c
	_rebuild()

func _cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for r in cost:
		parts.append("%d %s" % [int(cost[r]), r])
	return ", ".join(parts) if not parts.is_empty() else "free"

func _add(text: String, allowed: Callable, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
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
		_add("Buy tile (%d gold)" % state.tile_price(), func(): return state.can_buy(c), func(): return state.buy(c))
	if t.building == "town_hall":
		if state.hall_level < b.hall_levels.size():
			var nxt: Dictionary = b.hall_levels[state.hall_level]
			_add("Upgrade to %s (%s)" % [nxt.name, _cost_text(nxt.cost)], state.can_upgrade_hall, state.upgrade_hall)
	elif t.owned and t.feature != "":
		var f: Dictionary = b.features[t.feature]
		if not t.feature_active:
			_add("Activate %s (%s)" % [f.name, _cost_text(f.activate_cost)], func(): return not t.feature_active and state.can_afford(f.activate_cost), func(): return state.activate_feature(c))
		_add("Demolish %s (%s)" % [f.name, _cost_text(f.demolish_cost)], func(): return state.can_afford(f.demolish_cost), func(): return state.demolish_feature(c))
	elif t.owned and t.building == "":
		for id in b.biomes[t.biome].allowed:
			var bd: Dictionary = b.buildings[id]
			_add("Build %s (%s)" % [bd.name, _cost_text(bd.cost)], func(): return state.can_build(c, id), func(): return state.build(c, id))

func refresh() -> void:
	if state == null or not state.tiles.has(coord):
		return
	var b := state.balance
	var t: Tile = state.tiles[coord]
	var lines: Array[String] = []
	lines.append("%s, ring %d" % [b.biomes[t.biome].name, Hex.ring_of(coord)])
	if t.building == "town_hall":
		lines.append("Town hall: %s (level %d)" % [b.hall_levels[state.hall_level - 1].name, state.hall_level])
	elif t.building != "":
		lines.append("Building: %s" % b.buildings[t.building].name)
	if t.feature != "":
		lines.append("%s (%s)" % [b.features[t.feature].name, "active" if t.feature_active else "inactive"])
	if Hex.ring_of(coord) > state.hall_level:
		lines.append("Locked: upgrade the town hall to reach ring %d" % Hex.ring_of(coord))
	elif not t.owned:
		lines.append("Not owned")
	info.text = "\n".join(lines)
	for pair in checks:
		pair[0].disabled = not state.alive or not pair[1].call()
