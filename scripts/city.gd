class_name City
## World layout constants and small helpers for the Midtown street grid.
## Godot and three.js share axes (Y up, -Z forward), so the original numbers carry over unchanged.

const NX := 7          # blocks east-west
const NZ := 10         # blocks north-south
const W := 80.0        # block width (x)
const D := 48.0        # block depth (z)
const AW := 24.0       # avenue width
const SW := 14.0       # street width
const M := 18.0        # promenade margin around the island
const CURB := 0.15
const PX := W + AW
const PZ := D + SW
const X0 := -(NX * W + (NX + 1) * AW) / 2.0
const Z0 := -(NZ * D + (NZ + 1) * SW) / 2.0
const X1 := -X0
const Z1 := -Z0
const XMIN := X0 - M
const XMAX := X1 + M
const ZMIN := Z0 - M
const ZMAX := Z1 + M
const WATER_Y := -1.6
# the whole playable world: the island, the northern countryside and the archipelago to the east
const WORLD_X0 := -9000.0      # (Iceland, far out in the north-west)
const WORLD_X1 := 8500.0
const WORLD_Z0 := -7200.0
const WORLD_Z1 := 6400.0
const BRIDGE_AVE := 4      # 7th Ave runs north out of the city as Road 51 into Finland
const BRIDGE_ST := 3       # W 49th St runs east onto the bridge to Stadsholmen
const SOUTH_AVE := 4       # 7th Ave runs south out of the city as the E4 into Småland
const BRIDGE_WST := 7      # W 45th St runs west out of the city as the E16 into Norway

static var aland
static var finland
static var north: NorthLand = null
static var arch: Archipelago = null
static var norway: NorwayLand = null
static var south: SouthLand = null
static var denmark: DenmarkLand = null
static var iceland: IcelandLand = null
static var rail = null          # the Railway, once built
static var moon = null          # the Moon's landing country (MoonLand), far off to the north

## Out past the Earth's map: the Moon has its own patch of ground, and gravity a sixth of ours.
static func on_moon(x: float, z: float) -> bool:
	return moon != null and moon.contains(x, z)

static func gravity_k(x: float, z: float) -> float:
	return 0.165 if on_moon(x, z) else 1.0

## The edges a flyer is turned back at: the Earth's map, or the Moon's patch.
static func bounds_at(x: float, z: float) -> Rect2:
	if Planet.far: return Rect2(-1e6, -1e6, 2e6, 2e6)
	if on_moon(x, z): return moon.rect()
	return Rect2(WORLD_X0, WORLD_Z0, WORLD_X1 - WORLD_X0, WORLD_Z1 - WORLD_Z0)

## View distance (settings, 0.4..1). Things that fade out with distance register here, so the
## setting can pull them all in at once.
static var view_k := 1.0
static var _vis_nodes: Array = []

static func vis(n: GeometryInstance3D, range_end: float) -> void:
	n.set_meta("vis_end", range_end)
	n.visibility_range_end = range_end * view_k
	n.visibility_range_end_margin = 40.0
	_vis_nodes.append(n)

static func vis_begin(n: GeometryInstance3D, range_begin: float) -> void:
	n.set_meta("vis_begin", range_begin)
	n.visibility_range_begin = range_begin * view_k
	n.visibility_range_begin_margin = 40.0
	_vis_nodes.append(n)

static func set_view(k: float) -> void:
	view_k = k
	for n in _vis_nodes:
		if not is_instance_valid(n): continue
		if n.has_meta("vis_end"): n.visibility_range_end = n.get_meta("vis_end") * k
		if n.has_meta("vis_begin"): n.visibility_range_begin = n.get_meta("vis_begin") * k

const AVES := ["11th Ave", "10th Ave", "9th Ave", "8th Ave", "7th Ave", "6th Ave", "5th Ave", "Madison Ave"]

static func ave_x(i: int) -> float: return X0 + AW / 2.0 + i * PX
static func st_z(j: int) -> float: return Z0 + SW / 2.0 + j * PZ
static func block_x(i: int) -> float: return X0 + AW + i * PX
static func block_z(j: int) -> float: return Z0 + SW + j * PZ
static func is_park(i: int, j: int) -> bool: return (i == 3 or i == 4) and (j == 6 or j == 7)

