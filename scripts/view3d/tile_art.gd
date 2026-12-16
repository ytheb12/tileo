class_name TileArt
extends RefCounted
## Builds the low-poly model for one hex tile: the chunky ground block, biome
## props (trees, rocks, cacti, crystals) and any building or mine on it.
## Everything is made from code out of simple shapes, so there are no art
## files to manage, and every tile is one mesh.

const R := 0.94          ## outer radius of a tile (1.0 = touching neighbours)
const TOP := 0.0         ## height of the tile's top face (tile node is moved)
const BOTTOM := -1.6     ## cliffs go down into the sea
const PROP_SCALE := 1.4  ## props and buildings are modelled small, then scaled up

const P := {
	"grass": {"top": Color("72c450"), "band": Color("4f9e3e"), "earth": Color("9a6a45")},
	"desert": {"top": Color("f3d58f"), "band": Color("e2b86a"), "earth": Color("c98f5a")},
	"snow": {"top": Color("e6eef5"), "band": Color("c9d6e3"), "earth": Color("8d9bb0")},
	"river": {"top": Color("72c450"), "band": Color("4f9e3e"), "earth": Color("9a6a45")},
	"hollow": {"top": Color("4b3460"), "band": Color("35244a"), "earth": Color("251a33")},
}
const WOOD := Color("8a5a36")
const WOOD_LIGHT := Color("b9844f")
const PLASTER := Color("f6ead2")
const STONE := Color("a9aeb8")
const STONE_DARK := Color("7c8290")
const ROOF_REDS := [Color("d9573f"), Color("c8463a"), Color("e0703f")]
const ROOF_BLUES := [Color("4f7fc9"), Color("3f6bb0")]
const WINDOW := Color("8a6a3a")   ## dim by day; the lamp material lights it at dusk

static var _rng := RandomNumberGenerator.new()

## Returns the model for `t`. `hall_level` picks the town hall's look.
## While a building goes up it rises out of the ground inside scaffolding.
static func build(t: Tile, hall_level: int, locked: bool, owned: bool, progress := 1.0) -> LowPoly:
	var b := LowPoly.new()
	_rng.seed = hash(t.coord) + 7
	var pal: Dictionary = P.get(t.biome, P.grass)
	_ground(b, t.biome, pal)
	b.post = Transform3D(Basis.from_scale(Vector3.ONE * PROP_SCALE), Vector3.ZERO)
	var busy := t.building != "" or t.feature != ""
	match t.biome:
		"grass": _grass_props(b, busy)
		"desert": _desert_props(b, busy)
		"snow": _snow_props(b, busy)
		"river": _river_props(b, busy)
		"hollow": _hollow_props(b, busy)
	var building := progress < 1.0
	if t.feature == "mine":
		_mine(b, t.feature_active, t.biome)
	if building and t.building != "":
		var rise := 0.15 + 0.85 * progress
		b.post = Transform3D(Basis.from_scale(Vector3(PROP_SCALE, PROP_SCALE * rise, PROP_SCALE)), Vector3.ZERO)
	match t.building:
		"town_hall": _town_hall(b, hall_level)
		"home": _homes(b)
		"farm": _farm(b)
		"workshop": _workshop(b)
		"market": _market(b)
		"shrine": _shrine(b, t.biome == "hollow")
		"dock": _dock(b)
		"guild": _guild(b)
		"lighthouse": _lighthouse(b)
		"cathedral": _cathedral(b, t.biome == "hollow")
		"mint": _mint(b)
		"monument": _monument(b)
	if building:
		b.post = Transform3D(Basis.from_scale(Vector3.ONE * PROP_SCALE), Vector3.ZERO)
		_scaffold(b, t.feature != "" and t.building == "")
	if locked:
		b.grade(0.35, 0.62, Color(0.5, 0.56, 0.7, 0.25))
	elif not owned:
		b.grade(0.8, 0.93)
	return b

# --- helpers -----------------------------------------------------------------

static func _xf(pos: Vector3, yaw := 0.0, s := Vector3.ONE, tilt := Vector3.ZERO) -> Transform3D:
	var basis := Basis(Vector3.UP, yaw) * Basis.from_euler(tilt) * Basis.from_scale(s)
	return Transform3D(basis, pos)

static func _corner(i: int, radius: float, y: float) -> Vector3:
	var a := deg_to_rad(60.0 * i - 30.0)
	return Vector3(cos(a) * radius, y, sin(a) * radius)

## A random spot on the tile, away from the centre if a building sits there.
static func _spot(busy: bool, min_r := 0.0, max_r := 0.5) -> Vector3:
	var lo := maxf(min_r, 0.36 if busy else 0.0)
	var a := _rng.randf() * TAU
	var d := sqrt(_rng.randf_range(lo * lo, max_r * max_r))
	return Vector3(cos(a) * d, TOP, sin(a) * d)

static func _vary(c: Color, amount := 0.08) -> Color:
	var k := _rng.randf_range(-amount, amount)
	return c.lightened(k) if k > 0.0 else c.darkened(-k)

static func _box(b: LowPoly, size: Vector3, pos: Vector3, col: Color, yaw := 0.0, bucket := LowPoly.MAIN) -> void:
	var m := BoxMesh.new()
	m.size = size
	b.add(m, _xf(pos + Vector3(0, size.y / 2.0, 0), yaw), col, 0.03, bucket, _rng)

