class_name HexMap3D
extends Node3D
## 3D version of the hex map: low-poly tiles on a sea, with its own camera,
## light and sky. Same interface as the 2D HexMapView (setup, selected,
## queue_redraw, tile_clicked), so main.gd can use either.
##
## Camera: left-drag to pan (a click without dragging selects a tile), right- or
## middle-drag to orbit, wheel to zoom, WASD / arrows to pan,
## Q / E to turn. G toggles the expensive effects (shadows, ambient occlusion)
## to compare speed on a weaker laptop.

signal tile_clicked(c: Vector2i)

const WATER_SHADER := preload("res://assets/shaders/water.gdshader")
const BASE_Y := 0.55         ## owned and open tiles sit this far above the sea
const LOCKED_Y := 0.3       ## locked rings sit lower
const HOVER_LIFT := 0.12

var state: GameState
var selected := Vector2i.ZERO
## Shifts the view sideways so the map clears a side panel (world units, x = screen right).
var view_offset := Vector3.ZERO
## For screenshots and clips: slowly turn the camera.
var auto_orbit := 0.0

var _tiles := {}             ## Vector2i -> {node, mesh, sig, lift}
var _hover := Vector2i(9999, 9999)
var _mat_main: StandardMaterial3D
var _ambient_scale := 1.0  ## lowered in the web build (see _make_world)
var _sun_scale := 1.0
var _mat_glow: StandardMaterial3D
var _mat_water: ShaderMaterial
var _mat_lamp: StandardMaterial3D
var _sky_mat: ProceduralSkyMaterial
var _overlay: CanvasLayer     ## 2D layer for harvest pop-ups and the day banner
var _last_day := -1
## When set (0..1), the light follows this instead of the game clock.
var time_of_day_override := -1.0
var _mat_ring_buy: StandardMaterial3D
var _mat_ring_sel: StandardMaterial3D
var _ring_mesh: ArrayMesh
var _sel_ring: MeshInstance3D
var _buy_rings := {}         ## Vector2i -> MeshInstance3D
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _high_quality := true

# camera rig
var _cam: Camera3D
var _yaw := deg_to_rad(-20.0)
var _pitch := deg_to_rad(46.0)
var _dist := 14.0
var _target := Vector3.ZERO
var _yaw_t := _yaw
var _dist_t := 14.0
var _target_t := Vector3.ZERO
var _dragging := false     ## orbiting with right / middle button
var _left_down := false
var _panning := false      ## left button moved far enough to count as a drag
var _press_pos := Vector2.ZERO
const DRAG_THRESHOLD := 6.0
var _t := 0.0

func _ready() -> void:
	_make_materials()
	_make_world()
	_ring_mesh = _make_ring_mesh(0.9, 0.06)
	_overlay = CanvasLayer.new()
	_overlay.layer = -1  # above the 3D view, below the HUD and the Reckoning board
	add_child(_overlay)
	_sel_ring = MeshInstance3D.new()
	_sel_ring.mesh = _ring_mesh
	_sel_ring.material_override = _mat_ring_sel
	_sel_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sel_ring)
	_camera_step(0.0)

func setup(s: GameState) -> void:
	state = s
	for c in _tiles:
		_tiles[c].node.queue_free()
	_tiles.clear()
	for c in _buy_rings:
		_buy_rings[c].queue_free()
	_buy_rings.clear()
	queue_redraw()

## Called every frame by main.gd. Only rebuilds tiles whose look changed.
func queue_redraw() -> void:
	if state == null or not is_inside_tree():
		return
	for c in state.tiles:
		var t: Tile = state.tiles[c]
		var locked := Hex.ring_of(c) > state.hall_level
		var step := int(t.build_progress() * 10.0)  # rebuild the mesh in 10 steps as it rises
		var sig := "%s|%s|%s|%s|%s|%s|%d|%d" % [t.biome, t.building, t.feature, t.feature_active, t.owned, locked,
				state.hall_level if t.building == "town_hall" else 0, step]
		var entry: Dictionary = _tiles.get(c, {})
		if entry.is_empty():
			entry = _new_tile(c)
			_tiles[c] = entry
		if entry.sig != sig:
			entry.sig = sig
			entry.locked = locked
			var art := TileArt.build(t, state.hall_level, locked, t.owned, step / 10.0 if t.under_construction() else 1.0)
			entry.mesh.mesh = art.commit([_mat_main, _mat_glow, _mat_water, _mat_lamp])
		_update_build_label(entry, t)
		var can_buy := state.can_buy(c)
		if can_buy and not _buy_rings.has(c):
			var ring := MeshInstance3D.new()
			ring.mesh = _ring_mesh
			ring.material_override = _mat_ring_buy
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			entry.node.add_child(ring)
			ring.position.y = 0.02
			_buy_rings[c] = ring
		elif not can_buy and _buy_rings.has(c):
			_buy_rings[c].queue_free()
			_buy_rings.erase(c)

