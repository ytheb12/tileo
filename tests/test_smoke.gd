extends "res://tests/test_case.gd"

func _spawn() -> Node:
	var root := (Engine.get_main_loop() as SceneTree).root
	root.size = Vector2i(1280, 720)
	var node: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(node)
	return node

func test_main_scene_runs() -> void:
	var m = _spawn()
	for i in 120:
		m._process(0.5)
	assert_true(m.state.alive)
	assert_true(m.state.day > 0.0)
	m.free()

func _kill(m) -> void:
	for r in m.state.resources:
		m.state.resources[r] = 0.0
	m.state.balance.hall_levels[0].rates = {}
	m.state.curses.append(m.state.make_curse("sloth"))
	m.state.curses.append(m.state.make_curse("blight"))
	m.state.day = m.state.next_tribute_day - 0.01
	m._process(1.0)
	m.tribute_popup.refused.emit()  # holding two curses: refusing ends the run
	m._process(0.1)

func test_tribute_popup_shows_and_continues() -> void:
	var m = _spawn()
	m.state.day = m.state.next_tribute_day - 0.01
	m._process(1.0)
	assert_true(m.tribute_popup.visible)
	assert_true(m.state.tribute_due())
	m.tribute_popup.refused.emit()
	assert_eq(m.state.pending_result.outcome, "cursed")
	assert_true(m.tribute_popup.visible, "shows what happened")
	m.tribute_popup.continue_pressed()
	assert_false(m.tribute_popup.visible)
	assert_true(m.state.pending_result.is_empty())
	m.free()

func test_pay_from_the_board() -> void:
	var m = _spawn()
	for r in m.state.resources:
		m.state.resources[r] = 10000.0
	m.state.day = m.state.next_tribute_day - 0.01
	m._process(1.0)
	m.tribute_popup.paid.emit()
	assert_eq(m.state.pending_result.outcome, "paid")
	m.tribute_popup.continue_pressed()
	assert_true(m.state.pending_result.is_empty())
	m.free()

func test_game_over_saves_best() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_best.json"))
	var m = _spawn()
	m.best_path = "user://test_best.json"
	_kill(m)
	assert_false(m.state.alive)
	assert_true(m.game_over.visible)
	var data = JSON.parse_string(FileAccess.get_file_as_string("user://test_best.json"))
	assert_eq(data.best_days, int(floor(m.state.day)))
	m.free()

func test_new_run_resets() -> void:
	var m = _spawn()
	m.best_path = "user://test_best.json"
	_kill(m)
	m.game_over.new_run_pressed()
	assert_eq(m.state.day, 0.0)
	assert_true(m.state.alive)
	assert_false(m.game_over.visible)
	m.free()

func _buttons(m) -> Array:
	return m.tile_panel.buttons.get_children().filter(func(b): return not b.is_queued_for_deletion())

func _button(m, prefix: String) -> Button:
	for b in _buttons(m):
		if b.text.begins_with(prefix):
			return b
	return null

func test_click_selects_tile() -> void:
	var m = _spawn()
	var c := Vector2i(1, 0)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = m.map_view.screen_point(c)
	m.get_viewport().push_input(ev)
	var up := ev.duplicate()
	up.pressed = false
	m.get_viewport().push_input(up)
	assert_eq(m.selected, c)
	m.free()

func test_left_drag_pans_without_selecting() -> void:
	var m = _spawn()
	if not m.map_view is HexMap3D:
		m.free()
		return
	var start: Vector2 = m.map_view.screen_point(Vector2i(1, 0))
	var target_before: Vector3 = m.map_view._target_t
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = start
	m.get_viewport().push_input(down)
	var move := InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.position = start + Vector2(80, 0)
	move.relative = Vector2(80, 0)
	m.get_viewport().push_input(move)
	var up := down.duplicate()
	up.pressed = false
	up.position = move.position
	m.get_viewport().push_input(up)
	assert_eq(m.selected, Vector2i.ZERO, "a drag must not select")
	assert_true(m.map_view._target_t.distance_to(target_before) > 0.1, "view moved")
	m.free()

func test_buy_button_then_build_buttons() -> void:
	var m = _spawn()
	var c := Vector2i(1, 0)
	m.state.tiles[c].biome = "grass"
	m.state.tiles[c].feature = ""
	m._on_tile_clicked(c)
	_button(m, "Buy").pressed.emit()
	assert_true(m.state.tiles[c].owned)
	assert_true(_button(m, "Buy") == null, "buy button gone")
	assert_true(_button(m, "Build Farm") != null, "build buttons shown")
	m.free()

func test_space_does_not_press_focused_button() -> void:
	var m = _spawn()
	for r in m.state.resources:
		m.state.resources[r] = 10000.0
	m._on_tile_clicked(Vector2i.ZERO)
	_button(m, "Upgrade").pressed.emit()
	assert_eq(m.state.hall_level, 2)
	var b := _button(m, "Upgrade")
	if b and b.focus_mode != Control.FOCUS_NONE:
		b.grab_focus()
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.pressed = true
	m.get_viewport().push_input(ev)
	assert_eq(m.state.hall_level, 2, "space must not upgrade")
	assert_true(m.paused, "space pauses")
	m.free()

func test_top_bar_matches_game_over_days() -> void:
	var m = _spawn()
	m.state.day = 10.0
	m._refresh()
	assert_eq(m.top_bar.dial.day, 10)
	assert_eq(m.top_bar.dial.tooltip_text, "Days survived 10")
	m.free()

func test_demolish_needs_two_clicks() -> void:
	var m = _spawn()
	var c := Vector2i(1, 0)
	m.state.tiles[c].biome = "grass"
	m.state.tiles[c].feature = ""
	m.state.buy(c)
	m.state.build(c, "farm")
	m._on_tile_clicked(c)
	_button(m, "Demolish").pressed.emit()
	assert_eq(m.state.tiles[c].building, "farm", "first click only asks")
	_button(m, "Click again").pressed.emit()
	assert_eq(m.state.tiles[c].building, "")
	m.free()

func test_speed_buttons_and_curse_badges() -> void:
	var m = _spawn()
	m.top_bar.speed_buttons["fast"].pressed.emit()
	assert_true(m.fast and not m.paused, "fast button speeds up")
	m.top_bar.speed_buttons["pause"].pressed.emit()
	assert_true(m.paused, "pause button pauses")
	assert_true(m.top_bar.speed_buttons["pause"].button_pressed, "pause shows pressed")
	m.state.curses.append(m.state.make_curse("sloth"))
	m._refresh()
	assert_eq(m.top_bar.curse_badges[0].id, "sloth")
	assert_eq(m.top_bar.curse_badges[1].id, "")
	assert_true(m.top_bar.curse_badges[0].tooltip_text.begins_with("Sloth"))
	m.free()