static func _cyl(b: LowPoly, r_top: float, r_bot: float, h: float, pos: Vector3, col: Color, sides := 6, yaw := 0.0, bucket := LowPoly.MAIN, tilt := Vector3.ZERO) -> void:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = sides
	m.rings = 0
	m.cap_top = r_top > 0.0
	var xf := _xf(pos, yaw, Vector3.ONE, tilt)
	b.add(m, xf * Transform3D(Basis(), Vector3(0, h / 2.0, 0)), col, 0.05, bucket, _rng)

static func _ball(b: LowPoly, radius: float, pos: Vector3, col: Color, squash := Vector3.ONE, sides := 6, rings := 4, bucket := LowPoly.MAIN) -> void:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = sides
	m.rings = rings
	b.add(m, _xf(pos, _rng.randf() * TAU, squash), col, 0.07, bucket, _rng)

## A gable roof: a triangular prism, ridge along x.
static func _roof(b: LowPoly, size: Vector3, pos: Vector3, col: Color, yaw := 0.0) -> void:
	var m := PrismMesh.new()
	m.size = Vector3(size.z, size.y, size.x)
	b.add(m, _xf(pos + Vector3(0, size.y / 2.0, 0), yaw + PI / 2.0), col, 0.03, LowPoly.MAIN, _rng)

# --- ground ------------------------------------------------------------------

static func _ground(b: LowPoly, biome: String, pal: Dictionary) -> void:
	var top_c: Color = pal.top
	var band_c: Color = pal.band
	var earth_c: Color = pal.earth
	var rb := R - 0.07           # where the bevel starts
	var y_bevel := TOP - 0.05
	var y_band := TOP - 0.26
	# top face: centre, 6 mid points, 6 bevel corners, a little bumpy
	var centre := Vector3(0, TOP + _rng.randf_range(0.0, 0.03), 0)
	var mid: Array[Vector3] = []
	var cor: Array[Vector3] = []
	for i in 6:
		var a := deg_to_rad(60.0 * i)
		mid.append(Vector3(cos(a) * 0.48, TOP + _rng.randf_range(-0.015, 0.03), sin(a) * 0.48))
		cor.append(_corner(i, rb, TOP))
	var river := biome == "river"
	if not river:
		for i in 6:
			var j := (i + 1) % 6
			b.tri(centre, mid[i], mid[j], _vary(top_c, 0.04), Vector3.UP)
			b.tri(mid[i], cor[j], mid[j], _vary(top_c, 0.04), Vector3.UP)
			b.tri(mid[i], cor[i], cor[j], _vary(top_c, 0.04), Vector3.UP)
	else:
		_pond(b, cor, top_c, band_c)
	# bevel, grassy band, then cliff that narrows a bit as it goes down
	for i in 6:
		var j := (i + 1) % 6
		var out := _corner(i, 1.0, 0).lerp(_corner(j, 1.0, 0), 0.5).normalized()
		var o1 := _corner(i, R, y_bevel)
		var o2 := _corner(j, R, y_bevel)
		b.quad(cor[i], cor[j], o2, o1, _vary(top_c.darkened(0.06), 0.03), out + Vector3.UP)
		var d1 := _corner(i, R, y_band)
		var d2 := _corner(j, R, y_band)
		b.quad(o1, o2, d2, d1, _vary(band_c, 0.03), out)
		# little drips of turf over the cliff edge
		var e1 := _corner(i, R * 0.985, y_band - 0.06 - _rng.randf() * 0.08)
		var e2 := _corner(j, R * 0.985, y_band - 0.06 - _rng.randf() * 0.08)
		var em := d1.lerp(d2, 0.5) + Vector3(0, -0.02 - _rng.randf() * 0.1, 0)
		em = Vector3(em.x * 0.985, em.y, em.z * 0.985)
		var f1 := _corner(i, R * 0.97, BOTTOM)
		var f2 := _corner(j, R * 0.97, BOTTOM)
		b.tri(d1, d2, em, _vary(band_c.darkened(0.08), 0.03), out)
		b.tri(d1, em, e1, _vary(earth_c, 0.05), out)
		b.tri(d2, e2, em, _vary(earth_c, 0.05), out)
		b.quad(e1, em, f1.lerp(f2, 0.5), f1, _vary(earth_c, 0.06), out)
		b.quad(em, e2, f2, f1.lerp(f2, 0.5), _vary(earth_c.darkened(0.05), 0.06), out)

## River tiles: a grass rim around a sunken pond. Water goes in its own bucket.
static func _pond(b: LowPoly, cor: Array[Vector3], top_c: Color, band_c: Color) -> void:
	var inner: Array[Vector3] = []
	var bed: Array[Vector3] = []
	for i in 6:
		var a := deg_to_rad(60.0 * i - 30.0 + _rng.randf_range(-6, 6))
		var r := 0.6 + _rng.randf_range(-0.04, 0.04)
		inner.append(Vector3(cos(a) * r, TOP, sin(a) * r))
		bed.append(Vector3(cos(a) * r * 0.85, TOP - 0.2, sin(a) * r * 0.85))
	var sand := Color("e8d29a")
	for i in 6:
		var j := (i + 1) % 6
		b.quad(cor[i], cor[j], inner[j], inner[i], _vary(top_c, 0.04), Vector3.UP)
		b.quad(inner[i], inner[j], bed[j], bed[i], _vary(sand, 0.04), Vector3.UP)
		b.tri(Vector3(0, TOP - 0.22, 0), bed[i], bed[j], _vary(sand.darkened(0.15), 0.03), Vector3.UP)
		var w1 := Vector3(inner[i].x * 0.96, TOP - 0.07, inner[i].z * 0.96)
		var w2 := Vector3(inner[j].x * 0.96, TOP - 0.07, inner[j].z * 0.96)
		b.tri(Vector3(0, TOP - 0.07, 0), w1, w2, Color("5fb8e8"), Vector3.UP, LowPoly.WATER)

