class_name AlienCockpit
extends CockpitKit
## Inside the alien craft. Nothing here was made for people: you sit in a pearly, veined chamber
## that breathes, cupped in a seat like a hand; there is no panel, no switch, no straight line.
## Its controls are orbs floating in the air in front of you, slowly circling, each on a living
## tendril from the floor. Over them hangs its instrument: a crystal turning inside rings of light,
## and two rows of glowing glyphs — its numerals (height above the ground and speed, in metres
## and metres a second, base ten; learn them from the legend scratched on the left wall). An eye
## on a stalk watches whatever you look at; something like a heart beats behind you. The view
## itself swims, and in warp it tunnels (shaders/alien_warp.gdshader).
## Cabin space: +X right, -Z forward.

const EYE := Vector3(0.0, 1.05, 0.15)

var craft
var cam: Camera3D
var active_view := false
var skin: ShaderMaterial
var film: ShaderMaterial
var warp_mat: ShaderMaterial
var warp_quad: MeshInstance3D
var orbs: Array = []            # [node, base pos, phase, glow material]
var tendrils: Array = []        # [mesh instance, from, orb index]
var rings: Array = []
var crystal: MeshInstance3D
var eye_n: Node3D
var heart: MeshInstance3D
var heart_mat: StandardMaterial3D
var alt_digits: Array = []      # ShaderMaterials, most significant first
var spd_digits: Array = []
var _t := 0.0
var _glyph_t := 0.0
static var _atlas: ImageTexture

func setup(c) -> void:
	craft = c
	skin = ShaderMaterial.new()
	skin.shader = preload("res://shaders/alien_skin.gdshader")
	skin.set_shader_parameter("mode", 1)
	skin.set_shader_parameter("breathe", 0.05)
	film = ShaderMaterial.new()
	film.shader = preload("res://shaders/alien_membrane.gdshader")
	film.render_priority = 1
	_chamber()
	_seat()
	_orbs()
	_instrument()
	_eye()
	_heart()
	_legend()
	_hold()
	_pool()
	_warp_quad()

# ---------- the pool ----------
## A round window in the floor in front of the seat, a pool of light rimmed with flesh, showing
## the ground straight below the hull as an eye under the craft sees it, with the beam's circle
## drawn on it: the way to find the animals and line them up.
var pool_vp: SubViewport
var pool_cam: Camera3D
var pool_disc: MeshInstance3D
func _pool() -> void:
	pool_vp = SubViewport.new()
	pool_vp.size = Vector2i(384, 384)
	pool_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(pool_vp)
	pool_cam = Camera3D.new()
	pool_cam.fov = 70.0
	pool_cam.near = 0.5
	pool_cam.far = 900.0
	pool_vp.add_child(pool_cam)
	pool_disc = MeshInstance3D.new()
	var cm := PlaneMesh.new()
	cm.size = Vector2(0.84, 0.84)
	pool_disc.mesh = cm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded;
