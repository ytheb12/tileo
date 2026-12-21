extends Control
## Owns the run, drives the clock, wires the screens together.
## Space pauses, F toggles fast-forward (x4), M mutes the sound.
## USE_3D picks the low-poly 3D map (scripts/view3d) or the flat 2D one.

const HexMapView := preload("res://scripts/ui/hex_map_view.gd")
const TopBar := preload("res://scripts/ui/top_bar.gd")
const TilePanel := preload("res://scripts/ui/tile_panel.gd")
const TributePopup := preload("res://scripts/ui/tribute_popup.gd")
const GameOver := preload("res://scripts/ui/game_over.gd")
const USE_3D := true

var state: GameState
var balance: Dictionary
var paused := false
var fast := false
var selected := Vector2i.ZERO

var map_view: Node
var top_bar: Control
var tile_panel: Control
var tribute_popup: Control
var game_over: Control
var best_path := "user://best.json"
var _game_over_shown := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # let clicks reach the map
	theme = UiKit.make_theme()
	add_child(GameAudio.new())
	balance = Balance.load_default()
	if USE_3D:
		map_view = HexMap3D.new()
		map_view.view_offset = Vector3(1.6, 0, 0)  # keep the map clear of the side panel
		add_child(map_view)
	else:
		var bg := ColorRect.new()
		bg.color = Color("1d2026")
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)
		map_view = HexMapView.new()
		map_view.position = Vector2(480, 400)
		add_child(map_view)
	map_view.tile_clicked.connect(func(c: Vector2i):
		GameAudio.play("select")
		_on_tile_clicked(c))
	top_bar = TopBar.new()
	add_child(top_bar)
	top_bar.speed_picked.connect(_on_speed_picked)
	tile_panel = TilePanel.new()
	tile_panel.acted.connect(_refresh)
	add_child(tile_panel)
	tribute_popup = TributePopup.new()
	tribute_popup.continued.connect(func():
		GameAudio.play("click")
		GameAudio.duck(false)
		state.acknowledge_tribute())
	tribute_popup.paid.connect(func():
		if state.pay_tribute():
			GameAudio.play("paid", 0.0)
			tribute_popup.show_result(state.pending_result, balance))
	tribute_popup.refused.connect(func():
		if state.refuse_tribute():
			if state.pending_result.outcome == "cursed":
				GameAudio.play("cursed", 0.0)
			tribute_popup.show_result(state.pending_result, balance))
	add_child(tribute_popup)
	game_over = GameOver.new()
	game_over.new_run.connect(func():
		GameAudio.play("click")
		new_run(randi()))
	add_child(game_over)
	new_run(randi())

func new_run(seed: int) -> void:
	balance = Balance.load_default()
	state = GameState.new(balance, seed)
	paused = false
	fast = false
	selected = Vector2i.ZERO
	_game_over_shown = false
	tribute_popup.visible = false
	game_over.visible = false
	GameAudio.duck(false)
	map_view.setup(state)
	top_bar.setup(state)
	tile_panel.setup(state)
	_on_tile_clicked(selected)

func speed() -> float:
	if paused:
		return 0.0
	return 4.0 if fast else 1.0

func _process(delta: float) -> void:
	if state == null:
		return
	if tribute_popup.visible:
		_refresh()
		return
	if not state.alive and not _game_over_shown:
		_show_game_over()
		return
	var building := _under_construction()
	state.advance(delta * speed())
	for c in building:
		if not state.tiles[c].under_construction():
			GameAudio.play("built")
			break
	if state.tribute_due():
		GameAudio.play("reckoning", 0.0)
		GameAudio.duck(true)
		tribute_popup.show_due(state)
	_refresh()

## Tiles still being built or opened, so _process can hear one finish.
func _under_construction() -> Array:
	var out := []
	for c in state.tiles:
		if state.tiles[c].under_construction():
			out.append(c)
	return out

func _show_game_over() -> void:
	_game_over_shown = true
	GameAudio.duck(false)
	GameAudio.play("death", 0.0)
	var days := int(floor(state.day))
	game_over.show_summary(days, _save_best(days), state.seed)
	_refresh()

## Stores the best score and returns it.
func _save_best(days: int) -> int:
	var best := 0
	if FileAccess.file_exists(best_path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(best_path))
		if typeof(data) == TYPE_DICTIONARY:
			best = int(data.get("best_days", 0))
	best = maxi(best, days)
	var f := FileAccess.open(best_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"best_days": best}))
	return best

func _refresh() -> void:
	top_bar.refresh(paused, fast)
	tile_panel.refresh()
	map_view.queue_redraw()

func _on_speed_picked(mode: String) -> void:
	GameAudio.play("click")
	paused = mode == "pause"
	fast = mode == "fast"
	_refresh()

func _on_tile_clicked(c: Vector2i) -> void:
	selected = c
	map_view.selected = c
	tile_panel.select(c)
	_refresh()

## _input (not _unhandled_input) so a focused button never swallows Space.
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			paused = not paused
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F:
			fast = not fast
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_M:
			GameAudio.toggle_mute()
			get_viewport().set_input_as_handled()
