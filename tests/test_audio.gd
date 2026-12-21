extends "res://tests/test_case.gd"

func _spawn() -> Node:
	var root := (Engine.get_main_loop() as SceneTree).root
	root.size = Vector2i(1280, 720)
	var node: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(node)
	return node

func _audio(m: Node) -> GameAudio:
	for c in m.get_children():
		if c is GameAudio:
			return c
	return null

func test_every_sound_loads_and_music_loops() -> void:
	var m = _spawn()
	var a := _audio(m)
	assert_true(a != null, "main adds a GameAudio")
	for n in GameAudio.SFX:
		assert_true(a._streams.has(n), "loads %s" % n)
	assert_true(a._music.stream != null and a._music.stream.loop, "music loops")
	m.free()

func test_play_without_audio_is_harmless() -> void:
	GameAudio.play("build")
	GameAudio.duck(true)
	GameAudio.duck(false)
	assert_true(true)

func test_building_clanks_and_reckoning_ducks() -> void:
	var m = _spawn()
	var a := _audio(m)
	var s: GameState = m.state
	var spot := Vector2i.ZERO
	for c in s.tiles:
		if s.can_buy(c):
			spot = c
			break
	m._on_tile_clicked(spot)
	m.tile_panel.buttons.get_child(0).pressed.emit()  # Buy tile
	assert_eq(a.history.back(), "buy_tile")
	for r in s.resources:
		s.resources[r] = 9999.0
	m.tile_panel._rebuild()
	var pressed := false
	for b in m.tile_panel.buttons.get_children():
		if b.text.begins_with("Build ") and not b.disabled:
			b.pressed.emit()
			pressed = true
			break
	if pressed:
		assert_eq(a.history.back(), "build")
	s.day = s.next_tribute_day - 0.01
	m._process(1.0)
	assert_true("reckoning" in a.history)
	assert_true(a._duck < 0.0, "music ducks under the Reckoning")
	m.tribute_popup.paid.emit()
	m.tribute_popup.continue_pressed()
	assert_eq(a._duck, 0.0)
	m.free()
