class_name GrassField
extends Node3D
## Grass that stands up out of the ground near the camera: tufts on a jittered grid in 16 m cells
## within RADIUS, built a few cells a frame as the camera moves and dropped behind it. A spot gets
## grass if the world map (which every region paints in its own ground colours) is green there,
## it isn't on a road, and nothing solid stands on it; each tuft takes the map's colour, so the
## grass matches the meadow, moss or lawn beneath it.

const CELL := 16.0
const RADIUS := 62.0
const SPACING := 0.6

var map: Image
static var clear_spots: Array = []   # [Vector2, radius]: trodden flat (round the rävjakt transmitters)
var cells := {}          # Vector2i -> Node3D of tufts (or null where there was no grass)
var mat: ShaderMaterial
var meshes: Array = []   # [grass, meadow]
var col: CityCollision
var arch_roads: Array = []

func setup(map_img: Image, collision: CityCollision) -> void:
	map = map_img
	col = collision
	Flora.materials()
	mat = ShaderMaterial.new()
	mat.shader = preload("res://shaders/grass.gdshader")
	mat.set_shader_parameter("atlas", Flora.leaf_mat.get_shader_parameter("atlas"))
	mat.set_shader_parameter("radius", RADIUS)
	meshes = [Flora.tuft(Flora.GRASS, 0.85, 0.5), Flora.tuft(Flora.MEADOW, 0.85, 0.6)]

## Builds every cell round cp at once (for screenshots).
func fill(cp: Vector3) -> void:
	for k in 200: update(cp, 1000)

func update(cp: Vector3, per_frame := 3) -> void:
	if map == null: return
	# too high up to see blades: nothing new (keep what is there)
	if cp.y - City.ground_y(cp.x, cp.z) > 60.0: return
	var c0 := Vector2i(floori(cp.x / CELL), floori(cp.z / CELL))
	var r := int(ceil(RADIUS / CELL))
	var built := 0
	var best: Array = []
	for j in range(-r, r + 1):
		for i in range(-r, r + 1):
			var key := c0 + Vector2i(i, j)
			if cells.has(key): continue
			var d := Vector2((key.x + 0.5) * CELL - cp.x, (key.y + 0.5) * CELL - cp.z).length()
			if d < RADIUS + CELL * 0.7: best.append([d, key])
	best.sort_custom(func(a, b): return a[0] < b[0])
	for e in best:
		cells[e[1]] = _build(e[1])
		built += 1
		if built >= per_frame: break
	# drop the far ones
	for key in cells.keys():
		var d := Vector2((key.x + 0.5) * CELL - cp.x, (key.y + 0.5) * CELL - cp.z).length()
		if d > RADIUS + CELL * 2.0:
			if cells[key]: cells[key].queue_free()
			cells.erase(key)

func _map_col(x: float, z: float) -> Color:
	var px := int((x - City.WORLD_X0) / 4.0)
	var pz := int((z - City.WORLD_Z0) / 4.0)
	if px < 0 or pz < 0 or px >= map.get_width() or pz >= map.get_height(): return Color.BLACK
	return map.get_pixel(px, pz)

func _green(mc: Color) -> bool:
	return mc.g >= mc.r * 1.04 and mc.g >= mc.b * 1.15 and mc.g >= 0.2

func _on_road(x: float, z: float) -> bool:
	if City.aland and City.aland.contains(x,z): return City.aland.mask_at(x,z) & NorwayLand.M_ROAD != 0
	if City.finland and City.finland.contains(x,z): return City.finland.mask_at(x,z) & NorwayLand.M_ROAD != 0
	for cs in clear_spots:
		if Vector2(x, z).distance_to(cs[0]) < cs[1]: return true
	if City.north and City.north.contains(x, z): return City.north.mask_at(x, z) & (NorthLand.M_ROAD | NorthLand.M_PAD) != 0
	# (and no grass on the decks: quays, or up on Prekestolen and Trollstunga's bare rock)
	if City.norway and City.norway.contains(x, z): return City.norway.mask_at(x, z) & NorwayLand.M_ROAD != 0 or City.norway.deck_y(x, z) > -90.0
	# (no grass in the cabin by Åsnen, nor on its porch and jetty; nor on the shop's yard)
	if Stuga.inside(x, z, 1.2) or Stuga.on_path(x, z) or Vector2(x - Jaktbod.SHOP.x, z - Jaktbod.SHOP.y - 2.0).length() < 10.0: return true
	# the range's lane is kept mown, so you can see the plates from the bench
	if absf(x - Jaktbod.F.x) < Jaktbod.HW + 2.0 and z < Jaktbod.F.y + 3.0 and z > Jaktbod.F.y - Jaktbod.LANE - 10.0: return true
	if City.south and City.south.contains(x, z): return City.south.mask_at(x, z) & NorwayLand.M_ROAD != 0 or City.south.deck_y(x, z) > -90.0
	if City.iceland and City.iceland.contains(x, z):
		var il: IcelandLand = City.iceland
		if il.mask_at(x, z) & NorwayLand.M_ROAD or il.deck_y(x, z) > -90.0 or not is_nan(il.river_at(x, z, 1.0)): return true
		var ipl := il.plan_at(x, z)
		if ipl == 1 or ipl == 2: return true
		var ik := il.kind_at(x, z)
		return not (ik == IcelandLand.I_HAY or ik == IcelandLand.I_PAST or ik == IcelandLand.I_HEATH or ik == IcelandLand.I_TOWN or ik == IcelandLand.I_LUPINE)
	if City.denmark and City.denmark.contains(x, z):
		var dk: DenmarkLand = City.denmark
		if dk.mask_at(x, z) & NorwayLand.M_ROAD or dk.deck_y(x, z) > -90.0: return true
		var pl := dk.plan_at(x, z)
		if pl == 1 or pl == 2 or pl == 4 or pl == 6: return true
		var kk := dk.kind_at(x, z)
		return kk == DenmarkLand.K_BEACH or (kk == DenmarkLand.K_CITY and pl != 3 and pl != 5)
	return false

