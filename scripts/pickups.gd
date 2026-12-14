class_name Pickups
extends Node3D
## Things lying about to be had, the old way: hovering a hand's breadth off the floor, turning
## slowly, in a soft glowing ring. Walk into one and it's yours (a chime). A weapon you already
## have isn't taken; rounds always are. Gone, they come back after a few minutes.

const RESPAWN := 180.0
const SPECS := {
	"bat": {"name": "a baseball bat", "add": 1},
	"klubba": {"name": "an ice hockey stick", "add": 1},
	"kofot": {"name": "a crowbar", "add": 1},
	"pistol": {"name": "a pistol (and 17 rounds)", "add": 1, "with": ["ammo9", 17]},
	"ammo9": {"name": "a box of 9 mm rounds", "add": 34},
	"ammo308": {"name": "a box of .308 rounds", "add": 20},
	"demon_heart": {"name": "the Demon Heart", "add": 1},
}

var list: Array = []             # {kind, p, room, node, gone}
var synth: CarSynth
var _t := 0.0
var _ring_mat: ShaderMaterial
var _quiet := 0.0

func _ready() -> void:
	synth = CarSynth.new()
	add_child(synth)
	_ring_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.85, 0.55, 1.0);
void vertex() {
	// face the camera
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// an octagon: the largest of the distances along eight directions
	float d = 0.0;
	for (int k = 0; k < 4; k++) {
		float a = float(k) * 0.785398 + 0.392699;
		vec2 n = vec2(cos(a), sin(a));
		d = max(d, abs(dot(p, n)));
	}
	float ring = exp(-pow((d - 0.78) / 0.07, 2.0)) + smoothstep(0.82, 0.3, d) * 0.12;
	float edge = smoothstep(1.0, 0.92, d);
	ALBEDO = tint.rgb * ring * edge * 1.6;
}"""
	_ring_mat.shader = sh

## A pickup at p (its floor), in a room (an Interiors kind) or outside ("").
func add(kind: String, p: Vector3, room := "") -> void:
	var n := Node3D.new()
	add_child(n)
	n.global_position = p
	var item := _model(kind)
	item.name = "item"
	n.add_child(item)
	var ring := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	ring.mesh = q
	ring.material_override = _ring_mat
	if kind == "demon_heart":
		var rm := _ring_mat.duplicate() as ShaderMaterial
		rm.set_shader_parameter("tint", Color(1.0, 0.12, 0.05))
		ring.material_override = rm
	ring.position = Vector3(0, 0.5, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(ring)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.15, 0.05) if kind == "demon_heart" else Color(1.0, 0.85, 0.55)
	l.light_energy = 0.35
	l.omni_range = 1.8
	l.position = Vector3(0, 0.5, 0)
	n.add_child(l)
	if room != "":
		Interiors.tag_room(n)
		l.light_cull_mask = Interiors.LAYER | Interiors.ME
	else:
		for c in n.find_children("*", "GeometryInstance3D", true, false): (c as GeometryInstance3D).visibility_range_end = 120.0
		l.distance_fade_enabled = true
		l.distance_fade_begin = 60.0
		l.distance_fade_length = 30.0
	list.append({"kind": kind, "p": p, "room": room, "node": n, "gone": 0.0})

## Each frame: turn and bob them, and hand over the one you walk into. Returns its name, or "".
func update(dt: float, me: Vector3, inside: String, inv: Inventory) -> String:
	_t += dt
	_quiet -= dt
	if _quiet <= 0.0: synth.active = false
	var got := ""
	for e in list:
		var n: Node3D = e.node
		if e.gone > 0.0:
			e.gone -= dt
			if e.gone <= 0.0: n.visible = true
			continue
		if e.room != inside: continue
		var item: Node3D = n.get_node("item")
		item.position.y = 0.42 + 0.06 * sin(_t * 2.2 + e.p.x)
		item.rotation.y = _t * 1.4
		var p: Vector3 = e.p
		if Vector2(me.x - p.x, me.z - p.z).length() < 0.9 and absf(me.y - p.y) < 1.4:
			var sp: Dictionary = SPECS[e.kind]
			var weapon: bool = sp.add == 1
			if weapon and inv.has(e.kind): continue
			inv.add(e.kind, sp.add)
			if sp.has("with"): inv.add(sp.with[0], sp.with[1])
			n.visible = false
			e.gone = RESPAWN
			synth.active = true
			synth.play("chime")
			_quiet = 1.5
			got = sp.name
	return got

# ---------- the things ----------
func _m(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m

func _cyl(parent: Node3D, r0: float, r1: float, h: float, at: Vector3, m: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0; cm.top_radius = r1; cm.height = h; cm.radial_segments = 12; cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)

func _box(parent: Node3D, size: Vector3, at: Vector3, m: Material, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)

## The things, about life size, standing up (they're displayed upright, turning).
func _model(kind: String) -> Node3D:
	var r := Node3D.new()
	match kind:
		"bat":
			_cyl(r, 0.018, 0.034, 0.84, Vector3.ZERO, _m(Color(0.78, 0.6, 0.38), 0.45), Vector3(0, 0, 0.35))
			_cyl(r, 0.026, 0.026, 0.12, Vector3(-0.155, -0.37, 0), _m(Color(0.1, 0.1, 0.1)), Vector3(0, 0, 0.35))
		"klubba":
			_cyl(r, 0.016, 0.016, 0.9, Vector3(0, 0.05, 0), _m(Color(0.15, 0.15, 0.18), 0.4), Vector3(0, 0, 0.12))
			_box(r, Vector3(0.3, 0.07, 0.02), Vector3(0.1, -0.42, 0), _m(Color(0.15, 0.15, 0.18), 0.4), Vector3(0, 0, -0.15))
			_cyl(r, 0.02, 0.02, 0.12, Vector3(-0.045, 0.42, 0), _m(Color(0.9, 0.9, 0.9)), Vector3(0, 0, 0.12))
		"kofot":
			_cyl(r, 0.012, 0.012, 0.7, Vector3.ZERO, _m(Color(0.6, 0.08, 0.06), 0.35, 0.5), Vector3(0, 0, 0.25))
			_box(r, Vector3(0.1, 0.025, 0.02), Vector3(0.12, 0.34, 0), _m(Color(0.6, 0.08, 0.06), 0.35, 0.5), Vector3(0, 0, 0.9))
		"pistol":
			_box(r, Vector3(0.03, 0.12, 0.05), Vector3(0, -0.05, 0.03), _m(Color(0.07, 0.07, 0.08)), Vector3(-0.28, 0, 0))
			_box(r, Vector3(0.03, 0.035, 0.19), Vector3(0, 0.03, -0.04), _m(Color(0.16, 0.16, 0.17), 0.35, 0.8))
		"demon_heart":
			r.add_child(Demon.heart_model())
		"ammo9", "ammo308":
			var green := Color(0.25, 0.4, 0.2) if kind == "ammo308" else Color(0.6, 0.15, 0.1)
			_box(r, Vector3(0.16, 0.1, 0.1), Vector3.ZERO, _m(green))
			_box(r, Vector3(0.161, 0.03, 0.101), Vector3(0, 0.02, 0), _m(Color(0.9, 0.85, 0.6)))
	return r