# --- biome props -------------------------------------------------------------

static func _tree(b: LowPoly, pos: Vector3, s: float) -> void:
	_cyl(b, 0.025 * s, 0.04 * s, 0.18 * s, pos, WOOD)
	var greens := [Color("4fae3f"), Color("63bf45"), Color("3f9a3a"), Color("7cc84a")]
	var g: Color = greens[_rng.randi() % greens.size()]
	_ball(b, 0.13 * s, pos + Vector3(0, 0.26 * s, 0), g, Vector3(1, 1.1, 1), 6, 3)
	if _rng.randf() < 0.5:
		_ball(b, 0.08 * s, pos + Vector3(0.06 * s, 0.36 * s, 0.02 * s), g.lightened(0.08), Vector3.ONE, 5, 3)

static func _pine(b: LowPoly, pos: Vector3, s: float, snowy: bool) -> void:
	_cyl(b, 0.02 * s, 0.03 * s, 0.1 * s, pos, WOOD)
	var g := Color("2f7d4f") if not snowy else Color("3d7a5e")
	for k in 3:
		var y := (0.07 + k * 0.1) * s
		var r := (0.15 - k * 0.035) * s
		_cyl(b, 0.0, r, 0.17 * s, pos + Vector3(0, y, 0), _vary(g, 0.05), 6, _rng.randf() * TAU)
		if snowy:
			_cyl(b, 0.0, r * 0.62, 0.08 * s, pos + Vector3(0, y + 0.1 * s, 0), Color("f4f8fb"), 6, _rng.randf() * TAU)

static func _rock(b: LowPoly, pos: Vector3, s: float, col := STONE) -> void:
	_ball(b, 0.07 * s, pos + Vector3(0, 0.02 * s, 0), _vary(col, 0.06), Vector3(1.2, 0.75, 1.0), 5, 2)

static func _grass_props(b: LowPoly, busy: bool) -> void:
	var trees := _rng.randi_range(2, 5) if not busy else _rng.randi_range(1, 3)
	for i in trees:
		_tree(b, _spot(busy, 0.15), _rng.randf_range(0.8, 1.25))
	for i in _rng.randi_range(1, 3):
		_ball(b, 0.05, _spot(busy) + Vector3(0, 0.025, 0), Color("5cb544"), Vector3(1.3, 0.8, 1.3), 5, 3)
	var flower_cols := [Color("ffffff"), Color("ffd84a"), Color("ff7aa8"), Color("b38cff")]
	for i in _rng.randi_range(3, 8):
		var p := _spot(busy)
		_box(b, Vector3(0.025, 0.03, 0.025), p, flower_cols[_rng.randi() % 4], _rng.randf())
	if _rng.randf() < 0.4:
		_rock(b, _spot(busy), 1.0)

static func _desert_props(b: LowPoly, busy: bool) -> void:
	for i in _rng.randi_range(1, 3):
		var p := _spot(busy, 0.15)
		var h := _rng.randf_range(0.22, 0.34)
		var green := Color("5c9e4a")
		_cyl(b, 0.035, 0.04, h, p, green, 6)
		if _rng.randf() < 0.8:
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			_cyl(b, 0.025, 0.025, 0.06, p + Vector3(0.045 * side, h * 0.45, 0), green, 5, 0.0, LowPoly.MAIN, Vector3(0, 0, -side * PI / 2))
			_cyl(b, 0.022, 0.025, 0.1, p + Vector3(0.09 * side, h * 0.45, 0), green, 5)
	for i in _rng.randi_range(1, 3):
		_rock(b, _spot(busy), _rng.randf_range(0.8, 1.6), Color("d39a62"))
	# a dune
	if not busy or _rng.randf() < 0.5:
		_ball(b, 0.16, _spot(busy, 0.2) + Vector3(0, -0.04, 0), Color("eccb80"), Vector3(1.6, 0.45, 1.0), 6, 3)

static func _snow_props(b: LowPoly, busy: bool) -> void:
	for i in (_rng.randi_range(2, 4) if not busy else _rng.randi_range(1, 2)):
		_pine(b, _spot(busy, 0.15), _rng.randf_range(0.8, 1.3), true)
	for i in _rng.randi_range(1, 2):
		_rock(b, _spot(busy), _rng.randf_range(1.0, 1.8), Color("b9c3d3"))
	if _rng.randf() < 0.5 and not busy:
		# a small icy peak
		var p := _spot(false, 0.25, 0.45)
		_cyl(b, 0.0, 0.2, 0.38, p, Color("9eabc0"), 5, _rng.randf() * TAU)
		_cyl(b, 0.0, 0.1, 0.19, p + Vector3(0, 0.19, 0), Color("f7fbff"), 5, _rng.randf() * TAU)

static func _river_props(b: LowPoly, busy: bool) -> void:
	for i in _rng.randi_range(2, 4):
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(0.08, 0.3)
		var p := Vector3(cos(a) * d, (TOP - 0.068) / PROP_SCALE, sin(a) * d)
		_cyl(b, 0.05, 0.05, 0.01, p, Color("4f9e3c"), 7)
	for i in _rng.randi_range(3, 6):
		var a := _rng.randf() * TAU
		var p := Vector3(cos(a) * 0.45, TOP, sin(a) * 0.45)
		_cyl(b, 0.0, 0.012, _rng.randf_range(0.1, 0.18), p, Color("7a9a3c"), 4)
	if _rng.randf() < 0.6:
		var a := _rng.randf() * TAU
		_tree(b, Vector3(cos(a) * 0.54, TOP, sin(a) * 0.54), 0.8)