func _new_tile(c: Vector2i) -> Dictionary:
	var node := Node3D.new()
	var p := Hex.to_pixel(c, 1.0)
	node.position = Vector3(p.x, BASE_Y, p.y)
	add_child(node)
	var mi := MeshInstance3D.new()
	node.add_child(mi)
	return {"node": node, "mesh": mi, "sig": "", "lift": 0.0, "locked": false, "label": null}

## A small floating "40%" tag over tiles under construction.
func _update_build_label(entry: Dictionary, t: Tile) -> void:
	if not t.under_construction():
		if entry.label != null:
			entry.label.queue_free()
			entry.label = null
		return
	if entry.label == null:
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.pixel_size = 0.0007
		l.font_size = 30
		l.outline_size = 12
		l.modulate = Color("fff4dc")
		l.outline_modulate = Color("5a3a1e")
		l.position = Vector3(0, 0.8, 0)
		entry.node.add_child(l)
		entry.label = l
	entry.label.text = "%d%%" % int(t.build_progress() * 100.0)

# --- per frame -----------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	_camera_step(delta)
	if state == null:
		return
	var frac := state.day - floorf(state.day)
	_apply_daylight(time_of_day_override if time_of_day_override >= 0.0 else frac)
	var today := int(floor(state.day))
	if _last_day >= 0 and today > _last_day:
		_dawn(today)
	_last_day = today
	# hover / selection lift, eased
	for c in _tiles:
		var e: Dictionary = _tiles[c]
		var want := 0.0
		if c == _hover:
			want = HOVER_LIFT
		if c == selected:
			want = HOVER_LIFT * 1.2
		e.lift = lerpf(e.lift, want, 1.0 - exp(-12.0 * delta))
		var base := LOCKED_Y if e.locked else BASE_Y
		e.node.position.y = base + e.lift
	if _tiles.has(selected):
		_sel_ring.visible = true
		_sel_ring.global_position = _tiles[selected].node.global_position + Vector3(0, 0.03, 0)
	else:
		_sel_ring.visible = false
	var pulse := 0.5 + 0.5 * sin(_t * 3.0)
	_mat_ring_buy.emission_energy_multiplier = 0.6 + pulse * 1.2
	_mat_ring_buy.albedo_color.a = 0.55 + pulse * 0.35

# --- day and night -----------------------------------------------------------------

const SUN_DAY := Color("fff1d6")
const SUN_DUSK := Color("ff9a5a")
const SKY_TOP_DAY := Color("4f9fe6")
const SKY_TOP_DUSK := Color("3b4a8c")
const HORIZON_DAY := Color("cfe9fb")
const HORIZON_DUSK := Color("ffb07a")

## How "evening" it is: 0 in the middle of the day, 1 just before dawn.
static func dusk_amount(frac: float) -> float:
	var dusk := smoothstep(0.72, 0.97, frac)
	var dawn := 1.0 - smoothstep(0.0, 0.1, frac)
	return maxf(dusk, dawn * 0.7)

## The sun crosses the sky once a day; the light warms and lamps come on at dusk.
func _apply_daylight(frac: float) -> void:
	var dusk := dusk_amount(frac)
	var elevation := 18.0 + 42.0 * sin(PI * clampf(frac, 0.0, 1.0))
	_sun.rotation = Vector3(deg_to_rad(-elevation), deg_to_rad(lerpf(75.0, -75.0, frac)), 0)
	_sun.light_color = SUN_DAY.lerp(SUN_DUSK, dusk)
	_sun.light_energy = lerpf(1.25, 0.6, dusk)
	_sky_mat.sky_top_color = SKY_TOP_DAY.lerp(SKY_TOP_DUSK, dusk)
	_sky_mat.sky_horizon_color = HORIZON_DAY.lerp(HORIZON_DUSK, dusk)
	_sky_mat.ground_horizon_color = _sky_mat.sky_horizon_color
	_env.environment.ambient_light_energy = lerpf(0.9, 0.45, dusk) * _ambient_scale
	_sun.light_energy *= _sun_scale
	_env.environment.fog_light_color = _sky_mat.sky_horizon_color
	_mat_lamp.emission_energy_multiplier = lerpf(0.0, 6.0, dusk)
	_mat_glow.emission_energy_multiplier = lerpf(2.5, 4.0, dusk)

