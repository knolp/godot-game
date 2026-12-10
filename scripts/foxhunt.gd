class_name Foxhunt
extends Node3D
## Rävjakt: hunting hidden transmitters with a receiver and a directional aerial, and the story
## the transmitters tell.
##
## Masten radioklubb, who meet at Ljungbymasten, the TV mast in Småland, have been hearing something they can't pin
## down. They lend you a receiver (5) and start you on their practice foxes: three little
## transmitters, MOE, MOI and MOS, hidden in the woods round the mast, keying their names in Morse
## a third of every minute each, the way real rävjakt is run. Then the warbling on 403.500 MHz: a
## radiosonde down in a Småland bog that should have gone quiet long ago, whose last data frame
## points north, to a numbers station on the 80-metre band in a Cold War bunker in the Norwegian
## mountains (you can hear it everywhere at night, bounced off the sky, but you can only take a
## bearing on it by day, within a couple of kilometres), whose logbook sends you to the lighthouse
## on Fyrskär at night on 432.100, whose box answers something on 2287.500 MHz, the old Apollo
## band. And that comes from the Moon.
##
## Each transmitter is a real object out in the world: walk up to it and press F.

signal toast(text: String)
signal note(title: String, body: String, sig: String)

const CH := [
	{"f": 144.500, "name": "144.500 MHz", "what": "Rävjakt practice foxes (MOE, MOI, MOS)", "col": Color("ff8a2a")},
	{"f": 403.500, "name": "403.500 MHz", "what": "The warbling: a radiosonde", "col": Color("f6c21c")},
	{"f": 3.585, "name": "3.585 MHz", "what": "80 m: five-figure groups", "col": Color("6fd06f")},
	{"f": 432.100, "name": "432.100 MHz", "what": "70 cm: when Fyrskär is lit", "col": Color("5fb8ff")},
	{"f": 2287.500, "name": "2287.500 MHz", "what": "13 cm: the old Apollo band", "col": Color("d08aff")},
]

const MORSE := {"M": "--", "O": "---", "E": ".", "I": "..", "S": "..."}
const U := 0.085             # one Morse unit (s): about 14 words a minute
const DIGITS := "48213 90576 33108 71264 05519"
const MELODY := [784.0, 659.0, 698.0, 587.0, 659.0, 523.0, 587.0, 392.0]