static func ave_band(x: float) -> bool:
	if x < X0 or x > X1: return false
	return fmod(x - X0, PX) < AW

static func st_band(z: float) -> bool:
	if z < Z0 or z > Z1: return false
	return fmod(z - Z0, PZ) < SW

## Height of the ground at x,z: road or sidewalk on the island, the bridge, the northern
## countryside (terrain, roads, lake ice), or open water.
static func ground_y(x: float, z: float) -> float:
	if Planet.far: return Planet.ground(x, z)
	if moon and moon.contains(x, z): return moon.ground(x, z)
	if aland and aland.contains(x,z): return aland.ground(x,z)
	if finland and finland.contains(x,z): return finland.ground(x,z)
	if rail:
		var py: float = rail.platform_y(x, z)
		if py > -90.0: return py
	if x >= XMIN and x <= XMAX and z >= ZMIN and z <= ZMAX:
		return 0.0 if (ave_band(x) or st_band(z)) else CURB
	if north:
		var b := north.bridge_y(x, z)
		if b > -90: return b
		if north.contains(x, z): return maxf(-1.5, north.ground(x, z))
	if arch and (arch.contains(x, z) or arch.deck(x, z) > -90): return arch.ground(x, z)
	if denmark:
		var db := denmark.bridge_y(x, z)
		if db > -90: return db
	if norway:
		var nb := norway.bridge_y(x, z)
		if nb > -90: return nb
		if norway.contains(x, z): return maxf(-1.5, norway.ground(x, z))
	if south and south.contains(x, z): return maxf(-1.5, south.ground(x, z))
	if denmark and denmark.contains(x, z): return maxf(-1.5, denmark.ground(x, z))
	if iceland:
		var ib := iceland.bridge_y(x, z)
		if ib > -90: return ib
		if iceland.contains(x, z): return maxf(-1.5, iceland.ground(x, z))
	return -1.5

## Can someone stand here (with margin m)? Island, bridge deck or dry northern land.
static func in_world(x: float, z: float, m: float) -> bool:
	if Planet.far: return true            # out at sea, round the planet: swim where you like
	if moon and moon.contains(x, z): return moon.contains(x, z, m)
	if aland and aland.contains(x,z): return aland.terrain(x,z) > -0.6
	if finland and finland.contains(x,z): return finland.on_deck(x,z,m) or finland.terrain(x,z) > -0.6
	# the north, west and south edges run straight on into land, so only the east side
	# (the archipelago) keeps a margin
	if x >= XMIN and x < XMAX - m and z >= ZMIN and z <= ZMAX: return true
	if north:
		if north.bridge_y(x, z, m) > -90: return true
		if north.contains(x, z) and north.ground(x, z) > -0.6: return true
	if arch:
		if arch.contains(x, z) and arch.walkable(x, z, m): return true
		# the bridge decks, including the strip where Strömbron meets the city's edge
		if arch.deck(x, z) > -90: return true
		if x <= XMAX + 0.1 and arch.deck(x + m + 0.2, z) > -90: return true
	if norway:
		if norway.bridge_y(x, z, m) > -90: return true
		if norway.contains(x, z) and norway.ground(x, z) > -0.6: return true
	if south and south.contains(x, z) and south.ground(x, z) > -0.6: return true
	if denmark:
		if denmark.bridge_y(x, z, m) > -90: return true
		if denmark.contains(x, z) and denmark.ground(x, z) > -0.6: return true
	if iceland:
		if iceland.bridge_y(x, z, m) > -90: return true
		if iceland.contains(x, z) and iceland.ground(x, z) > -0.6: return true
	return false

## Height of the land itself, ignoring bridges and jetties (for boats: anything above the water
## surface is a shore to run into).
static func land_y(x: float, z: float) -> float:
	if Planet.far: return Planet.land(x, z)
	if moon and moon.contains(x, z): return moon.ground(x, z)
	if aland and aland.contains(x,z): return aland.terrain(x,z)
	if finland and finland.contains(x,z): return finland.terrain(x,z)
	if x >= XMIN and x <= XMAX and z >= ZMIN and z <= ZMAX: return 0.0
	if north and north.contains(x, z): return north.terrain(x, z)
	if arch and arch.contains(x, z): return arch.terrain(x, z)
	if norway and norway.contains(x, z): return norway.terrain(x, z)
	if south and south.contains(x, z): return south.terrain(x, z)
	if denmark and denmark.contains(x, z): return denmark.terrain(x, z)
	if iceland and iceland.contains(x, z): return iceland.terrain(x, z)
	return -8.0

