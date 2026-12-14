class_name Inventory
extends RefCounted
## Everything about you that lasts between sessions (user://inventory.json): what you carry (items
## by id and count, which one is in your hand), your money, your catch (every fish, and whether
## it's still in the cool box or sold), your game (meat in kilos, trophies with their scores), the
## specimens delivered to Area FemtioEtt, your two skills (hunting and angling, as experience
## that buys levels and perks), the jobs on the board, whether you own the cabin, and a few
## milestones the cabin remembers (a walk on the Moon, a fast lap, a 500 m hit).

signal changed
signal money_changed(delta: int)
signal level_up(skill: String, level: int)

const PATH := "user://inventory.json"
## id -> [name, description, can be held, sell price each (kr, 0 = keep)]
const ITEMS := {
	"rod": ["Fishing rod", "A two-metre spinning rod with a red-and-white float. Hold it (1) and click to cast into water: the sea, a lake, the harbour, or a hole in the ice.", true, 0],
	"licence": ["Jaktkort", "This year's hunting licence, stamped by Naturvårdsverket. Lets the shop sell you a rifle, and lets you hunt.", false, 0],
	"rifle": ["Rifle, 6.5×55 Swedish", "A bolt-action hunting rifle in the classic Swedish moose calibre, with a 3–12× scope (mil reticle in the first focal plane, 0.1 mil clicks), zeroed at 100 m. Hold it (2). Right mouse: the scope.", true, 0],
	"ammo": ["6.5×55 cartridges", "140 grain soft points: 790 m/s at the muzzle, ballistic coefficient 0.47 (G1).", false, 0],
	"carbine": ["Semi-auto rifle, .308", "A black semi-automatic .308 Win. with a 20-round magazine and a red-dot sight. Hold it (6). Right mouse: the dot up to your eye (1.6×). One shot per click, as fast as you like. R reloads.", true, 0],
	"ammo308": [".308 Win. cartridges", "150 grain full metal jacket, 820 m/s.", false, 0],
	"pistol": ["Pistol, 9 mm", "A polymer-framed 9 mm with a 17-round magazine and three-dot sights. Hold it (7). Right mouse: the sights. R reloads.", true, 0],
	"ammo9": ["9 mm cartridges", "124 grain full metal jacket, 360 m/s: a fat, slow bullet that runs out of speed fast.", false, 0],
	"bat": ["Baseball bat", "Ash, 34 inches, somebody's initials carved in the handle. Hold it (from the action bar) and click to swing.", true, 0],
	"klubba": ["Ice hockey stick", "A Finnish composite stick, taped. Hold it (from the action bar) and click to swing.", true, 0],
	"kofot": ["Crowbar", "A red crowbar, old mine stock. Hold it (from the action bar) and click to swing.", true, 0],
	"demon_heart": ["Demon Heart", "Black and wet and still beating, warm in your hand, from the middle of the circle in Svartholet. Hold it and click: for a minute you are the demon. It needs a minute to beat itself back to life after.", true, 0],
	"rangefinder": ["Laser rangefinder", "7× and a laser: hold it (3), aim, click, and it gives the distance and the angle.", true, 0],
	"receiver": ["Rävjakt receiver", "Masten radioklubb's handheld receiver, with a three-element Yagi for 2 m and 70 cm and a ferrite loop for 80 m. Hold it (5), raise the aerial (right mouse) and turn: loudest where the signal's coming from. Click to take a bearing; they go on your map.", true, 0],
	"windmeter": ["Wind meter", "A pocket anemometer. Hold it (4) up: it gives the wind's speed and where it's coming from, across your line of sight.", true, 0],
	"boot": ["Old boot", "A waterlogged rubber boot. Someone in Midtown is walking about in just the one.", false, 5],
	"bicycle": ["Rusty bicycle", "Hauled up off the bottom. It has seen better days, and the harbour.", false, 40],
	"crown": ["Old coin", "A worn silver coin, very old. The shop's owner would give a lot for it.", false, 2500],
	"meat_moose": ["Älgkött (moose meat)", "Kilos of it, butchered and bagged.", false, 45],
	"meat_roe": ["Rådjurskött (venison)", "Kilos of it, the finest game meat there is.", false, 140],
	"meat_boar": ["Vildsvinskött (wild boar)", "Kilos of it, dark and rich.", false, 55],
	"meat_hare": ["Harkött (hare)", "Kilos of it.", false, 60],
}

var items := {}            # id -> count (meat: kilos)
const GRID := 36           # the backpack's slots, 9 across and 4 down
const DEFAULT_BAR := ["rod", "rifle", "rangefinder", "windmeter", "receiver", "carbine", "pistol", "bat", "klubba", "kofot"]
var grid: Array = []       # GRID slots: an item id or "" (where things are in the backpack)
var bar: Array = []        # the action bar, keys 1..9, 0: an id you can hold, or ""
var bar_seen := {}         # things already put on the bar once (so one you took off stays off)
var held := ""             # the id of what's in your hand, or ""
var money := 0
var fish: Array = []       # {sp, name, kg, where, sold}
var game: Array = []       # every animal taken: {sp, name, d (shot distance), where, score}
var trophies: Array = []   # {sp, name, score, label, where}
var delivered := {}        # species -> count
var xp := {"hunting": 0, "angling": 0}
var jobs: Array = []       # the board's current jobs (jobs.gd)
var jobs_done := 0
var cabin := false
var marks := {}            # milestones: "moon", "lap", "plate500", "abduct", "space"...
var save_enabled := true
var fresh := true          # never saved before: a first visit