func _build(key: Vector2i) -> Node3D:
	var lists := [[], []]
	var n := int(CELL / SPACING)
	# on the islands the map is drawn in paper colours, so ask the island itself instead
	var cx := (key.x + 0.5) * CELL
	var cz := (key.y + 0.5) * CELL
	var isl := {}
	var norway_k: bool = City.norway != null and City.norway.contains(cx, cz)
	if City.arch and City.arch.contains(cx, cz):
		isl = City.arch.island_at(cx, cz)
		if isl.is_empty() or not isl.kind in ["cabins", "forest", "village", "park"]: return null
		arch_roads = City.arch.roads_near(Rect2(key.x * CELL, key.y * CELL, CELL, CELL))
	for j in n:
		for i in n:
			var hh := absi(hash(Vector3i(key.x * 64 + i, key.y * 64 + j, 5)))
			# (half as thick on Norway's hillsides: tufts on a slope facing you stack up into a lot of
			# overdraw, and that's where the frame rate was worst)
			if norway_k and hh % 2 == 0: continue
			var x := key.x * CELL + (i + float(hh % 97) / 97.0) * SPACING
			var z := key.y * CELL + (j + float((hh / 97) % 89) / 89.0) * SPACING
			var mc := _map_col(x, z)
			if not isl.is_empty():
				var ih := City.arch.terrain(x, z)
				if ih < 1.2 or absf(City.arch.terrain(x + 1.5, z) - ih) > 0.5: continue
				mc = Color(0.42, 0.54, 0.26)
				var on_path := false
				for rd in arch_roads:
					if Geometry2D.get_closest_point_to_segment(Vector2(x, z), rd[0], rd[1]).distance_to(Vector2(x, z)) < rd[2] + 0.5:
						on_path = true
						break
				if on_path: continue
			# green enough to be grass (not rock, sand, snow, fields, tarmac or water)
			if isl.is_empty() and not _green(mc): continue
			# keep a margin off roads, sand and rock: the map pixels round about must be green too
			if isl.is_empty() and not (_green(_map_col(x + 3.0, z)) and _green(_map_col(x - 3.0, z)) and _green(_map_col(x, z + 3.0)) and _green(_map_col(x, z - 3.0))): continue
			if _on_road(x, z): continue
			var y := City.ground_y(x, z)
			if y < 0.3: continue
			if col.hits(x, z, y + 0.2, 0.05): continue
			var l := mc.r * 0.3 + mc.g * 0.59 + mc.b * 0.11
			var tint := Color(mc.r / l, mc.g / l, mc.b / l).lerp(Color(0.85, 0.82, 0.7), 0.5) * (0.62 + 0.28 * float((hh / 7) % 100) / 100.0)
			tint.a = 1.0
			var s := 0.7 + float((hh / 11) % 100) / 140.0
			var b := Basis(Vector3.UP, float(hh % 628) / 100.0).scaled(Vector3(s, s * (0.8 + float((hh / 3) % 50) / 100.0), s))
			lists[1 if (hh / 13) % 9 == 0 else 0].append([Transform3D(b, Vector3(x, y - 0.03, z)), tint])
	if lists[0].is_empty() and lists[1].is_empty(): return null
	var holder := Node3D.new()
	for k in 2:
		if lists[k].is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = meshes[k]
		mm.instance_count = lists[k].size()
		for q in lists[k].size():
			mm.set_instance_transform(q, lists[k][q][0])
			mm.set_instance_color(q, lists[k][q][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
	add_child(holder)
	return holder