## A new day: a banner, and each tile shows what it made.
func _dawn(day: int) -> void:
	_banner("Day %d" % day)
	var harvested := false
	for c in state.tiles:
		var out := Economy.tile_output(state, c)
		if out.is_empty():
			continue
		var keys: Array = out.keys().filter(func(k): return out[k] >= 1.0)
		keys.sort_custom(func(a, b): return out[a] > out[b])
		if keys.is_empty():
			continue
		var p := Hex.to_pixel(c, 1.0)
		var world := Vector3(p.x, BASE_Y + 0.7, p.y)
		if _cam.is_position_behind(world):
			continue
		_popup(_cam.unproject_position(world), keys.slice(0, 2), out)
		harvested = true
	if harvested:
		GameAudio.play("collect", 0.0)

func _popup(at: Vector2, keys: Array, amounts: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in keys:
		var icon := ResIcon.new()
		icon.resource = k
		icon.custom_minimum_size = Vector2(22, 22)
		row.add_child(icon)
		var l := Label.new()
		l.text = "+%d " % int(round(amounts[k]))
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_color_override("font_color", Color("fff8e6"))
		l.add_theme_color_override("font_outline_color", Color("4a3222"))
		l.add_theme_constant_override("outline_size", 6)
		row.add_child(l)
	_overlay.add_child(row)
	row.position = at - Vector2(30, 12)
	var tw := row.create_tween()
	tw.set_parallel(true)
	tw.tween_property(row, "position:y", row.position.y - 46.0, 1.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(row, "modulate:a", 0.0, 0.6).set_delay(1.2)
	tw.chain().tween_callback(row.queue_free)

func _banner(text: String) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(UiKit.PAPER, UiKit.ACCENT, 16, 14))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", UiKit.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(l)
	_overlay.add_child(panel)
	var vp := get_viewport().get_visible_rect().size
	panel.reset_size()
	panel.position = Vector2(vp.x * 0.42 - panel.size.x / 2.0, vp.y * 0.14)
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.3)
	tw.tween_interval(1.4)
	tw.tween_property(panel, "modulate:a", 0.0, 0.6)
	tw.tween_callback(panel.queue_free)