const STORY := {
	"intro": ["Masten radioklubb · SK7XM",
		"Hej!\n\nFor a few weeks now we've been hearing something on 403.500 MHz that we can't pin down: a warbling data burst every few seconds. It's strongest from up the mast, and that's all we know.\n\nYou get around. We've left you a receiver and a three-element Yagi (press 5). Raise the aerial (right mouse) and turn slowly: the tone's loudest where the signal's coming from. Click to take a bearing; it goes on your map. Walk a few hundred metres, take another, and where the lines cross, that's your fox. When you're close and it's deafening, turn the attenuator down (↑↓) so you can still hear which way is loudest.\n\nFirst do our practice hunt: three foxes, MOE, MOI and MOS, are hidden in the woods round Ljungbymasten, the TV mast in Småland (you can fast-travel there from the map), on 144.500; we're at the foot of the mast by the folding table, each sending its name a third of every minute. Then see if you can find our warbler.",
		"— Britt Lindqvist, SK7XM, chair"],
	"practice": ["Masten radioklubb · SK7XM",
		"All three! You've got the knack: bearings from far apart, cross them, and use the attenuator at the end.\n\nNow the real one. 403.500 MHz is the radiosonde band: the little transmitters that weather balloons carry up to thirty kilometres. They come down all over Småland and nobody fetches them. But their batteries last a few hours, and this one's been sending for three weeks. Tune it in (←→) and find it.\n\nThere's 500 kr from the club for the practice. You earned it.",
		"— Britt"],
	"sonde": ["A radiosonde, in a bog",
		"A white polystyrene box the size of a lunch box, face down in the sphagnum, the shreds of its balloon tangled in the heather and the orange parachute caught in a dwarf pine. RS41, it says on the side, and a serial number. The battery should have been dead a fortnight after it landed. It's still sending.\n\nThe data frame on its little screen isn't weather:\n\n    HÖJD 14 212 M  ·  OKÄNT EKO\n    3585 KHZ  ·  NORR  ·  FJÄLL\n\nSomething talked to it on the way up. 3.585 MHz is the 80-metre band, where a handheld Yagi is no use; the receiver switches to its ferrite loop by itself. On 80 m a signal comes two ways: the ground wave, which only reaches a couple of kilometres over land but which you can take a bearing on, and at night the sky wave, bounced back down off the ionosphere, which you'll hear from anywhere but which arrives from wherever the sky pleases. North. The mountains.",
		"(Masten radioklubb pays 2 000 kr for the sonde.)"],
	"bunker": ["A door in the mountain",
		"A concrete face in the hillside, a green steel door, and on it, painted over in the eighties and showing through: FÖRSVARSMAKTEN · TILLTRÄDE FÖRBJUDET. A long wire runs between two poles up the slope and down to the door: an aerial for the 80-metre band.\n\nThrough the grille: a tape machine turning on a car battery, a music-box tune and then numbers, five at a time, read out as pips. Someone's been changing the battery.\n\nOn the table, under the dust, a logbook, the last page in pencil, 1971:\n\n    Svarar på 432,100 när fyren på Fyrskär är tänd.\n\nThey answer on 432.100 when the lighthouse on Fyrskär is lit. Fyrskär is out at the edge of the archipelago, east of Midtown. The lamp only burns at night.",
		"(Masten radioklubb: 4 000 kr. \"And we're telling nobody about the door.\")"],
	"lighthouse": ["Fyrskär",
		"At the foot of the lighthouse, by the door, a grey box that's on no plan of the light, with a cable up to the gallery and a little aerial there pointing straight up at the sky. It keys every time the lamp flashes. It isn't talking to anything on Earth.\n\nInside the lid, in the keeper's hand, 1969:\n\n    Det svarar. 2287,5. Det kommer från månen.\n\nIt answers. 2287.5. It comes from the Moon.\n\n2287.5 MHz is the frequency Apollo talked home on. You stand under the lamp a long time, looking up.",
		"(Masten radioklubb: 5 000 kr. \"The Moon. Well. One day, perhaps.\")"],
	"moon": ["What was answering",
		"In a crater well away from Månbas Ett, half buried in the grey dust: a ring of something like glass, taller than you, round a slowly turning rod. No seams, no bolts, no writing. It has been sending the same few notes since before the radiosonde, before the bunker, before the lighthouse; everyone who ever heard it built something to answer it.\n\nYou stand in front of it. The notes stop. The rod stops turning, pointing at you. Then the ring goes dark, and when you look up at the Earth, you could swear that something, very far away, out past everything, has just heard that somebody came.\n\nA sliver of the glass has broken off and lies in the dust. You take it.",
		"(Masten radioklubb: 10 000 kr. \"Britt says you've to come to the club and tell it properly.\")"],
}

var inv: Inventory
var tx: Array = []                 # {id, ch, f, dbm, p (the aerial), find (where to press F), node, kind}
var t := 0.0
var night := 0.0                   # 0 day .. 1 night
var lit_fn: Callable               # () -> bool: is Fyrskär's lamp burning?
var moon_dir_fn: Callable          # (from) -> Vector3: the direction of the Moon in the sky (ZERO if down)
var morse := {}                    # ident -> [period, [[on, off], ...]]
var bunker_tl: Array = []          # [[from, to, Hz], ...]
var bunker_p := 0.0
var beacon: Node3D
var _mats := {}

func setup(i: Inventory) -> void:
	inv = i
	for id in ["MOE", "MOI", "MOS"]: morse[id] = _morse(id)
	_bunker_timeline()

# ---------- the timing of each transmitter ----------
func _morse(s: String) -> Array:
	var on: Array = []
	var x := 0.0
	for ci in s.length():
		var code: String = MORSE[s[ci]]
		for k in code.length():
			var len := U if code[k] == "." else 3.0 * U
			on.append([x, x + len])
			x += len + U
		x += 2.0 * U
	return [x + 5.0 * U, on]

func _bunker_timeline() -> void:
	var x := 0.0
	for hz in MELODY:
		bunker_tl.append([x, x + 0.5, hz])
		x += 0.85
	x += 2.0
	for ch in DIGITS:
		if ch == " ":
			x += 1.0
			continue
		var d := int(ch)
		if d == 0:
			bunker_tl.append([x, x + 0.55, 1000.0])
			x += 0.85
		else:
			for k in d:
				bunker_tl.append([x, x + 0.11, 1000.0])
				x += 0.22
			x += 0.45
	bunker_p = x + 3.0