uniform sampler2D view : source_color, filter_linear;
uniform float reach = 0.2;     // the beam's circle, as a fraction of the view's half-width
uniform float beam = 0.0;
uniform float power = 1.0;
void fragment() {
	vec2 c = UV - 0.5;
	float r = length(c) * 2.0;
	if (r > 1.0) discard;
	// a little lens bulge, like looking down through water
	vec2 uv = 0.5 + c * (0.82 + 0.18 * r);
	vec3 col = texture(view, uv).rgb;
	col = mix(col, col * vec3(0.7, 1.05, 1.0), 0.25);
	float ring = smoothstep(0.012, 0.0, abs(r - reach)) * (0.35 + 0.65 * beam);
	col += vec3(0.4, 1.0, 0.85) * ring;
	col += vec3(0.4, 1.0, 0.85) * beam * 0.08 * step(r, reach);
	col = mix(col, vec3(0.1, 0.25, 0.22), smoothstep(0.86, 1.0, r));
	ALBEDO = col * (0.25 + 0.75 * power);
}
"""
	var pm := ShaderMaterial.new()
	pm.shader = sh
	pm.set_shader_parameter("view", pool_vp.get_texture())
	pool_disc.material_override = pm
	# (the hull's deck runs through the chamber at about knee height: the pool sits on it)
	pool_disc.position = Vector3(0, 0.6, -0.55)
	pool_disc.rotation.x = 0.25
	add_child(pool_disc)
	# a lip of flesh round it
	var lip := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.41; tm.outer_radius = 0.48; tm.rings = 40; tm.ring_segments = 10
	lip.mesh = tm
	lip.material_override = skin
	pool_disc.add_child(lip)

func _show_pool() -> void:
	var on: bool = active_view and visible
	pool_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	if not on: return
	# the eye under the hull, looking straight down, the craft's nose at the top of the pool
	var cp: Vector3 = craft.global_position
	var f: Vector3 = craft.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	pool_cam.global_transform = Transform3D(Basis.looking_at(Vector3.DOWN, f), cp + Vector3(0, 0.1, 0))
	var alt: float = craft.altitude()
	var reach := 3.5 + alt * 0.22
	var half := maxf(alt, 1.0) * tan(deg_to_rad(pool_cam.fov * 0.5))
	var pm := pool_disc.material_override as ShaderMaterial
	pm.set_shader_parameter("reach", clampf(reach / half, 0.0, 1.2) if alt < 60.0 else 0.0)
	pm.set_shader_parameter("beam", 1.0 if craft.beam else 0.0)
	pm.set_shader_parameter("power", craft.charge)

# ---------- the hold ----------
## Eight translucent pods along the right wall, one per animal the hold can take: a pod glows
## and its little shape inside turns slowly once something is in it.
var pods: Array = []    # [material, shape node]
func _hold() -> void:
	for k in craft.HOLD:
		var a := lerpf(-0.75, 0.55, float(k) / (craft.HOLD - 1))
		var c := Vector3(1.62 * cos(a) + 0.15, 0.55 + 0.12 * sin(k * 1.7), 1.62 * sin(a))
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.5, 0.9, 0.8, 0.25)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.emission_enabled = true
		m.emission = Color(0.1, 0.25, 0.22)
		m.roughness = 0.1
		var pod := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.11; sm.height = 0.3; sm.radial_segments = 14; sm.rings = 7
		pod.mesh = sm
		pod.material_override = m
		pod.position = c
		add_child(pod)
		var stalk := _tendril_stub(c)
		add_child(stalk)
		var shape := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.1, 0.055, 0.05)
		shape.mesh = bm
		shape.material_override = glow(0xffc0f2)
		shape.visible = false
		pod.add_child(shape)
		pods.append([m, shape])

func _tendril_stub(c: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.015; cm.bottom_radius = 0.04; cm.height = c.y + 0.3; cm.radial_segments = 8; cm.rings = 1
	mi.mesh = cm
	mi.material_override = skin
	mi.position = Vector3(c.x, (c.y - 0.3) * 0.5 - 0.15, c.z)
	return mi

func _show_hold() -> void:
	var n: int = craft.cargo_n()
	for k in pods.size():
		var m: StandardMaterial3D = pods[k][0]
		var full := k < n
		m.emission = Color(0.9, 0.35, 0.8) if full else Color(0.1, 0.25, 0.22)
		m.albedo_color = Color(0.95, 0.6, 0.9, 0.45) if full else Color(0.5, 0.9, 0.8, 0.22)
		var sh: MeshInstance3D = pods[k][1]
		sh.visible = full
		sh.rotation.y = _t * 0.8 + k

# ---------- the chamber ----------
## A lumpy egg of flesh round you, open at the front in a wide curved window (a soap-film membrane
## over it), with ribs arching overhead.
func _chamber() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ns := 40
	var nr := 22
	var pts := []
	for j in nr + 1:
		var th := PI * float(j) / nr                  # 0 top .. PI bottom
		var row := []
		for i in ns + 1:
			var ph := TAU * float(i) / ns
			var r := 2.2 + 0.18 * sin(ph * 3.0 + th * 4.0) + 0.1 * sin(ph * 7.0 - th * 5.0)
			row.append(Vector3(sin(ph) * sin(th) * r * 1.05, cos(th) * r * 0.85 + 0.9, cos(ph) * sin(th) * r))
		pts.append(row)
	for j in nr:
		for i in ns:
			# leave the window: ahead (-Z, ph near PI), from a little below the eye to well above it
			var ph := TAU * (i + 0.5) / ns
			var th := PI * (j + 0.5) / nr
			var ahead := absf(wrapf(ph - PI, -PI, PI)) < 1.55
			if ahead and th > 0.4 and th < 2.05: continue
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var cc: Vector3 = pts[j + 1][i + 1]
			var d: Vector3 = pts[j + 1][i]
			for v in [a, b, cc, a, cc, d]: st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = skin
	add_child(mi)
	# the membrane over the window: a curved sheet of shimmer
	var fm := SurfaceTool.new()
	fm.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fr := []
	for j in 9:
		var th := lerpf(0.4, 2.05, float(j) / 8.0)
		var row := []
		for i in 17:
			var ph := PI + lerpf(-1.55, 1.55, float(i) / 16.0)
			var r := 2.15
			row.append(Vector3(sin(ph) * sin(th) * r * 1.05, cos(th) * r * 0.85 + 0.9, cos(ph) * sin(th) * r))
		fr.append(row)
	for j in 8:
		for i in 16:
			for v in [fr[j][i], fr[j][i + 1], fr[j + 1][i + 1], fr[j][i], fr[j + 1][i + 1], fr[j + 1][i]]: fm.add_vertex(v)
	fm.generate_normals()
	var fmi := MeshInstance3D.new()
	fmi.mesh = fm.commit()
	fmi.material_override = film
	add_child(fmi)
	# ribs: bones framing the window down its sides, and arching over the roof to its top edge
	# (none across the window itself: you're meant to see out)
	for k in 5:
		var ph := PI + lerpf(-1.55, 1.55, k / 4.0)
		var th_end := 2.0 if k == 0 or k == 4 else 0.45
		var prev := Vector3.ZERO
		for j in 13:
			var th := lerpf(0.12, th_end, j / 12.0)
			var q := Vector3(sin(ph) * sin(th) * 2.08, cos(th) * 1.77 + 0.9, cos(ph) * sin(th) * 1.98)
			if j > 0: _blob_tube(prev, q, 0.07 - 0.002 * j, skin)
			prev = q
	# the floor: a shallow, ridged bowl
	var floor := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.9; sm.height = 0.7; sm.radial_segments = 32; sm.rings = 10
	floor.mesh = sm
	floor.material_override = skin
	floor.position = Vector3(0, -0.55, 0)
	floor.scale = Vector3(1.0, 0.6, 1.0)
	add_child(floor)

func _blob_tube(a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = a.distance_to(b) + r * 2.0
	c.radial_segments = 10; c.rings = 2
	mi.mesh = c
	mi.material_override = m
	var d := (b - a).normalized()
	var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var bs := Basis.looking_at(d, up) * Basis(Vector3.RIGHT, PI / 2)
	mi.transform = Transform3D(bs, (a + b) * 0.5)
	add_child(mi)
	return mi

## The seat: a cupped hand of the same flesh, fingers curling up round you.
func _seat() -> void:
	var palm := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.55; sm.height = 0.6; sm.radial_segments = 20; sm.rings = 10
	palm.mesh = sm
	palm.material_override = skin
	palm.position = Vector3(0, 0.2, 0.35)
	palm.scale = Vector3(1.0, 0.45, 1.1)
	add_child(palm)
	for k in 5:
		var a := lerpf(-1.9, 1.9, k / 4.0)
		var base := Vector3(sin(a) * 0.5, 0.25, 0.35 + cos(a) * 0.45)
		var mid := base + Vector3(sin(a) * 0.12, 0.45, cos(a) * 0.12)
		var tip := mid + Vector3(-sin(a) * 0.12, 0.32, -cos(a) * 0.1)
		_blob_tube(base, mid, 0.07, skin)
		_blob_tube(mid, tip, 0.055, skin)

# ---------- the controls ----------
## Four orbs hanging in the air, each on a tendril from the floor: AWAKEN (power), RISE/SETTLE
## (hold height or settle to the ground), WARP and LIGHT (the beam underneath).
func _orbs() -> void:
	var specs := [
		[Vector3(0.0, 0.84, -0.62), 0x40ffd0, "Awaken / sleep (I)", "POWER", 0.075],
		[Vector3(-0.46, 0.9, -0.55), 0xffb040, "Settle onto the ground / rise (G)", "LAND", 0.055],
		[Vector3(0.46, 0.9, -0.55), 0xc060ff, "Warp (X)", "WARP", 0.06],
		[Vector3(0.62, 0.74, -0.3), 0xe8f8ff, "The beam beneath (L)", "LIGHTS", 0.045],
	]
	for k in specs.size():
		var sp: Array = specs[k]
		var n := node(self, sp[0])
		var m := StandardMaterial3D.new()
		m.albedo_color = City.hexc(sp[1])
		m.emission_enabled = true
		m.emission = City.hexc(sp[1])
		m.emission_energy_multiplier = 1.5
		m.roughness = 0.05
		m.metallic = 0.2
		m.rim_enabled = true
		var o := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = sp[4]; s.height = sp[4] * 2.0; s.radial_segments = 20; s.rings = 10
		o.mesh = s
		o.material_override = m
		n.add_child(o)
		# a ring of light orbiting each orb
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = sp[4] * 1.45; tm.outer_radius = sp[4] * 1.55; tm.rings = 24; tm.ring_segments = 6
		ring.mesh = tm
		ring.material_override = glow(sp[1])
		n.add_child(ring)
		ctl(n, Vector3.ONE * sp[4] * 1.4, sp[2], sp[3], o)
		orbs.append([n, sp[0], k * 1.7, m, ring])
		# the tendril from the floor up to it
		var from := Vector3(sp[0].x * 1.6, -0.15, sp[0].z * 0.6 + 0.1)
		tendrils.append([_tendril(from, sp[0]), from, k])

func _tendril(a: Vector3, b: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = skin
	add_child(mi)
	_tendril_mesh(mi, a, b, 0.0)
	return mi

## A tapering S-curve tube from a up to just under b, swaying with t.
func _tendril_mesh(mi: MeshInstance3D, a: Vector3, b: Vector3, t: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 12
	var seg := 6
	var tip := b - Vector3(0, 0.09, 0)
	var ctrl := a.lerp(tip, 0.5) + Vector3(sin(t * 0.8) * 0.12, 0.05, cos(t * 0.6) * 0.1)
	var prev_ring := []
	for k in n + 1:
		var u := float(k) / n
		var p := a.lerp(ctrl, u).lerp(ctrl.lerp(tip, u), u)
		var r := lerpf(0.045, 0.012, u)
		var ring := []
		for j in seg:
			var ang := TAU * j / seg
			ring.append(p + Vector3(cos(ang) * r, 0, sin(ang) * r))
		if k > 0:
			for j in seg:
				var j2 := (j + 1) % seg
				for v in [prev_ring[j], ring[j], ring[j2], prev_ring[j], ring[j2], prev_ring[j2]]: st.add_vertex(v)
		prev_ring = ring
	st.generate_normals()
	mi.mesh = st.commit()

# ---------- the instrument ----------
## A crystal turning in rings of light, and the two rows of glyphs: height and speed.
func _instrument() -> void:
	var hub := node(self, Vector3(0, 1.52, -0.8))
	crystal = MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.09, 0.16, 0.09)
	crystal.mesh = pm
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(0.6, 1.0, 0.9, 0.55)
	cm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cm.emission_enabled = true
	cm.emission = Color(0.3, 1.0, 0.8)
	cm.emission_energy_multiplier = 0.8
	crystal.material_override = cm
	hub.add_child(crystal)
	var under := MeshInstance3D.new()
	var pm2 := PrismMesh.new()
	pm2.size = Vector3(0.09, 0.16, 0.09)
	under.mesh = pm2
	under.material_override = cm
	under.rotation.x = PI
	under.position.y = -0.16
	crystal.add_child(under)
	for k in 3:
		var r := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.15 + k * 0.05; tm.outer_radius = 0.157 + k * 0.05; tm.rings = 48; tm.ring_segments = 4
		r.mesh = tm
		r.material_override = glow([0x40ffd0, 0xc060ff, 0xffb040][k])
		hub.add_child(r)
		rings.append(r)
	# the glyph rows, curving a little round you, above and below the crystal
	for row in 2:
		var arr: Array = alt_digits if row == 0 else spd_digits
		for k in 5:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.075, 0.075)
			q.mesh = qm
			var m := ShaderMaterial.new()
			m.shader = preload("res://shaders/alien_glyph.gdshader")
			m.set_shader_parameter("atlas", glyph_atlas())
			m.set_shader_parameter("colour", Color(0.4, 1.0, 0.85) if row == 0 else Color(0.85, 0.55, 1.0))
			m.set_shader_parameter("flicker", 1.0)
			m.render_priority = 2
			q.material_override = m
			var ang := (k - 2) * 0.11
			q.position = Vector3(sin(ang) * 0.95, 1.82 - row * 0.3, -0.95 * cos(ang) + 0.1)
			q.rotation.y = -ang
			add_child(q)
			arr.append(m)
		# a marker before each row: a sigil for "height" (rising wedge) or "speed" (rings)
		var mk := MeshInstance3D.new()
		var mq := QuadMesh.new()
		mq.size = Vector2(0.05, 0.05)
		mk.mesh = mq
		var mm := ShaderMaterial.new()
		mm.shader = preload("res://shaders/alien_glyph.gdshader")
		mm.set_shader_parameter("atlas", sigil_atlas())
		mm.set_shader_parameter("digit", row)
		mm.set_shader_parameter("colour", Color(1.0, 0.9, 0.6))
		mm.render_priority = 2
		mk.material_override = mm
		var a0 := -3 * 0.11
		mk.position = Vector3(sin(a0) * 0.95, 1.82 - row * 0.3, -0.95 * cos(a0) + 0.1)
		mk.rotation.y = -a0
		add_child(mk)

## The alien numerals: ten glyphs, each built from strokes chosen by the bits of its value, so
## they read as a system (a curve for 1, a bar for 2, a dot for 4, a hook for 8, and a ring
## round 0), drawn into one atlas texture (640 x 64).
static func glyph_atlas() -> ImageTexture:
	if _atlas: return _atlas
	var img := Image.create(640, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	for d in 10:
		var ox := d * 64
		if d == 0:
			_circle(img, ox + 32, 32, 20, 3.0)
			_dot(img, ox + 32, 32, 4.0)
		if d & 1: _arc(img, ox + 32, 50, 22, PI * 1.1, PI * 1.9, 3.0)        # a curve over the top
		if d & 2: _line(img, ox + 18, 14, ox + 46, 50, 3.0)                    # a slash
		if d & 4:
			_dot(img, ox + 20, 46, 4.5)
			_dot(img, ox + 44, 18, 4.5)
		if d & 8: _arc(img, ox + 40, 32, 12, -PI * 0.5, PI * 0.7, 3.0)         # a hook on the right
		_line(img, ox + 32, 4, ox + 32, 12, 2.0)                                # the stem every glyph carries
	_atlas = ImageTexture.create_from_image(img)
	return _atlas

static var _sigils: ImageTexture
static func sigil_atlas() -> ImageTexture:
	if _sigils: return _sigils
	var img := Image.create(640, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	# 0: height, a wedge pointing up over a ground line; 1: speed, three nested arcs
	_line(img, 12, 52, 52, 52, 3.0)
	_line(img, 32, 10, 16, 44, 3.0)
	_line(img, 32, 10, 48, 44, 3.0)
	for k in 3: _arc(img, 64 + 14, 32, 10 + k * 10, -0.9, 0.9, 3.0)
	_sigils = ImageTexture.create_from_image(img)
	return _sigils

static func _dot(img: Image, cx: float, cy: float, r: float) -> void:
	for y in range(int(cy - r - 1), int(cy + r + 2)):
		for x in range(int(cx - r - 1), int(cx + r + 2)):
			var d := Vector2(x - cx, y - cy).length()
			if d < r + 1 and x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				var a := clampf(r + 1 - d, 0, 1)
				img.set_pixel(x, y, Color(maxf(img.get_pixel(x, y).r, a), 0, 0, 1))

static func _line(img: Image, x0: float, y0: float, x1: float, y1: float, w: float) -> void:
	var n := int(Vector2(x1 - x0, y1 - y0).length())
	for k in n + 1:
		var t := float(k) / maxf(n, 1)
		_dot(img, lerpf(x0, x1, t), lerpf(y0, y1, t), w * 0.5)

static func _arc(img: Image, cx: float, cy: float, r: float, a0: float, a1: float, w: float) -> void:
	var n := int(absf(a1 - a0) * r) + 2
	for k in n + 1:
		var a := lerpf(a0, a1, float(k) / n)
		_dot(img, cx + cos(a) * r, cy + sin(a) * r, w * 0.5)

static func _circle(img: Image, cx: float, cy: float, r: float, w: float) -> void:
	_arc(img, cx, cy, r, 0, TAU, w)

## The legend on the left wall: each glyph beside a cluster of that many dots, so you can learn it.
func _legend() -> void:
	for d in 10:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.07, 0.07)
		q.mesh = qm
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/alien_glyph.gdshader")
		m.set_shader_parameter("atlas", glyph_atlas())
		m.set_shader_parameter("digit", d)
		m.set_shader_parameter("colour", Color(0.9, 0.75, 0.5))
		m.render_priority = 2
		q.material_override = m
		var row := d / 5
		var col := d % 5
		q.position = Vector3(-1.62, 1.25 - row * 0.32, -0.55 + col * 0.2)
		q.rotation.y = PI / 2
		add_child(q)
		for k in d:
			var dot := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.008; sm.height = 0.016; sm.radial_segments = 6; sm.rings = 3
			dot.mesh = sm
			dot.material_override = glow(0xffd890)
			dot.position = q.position + Vector3(0.01, -0.07 - (k / 5) * 0.022, -0.045 + (k % 5) * 0.022)
			add_child(dot)

# ---------- the eye and the heart ----------
func _eye() -> void:
	var stalk_base := Vector3(0.75, -0.1, -0.35)
	eye_n = node(self, Vector3(0.62, 1.25, -0.5))
	_tendril(stalk_base, eye_n.position + Vector3(0, -0.02, 0))
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07; sm.height = 0.14; sm.radial_segments = 20; sm.rings = 12
	ball.mesh = sm
	ball.material_override = mat(0xf0ece4, 0.15)
	eye_n.add_child(ball)
	var iris := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.035; cy.bottom_radius = 0.035; cy.height = 0.01; cy.radial_segments = 16
	iris.mesh = cy
	iris.material_override = glow(0x30d0a0)
	iris.rotation.x = PI / 2
	iris.position = Vector3(0, 0, -0.066)
	eye_n.add_child(iris)
	var pupil := MeshInstance3D.new()
	var cy2 := CylinderMesh.new()
	cy2.top_radius = 0.008; cy2.bottom_radius = 0.008; cy2.height = 0.012; cy2.radial_segments = 8
	pupil.mesh = cy2
	pupil.material_override = glow(0x000000)
	pupil.rotation.x = PI / 2
	pupil.position = Vector3(0, 0, -0.07)
	pupil.scale = Vector3(1, 1, 3.5)       # a slit
	eye_n.add_child(pupil)

func _heart() -> void:
	heart = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32; sm.height = 0.5; sm.radial_segments = 24; sm.rings = 12
	heart.mesh = sm
	heart_mat = StandardMaterial3D.new()
	heart_mat.albedo_color = Color(0.5, 0.05, 0.2)
	heart_mat.emission_enabled = true
	heart_mat.emission = Color(0.9, 0.1, 0.4)
	heart_mat.roughness = 0.2
	heart_mat.clearcoat_enabled = true
	heart.material_override = heart_mat
	heart.position = Vector3(0, 0.7, 1.55)
	add_child(heart)
	# vessels from it into the walls
	for k in 6:
		var a := TAU * k / 6
		_blob_tube(heart.position, heart.position + Vector3(cos(a) * 0.9, sin(a) * 0.7 + 0.2, 0.25), 0.03, skin)

# ---------- the warp: what the chamber does to your sight ----------
func _warp_quad() -> void:
	warp_quad = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	warp_quad.mesh = qm
	warp_mat = ShaderMaterial.new()
	warp_mat.shader = preload("res://shaders/alien_warp.gdshader")
	warp_mat.render_priority = 10
	warp_quad.material_override = warp_mat
	warp_quad.extra_cull_margin = 16384.0
	warp_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Called by the craft when you enter or leave the cockpit view: the warp quad rides on the camera.
func attach_view(on: bool, camera: Camera3D) -> void:
	if warp_quad.get_parent(): warp_quad.get_parent().remove_child(warp_quad)
	if on and camera:
		camera.add_child(warp_quad)
		warp_quad.position = Vector3(0, 0, -0.2)

func press(act: String, _dir: int) -> void:
	match act:
		"POWER": craft.toggle_power()
		"LAND": craft.toggle_land()
		"WARP": craft.toggle_warp()
		"LIGHTS": craft.beam = not craft.beam
	craft.chime()

func release() -> void:
	pass

func update(dt: float) -> void:
	_t += dt
	_show_hold()
	_show_pool()
	var p: float = craft.charge
	skin.set_shader_parameter("power", 0.25 + 0.75 * p)
	film.set_shader_parameter("power", 0.3 + 0.7 * p)
	warp_mat.set_shader_parameter("warp", craft.warp_k)
	# the screen copy it bends holds only the opaque world, so the glowing glyphs and the membrane
	# drop out under it: it only goes up while the warp is bending your sight anyway
	warp_quad.visible = craft.warp_k > 0.02
	warp_mat.set_shader_parameter("power", 0.4 + 0.6 * p)
	if not visible: return
	# the orbs drift in little circles and pulse; the active ones brighter
	for k in orbs.size():
		var o: Array = orbs[k]
		var n: Node3D = o[0]
		var base: Vector3 = o[1]
		var ph: float = o[2]
		n.position = base + Vector3(sin(_t * 0.7 + ph) * 0.02, sin(_t * 1.1 + ph) * 0.015, cos(_t * 0.6 + ph) * 0.015)
		var on: bool = [craft.powered, not craft.landing, craft.warp, craft.beam][k]
		(o[3] as StandardMaterial3D).emission_energy_multiplier = (1.8 if on else 0.35) * (0.8 + 0.2 * sin(_t * 3.0 + ph))
		(o[4] as Node3D).rotation = Vector3(_t * (0.9 + k * 0.2), _t * 0.5, sin(_t + ph))
	# the tendrils sway (rebuilt a few times a second: they're small)
	if int(_t * 12.0) != int((_t - dt) * 12.0):
		for td in tendrils:
			var n: Node3D = orbs[td[2]][0]
			_tendril_mesh(td[0], td[1], n.position, _t + td[2])
	# the instrument: the crystal turns faster with speed; the rings tilt with the craft's bank
	var spd: float = craft.vel.length()
	crystal.rotation.y += dt * (0.4 + spd * 0.02)
	crystal.position.y = 0.02 * sin(_t * 1.3)
	for k in rings.size():
		var r: Node3D = rings[k]
		r.rotation = Vector3(PI / 2 + craft.pitch_v * (1.0 + k * 0.4), _t * (0.2 + k * 0.15), -craft.bank_v * (1.0 + k * 0.5))
	# the glyphs, five times a second
	_glyph_t -= dt
	if _glyph_t <= 0.0:
		_glyph_t = 0.2
		_show(alt_digits, int(clampf(craft.altitude(), 0, 99999)))
		_show(spd_digits, int(clampf(spd, 0, 99999)))
	# the heart beats: faster in warp
	var bpm: float = 48.0 + 50.0 * craft.warp_k + 20.0 * clampf(spd / 100.0, 0, 1)
	var beat := pow(maxf(0.0, sin(_t * bpm / 60.0 * TAU)), 8.0)
	heart.scale = Vector3.ONE * (1.0 + 0.12 * beat)
	heart_mat.emission_energy_multiplier = (0.4 + 2.0 * beat) * (0.3 + 0.7 * p)
	# the eye watches what you look at
	if cam:
		var target := cam.global_position - cam.global_basis.z * 6.0
		var to := (eye_n.global_transform.affine_inverse() * target)
		eye_n.rotation.y += atan2(-to.x, -to.z) * minf(1.0, dt * 4.0)
		eye_n.rotation.x += atan2(to.y, Vector2(to.x, to.z).length()) * minf(1.0, dt * 4.0)
		eye_n.rotation.x = clampf(eye_n.rotation.x, -0.8, 0.8)
	if active_view and cam:
		set_hover(pick(cam.global_position, -cam.global_basis.z, 1.4))
	elif not hover.is_empty():
		set_hover({})

func _show(arr: Array, n: int) -> void:
	var s := str(n).pad_zeros(arr.size())
	if s.length() > arr.size(): s = s.right(arr.size())
	for k in arr.size():
		(arr[k] as ShaderMaterial).set_shader_parameter("digit", int(s[k]))