static func _hollow_props(b: LowPoly, busy: bool) -> void:
	var crystal_cols := [Color("d36bff"), Color("7af0ff"), Color("ff6bd5")]
	for i in _rng.randi_range(2, 4):
		var p := _spot(busy, 0.15)
		var col: Color = crystal_cols[_rng.randi() % 3]
		var h := _rng.randf_range(0.16, 0.34)
		var tilt := Vector3(_rng.randf_range(-0.35, 0.35), 0, _rng.randf_range(-0.35, 0.35))
		_cyl(b, 0.0, 0.05, h, p, col, 4, _rng.randf() * TAU, LowPoly.GLOW, tilt)
		_cyl(b, 0.0, 0.03, h * 0.6, p + Vector3(0.05, 0, 0.03), col, 4, _rng.randf() * TAU, LowPoly.GLOW, tilt * -1.0)
	for i in _rng.randi_range(1, 2):
		# dead, twisted tree
		var p := _spot(busy, 0.2)
		var dark := Color("2b2033")
		_cyl(b, 0.015, 0.035, 0.26, p, dark, 5)
		_cyl(b, 0.006, 0.015, 0.14, p + Vector3(0, 0.18, 0), dark, 4, _rng.randf() * TAU, LowPoly.MAIN, Vector3(0.7, 0, 0.3))
		_cyl(b, 0.006, 0.015, 0.12, p + Vector3(0, 0.14, 0), dark, 4, _rng.randf() * TAU, LowPoly.MAIN, Vector3(-0.6, 0, -0.5))
	for i in 2:
		_rock(b, _spot(busy), 1.2, Color("3a2d47"))

# --- construction ------------------------------------------------------------

## Wooden scaffolding, a stack of planks and a few stones. For a mine being
## opened it stands in front of the entrance instead of around the middle.
static func _scaffold(b: LowPoly, at_mine: bool) -> void:
	var centre := Vector3(0, TOP, 0.2) if at_mine else Vector3(0, TOP, 0)
	var half := 0.12 if at_mine else 0.22
	var h := 0.22 if at_mine else 0.38
	var pole := Color("c99a5c")
	for x in [-half, half]:
		for z in [-half, half]:
			_box(b, Vector3(0.018, h, 0.018), centre + Vector3(x, 0, z), pole)
	for y in [h * 0.45, h * 0.95]:
		for z in [-half, half]:
			_box(b, Vector3(half * 2.0 + 0.03, 0.014, 0.014), centre + Vector3(0, y, z), pole)
		for x in [-half, half]:
			_box(b, Vector3(0.014, 0.014, half * 2.0 + 0.03), centre + Vector3(x, y, 0), pole)
	# a diagonal brace on the front
	var brace := BoxMesh.new()
	brace.size = Vector3(0.012, h * 1.3, 0.012)
	b.add(brace, _xf(centre + Vector3(0, h * 0.5, half), 0.0, Vector3.ONE, Vector3(0, 0, 0.75)), pole, 0.02, LowPoly.MAIN, _rng)
	# planks and stones waiting to be used
	var pile := centre + Vector3(half + 0.12, 0, half * 0.3)
	for i in 3:
		_box(b, Vector3(0.18, 0.018, 0.04), pile + Vector3(0, i * 0.018, (i % 2) * 0.03), WOOD_LIGHT, 0.3)
	_rock(b, pile + Vector3(-0.02, 0, -0.12), 0.6)
	_rock(b, pile + Vector3(0.05, 0, -0.1), 0.5)

## A post with a lamp that lights up at dusk.
static func _lantern(b: LowPoly, pos: Vector3) -> void:
	_cyl(b, 0.007, 0.009, 0.16, pos, Color("4a3a30"), 4)
	_box(b, Vector3(0.03, 0.035, 0.03), pos + Vector3(0, 0.155, 0), Color("c9a060"), 0.0, LowPoly.LAMP)
	_cyl(b, 0.0, 0.025, 0.02, pos + Vector3(0, 0.19, 0), Color("4a3a30"), 4, PI / 4)

# --- buildings ---------------------------------------------------------------

static func _house(b: LowPoly, pos: Vector3, yaw: float, s: float, roof: Color) -> void:
	var w := 0.2 * s
	var d := 0.16 * s
	var h := 0.13 * s
	_box(b, Vector3(w, h, d), pos, PLASTER, yaw)
	_roof(b, Vector3(w + 0.04 * s, 0.11 * s, d + 0.05 * s), pos + Vector3(0, h, 0), roof, yaw)
	var door := Basis(Vector3.UP, yaw) * Vector3(0, 0, d / 2.0 + 0.002)
	_box(b, Vector3(0.04 * s, 0.07 * s, 0.01), pos + door, WOOD, yaw)
	for side in [-1.0, 1.0]:
		var win := Basis(Vector3.UP, yaw) * Vector3(side * w * 0.3, h * 0.35, d / 2.0 + 0.003)
		_box(b, Vector3(0.03 * s, 0.035 * s, 0.008), pos + win, WINDOW, yaw, LowPoly.LAMP)
	var chim := Basis(Vector3.UP, yaw) * Vector3(w * 0.28, h + 0.03 * s, 0)
	_box(b, Vector3(0.035 * s, 0.1 * s, 0.035 * s), pos + chim, STONE_DARK, yaw)