## The water's surface at (x, z): the sea, an open lake, one of Iceland's rivers; NAN where there's
## none (dry land, a bridge, ice). What a car wades through, a horse fords, a boat floats on.
static func water_surface(x: float, z: float) -> float:
	if Planet.far: return Planet.SEA if Planet.land(x, z) < Planet.SEA else NAN
	if north and north.contains(x,z) and north.lake_q(x,z)<1.17 and north.terrain(x,z)<NorthLand.ICE_Y:
		return NorthLand.ICE_Y
	if finland and finland.on_deck(x,z): return NAN
	if x >= XMIN and x <= XMAX and z >= ZMIN and z <= ZMAX: return NAN
	for L in [iceland, denmark, south, norway]:
		if L == null or not L.contains(x, z): continue
		if L.bridge_y(x, z) > -90.0: return NAN
		var t: float = L.terrain(x, z)
		var s := WATER_Y if t < WATER_Y else NAN
		var l: Dictionary = L.lake_at(x, z)
		if not l.is_empty() and not l.frozen and float(l.level) > t: s = float(l.level) if is_nan(s) else maxf(s, float(l.level))
		if L == iceland:
			var rv := iceland.river_at(x, z)
			if not is_nan(rv) and rv > t: s = rv if is_nan(s) else maxf(s, rv)
		return s
	return WATER_Y if land_y(x, z) < WATER_Y else NAN

## How deep the water is at (x, z) over the bottom (0 on dry land).
static func water_depth(x: float, z: float) -> float:
	var s := water_surface(x, z)
	if is_nan(s): return 0.0
	return maxf(0.0, s - land_y(x, z))

## How much grip the surface gives a tyre: 1 on city tarmac, less on snow and much less on ice.
static func grip(x: float, z: float) -> float:
	if Planet.far: return Planet.grip(x, z)
	if moon and moon.contains(x, z): return 0.7
	if aland and aland.contains(x,z): return aland.grip(x,z)
	if finland and finland.contains(x,z): return finland.grip(x,z)
	if north and north.contains(x,z) and z < ZMIN - 2 and north.bridge_y(x, z) < -90: return north.grip(x, z)
	if arch and x > XMAX + 1 and arch.contains(x, z): return arch.grip(x, z)
	if norway and x < XMIN - 1 and norway.contains(x, z): return norway.grip(x, z)
	if denmark and denmark.bridge_y(x, z) > -90: return 0.9
	if south and z > ZMAX + 1 and south.contains(x, z): return south.grip(x, z)
	if denmark and denmark.contains(x, z): return denmark.grip(x, z)
	if iceland:
		if iceland.bridge_y(x, z) > -90: return 0.9
		if iceland.contains(x, z): return iceland.grip(x, z)
	return 1.0

static func ordinal(n: int) -> String:
	var s := n % 100
	if s > 10 and s < 14: return str(n) + "th"
	var suf := ["th", "st", "nd", "rd"]
	return str(n) + (suf[n % 10] if n % 10 < 4 else "th")

## sRGB hex to linear colour, so the original palette reads the same under Godot's linear pipeline.
static func col(hex: int) -> Color:
	return Color.hex((hex << 8) | 0xff).srgb_to_linear()

## A surface finish for the city shader, carried in the colour's alpha: the geometry stays a plain
## box and the shader draws the boards, tiles or bricks. Kinds: "boards" (vertical panel),
## "clapboard" (horizontal panel), "roof" (tiles if red, else standing-seam metal), "render",
## "brick", "stone". The alpha is otherwise unused by the city shader.
const FINISH := {"tiles": 0.4, "slabs": 0.45, "planks": 0.5, "boards": 0.5, "clapboard": 0.55, "wood": 0.63, "roof": 0.7, "render": 0.8, "brick": 0.85, "stone": 0.9, "rock": 0.95}
static func finish(c: Color, kind: String) -> Color:
	return Color(c.r, c.g, c.b, FINISH[kind])

## sRGB hex colour, for material and light properties (Godot converts those itself).
static func hexc(hex: int) -> Color:
	return Color.hex((hex << 8) | 0xff)
