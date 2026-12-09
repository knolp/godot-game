class_name GeoBuilder
extends RefCounted
## Accumulates coloured, textured quads and merges them into one ArrayMesh (the browser version's Builder).

var p := PackedVector3Array()
var n := PackedVector3Array()
var u := PackedVector2Array()
var c := PackedColorArray()
var idx := PackedInt32Array()

func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, nrm: Vector3, u0: float, v0: float, u1: float, v1: float, colr: Color) -> void:
	var s := p.size()
	p.append(a); p.append(b); p.append(cc); p.append(d)
	for k in 4:
		n.append(nrm); c.append(colr)
	# texture V runs downward in Godot, upward in the original
	u.append(Vector2(u0, -v0)); u.append(Vector2(u1, -v0)); u.append(Vector2(u1, -v1)); u.append(Vector2(u0, -v1))
	# Godot treats clockwise as front-facing: reverse the original winding
	idx.append(s); idx.append(s + 2); idx.append(s + 1)
	idx.append(s); idx.append(s + 3); idx.append(s + 2)

func tri(a: Vector3, b: Vector3, cc: Vector3, nrm: Vector3, colr: Color) -> void:
	var s := p.size()
	p.append(a); p.append(b); p.append(cc)
	for k in 3:
		n.append(nrm); c.append(colr); u.append(Vector2.ZERO)
	idx.append(s); idx.append(s + 2); idx.append(s + 1)

## A flat polygon (3 or 4 points) facing roughly toward `out`; winding is sorted out here.
func face(pts: Array, out: Vector3, colr: Color) -> void:
	var a: Vector3 = pts[0]
	var nrm: Vector3 = (pts[1] - a).cross(pts[2] - a).normalized()
	if nrm.dot(out) < 0:
		pts = pts.duplicate()
		pts.reverse()
		a = pts[0]
		nrm = -nrm
	if pts.size() == 3: tri(pts[0], pts[1], pts[2], nrm, colr)
	else: quad(pts[0], pts[1], pts[2], pts[3], nrm, 0, 0, 1, 1, colr)

## A triangle with its own normal at each corner (smooth shading on curved things: boulders),
## turned to face `out` like face().
func smooth_tri(a: Vector3, b: Vector3, cc: Vector3, na: Vector3, nb: Vector3, nc: Vector3, out: Vector3, colr: Color) -> void:
	if (b - a).cross(cc - a).dot(out) < 0:
		var t := b; b = cc; cc = t
		var tn := nb; nb = nc; nc = tn
	var s := p.size()
	p.append(a); p.append(b); p.append(cc)
	n.append(na); n.append(nb); n.append(nc)
	for k in 3:
		c.append(colr); u.append(Vector2.ZERO)
	idx.append(s); idx.append(s + 2); idx.append(s + 1)

## A pitched roof over the rectangle, ridge along x (or z), with gable ends in the wall colour.
func gable(x0: float, z0: float, x1: float, z1: float, y: float, h: float, ov: float, roof: Color, wall: Color, along_x: bool) -> void:
	# roofs get the tiles / sheet-metal finish of the city shader unless the caller chose another
	if roof.a > 0.97: roof.a = City.FINISH["roof"]
	if along_x:
		var zm := (z0 + z1) / 2
		var A := Vector3(x0 - ov, y - ov * 0.5, z0 - ov); var B := Vector3(x1 + ov, y - ov * 0.5, z0 - ov)
		var C := Vector3(x1 + ov, y - ov * 0.5, z1 + ov); var Dd := Vector3(x0 - ov, y - ov * 0.5, z1 + ov)
		var R0 := Vector3(x0 - ov, y + h, zm); var R1 := Vector3(x1 + ov, y + h, zm)
		face([A, B, R1, R0], Vector3(0, 1, -1), roof)
		face([Dd, C, R1, R0], Vector3(0, 1, 1), roof)
		_under([A, B, R1, R0], roof)
		_under([Dd, C, R1, R0], roof)
		face([Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x0, y + h, zm)], Vector3.LEFT, wall)
		face([Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x1, y + h, zm)], Vector3.RIGHT, wall)
	else:
		var xm := (x0 + x1) / 2
		var A := Vector3(x0 - ov, y - ov * 0.5, z0 - ov); var B := Vector3(x0 - ov, y - ov * 0.5, z1 + ov)
		var C := Vector3(x1 + ov, y - ov * 0.5, z1 + ov); var Dd := Vector3(x1 + ov, y - ov * 0.5, z0 - ov)
		var R0 := Vector3(xm, y + h, z0 - ov); var R1 := Vector3(xm, y + h, z1 + ov)
		face([A, B, R1, R0], Vector3(-1, 1, 0), roof)
		face([Dd, C, R1, R0], Vector3(1, 1, 0), roof)
		_under([A, B, R1, R0], roof)
		_under([Dd, C, R1, R0], roof)
		face([Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(xm, y + h, z0)], Vector3.FORWARD, wall)
		face([Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(xm, y + h, z1)], Vector3.BACK, wall)

## The underside of a roof plane (the eaves, seen from below), a hand's breadth under it.
func _under(q: Array, roof: Color) -> void:
	var dn := Vector3(0, -0.12, 0)
	face([q[0] + dn, q[1] + dn, q[2] + dn, q[3] + dn], Vector3.DOWN, roof.darkened(0.45))

## A four-sided spire.
func pyramid(cx: float, cz: float, hw: float, y: float, h: float, colr: Color) -> void:
	if colr.a > 0.97: colr.a = City.FINISH["roof"]
	var t := Vector3(cx, y + h, cz)
	var q := [Vector3(cx - hw, y, cz - hw), Vector3(cx + hw, y, cz - hw), Vector3(cx + hw, y, cz + hw), Vector3(cx - hw, y, cz + hw)]
	for i in 4:
		var a: Vector3 = q[i]
		var b: Vector3 = q[(i + 1) % 4]
		var mid := (a + b) / 2 - Vector3(cx, y, cz)
		face([a, b, t], mid + Vector3(0, 0.3, 0), colr)

func sides(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, colr: Color, tw := 1.0, th := 1.0, uo := 0.0, vo := 0.0) -> void:
	var uu := uo
	var v0 := vo
	var v1 := v0 + (y1 - y0) / th
	var lx := (x1 - x0) / tw
	var lz := (z1 - z0) / tw
	quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3(0, 0, 1), uu, v0, uu + lx, v1, colr); uu += lx
	quad(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(1, 0, 0), uu, v0, uu + lz, v1, colr); uu += lz
	quad(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(0, 0, -1), uu, v0, uu + lx, v1, colr); uu += lx
	quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(-1, 0, 0), uu, v0, uu + lz, v1, colr)

func top(x0: float, z0: float, x1: float, z1: float, y: float, colr: Color) -> void:
	quad(Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector3.UP, 0, 0, 1, 1, colr)

func bottom(x0: float, z0: float, x1: float, z1: float, y: float, colr: Color) -> void:
	quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.DOWN, 0, 0, 1, 1, colr)

func box(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, colr: Color) -> void:
	sides(x0, y0, z0, x1, y1, z1, colr)
	top(x0, z0, x1, z1, y1, colr)
	bottom(x0, z0, x1, z1, y0, colr.darkened(0.25))     # so canopies, eaves and decks have an underside

func snapshot() -> Array:
	return [p.size(), idx.size()]

func restore(s: Array) -> void:
	p.resize(s[0]); n.resize(s[0]); u.resize(s[0]); c.resize(s[0]); idx.resize(s[1])

func to_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	if p.is_empty(): return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = p
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