static func _town_hall(b: LowPoly, level: int) -> void:
	var base := Vector3(0, TOP, 0)
	# stone plinth and steps
	_cyl(b, 0.36, 0.4, 0.06, base, STONE, 6, PI / 6)
	_box(b, Vector3(0.14, 0.03, 0.08), base + Vector3(0, 0, 0.38), STONE)
	var top := base + Vector3(0, 0.06, 0)
	var roof: Color = ROOF_REDS[0]
	_box(b, Vector3(0.38, 0.2, 0.28), top, PLASTER)
	# timber frame stripes
	for x in [-0.17, 0.0, 0.17]:
		_box(b, Vector3(0.02, 0.2, 0.285), top + Vector3(x, 0, 0), WOOD)
	_roof(b, Vector3(0.44, 0.18, 0.34), top + Vector3(0, 0.2, 0), roof)
	_box(b, Vector3(0.08, 0.12, 0.01), top + Vector3(0, 0, 0.142), WOOD)
	for x in [-0.1, 0.1]:
		_box(b, Vector3(0.05, 0.06, 0.01), top + Vector3(x, 0.08, 0.142), WINDOW, 0.0, LowPoly.LAMP)
	# a tower that grows with each upgrade
	var tower_h := 0.2 + 0.1 * level
	var tp := top + Vector3(0.24, 0, -0.08)
	_cyl(b, 0.08, 0.09, tower_h, tp, STONE, 6)
	_box(b, Vector3(0.03, 0.05, 0.01), tp + Vector3(0, tower_h * 0.7, 0.088), WINDOW, 0.0, LowPoly.LAMP)
	_cyl(b, 0.0, 0.12, 0.18, tp + Vector3(0, tower_h, 0), roof, 6)
	_cyl(b, 0.005, 0.005, 0.12, tp + Vector3(0, tower_h + 0.16, 0), WOOD, 4)
	_box(b, Vector3(0.08, 0.045, 0.006), tp + Vector3(0.04, tower_h + 0.22, 0), Color("ffd34d"))
	if level >= 2:
		var t2 := top + Vector3(-0.24, 0, -0.08)
		_cyl(b, 0.065, 0.075, tower_h * 0.8, t2, STONE, 6)
		_cyl(b, 0.0, 0.1, 0.15, t2 + Vector3(0, tower_h * 0.8, 0), roof, 6)
	if level >= 3:
		# walls with crenellations around the plinth
		for i in 6:
			var c1 := _corner(i, 0.42, 0)
			var c2 := _corner((i + 1) % 6, 0.42, 0)
			if i == 1:
				continue  # gate side
			var mid := c1.lerp(c2, 0.5)
			var yaw := atan2(-(c2 - c1).z, (c2 - c1).x)
			_box(b, Vector3(0.4, 0.08, 0.04), base + mid, STONE_DARK, yaw)
	if level >= 4:
		_cyl(b, 0.0, 0.07, 0.25, top + Vector3(0, 0.38, 0), Color("ffd34d"), 6, 0, LowPoly.GLOW)

static func _homes(b: LowPoly) -> void:
	var roof: Color = ROOF_REDS[_rng.randi() % ROOF_REDS.size()] if _rng.randf() < 0.6 else ROOF_BLUES[_rng.randi() % 2]
	_house(b, Vector3(-0.14, TOP, 0.08), 0.3, 1.1, roof)
	_house(b, Vector3(0.18, TOP, -0.1), -0.4, 0.95, ROOF_REDS[_rng.randi() % ROOF_REDS.size()])
	_house(b, Vector3(0.05, TOP, -0.33), 0.1, 0.8, roof)
	# path, a lantern and a fence
	_box(b, Vector3(0.06, 0.006, 0.4), Vector3(0.02, TOP, 0.3), Color("d8c08a"), 0.2)
	_lantern(b, Vector3(0.1, TOP, 0.3))
	for i in 5:
		_box(b, Vector3(0.015, 0.05, 0.015), Vector3(-0.42 + i * 0.07, TOP, 0.32), WOOD_LIGHT)
	_box(b, Vector3(0.3, 0.012, 0.01), Vector3(-0.28, TOP + 0.035, 0.32), WOOD_LIGHT)

static func _farm(b: LowPoly) -> void:
	var soil := Color("8b5a3a")
	var crops := [Color("f2c94c"), Color("e8b93a")]
	_box(b, Vector3(0.62, 0.02, 0.42), Vector3(-0.05, TOP, 0.08), soil, 0.15)
	var basis := Basis(Vector3.UP, 0.15)
	for i in 6:
		var off := basis * Vector3(-0.32 + i * 0.11 + 0.0, 0, 0)
		var p := Vector3(-0.05, TOP + 0.02, 0.08) + off
		_box(b, Vector3(0.06, 0.06, 0.38), p, crops[i % 2], 0.15)
	# barn
	var barn := Vector3(0.12, TOP, -0.36)
	_box(b, Vector3(0.22, 0.14, 0.16), barn, Color("c8463a"), -0.1)
	_roof(b, Vector3(0.26, 0.1, 0.2), barn + Vector3(0, 0.14, 0), Color("6b4a3a"), -0.1)
	_box(b, Vector3(0.07, 0.09, 0.01), barn + Basis(Vector3.UP, -0.1) * Vector3(0, 0, 0.082), Color("f6ead2"), -0.1)
	# haystack
	_ball(b, 0.06, Vector3(-0.3, TOP + 0.03, -0.3), Color("f2c94c"), Vector3(1, 0.9, 1), 6, 3)

