class_name Inventory
extends RefCounted
## What you carry, what you've caught and what you've handed over, kept between sessions
## (user://inventory.json). Items by id and count, which one is in your hand, every fish with its
## species, weight and where it bit, and the specimens delivered to Area FemtioEtt.

signal changed

const PATH := "user://inventory.json"
## id -> [name, description, can be held]
const ITEMS := {
	"rod": ["Fishing rod", "A two-metre spinning rod with a red-and-white float. Hold it (1) and click to cast into water: the sea, a lake, the harbour, or a hole in the ice.", true],
	"boot": ["Old boot", "A waterlogged rubber boot. Someone in Midtown is walking about in just the one.", false],
	"bicycle": ["Rusty bicycle", "Hauled up off the bottom. It has seen better days, and the harbour.", false],
	"crown": ["Old coin", "A worn silver coin, very old. How did it get down there?", false],
}

var items := {}            # id -> count
var held := ""             # the id of what's in your hand, or ""
var fish: Array = []       # {sp, name, kg, where}
var delivered := {}        # species -> count
var save_enabled := true

func has(id: String) -> bool: return items.get(id, 0) > 0

func add(id: String, n := 1) -> void:
	items[id] = items.get(id, 0) + n
	_changed()

func hold(id: String) -> void:
	held = id if has(id) and ITEMS.get(id, ["", "", false])[2] else ""
	_changed()

func add_fish(f: Dictionary) -> void:
	fish.append({"sp": f.sp, "name": f.name, "kg": snappedf(f.kg, 0.01), "where": f.get("where", "")})
	_changed()

func add_delivered(c: Dictionary) -> void:
	for k in c: delivered[k] = delivered.get(k, 0) + int(c[k])
	_changed()

## Fish grouped: name -> [count, heaviest kg]
func fish_summary() -> Dictionary:
	var out := {}
	for f in fish:
		var e: Array = out.get(f.name, [0, 0.0])
		e[0] += 1
		e[1] = maxf(e[1], f.kg)
		out[f.name] = e
	return out

func _changed() -> void:
	save()
	changed.emit()

func save() -> void:
	if not save_enabled: return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify({"items": items, "held": held, "fish": fish, "delivered": delivered}))

func load_saved() -> void:
	if not FileAccess.file_exists(PATH): return
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(d) != TYPE_DICTIONARY: return
	for k in d.get("items", {}): items[k] = int(d.items[k])
	held = str(d.get("held", ""))
	fish = d.get("fish", [])
	for k in d.get("delivered", {}): delivered[k] = int(d.delivered[k])