## Is this transmitter keyed right now (0/1), and at what audio pitch (Hz)? [key, hz]
func keying(tr: Dictionary, now: float) -> Array:
	match tr.kind:
		"fox":
			# three foxes, a twenty-second slot each in every minute
			if int(fmod(now, 60.0) / 20.0) != tr.slot: return [0.0, 0.0]
			var m: Array = morse[tr.id]
			var u := fmod(now, m[0])
			for e in m[1]:
				if u >= e[0] and u < e[1]: return [1.0, 760.0]
			return [0.0, 760.0]
		"sonde":
			var u := fmod(now, 4.0)
			if u > 1.1: return [0.0, 0.0]
			var bit := int(now * 80.0)
			return [1.0, 1250.0 if ((bit * 2654435761) >> 7) & 1 else 2150.0]
		"bunker":
			var u := fmod(now, bunker_p)
			for e in bunker_tl:
				if u >= e[0] and u < e[1]: return [1.0, e[2]]
			return [0.0, 0.0]
		"lighthouse":
			if not (lit_fn.is_valid() and lit_fn.call()): return [0.0, 0.0]
			if fmod(Time.get_ticks_msec() / 1000.0, 6.0) < 0.9: return [1.0, 1200.0 + 60.0 * sin(now * 50.0)]
			return [0.0, 0.0]
		"moon":
			if inv.marks.has("radio_moon"): return [0.0, 0.0]
			var u := fmod(now, 4.2)
			var vib := 1.0 + 0.012 * sin(now * 31.0)
			if u < 0.6: return [1.0, 523.0 * vib]
			if u > 0.7 and u < 1.3: return [1.0, 659.0 * vib]
			if u > 1.4 and u < 2.4: return [1.0, 494.0 * vib]
			return [0.0, 0.0]
	return [0.0, 0.0]

## What's on the air on a channel (the transmitters there, keyed or not).
func on_channel(ch: int) -> Array:
	return tx.filter(func(tr): return tr.ch == ch)

## The channels you know about.
func unlocked() -> Array:
	var u := [0, 1]
	if inv.marks.has("radio_sonde"): u.append(2)
	if inv.marks.has("radio_bunker"): u.append(3)
	if inv.marks.has("radio_lighthouse") and on_channel(4).size() > 0: u.append(4)
	return u

## Where the story's got to, for the backpack: [lines]
func log_lines() -> Array:
	var out: Array = []
	var foxes := ["MOE", "MOI", "MOS"].filter(func(f): return inv.marks.has("fox_" + f))
	out.append("Practice foxes round Ljungbymasten: %d of 3%s" % [foxes.size(), "" if foxes.size() < 3 else " ✓"])
	for k in [["radio_sonde", "403.500: the radiosonde in a Småland bog"], ["radio_bunker", "3.585: the numbers station in the mountains"], ["radio_lighthouse", "432.100: the box at Fyrskär"], ["radio_moon", "2287.500: what was answering, on the Moon"]]:
		if inv.marks.has(k[0]): out.append(k[1] + " ✓")
	out.append("Next: " + lead())
	return out

func lead() -> String:
	if not inv.marks.has("fox_MOE") or not inv.marks.has("fox_MOI") or not inv.marks.has("fox_MOS"):
		if not inv.marks.has("radio_sonde"): return "the practice foxes round Ljungbymasten, the TV mast in Småland (144.500), then the warbler on 403.500."
	if not inv.marks.has("radio_sonde"): return "the warbler on 403.500 MHz. Strongest from up by the mast, Britt said."
	if not inv.marks.has("radio_bunker"): return "3.585 MHz, \"north, the mountains\". Listen at night to get the drift of it; take bearings by day within a couple of kilometres."
	if not inv.marks.has("radio_lighthouse"): return "432.100 when Fyrskär is lit: at night, out at the edge of the archipelago east of Midtown."
	if not inv.marks.has("radio_moon") and on_channel(4).size() > 0: return "2287.500 MHz. It comes from the Moon. Point at it from here; go there to find it."
	if not inv.marks.has("radio_moon"): return "the Moon, one day. For now the foxes at the mast still send, for practice."
	return "nothing. The ring is dark. The foxes at the mast still send, for practice."

# ---------- finding ----------
func near(p: Vector3) -> Dictionary:
	for tr in tx:
		var f: Vector3 = tr.find
		if Vector2(p.x - f.x, p.z - f.z).length() < tr.get("reach", 2.6) and absf(p.y - f.y) < 4.0: return tr
	return {}