static func _workshop(b: LowPoly) -> void:
	var p := Vector3(0, TOP, 0)
	_box(b, Vector3(0.36, 0.17, 0.26), p, Color("b98a5e"), 0.2)
	_roof(b, Vector3(0.4, 0.12, 0.3), p + Vector3(0, 0.17, 0), Color("5b6270"), 0.2)
	var bas := Basis(Vector3.UP, 0.2)
	_cyl(b, 0.035, 0.045, 0.32, p + bas * Vector3(0.12, 0, -0.08), STONE_DARK, 6)
	_box(b, Vector3(0.06, 0.05, 0.01), p + bas * Vector3(0.11, 0.07, 0.132), WINDOW, 0.2, LowPoly.LAMP)
	# gear on the front wall
	var g := p + bas * Vector3(-0.05, 0.12, 0.14)
	_cyl(b, 0.06, 0.06, 0.02, g, Color("e0a33a"), 8, 0.2, LowPoly.MAIN, Vector3(PI / 2, 0, 0))
	for i in 8:
		var a := TAU * i / 8.0
		var tooth := bas * Vector3(cos(a) * 0.07, sin(a) * 0.07, 0.01)
		_box(b, Vector3(0.025, 0.025, 0.02), g + tooth - Vector3(0, 0.0125, 0), Color("e0a33a"), 0.2)
	# crates and logs
	_box(b, Vector3(0.07, 0.07, 0.07), p + bas * Vector3(0.25, 0, 0.18), WOOD_LIGHT, 0.5)
	_box(b, Vector3(0.06, 0.06, 0.06), p + bas * Vector3(0.3, 0, 0.08), WOOD_LIGHT, 0.1)
	for i in 3:
		_cyl(b, 0.025, 0.025, 0.2, p + bas * Vector3(-0.3, 0.025 + i * 0.045, 0.12 + (i % 2) * 0.02), WOOD, 6, 0.2, LowPoly.MAIN, Vector3(PI / 2, 0, 0))

static func _market(b: LowPoly) -> void:
	var stripes := [[Color("e8574a"), Color("fff4e0")], [Color("4f7fc9"), Color("fff4e0")], [Color("f2c94c"), Color("fff4e0")]]
	var spots := [Vector3(-0.2, TOP, 0.1), Vector3(0.18, TOP, 0.14), Vector3(0.0, TOP, -0.22)]
	var yaws := [0.5, -0.4, 0.0]
	for i in 3:
		var p: Vector3 = spots[i]
		var yaw: float = yaws[i]
		var bas := Basis(Vector3.UP, yaw)
		_box(b, Vector3(0.2, 0.07, 0.1), p, WOOD_LIGHT, yaw)  # counter
		for x in [-0.09, 0.09]:
			_box(b, Vector3(0.015, 0.17, 0.015), p + bas * Vector3(x, 0, -0.05), WOOD, yaw)
			_box(b, Vector3(0.015, 0.14, 0.015), p + bas * Vector3(x, 0, 0.05), WOOD, yaw)
		for s in 4:
			var col: Color = stripes[i][s % 2]
			_box(b, Vector3(0.055, 0.012, 0.15), p + bas * Vector3(-0.0825 + s * 0.055, 0.155, 0.0), col, yaw)
		# goods on the counter
		for k in 3:
			_ball(b, 0.02, p + bas * Vector3(-0.06 + k * 0.06, 0.085, 0.0), [Color("ff7a4a"), Color("8fd14f"), Color("ffd84a")][k], Vector3.ONE, 5, 3)
	_box(b, Vector3(0.06, 0.06, 0.06), Vector3(0.3, TOP, -0.1), WOOD_LIGHT, 0.3)
	_cyl(b, 0.035, 0.03, 0.07, Vector3(-0.32, TOP, -0.15), WOOD, 6)
	_lantern(b, Vector3(0.0, TOP, 0.32))

static func _shrine(b: LowPoly, hollow: bool) -> void:
	var stone := STONE if not hollow else Color("5b4a6e")
	var p := Vector3(0, TOP, 0)
	_cyl(b, 0.26, 0.3, 0.05, p, stone, 6)
	_cyl(b, 0.2, 0.24, 0.04, p + Vector3(0, 0.05, 0), stone.lightened(0.1), 6)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4
		_cyl(b, 0.025, 0.03, 0.22, p + Vector3(cos(a) * 0.14, 0.09, sin(a) * 0.14), PLASTER if not hollow else Color("8a76a3"), 6)
	_cyl(b, 0.0, 0.24, 0.12, p + Vector3(0, 0.31, 0), Color("4f7fc9") if not hollow else Color("2b2033"), 4, PI / 4)
	var orb := Color("ffe27a") if not hollow else Color("d36bff")
	_ball(b, 0.045, p + Vector3(0, 0.18, 0), orb, Vector3.ONE, 6, 4, LowPoly.GLOW)

static func _dock(b: LowPoly) -> void:
	var yaw := _rng.randf() * TAU
	var bas := Basis(Vector3.UP, yaw)
	var start := bas * Vector3(0, 0, 0.52)
	for i in 6:
		var p := Vector3(start.x, TOP - 0.025, start.z) + bas * Vector3(0, 0, -0.08 * i)
		_box(b, Vector3(0.16, 0.02, 0.085), p, WOOD_LIGHT if i % 2 == 0 else WOOD_LIGHT.darkened(0.08), yaw)
	for z in [0.45, 0.25, 0.1]:
		for x in [-0.08, 0.08]:
			_cyl(b, 0.012, 0.012, 0.1, Vector3(0, TOP - 0.11, 0) + bas * Vector3(x, 0, z), WOOD, 5)
	# little sailing boat
	var boat := Vector3(0, TOP - 0.065, 0) + bas * Vector3(0.16, 0, -0.06)
	_box(b, Vector3(0.1, 0.04, 0.24), boat, Color("fff4e0"), yaw)
	_box(b, Vector3(0.11, 0.015, 0.25), boat + Vector3(0, 0.03, 0), Color("4f7fc9"), yaw)
	_cyl(b, 0.006, 0.006, 0.26, boat + Vector3(0, 0.04, 0), WOOD, 4)
	var sail := PrismMesh.new()
	sail.size = Vector3(0.16, 0.2, 0.006)
	sail.left_to_right = 0.0
	b.add(sail, _xf(boat + Vector3(0, 0.17, 0) + bas * Vector3(0, 0, -0.08), yaw + PI / 2), Color("fffaf0"), 0.02, LowPoly.MAIN, _rng)

