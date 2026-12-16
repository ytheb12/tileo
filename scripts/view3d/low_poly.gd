class_name LowPoly
extends RefCounted
## Collects flat-shaded, vertex-coloured triangles and bakes them into one
## ArrayMesh. Everything on a tile goes into one builder, so a tile is a single
## draw call (two if it has glowing bits). Cheap enough for a modest laptop.

enum { MAIN, GLOW, WATER, LAMP }   ## buckets: solid, always glowing (crystals), water, lit at dusk (windows)

var _v: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
var _c: Array[PackedColorArray] = [PackedColorArray(), PackedColorArray(), PackedColorArray(), PackedColorArray()]
## Applied to every point added after it is set (used to scale props up).
var post := Transform3D.IDENTITY

## Adds one triangle. With `outward` set, the winding is fixed so the face
## points that way.
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, outward := Vector3.ZERO, bucket := MAIN) -> void:
	a = post * a
	b = post * b
	c = post * c
	if outward != Vector3.ZERO and _normal(a, b, c).dot(outward) < 0.0:
		var t := b
		b = c
		c = t
	_v[bucket].append_array([a, b, c])
	_c[bucket].append_array([col, col, col])

func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, outward := Vector3.ZERO, bucket := MAIN) -> void:
	tri(a, b, c, col, outward, bucket)
	tri(a, c, d, col, outward, bucket)

## Copies a primitive mesh (BoxMesh, CylinderMesh, SphereMesh...) in, faceted.
## `vary` darkens or lightens each face a little for the hand-made look.
func add(m: PrimitiveMesh, xf: Transform3D, col: Color, vary := 0.04, bucket := MAIN, rng: RandomNumberGenerator = null) -> void:
	var arr := m.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var n := idx.size() if not idx.is_empty() else v.size()
	for i in range(0, n, 3):
		var a := v[idx[i]] if not idx.is_empty() else v[i]
		var b := v[idx[i + 1]] if not idx.is_empty() else v[i + 1]
		var c := v[idx[i + 2]] if not idx.is_empty() else v[i + 2]
		var fc := col
		if vary > 0.0:
			var k := (rng.randf() if rng else randf()) * 2.0 - 1.0
			fc = col.lightened(k * vary) if k > 0.0 else col.darkened(-k * vary)
		tri(xf * a, xf * b, xf * c, fc, Vector3.ZERO, bucket)

## Fades the solid colours, e.g. for land you can't reach yet.
func grade(saturation: float, value: float, tint := Color(0, 0, 0, 0)) -> void:
	var c := _c[MAIN]
	for i in c.size():
		var col := c[i]
		col = Color.from_hsv(col.h, col.s * saturation, col.v * value)
		c[i] = col.lerp(Color(tint, 1.0), tint.a)
	_c[MAIN] = c

## Bakes into one mesh, one surface per non-empty bucket; mats[i] goes with bucket i.
func commit(mats: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for i in _v.size():
		if not _v[i].is_empty():
			_surface(mesh, _v[i], _c[i], mats[i])
	return mesh

static func _normal(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a).normalized()

static func _surface(mesh: ArrayMesh, v: PackedVector3Array, c: PackedColorArray, mat: Material) -> void:
	var nrm := PackedVector3Array()
	nrm.resize(v.size())
	for i in range(0, v.size(), 3):
		var n := _normal(v[i], v[i + 1], v[i + 2])
		nrm[i] = n
		nrm[i + 1] = n
		nrm[i + 2] = n
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = c
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
