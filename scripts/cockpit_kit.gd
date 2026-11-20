class_name CockpitKit
extends Node3D
## Building blocks for clickable cockpits: boxes and discs, printed labels, toggle switches, knobs,
## push buttons and round gauges with needles; plus looking-at picking and a hover highlight.
## Subclasses build in "cabin space": +X to the pilot's right, +Y up, -Z forward.

var controls: Array = []     # {node, half, center, name, act, mi}
var hover: Dictionary = {}

func mat(hex: int, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = City.hexc(hex)
	m.roughness = rough
	m.metallic = metal
	return m

func glow(hex: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = City.hexc(hex)
	return m

func box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## A cylinder whose axis points at the pilot (+Z).
func disc(parent: Node3D, r: float, depth: float, pos: Vector3, m: Material, segs := 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r; c.bottom_radius = r; c.height = depth; c.radial_segments = segs; c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.rotation.x = PI / 2
	mi.position = pos
	parent.add_child(mi)
	return mi

## A straight tube (box) between two points.
func tube(parent: Node3D, a: Vector3, b: Vector3, w: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, w, a.distance_to(b))
	mi.mesh = bm
	mi.material_override = m
	parent.add_child(mi)
	var mid := (a + b) / 2
	var up := Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT
	mi.transform = Transform3D(Basis.looking_at(b - a, up), mid)
	return mi

func node(parent: Node3D, pos: Vector3, rot := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation = rot
	parent.add_child(n)
	return n

func label(parent: Node3D, text: String, pos: Vector3, h: float, colr := Color(0.92, 0.92, 0.9), fs := 32) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = fs
	l.pixel_size = h / fs
	l.modulate = colr
	l.outline_size = 0
	l.position = pos + Vector3(0, 0, 0.002)
	parent.add_child(l)
	return l

func ctl(n: Node3D, half: Vector3, name: String, act: String, mi: MeshInstance3D = null, center := Vector3.ZERO) -> void:
	if mi and mi.material_override:
		mi.material_override = mi.material_override.duplicate()
	controls.append({"node": n, "half": half, "center": center, "name": name, "act": act, "mi": mi})

## A toggle switch on a panel facing +Z: the lever points up when on. Returns the lever pivot.
func toggle(parent: Node3D, pos: Vector3, caption: String, name: String, act: String) -> Node3D:
	box(parent, Vector3(0.022, 0.03, 0.006), pos + Vector3(0, 0, 0.003), mat(0x9aa1a8, 0.3, 0.8))
	var pv := node(parent, pos + Vector3(0, 0, 0.006))
	var lever := box(pv, Vector3(0.006, 0.006, 0.026), Vector3(0, 0, 0.013), mat(0xd8dde2, 0.2, 1.0))
	box(pv, Vector3(0.009, 0.009, 0.007), Vector3(0, 0, 0.027), mat(0xd8dde2, 0.2, 1.0))
	label(parent, caption, pos + Vector3(0, -0.028, 0), 0.0075)
	ctl(pv, Vector3(0.016, 0.02, 0.03), name, act, lever, Vector3(0, 0, 0.015))
	return pv

func button(parent: Node3D, pos: Vector3, w: float, h: float, text: String, name: String, act: String) -> MeshInstance3D:
	var b := box(parent, Vector3(w, h, 0.012), pos, mat(0x17181b, 0.6))
	label(b, text, Vector3(0, 0, 0.006), h * (0.32 if text.length() > 3 else 0.45))
	ctl(b, Vector3(w / 2, h / 2, 0.012), name, act, b)
	return b

func knob(parent: Node3D, pos: Vector3, r: float, name: String, act: String) -> Node3D:
	var pv := node(parent, pos)
	var k := disc(pv, r, 0.02, Vector3(0, 0, 0.01), mat(0x17181b, 0.6), 18)
	box(pv, Vector3(0.003, r * 0.7, 0.003), Vector3(0, r * 0.5, 0.021), glow(0xf2f2ee))
	ctl(pv, Vector3(r, r, 0.025), name, act, k, Vector3(0, 0, 0.01))
	return pv

## Round gauge face: ticks swept from `start` degrees (anticlockwise from 3 o'clock) through `sweep`
## degrees clockwise, with coloured arcs [[f0, f1, Color]] and printed numbers.
func dial_tex(start: float, sweep: float, ticks: int, major: int, arcs: Array) -> ImageTexture:
	var s := 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(128, 128)
	for y in s:
		for x in s:
			var d := Vector2(x, y).distance_to(c)
			if d < 127: img.set_pixel(x, y, Color(0.035, 0.037, 0.042) if d < 121 else Color(0.18, 0.19, 0.2))
	for arc in arcs:
		var f := float(arc[0])
		while f < float(arc[1]):
			var a := deg_to_rad(start - sweep * f)
			for r in range(100, 110):
				var p := c + Vector2(cos(a), -sin(a)) * r
				img.set_pixel(int(p.x), int(p.y), arc[2])
			f += 0.002
	for i in ticks + 1:
		var f := float(i) / ticks
		var a := deg_to_rad(start - sweep * f)
		var big := i % major == 0
		var r := 96.0 if big else 106.0
		while r < 119.0:
			var p := c + Vector2(cos(a), -sin(a)) * r
			var w := 3 if big else 1
			img.fill_rect(Rect2i(int(p.x) - w / 2, int(p.y) - w / 2, w + 1, w + 1), Color(0.93, 0.93, 0.9))
			r += 0.7
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## A gauge on a panel facing +Z. Returns {face material, needle pivots...}; needles point up at 0 rotation.
func gauge(parent: Node3D, pos: Vector3, r: float, start: float, sweep: float, ticks: int, major: int, arcs: Array,
		numbers: Array, title: String, needles := 1, full := false) -> Dictionary:
	box(parent, Vector3(r * 2.25, r * 2.25, 0.02), pos + Vector3(0, 0, -0.006), mat(0x1a1b1e, 0.5))
	disc(parent, r * 1.06, 0.012, pos + Vector3(0, 0, 0.0), mat(0x0b0c0d, 0.4), 28)
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(r * 2, r * 2)
	face.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = dial_tex(start, sweep, ticks, major, arcs)
	face.material_override = m
	face.position = pos + Vector3(0, 0, 0.007)
	parent.add_child(face)
	var n := numbers.size()
	for i in n:
		var f := float(i) / (n if full else maxi(1, n - 1))
		var a := deg_to_rad(start - sweep * f)
		label(parent, str(numbers[i]), pos + Vector3(cos(a), sin(a), 0) * r * 0.64 + Vector3(0, 0, 0.007), r * 0.17)
	label(parent, title, pos + Vector3(0, -r * 0.42, 0.007), r * 0.12, Color(0.75, 0.77, 0.8))
	var out := {"face": m, "start": start, "sweep": sweep}
	for k in needles:
		var pv := node(parent, pos + Vector3(0, 0, 0.009 + k * 0.002))
		var len := r * (0.85 if k == 0 else 0.55)
		var nm := glow(0xf4f4f0 if k == 0 else 0xf0c040)
		box(pv, Vector3(r * (0.05 if k == 0 else 0.08), len, 0.002), Vector3(0, len * 0.4, 0), nm)
		out["n%d" % k] = pv
	disc(parent, r * 0.09, 0.006, pos + Vector3(0, 0, 0.012), mat(0x17181b), 12)
	return out

## Point a gauge needle at fraction f of its sweep.
func set_needle(g: Dictionary, f: float, k := 0) -> void:
	var a: float = g.start - g.sweep * f
	g["n%d" % k].rotation.z = deg_to_rad(a - 90.0)

# ---------- picking ----------
func pick(origin: Vector3, dir: Vector3, reach := 1.4) -> Dictionary:
	var best := {}
	var bt := reach
	for c in controls:
		var n: Node3D = c.node
		if not n.is_visible_in_tree(): continue
		var inv := n.global_transform.affine_inverse()
		var o: Vector3 = inv * origin - c.center
		var d: Vector3 = inv.basis * dir
		var h: Vector3 = c.half
		var t0 := 0.0
		var t1 := bt
		var ok := true
		for ax in 3:
			if absf(d[ax]) < 1e-7:
				if absf(o[ax]) > h[ax]:
					ok = false
					break
			else:
				var a := (-h[ax] - o[ax]) / d[ax]
				var b := (h[ax] - o[ax]) / d[ax]
				if a > b:
					var tmp := a
					a = b
					b = tmp
				t0 = maxf(t0, a)
				t1 = minf(t1, b)
				if t0 > t1:
					ok = false
					break
		if ok and t0 < bt:
			bt = t0
			best = c
	return best

func set_hover(c: Dictionary) -> void:
	if c == hover: return
	if not hover.is_empty() and hover.mi:
		(hover.mi.material_override as StandardMaterial3D).emission_enabled = false
	hover = c
	if not hover.is_empty() and hover.mi:
		var m := hover.mi.material_override as StandardMaterial3D
		m.emission_enabled = true
		m.emission = Color(0.95, 0.75, 0.2)
		m.emission_energy_multiplier = 0.4