# --- buildings that need a bigger town hall -----------------------------------

static func _guild(b: LowPoly) -> void:
	var p := Vector3(-0.02, TOP, 0.02)
	var yaw := 0.25
	var bas := Basis(Vector3.UP, yaw)
	_box(b, Vector3(0.44, 0.04, 0.32), p, STONE, yaw)
	_box(b, Vector3(0.4, 0.2, 0.28), p + Vector3(0, 0.04, 0), Color("e9d3a8"), yaw)
	for x in [-0.19, -0.06, 0.06, 0.19]:
		_box(b, Vector3(0.025, 0.2, 0.29), p + Vector3(0, 0.04, 0) + bas * Vector3(x, 0, 0), WOOD, yaw)
	_roof(b, Vector3(0.46, 0.16, 0.34), p + Vector3(0, 0.24, 0), Color("4f7fc9"), yaw)
	for x in [-0.125, 0.0, 0.125]:
		_box(b, Vector3(0.05, 0.06, 0.01), p + bas * Vector3(x, 0.12, 0.142), WINDOW, yaw, LowPoly.LAMP)
	# guild banner on a pole, anvil out front
	var pole := p + bas * Vector3(0.27, 0, 0.18)
	_cyl(b, 0.008, 0.008, 0.36, pole, WOOD, 4)
	_box(b, Vector3(0.006, 0.12, 0.08), pole + Vector3(0, 0.22, 0) + bas * Vector3(0, 0, 0.045), Color("e8574a"), yaw)
	var anvil := p + bas * Vector3(-0.08, 0, 0.26)
	_box(b, Vector3(0.05, 0.05, 0.04), anvil, STONE_DARK, yaw)
	_box(b, Vector3(0.1, 0.025, 0.05), anvil + Vector3(0, 0.05, 0), Color("5b6270"), yaw)
	_box(b, Vector3(0.07, 0.07, 0.07), p + bas * Vector3(0.12, 0, 0.27), WOOD_LIGHT, yaw + 0.4)

static func _lighthouse(b: LowPoly) -> void:
	# stands on a rocky islet in the middle of the pond
	var p := Vector3(0, TOP - 0.05, 0)
	_ball(b, 0.14, p, Color("9a9590"), Vector3(1.3, 0.6, 1.2), 6, 3)
	var base := p + Vector3(0, 0.05, 0)
	var h := 0.12
	for i in 4:
		var col := Color("f6ead2") if i % 2 == 0 else Color("d9573f")
		_cyl(b, 0.065 - (i + 1) * 0.006, 0.065 - i * 0.006, h, base + Vector3(0, i * h, 0), col, 8)
	var top := base + Vector3(0, 4 * h, 0)
	_cyl(b, 0.05, 0.05, 0.015, top, STONE_DARK, 8)
	_cyl(b, 0.035, 0.035, 0.06, top + Vector3(0, 0.015, 0), Color("fff1a8"), 8, 0.0, LowPoly.GLOW)
	_cyl(b, 0.0, 0.055, 0.06, top + Vector3(0, 0.075, 0), Color("d9573f"), 8)

static func _cathedral(b: LowPoly, hollow: bool) -> void:
	var wall := Color("ece4d6") if not hollow else Color("8a76a3")
	var roof := Color("5b6270") if not hollow else Color("2b2033")
	var p := Vector3(0.0, TOP, 0.06)
	_box(b, Vector3(0.24, 0.2, 0.48), p, wall)
	_roof(b, Vector3(0.28, 0.16, 0.5), p + Vector3(0, 0.2, 0), roof, PI / 2)
	# transept
	_box(b, Vector3(0.44, 0.16, 0.16), p + Vector3(0, 0, -0.06), wall)
	_roof(b, Vector3(0.48, 0.12, 0.2), p + Vector3(0, 0.16, -0.06), roof)
	# tall spire at the front
	var tower := p + Vector3(0, 0, 0.28)
	_box(b, Vector3(0.14, 0.42, 0.14), tower, wall)
	_cyl(b, 0.0, 0.11, 0.3, tower + Vector3(0, 0.42, 0), roof, 4, PI / 4)
	_box(b, Vector3(0.008, 0.08, 0.008), tower + Vector3(0, 0.72, 0), Color("ffd34d"))
	_box(b, Vector3(0.05, 0.008, 0.008), tower + Vector3(0, 0.77, 0), Color("ffd34d"))
	for z in [-0.15, 0.0, 0.15]:
		for x in [-0.122, 0.122]:
			_box(b, Vector3(0.008, 0.08, 0.04), p + Vector3(x, 0.07, z), WINDOW, 0.0, LowPoly.LAMP)
	# glowing rose window and door
	_cyl(b, 0.035, 0.035, 0.01, tower + Vector3(0, 0.26, 0.071), Color("ffb84a") if not hollow else Color("d36bff"), 8, 0.0, LowPoly.GLOW, Vector3(PI / 2, 0, 0))
	_box(b, Vector3(0.06, 0.1, 0.01), tower + Vector3(0, 0, 0.071), WOOD)