func has(id: String) -> bool: return items.get(id, 0) > 0
func count(id: String) -> int: return items.get(id, 0)

func add(id: String, n := 1) -> void:
	items[id] = items.get(id, 0) + n
	if items[id] <= 0: items.erase(id)
	_changed()

func take(id: String, n := 1) -> bool:
	if count(id) < n: return false
	add(id, -n)
	return true

func hold(id: String) -> void:
	held = id if has(id) and ITEMS.get(id, ["", "", false])[2] else ""
	_changed()

func pay(kr: int) -> bool:
	if money < kr: return false
	money -= kr
	money_changed.emit(-kr)
	_changed()
	return true

func earn(kr: int) -> void:
	money += kr
	money_changed.emit(kr)
	_changed()

func mark(key: String, value = true) -> void:
	marks[key] = value
	_changed()

func add_fish(f: Dictionary) -> void:
	fish.append({"sp": f.sp, "name": f.name, "kg": snappedf(f.kg, 0.01), "where": f.get("where", ""), "sold": false})
	_changed()

func add_delivered(c: Dictionary) -> void:
	for k in c: delivered[k] = delivered.get(k, 0) + int(c[k])
	_changed()

## Experience: level 2 at 100, then each level wants 50 more than the last, up to 10.
static func next_at(x: int) -> Array:
	var lv := 1
	var need := 100
	var acc := 0
	while lv < 10 and x >= acc + need:
		acc += need
		lv += 1
		need += 50
	return [lv, acc, acc + need]

static func level_of(x: int) -> int: return next_at(x)[0]

func level(skill: String) -> int: return level_of(xp.get(skill, 0))

func gain(skill: String, n: int) -> void:
	var before := level(skill)
	xp[skill] = xp.get(skill, 0) + n
	var after := level(skill)
	_changed()
	if after > before: level_up.emit(skill, after)

## Fish grouped: name -> [count, heaviest kg]
func fish_summary() -> Dictionary:
	var out := {}
	for f in fish:
		var e: Array = out.get(f.name, [0, 0.0])
		e[0] += 1
		e[1] = maxf(e[1], f.kg)
		out[f.name] = e
	return out

## The best trophy of a species (by score), or {}.
func best_trophy(sp: String) -> Dictionary:
	var best := {}
	for t in trophies:
		if t.sp == sp and (best.is_empty() or t.score > best.score): best = t
	return best

func heaviest_fish() -> Dictionary:
	var best := {}
	for f in fish:
		if best.is_empty() or f.kg > best.kg: best = f
	return best

## Every item you have has a place in the backpack (the first free one), nothing you've lost
## keeps one, and a thing you can hold goes on the action bar the first time you get it: in its
## usual slot if that's free, else the first free one.
func sync_slots() -> void:
	if grid.size() != GRID:
		grid.resize(GRID)
	for i in GRID:
		if grid[i] == null: grid[i] = ""
	if bar.size() != 10:
		bar.resize(10)
	for i in 10:
		if bar[i] == null: bar[i] = ""
	for i in GRID:
		if grid[i] != "" and not has(grid[i]): grid[i] = ""
	for id in items:
		if items[id] <= 0 or grid.has(id): continue
		var f := grid.find("")
		if f >= 0: grid[f] = id
	for i in 10:
		if bar[i] != "" and not has(bar[i]): bar[i] = ""
	for id in items:
		if items[id] <= 0 or bar_seen.has(id) or not ITEMS.get(id, ["", "", false])[2]: continue
		bar_seen[id] = true
		if bar.has(id): continue
		var want := DEFAULT_BAR.find(id)
		if want >= 0 and bar[want] == "": bar[want] = id
		elif bar.find("") >= 0: bar[bar.find("")] = id

func _changed() -> void:
	sync_slots()
	save()
	changed.emit()

func save() -> void:
	if not save_enabled: return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify({"items": items, "held": held, "money": money, "fish": fish, "game": game, "trophies": trophies,
		"delivered": delivered, "xp": xp, "jobs": jobs, "jobs_done": jobs_done, "cabin": cabin, "marks": marks,
		"grid": grid, "bar": bar, "bar_seen": bar_seen}))
	fresh = false

func load_saved() -> void:
	if not FileAccess.file_exists(PATH): return
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(d) != TYPE_DICTIONARY: return
	fresh = false
	for k in d.get("items", {}): items[k] = int(d.items[k])
	held = str(d.get("held", ""))
	money = int(d.get("money", 0))
	fish = d.get("fish", [])
	for f in fish:
		if not f.has("sold"): f["sold"] = false
	game = d.get("game", [])
	trophies = d.get("trophies", [])
	for k in d.get("delivered", {}): delivered[k] = int(d.delivered[k])
	for k in d.get("xp", {}): xp[k] = int(d.xp[k])
	jobs = d.get("jobs", [])
	jobs_done = int(d.get("jobs_done", 0))
	cabin = bool(d.get("cabin", false))
	marks = d.get("marks", {})
	grid = d.get("grid", [])
	bar = d.get("bar", [])
	bar_seen = d.get("bar_seen", {})
	if bar.is_empty():
		# an older save: the keys as they were
		bar = DEFAULT_BAR.duplicate()
	sync_slots()