func _camera_step(delta: float) -> void:
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): pan.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): pan.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): pan.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): pan.x += 1
	if Input.is_key_pressed(KEY_Q): _yaw_t += 1.6 * delta
	if Input.is_key_pressed(KEY_E): _yaw_t -= 1.6 * delta
	_yaw_t += auto_orbit * delta
	if pan != Vector2.ZERO:
		var fwd := Vector3(-sin(_yaw_t), 0, -cos(_yaw_t))
		var right := Vector3(cos(_yaw_t), 0, -sin(_yaw_t))
		_target_t += (right * pan.x + fwd * -pan.y) * delta * _dist * 0.6
		_target_t = _target_t.limit_length(6.0)
	var k := 1.0 - exp(-10.0 * delta)
	_yaw = lerp_angle(_yaw, _yaw_t, k)
	_dist = lerpf(_dist, _dist_t, k)
	_target = _target.lerp(_target_t, k)
	var focus := _target + Vector3(cos(_yaw), 0, -sin(_yaw)) * view_offset.x
	var off := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _dist
	_cam.position = focus + off
	_cam.look_at(focus, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dist_t = clampf(_dist_t * 0.9, 4.0, 22.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dist_t = clampf(_dist_t * 1.1, 4.0, 22.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			# left: drag to pan, or a click (press and release in place) to select
			if mb.pressed:
				_left_down = true
				_panning = false
				_press_pos = mb.position
			elif _left_down:
				_left_down = false
				if not _panning and state != null:
					var c := _pick(mb.position)
					if state.tiles.has(c):
						tile_clicked.emit(c)
						get_viewport().set_input_as_handled()
				_panning = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			_yaw_t -= mm.relative.x * 0.008
			_pitch = clampf(_pitch + mm.relative.y * 0.006, deg_to_rad(25), deg_to_rad(80))
		elif _left_down:
			if not _panning and mm.position.distance_to(_press_pos) > DRAG_THRESHOLD:
				_panning = true
			if _panning:
				_pan_by(mm.relative)
		else:
			var c := _pick(mm.position)
			_hover = c if state != null and state.tiles.has(c) else Vector2i(9999, 9999)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_G:
		set_high_quality(not _high_quality)

## Moves the view so the ground under the mouse follows it.
func _pan_by(screen_delta: Vector2) -> void:
	var h := float(get_viewport().get_visible_rect().size.y)
	var per_px := 2.0 * _dist * tan(deg_to_rad(_cam.fov) * 0.5) / maxf(h, 1.0)
	var right := Vector3(cos(_yaw), 0, -sin(_yaw))
	var fwd := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var move := -right * screen_delta.x * per_px + fwd * screen_delta.y * per_px / maxf(sin(_pitch), 0.3)
	_target_t = (_target_t + move).limit_length(7.0)
	_target = _target_t

## Where tile `c`'s centre is on screen (used by tests to click it).
func screen_point(c: Vector2i) -> Vector2:
	var p := Hex.to_pixel(c, 1.0)
	return _cam.unproject_position(Vector3(p.x, BASE_Y, p.y))

## Screen point -> hex, by hitting the plane the tile tops sit on.
func _pick(screen: Vector2) -> Vector2i:
	var from := _cam.project_ray_origin(screen)
	var dir := _cam.project_ray_normal(screen)
	if absf(dir.y) < 0.0001:
		return Vector2i(9999, 9999)
	var t := (BASE_Y - from.y) / dir.y
	var hit := from + dir * t
	return Hex.from_pixel(Vector2(hit.x, hit.z), 1.0)

func set_high_quality(on: bool) -> void:
	_high_quality = on
	_sun.shadow_enabled = on
	_env.environment.ssao_enabled = on
	_env.environment.glow_enabled = on

# --- setup -----------------------------------------------------------------------

func _make_materials() -> void:
	_mat_main = StandardMaterial3D.new()
	_mat_main.vertex_color_use_as_albedo = true
	_mat_main.vertex_color_is_srgb = true
	_mat_main.roughness = 0.9
	_mat_glow = StandardMaterial3D.new()
	_mat_glow.vertex_color_use_as_albedo = true
	_mat_glow.vertex_color_is_srgb = true
	_mat_glow.emission_enabled = true
	_mat_glow.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_mat_glow.emission = Color.WHITE
	_mat_glow.emission_energy_multiplier = 2.5
	_mat_glow.albedo_color = Color(1, 1, 1)
	_mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_water = ShaderMaterial.new()
	_mat_water.shader = WATER_SHADER
	_mat_water.set_shader_parameter("wave_height", 0.006)
	_mat_lamp = StandardMaterial3D.new()
	_mat_lamp.vertex_color_use_as_albedo = true
	_mat_lamp.vertex_color_is_srgb = true
	_mat_lamp.emission_enabled = true
	_mat_lamp.emission = Color("ffc860")
	_mat_lamp.emission_energy_multiplier = 0.0
	_mat_ring_buy = _ring_material(Color("ffd34d"))
	_mat_ring_sel = _ring_material(Color("ffffff"))
	_mat_ring_sel.emission_energy_multiplier = 1.5

func _ring_material(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = col
	m.no_depth_test = false
	return m

func _make_ring_mesh(radius: float, width: float) -> ArrayMesh:
	var b := LowPoly.new()
	for i in 6:
		var a0 := deg_to_rad(60.0 * i - 30.0)
		var a1 := deg_to_rad(60.0 * (i + 1) - 30.0)
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		b.quad(o0 * radius, o1 * radius, o1 * (radius - width), o0 * (radius - width), Color.WHITE, Vector3.UP)
	return b.commit([null, null, null, null])

func _make_world() -> void:
	_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	_sky_mat = sky_mat
	sky_mat.sky_top_color = Color("4f9fe6")
	sky_mat.sky_horizon_color = Color("cfe9fb")
	sky_mat.ground_horizon_color = Color("cfe9fb")
	sky_mat.ground_bottom_color = Color("3d8fc9")
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	if _web_compat():
		# The web build's renderer lights much brighter from the sky, washing the map out.
		# A flat sky-coloured ambient at a third of the strength, a weaker sun and lower exposure
		# match the desktop look (checked side by side against Forward+).
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("cfe9fb")
		_ambient_scale = 0.33
		_sun_scale = 0.8
		env.tonemap_exposure = 0.6
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color("cfe9fb")
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	_env.environment = env
	add_child(_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(deg_to_rad(-52), deg_to_rad(-38), 0)
	_sun.light_color = Color("fff1d6")
	_sun.light_energy = 1.25
	_sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY  # light the map, but draw no sun disc in the sky
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.5
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_max_distance = 40.0
	add_child(_sun)

	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	plane.subdivide_width = 80
	plane.subdivide_depth = 80
	sea.mesh = plane
	var sea_mat := ShaderMaterial.new()
	sea_mat.shader = WATER_SHADER
	sea_mat.set_shader_parameter("deep", Color("1f74bd"))
	sea_mat.set_shader_parameter("shallow", Color("5cc0e8"))
	sea_mat.set_shader_parameter("alpha", 1.0)
	sea_mat.set_shader_parameter("wave_height", 0.05)
	sea.material_override = sea_mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.far = 200.0
	add_child(_cam)
	_cam.make_current()

## The web build runs on the Compatibility renderer, which lights the scene differently.
func _web_compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"