func find(tr: Dictionary) -> void:
	var mk: String = ("fox_" + tr.id) if tr.kind == "fox" else ("radio_" + tr.kind)
	if inv.marks.has(mk):
		if tr.kind == "fox": toast.emit("%s: a practice fox, still sending its name. The club leaves them out." % tr.id)
		else:
			var s: Array = STORY[tr.kind]
			note.emit(s[0], s[1], s[2])
		return
	inv.mark(mk)
	match tr.kind:
		"fox":
			var n := ["MOE", "MOI", "MOS"].filter(func(f): return inv.marks.has("fox_" + f)).size()
			if n < 3:
				toast.emit("Found %s! %d of 3. (A little grey box under an orange-and-white flag, its whip aerial in the moss.)" % [tr.id, n])
			else:
				inv.earn(500)
				var s: Array = STORY.practice
				note.emit(s[0], s[1], s[2])
		"sonde":
			inv.earn(2000)
		"bunker":
			inv.earn(4000)
		"lighthouse":
			inv.earn(5000)
		"moon":
			inv.earn(10000)
			if beacon: beacon.set_meta("dark", true)
	if tr.kind != "fox":
		var s: Array = STORY[tr.kind]
		note.emit(s[0], s[1], s[2])
	inv.save()

func intro() -> void:
	if inv.marks.has("radio_intro"): return
	inv.mark("radio_intro")
	inv.add("receiver")
	var s: Array = STORY.intro
	note.emit(s[0], s[1], s[2])
	inv.save()

# ---------- building them into the world ----------
func _mat(c: Color, emit := 0.0, metal := 0.0, rough := 0.7) -> StandardMaterial3D:
	var key := "%s/%f/%f" % [c.to_html(), emit, metal]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	_mats[key] = m
	return m

