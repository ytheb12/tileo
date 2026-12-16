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