static func _mint(b: LowPoly) -> void:
	var p := Vector3(0, TOP, -0.04)
	_box(b, Vector3(0.46, 0.05, 0.34), p, STONE)
	_box(b, Vector3(0.42, 0.03, 0.3), p + Vector3(0, 0.05, 0), STONE.lightened(0.1))
	_box(b, Vector3(0.36, 0.18, 0.2), p + Vector3(0, 0.08, -0.04), Color("efe6d4"))
	for x in [-0.15, -0.05, 0.05, 0.15]:
		_cyl(b, 0.02, 0.022, 0.18, p + Vector3(x, 0.08, 0.1), Color("f6f0e2"), 6)
	_box(b, Vector3(0.42, 0.04, 0.3), p + Vector3(0, 0.26, 0), STONE)
	_roof(b, Vector3(0.42, 0.1, 0.3), p + Vector3(0, 0.3, 0), STONE.lightened(0.05))
	# stacks of coins out front
	for i in 3:
		var stack := Vector3(-0.12 + i * 0.12, TOP, 0.3)
		for k in 2 + i:
			_cyl(b, 0.03, 0.03, 0.012, stack + Vector3(0, k * 0.013, 0), Color("ffcf4a"), 8, 0.0, LowPoly.GLOW)

static func _monument(b: LowPoly) -> void:
	var p := Vector3(0, TOP, 0)
	_cyl(b, 0.36, 0.4, 0.05, p, STONE, 6, PI / 6)
	_cyl(b, 0.26, 0.3, 0.05, p + Vector3(0, 0.05, 0), STONE.lightened(0.08), 6, PI / 6)
	_box(b, Vector3(0.14, 0.12, 0.14), p + Vector3(0, 0.1, 0), STONE_DARK)
	_cyl(b, 0.03, 0.07, 0.62, p + Vector3(0, 0.22, 0), Color("f3ecdc"), 4, PI / 4)
	_cyl(b, 0.0, 0.05, 0.1, p + Vector3(0, 0.84, 0), Color("ffd34d"), 4, PI / 4, LowPoly.GLOW)
	for i in 6:
		var a := TAU * i / 6.0
		_cyl(b, 0.012, 0.012, 0.05, p + Vector3(cos(a) * 0.32, 0.05, sin(a) * 0.32), WOOD, 4)
		_ball(b, 0.018, p + Vector3(cos(a) * 0.32, 0.11, sin(a) * 0.32), Color("ffb347"), Vector3.ONE, 5, 3, LowPoly.GLOW)

static func _mine(b: LowPoly, active: bool, biome: String) -> void:
	var rock := Color("8f8a86") if biome != "snow" else Color("a7b2c4")
	if biome == "desert":
		rock = Color("c08a5c")
	var p := Vector3(0.0, TOP, -0.05)
	_ball(b, 0.3, p + Vector3(0, 0.02, -0.08), rock, Vector3(1.2, 0.85, 0.9), 6, 3)
	_ball(b, 0.18, p + Vector3(0.22, 0.0, 0.05), rock.darkened(0.08), Vector3(1, 0.8, 1), 5, 3)
	_ball(b, 0.15, p + Vector3(-0.24, 0.0, 0.02), rock.lightened(0.05), Vector3(1, 0.8, 1), 5, 3)
	if biome == "snow":
		_ball(b, 0.18, p + Vector3(0, 0.2, -0.12), Color("f4f8fb"), Vector3(1.2, 0.5, 0.9), 6, 3)
	# entrance with timber frame
	var door := p + Vector3(0, 0, 0.2)
	_box(b, Vector3(0.14, 0.15, 0.06), door, Color("1d1a22"))
	_box(b, Vector3(0.02, 0.17, 0.02), door + Vector3(-0.08, 0, 0.03), WOOD)
	_box(b, Vector3(0.02, 0.17, 0.02), door + Vector3(0.08, 0, 0.03), WOOD)
	_box(b, Vector3(0.2, 0.025, 0.03), door + Vector3(0, 0.165, 0.03), WOOD)
	# rails and a cart
	for x in [-0.035, 0.035]:
		_box(b, Vector3(0.01, 0.01, 0.32), Vector3(x, TOP, 0.38), Color("6b6f78"))
	for i in 4:
		_box(b, Vector3(0.11, 0.008, 0.02), Vector3(0, TOP, 0.25 + i * 0.08), WOOD)
	var cart := Vector3(0, TOP + 0.01, 0.42)
	_box(b, Vector3(0.1, 0.06, 0.12), cart, Color("6b6f78"))
	if active:
		for k in 4:
			_ball(b, 0.02, cart + Vector3(-0.03 + (k % 2) * 0.05, 0.065, -0.03 + (k / 2) * 0.05), Color("ffcf4a"), Vector3.ONE, 5, 2, LowPoly.GLOW)
		_cyl(b, 0.004, 0.004, 0.1, door + Vector3(0.11, 0.1, 0.05), WOOD, 4)
		_ball(b, 0.022, door + Vector3(0.11, 0.21, 0.05), Color("ffb347"), Vector3.ONE, 5, 3, LowPoly.GLOW)
	else:
		# boarded up until you pay to open it
		_box(b, Vector3(0.16, 0.025, 0.01), door + Vector3(0, 0.05, 0.035), WOOD_LIGHT, 0.2)
		_box(b, Vector3(0.16, 0.025, 0.01), door + Vector3(0, 0.1, 0.035), WOOD_LIGHT, -0.2)
