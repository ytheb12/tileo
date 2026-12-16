extends "res://tests/test_case.gd"

func _spawn() -> Node:
	var node: Node = load("res://scenes/main.tscn").instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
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

func test_tribute_popup_shows_and_continues() -> void:
	var m = _spawn()
	m.state.day = m.state.next_tribute_day - 0.01
	m._process(1.0)
	assert_true(m.tribute_popup.visible)
	m.tribute_popup.continue_pressed()
	assert_false(m.tribute_popup.visible)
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
