extends Control
## Owns the run, drives the clock, wires the screens together.
## Space pauses, F toggles fast-forward (x4).

const HexMapView := preload("res://scripts/ui/hex_map_view.gd")
const TopBar := preload("res://scripts/ui/top_bar.gd")
const TilePanel := preload("res://scripts/ui/tile_panel.gd")

var state: GameState
var balance: Dictionary
var paused := false
var fast := false
var selected := Vector2i.ZERO

var map_view: Node2D
var top_bar: Control
var tile_panel: Control

func _ready() -> void:
	balance = Balance.load_default()
	var bg := ColorRect.new()
	bg.color = Color("1d2026")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	map_view = HexMapView.new()
	map_view.position = Vector2(480, 400)
	map_view.tile_clicked.connect(_on_tile_clicked)
	add_child(map_view)
	top_bar = TopBar.new()
	add_child(top_bar)
	tile_panel = TilePanel.new()
	tile_panel.acted.connect(_refresh)
	add_child(tile_panel)
	new_run(randi())

func new_run(seed: int) -> void:
	balance = Balance.load_default()
	state = GameState.new(balance, seed)
	paused = false
	fast = false
	selected = Vector2i.ZERO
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
	state.advance(delta * speed())
	_refresh()

func _refresh() -> void:
	top_bar.refresh(paused, fast)
	tile_panel.refresh()
	map_view.queue_redraw()

func _on_tile_clicked(c: Vector2i) -> void:
	selected = c
	map_view.selected = c
	tile_panel.select(c)
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			paused = not paused
		elif event.keycode == KEY_F:
			fast = not fast