func _box(parent: Node3D, size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _rod(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r; cm.bottom_radius = r; cm.height = a.distance_to(b); cm.radial_segments = 6; cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	parent.add_child(mi)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
	return mi

## An orienteering flag: a little triangular prism, each face split corner to corner white and
## orange.
func _flag(parent: Node3D, pos: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Color(0.97, 0.97, 0.95)
	var o := Color(1.0, 0.42, 0.08)
	var s := 0.15
	var corners: Array = []
	for k in 3:
		var a := k * TAU / 3.0
		corners.append(Vector2(cos(a), sin(a)) * s)
	for k in 3:
		var c0: Vector2 = corners[k]
		var c1: Vector2 = corners[(k + 1) % 3]
		var tl := Vector3(c0.x, s * 2.0, c0.y)
		var tr := Vector3(c1.x, s * 2.0, c1.y)
		var bl := Vector3(c0.x, 0.0, c0.y)
		var br := Vector3(c1.x, 0.0, c1.y)
		for tri in [[tl, tr, bl, w], [tr, br, bl, o]]:
			st.set_color(tri[3])
			for v in [tri[0], tri[1], tri[2]]: st.add_vertex(v)
			st.set_color(tri[3])
			for v in [tri[2], tri[1], tri[0]]: st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)

## A good spot near anchor: try candidates in a ring, keep the best by score (−1 rejects).
func _spot(anchor: Vector2, r0: float, r1: float, R: Rng, score: Callable, tries := 500) -> Vector2:
	var best := anchor
	var bs := -INF
	for k in tries:
		var a := R.next() * TAU
		var r := lerpf(r0, r1, sqrt(R.next()))
		var q := anchor + Vector2(cos(a), sin(a)) * r
		var sc: float = score.call(q)
		if sc > bs: bs = sc; best = q
	return best

func _region(x: float, z: float):
	if City.south and City.south.contains(x, z): return City.south
	if City.norway and City.norway.contains(x, z): return City.norway
	if City.north and City.north.contains(x, z): return City.north
	return null

## Dry land, off the road and out of lakes and buildings.
func _land_ok(q: Vector2, col: CityCollision) -> bool:
	var g := City.ground_y(q.x, q.y)
	if g < 1.0: return false
	var reg = _region(q.x, q.y)
	if reg == null: return false
	if reg.mask_at(q.x, q.y) & 1: return false
	if reg.has_method("lake_at") and not reg.lake_at(q.x, q.y).is_empty(): return false
	if col.solid_at(q.x, g + 1.0, q.y): return false
	if reg == City.south and City.south.town and City.south.town.inside(q.x, q.y, 60.0): return false
	if reg is NorwayLand:
		for sp in reg.spots:
			if (sp[1] as Vector2).distance_to(q) < 45.0: return false
	return true

func _slope(q: Vector2) -> Vector2:
	var e := 4.0
	return Vector2(City.ground_y(q.x + e, q.y) - City.ground_y(q.x - e, q.y), City.ground_y(q.x, q.y + e) - City.ground_y(q.x, q.y - e)) / (2.0 * e)

func build(col: CityCollision, arch: Archipelago, moon) -> void:
	tx.clear()
	var R := Rng.new(5577)
	# the practice foxes round the TV mast, in the woods, a third of the way round from each other
	var mast := Vector2(650, 1500)
	_club(Vector2(658, 1542))
	var ids := ["MOE", "MOI", "MOS"]
	for k in 3:
		var dir0 := k * TAU / 3.0 + 0.4
		var anchor := mast + Vector2(cos(dir0), sin(dir0)) * 330.0
		var q := _spot(anchor, 0.0, 170.0, R, func(c: Vector2) -> float:
			if not _land_ok(c, col): return -1.0
			if c.distance_to(mast) < 160.0: return -1.0
			var f := World.forest(c.x, c.y)
			return -absf(f - 0.55) * 3.0 - _slope(c).length())
		var g := City.ground_y(q.x, q.y)
		var n := Node3D.new()
		n.position = Vector3(q.x, g, q.y)
		add_child(n)
		_box(n, Vector3(0.22, 0.12, 0.14), Vector3(0, 0.06, 0), _mat(Color(0.3, 0.32, 0.3)))
		_rod(n, Vector3(q.x + 0.06, g + 0.12, q.y), Vector3(q.x + 0.06, g + 1.3, q.y), 0.005, _mat(Color(0.1, 0.1, 0.1), 0.0, 0.8, 0.3))
		_rod(n, Vector3(q.x - 0.25, g, q.y + 0.1), Vector3(q.x - 0.25, g + 0.9, q.y + 0.1), 0.01, _mat(Color(0.5, 0.4, 0.3)))
		_flag(n, Vector3(-0.25, 0.62, 0.1))
		tx.append({"id": ids[k], "kind": "fox", "slot": k, "ch": 0, "f": 144.5, "dbm": -10.0, "p": Vector3(q.x, g + 0.8, q.y), "find": Vector3(q.x, g, q.y), "node": n})
	# the radiosonde, face down in a Småland bog: a wet, open, flat spot among trees
	var sq := _spot(Vector2(-30, 1330), 0.0, 260.0, R, func(c: Vector2) -> float:
		if not City.south or not City.south.contains(c.x, c.y) or not _land_ok(c, col): return -1.0
		var f := World.forest(c.x, c.y)
		return -absf(f - 0.35) * 2.0 - _slope(c).length() * 6.0 - City.ground_y(c.x, c.y) * 0.01)
	var sg := City.ground_y(sq.x, sq.y)
	var sn := Node3D.new()
	sn.position = Vector3(sq.x, sg, sq.y)
	add_child(sn)
	_box(sn, Vector3(0.11, 0.24, 0.08), Vector3(0, 0.05, 0), _mat(Color(0.95, 0.95, 0.92)), Vector3(PI / 2 - 0.15, 0.6, 0))
	_rod(sn, Vector3(sq.x + 0.05, sg + 0.08, sq.y), Vector3(sq.x + 0.35, sg + 0.05, sq.y + 0.2), 0.003, _mat(Color(0.8, 0.8, 0.8), 0.0, 0.8))
	for k in 6:    # balloon shreds, pale latex in the heather
		var a := k * 1.1
		_box(sn, Vector3(0.5 + 0.1 * k, 0.01, 0.25), Vector3(cos(a) * (0.9 + 0.2 * k), 0.03, sin(a) * (0.8 + 0.15 * k)), _mat(Color(0.9, 0.85, 0.7)), Vector3(0, a, 0.1))
	_box(sn, Vector3(0.9, 0.02, 0.7), Vector3(2.2, 0.08, -0.8), _mat(Color(1.0, 0.45, 0.1)), Vector3(0.12, 0.3, 0.08))   # the parachute, collapsed in the heather
	_rod(sn, Vector3(sq.x, sg + 0.05, sq.y), Vector3(sq.x + 2.0, sg + 0.08, sq.y - 0.7), 0.003, _mat(Color(0.9, 0.9, 0.9)))
	tx.append({"id": "sonde", "kind": "sonde", "ch": 1, "f": 403.5, "dbm": 6.0, "p": Vector3(sq.x, sg + 0.15, sq.y), "find": Vector3(sq.x, sg, sq.y), "node": sn})
	# the numbers station: a bunker door in a mountainside up beyond Fjellstua
	var bq := _spot(Vector2(-1640, -700), 0.0, 300.0, R, func(c: Vector2) -> float:
		if not City.norway or not City.norway.contains(c.x, c.y) or not _land_ok(c, col): return -1.0
		var s := _slope(c).length()
		if s < 0.3 or s > 1.0: return -1.0
		return -absf(s - 0.55) * 4.0 - c.distance_to(Vector2(-1640, -700)) * 0.002)
	_bunker(bq)
	# Fyrskär: the box at the lighthouse door, the aerial on the gallery
	if arch and arch.lighthouse_lamp:
		var lp: Vector3 = arch.lighthouse_lamp.global_position if arch.lighthouse_lamp.is_inside_tree() else arch.lighthouse_lamp.position
		var lg := City.ground_y(lp.x, lp.z)
		var ln := Node3D.new()
		add_child(ln)
		var door := Vector3(lp.x, lg, lp.z + 3.0)
		_box(ln, Vector3(0.4, 0.55, 0.22), door + Vector3(0, 0.6, 0), _mat(Color(0.55, 0.57, 0.55), 0.0, 0.3))
		_rod(ln, door + Vector3(0.15, 0.85, -0.05), Vector3(lp.x + 0.6, lp.y - 0.5, lp.z + 2.1), 0.01, _mat(Color(0.1, 0.1, 0.1)))
		_rod(ln, Vector3(lp.x + 1.6, lp.y - 0.6, lp.z), Vector3(lp.x + 1.6, lp.y + 1.2, lp.z), 0.01, _mat(Color(0.2, 0.2, 0.2), 0.0, 0.8))
		tx.append({"id": "lighthouse", "kind": "lighthouse", "ch": 3, "f": 432.1, "dbm": 10.0, "p": Vector3(lp.x + 1.6, lp.y + 0.5, lp.z), "find": door, "reach": 3.2, "node": ln})
	# the Moon: in a crater floor well out from the base
	if moon:
		var mo: Vector2 = MoonLand.O
		var mq := _spot(mo + Vector2(1350, -950), 0.0, 520.0, R, func(c: Vector2) -> float:
			if not moon.contains(c.x, c.y, 200.0) or c.distance_to(mo) < 1100.0: return -1.0
			return -moon.ground(c.x, c.y), 900)
		var mg: float = moon.ground(mq.x, mq.y)
		beacon = Node3D.new()
		beacon.position = Vector3(mq.x, mg, mq.y)
		add_child(beacon)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 1.25; tm.outer_radius = 1.5; tm.rings = 40; tm.ring_segments = 10
		ring.mesh = tm
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.55, 0.85, 0.95, 0.55)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.metallic = 0.6
		glass.roughness = 0.05
		glass.emission_enabled = true
		glass.emission = Color(0.3, 0.8, 1.0)
		glass.emission_energy_multiplier = 0.8
		ring.material_override = glass
		ring.rotation = Vector3(PI / 2 - 0.2, 0.3, 0.1)
		ring.position = Vector3(0, 1.0, 0)
		beacon.add_child(ring)
		var rod := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06; cm.bottom_radius = 0.1; cm.height = 2.2
		rod.mesh = cm
		rod.material_override = _mat(Color(0.15, 0.15, 0.18), 0.0, 0.9, 0.2)
		rod.position = Vector3(0, 1.0, 0)
		rod.rotation = Vector3(0, 0, PI / 2 - 0.2)
		rod.name = "rod"
		beacon.add_child(rod)
		var gl := OmniLight3D.new()
		gl.light_color = Color(0.4, 0.85, 1.0)
		gl.light_energy = 1.2
		gl.omni_range = 9.0
		gl.position = Vector3(0, 1.2, 0)
		gl.name = "glow"
		beacon.add_child(gl)
		# a ring of disturbed, darker dust round it
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 2.6; dm.bottom_radius = 3.0; dm.height = 0.06; dm.radial_segments = 28
		disc.mesh = dm
		disc.material_override = _mat(Color(0.42, 0.42, 0.43))
		disc.position = Vector3(0, 0.0, 0)
		beacon.add_child(disc)
		tx.append({"id": "moon", "kind": "moon", "ch": 4, "f": 2287.5, "dbm": 24.0, "p": Vector3(mq.x, mg + 1.0, mq.y), "find": Vector3(mq.x, mg, mq.y), "reach": 3.5, "node": beacon, "world": "moon"})
		if inv.marks.has("radio_moon"): _dark()

## The club's stand at the foot of the mast: a folding table, a rig, a Yagi on a tripod, a banner.
func _club(q: Vector2) -> void:
	var g := City.ground_y(q.x, q.y)
	var n := Node3D.new()
	n.position = Vector3(q.x, g, q.y)
	n.rotation.y = 0.4
	add_child(n)
	var top := _mat(Color(0.85, 0.85, 0.82))
	var leg := _mat(Color(0.3, 0.3, 0.3), 0.0, 0.7)
	_box(n, Vector3(1.6, 0.04, 0.7), Vector3(0, 0.74, 0), top)
	for sx in [-0.7, 0.7]:
		for sz in [-0.3, 0.3]:
			_box(n, Vector3(0.03, 0.74, 0.03), Vector3(sx, 0.37, sz), leg)
	_box(n, Vector3(0.36, 0.14, 0.28), Vector3(-0.3, 0.83, 0), _mat(Color(0.12, 0.12, 0.13)))     # the rig
	_box(n, Vector3(0.12, 0.05, 0.003), Vector3(-0.3, 0.86, 0.141), _mat(Color(1.0, 0.65, 0.2), 1.5))  # its display
	_box(n, Vector3(0.2, 0.03, 0.14), Vector3(0.35, 0.775, 0.05), _mat(Color(0.9, 0.88, 0.8)))   # the logbook
	_box(n, Vector3(0.09, 0.1, 0.09), Vector3(0.6, 0.81, -0.15), _mat(Color(0.75, 0.2, 0.15)))   # a thermos
	# the Yagi on its tripod, pointing up the hill
	var alu := _mat(Color(0.6, 0.62, 0.65), 0.0, 0.9)
	for k in 3:
		var a := k * TAU / 3.0
		_rod(n, n.to_global(Vector3(1.6 + cos(a) * 0.5, 0, -0.6 + sin(a) * 0.5)), n.to_global(Vector3(1.6, 1.6, -0.6)), 0.015, leg)
	_rod(n, n.to_global(Vector3(1.6, 1.6, -0.6)), n.to_global(Vector3(1.6, 1.75, -0.6)), 0.02, leg)
	_rod(n, n.to_global(Vector3(1.6, 1.8, 0.0)), n.to_global(Vector3(1.6, 1.8, -1.4)), 0.012, alu)
	for e in [[0.0, 1.04], [-0.5, 0.98], [-1.3, 0.88]]:
		_rod(n, n.to_global(Vector3(1.6 - e[1] * 0.5, 1.8, e[0])), n.to_global(Vector3(1.6 + e[1] * 0.5, 1.8, e[0])), 0.005, alu)
	# the banner between two poles
	for sx in [-1.2, 1.2]:
		_rod(n, n.to_global(Vector3(sx, 0, 0.9)), n.to_global(Vector3(sx, 2.2, 0.9)), 0.025, leg)
	_box(n, Vector3(2.4, 0.5, 0.01), Vector3(0, 1.85, 0.9), _mat(Color(0.95, 0.5, 0.12)))
	var b := Label3D.new()
	b.text = "MASTEN RADIOKLUBB · SK7XM"
	b.font_size = 44
	b.pixel_size = 0.0045
	b.modulate = Color(1, 1, 1)
	b.outline_size = 0
	b.position = Vector3(0, 1.85, 0.92)
	n.add_child(b)
	var b2 := b.duplicate()
	b2.position = Vector3(0, 1.85, 0.88)
	b2.rotation.y = PI
	n.add_child(b2)

func _bunker(q: Vector2) -> void:
	var g := City.ground_y(q.x, q.y)
	var up := _slope(q).normalized()          # uphill
	if up.length() < 0.5: up = Vector2(0, -1)
	var yaw := atan2(-up.x, -up.y)             # the door faces downhill
	var n := Node3D.new()
	n.position = Vector3(q.x, g - 0.4, q.y)
	n.rotation.y = yaw
	add_child(n)
	# the hill piled back over it
	var sa := atan(clampf(_slope(q).length(), 0.0, 1.2))
	var earth := _mat(Color(0.5, 0.48, 0.36), 0.0, 0.0, 1.0)
	_box(n, Vector3(8.0, 3.0, 7.0), Vector3(0, 2.4, -3.6), earth, Vector3(sa, 0, 0))
	_box(n, Vector3(10.0, 2.0, 6.0), Vector3(0, 0.6, -4.5), earth, Vector3(sa, 0, 0))
	var conc := _mat(Color(0.5, 0.5, 0.47), 0.0, 0.0, 0.95)
	# the portal: a concrete face sunk into the slope, wing walls, a steel door
	_box(n, Vector3(4.6, 3.6, 3.0), Vector3(0, 1.3, -1.0), conc)
	for sx in [-1.0, 1.0]:
		_box(n, Vector3(0.4, 2.6, 3.2), Vector3(sx * 2.5, 0.6, 1.0), conc, Vector3(-sa * 0.6, 0, 0))
	_box(n, Vector3(1.4, 2.2, 0.12), Vector3(0, 1.1, 0.52), _mat(Color(0.22, 0.3, 0.22), 0.0, 0.5, 0.6))
	_box(n, Vector3(0.6, 0.35, 0.02), Vector3(0, 1.75, 0.6), _mat(Color(0.08, 0.08, 0.08)))     # the grille
	var sign := Label3D.new()
	sign.text = "FÖRSVARSMAKTEN\nTILLTRÄDE FÖRBJUDET"
	sign.font_size = 40
	sign.pixel_size = 0.004
	sign.modulate = Color(0.85, 0.82, 0.7, 0.55)
	sign.position = Vector3(0, 2.55, 0.52)
	sign.outline_size = 0
	n.add_child(sign)
	# the long wire up the slope, along the contour, between two poles
	var along := Vector2(up.y, -up.x)
	var wood := _mat(Color(0.35, 0.28, 0.2))
	var tops: Array = []
	for s in [-1.0, 1.0]:
		var pq: Vector2 = q + up * 14.0 + along * (22.0 * s)
		var pg := City.ground_y(pq.x, pq.y)
		_rod(n, Vector3(pq.x, pg - 0.3, pq.y), Vector3(pq.x, pg + 6.0, pq.y), 0.07, wood)
		tops.append(Vector3(pq.x, pg + 5.8, pq.y))
	var wire := _mat(Color(0.1, 0.1, 0.1))
	_rod(n, tops[0], tops[1], 0.008, wire)
	var mid: Vector3 = (tops[0] + tops[1]) * 0.5
	var doorw := n.to_global(Vector3(0.6, 2.4, 0.5))
	_rod(n, mid, doorw, 0.006, wire)
	var find := n.to_global(Vector3(0, 0, 1.3))
	tx.append({"id": "bunker", "kind": "bunker", "ch": 2, "f": 3.585, "dbm": 20.0, "p": mid, "find": Vector3(find.x, City.ground_y(find.x, find.z), find.z), "reach": 2.8, "node": n, "face": -up})

func _dark() -> void:
	if not beacon: return
	var gl := beacon.get_node_or_null("glow")
	if gl: gl.visible = false
	for c in beacon.get_children():
		if c is MeshInstance3D and c.mesh is TorusMesh:
			var m: StandardMaterial3D = c.material_override.duplicate()
			m.emission_energy_multiplier = 0.0
			m.albedo_color = Color(0.3, 0.35, 0.38, 0.7)
			c.material_override = m

## Trample the grass flat round each one, so that when you've found it you can see it.
func clear_grass() -> void:
	for tr in tx:
		if tr.get("world", "") == "moon": continue
		GrassField.clear_spots.append([Vector2(tr.find.x, tr.find.z), 2.6 if tr.kind == "fox" else 4.0])
	GrassField.clear_spots.append([Vector2(658, 1542), 4.5])     # the club's stand

func update(dt: float) -> void:
	t += dt
	if beacon and is_instance_valid(beacon):
		if beacon.has_meta("dark"):
			beacon.remove_meta("dark")
			_dark()
		elif not inv.marks.has("radio_moon"):
			var rod := beacon.get_node_or_null("rod")
			if rod: rod.rotation.y += dt * 0.6

## Pictures and tests: where they all are.
func describe() -> String:
	var s := []
	for tr in tx: s.append("%s %s" % [tr.id, str(Vector3i(tr.find))])
	return ", ".join(s)
