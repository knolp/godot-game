class_name Jobs
extends RefCounted
## The noticeboard outside Jakt & Fiske: three jobs pinned up at a time, from the farmers, the
## hunting team, the restaurant in Midtown, the range, the space company in Kiruna, and once in a
## while an envelope with no sender. Do one and the money's paid straight away (it's a small
## place; they trust you) and a new note goes up.
## Each job is matched against what happens in the world: a kill (species, distance, antler
## points, how clean), a fish (species, weight, where), a steel plate rung, a landing on the Moon,
## a lap of Skåneringen, specimens delivered.

signal done(job: Dictionary, reward: int)

## id: [title, who's asking, the note, reward kr, skill, xp, event type, condition]
const POOL := {
	"boar": ["Vildsvin i havren", "Bengtssons gård, Skåne", "The wild boar have been at our oats again, rooting up half a field a night. Take one, any one. — Bengtsson", 2500, "hunting", 120, "kill", {"sp": "boar"}],
	"moose_bull": ["En tjur till jaktlaget", "Ekeby jaktlag", "We're one bull short of our quota. Bring down a moose bull of eight points or more. — Ekeby jaktlag", 6000, "hunting", 220, "kill", {"sp": "moose", "pts": 8}],
	"moose": ["Älg till frysen", "Ekeby jaktlag", "Freezers are empty. A moose, any moose, before the snow. — Ekeby jaktlag", 3500, "hunting", 160, "kill", {"sp": "moose"}],
	"roe_long": ["Ett långt skott", "Skjutbanan", "Roe deer are skittish. Take one at 200 m or more and the range buys you a box of cartridges. — Ture at the range", 2200, "hunting", 150, "kill", {"sp": "roe", "d": 200.0}],
	"hare": ["Harar i trädgården", "Fru Lindqvist, Ekeby", "Something is eating my tulips. I believe it is a hare. — Agda Lindqvist", 600, "hunting", 40, "kill", {"sp": "hare"}],
	"plate500": ["500 meter", "Skjutbanan", "Ring the 500 m plate. One hit. It's harder than it looks. — Ture", 1500, "hunting", 90, "plate", {"d": 500.0}],
	"plate300": ["Ring the 300", "Skjutbanan", "Three hundred metres, first shot, no sighters. Ring it. — Ture", 700, "hunting", 50, "plate", {"d": 300.0}],
	"pike": ["Gädda till Kvarnen", "Restaurang Kvarnen, Midtown", "Our pike quenelles need a pike of 4 kilos or better. Bring it in and we'll pay well. — Chef Mattias", 1800, "angling", 110, "fish", {"sp": "gadda", "kg": 4.0}],
	"perch": ["Abborre, fem stycken", "Restaurang Kvarnen, Midtown", "Five perch for Friday's fried perch. Any size. — Chef Mattias", 900, "angling", 60, "fish", {"sp": "abborre", "n": 5}],
	"char": ["Röding genom isen", "Kuusijärvi kalastus", "Bring us an Arctic char from under the ice up north. — Aila", 2000, "angling", 120, "fish", {"sp": "roding"}],
	"salmon": ["En lax från fjorden", "Fjordbu Fisk", "One Atlantic salmon from the fjord. Fly it in fresh. — Ola", 2600, "angling", 150, "fish", {"sp": "laks"}],
	"zander": ["Gös", "Restaurang Kvarnen, Midtown", "A zander, from any of the lakes. Nothing beats it. — Chef Mattias", 1400, "angling", 90, "fish", {"sp": "gos"}],
	"moon": ["Bilder från Månen", "Kiruna rymdbas", "We pay for pictures from the Moon. Land by Månbas Ett and walk about a bit. — Mission control, Kiruna", 8000, "", 0, "moon", {}],
	"lap": ["Ett snabbt varv", "Skåneringen", "Lap Skåneringen in under 1:30 in anything with wheels. — The track", 2000, "", 0, "lap", {"t": 90.0}],
	"sheep": ["Ett brev utan avsändare", "?", "We require three more of the woolly ones. You know where to bring them.", 5000, "", 0, "deliver", {"n": 3}],
}

var inv: Inventory
var _rng := RandomNumberGenerator.new()
var _perch := 0

func _init(i: Inventory) -> void:
	inv = i
	_rng.randomize()
	if inv.jobs.is_empty():
		for k in 3: _draw()

func _draw() -> void:
	var have := []
	inv.jobs = inv.jobs.filter(func(j): return j.id != "moon")
	for j in inv.jobs: have.append(j.id)
	var pool := []
	for id in POOL:
		if id in have: continue
		if id == "sheep" and inv.delivered.is_empty(): continue
		if id == "moon": continue          # (the Moon is parked for now)
		pool.append(id)
	if pool.is_empty(): return
	var id: String = pool[_rng.randi() % pool.size()]
	inv.jobs.append({"id": id, "n": 0})
	inv.save()

## Something happened: does it finish a job?
func event(e: Dictionary) -> void:
	for j in inv.jobs.duplicate():
		var spec: Array = POOL.get(j.id, [])
		if spec.is_empty(): continue
		if spec[6] != e.type: continue
		var c: Dictionary = spec[7]
		var ok := true
		match e.type:
			"kill":
				ok = e.sp == c.sp and e.get("d", 0.0) >= c.get("d", 0.0) and e.get("pts", 0) >= c.get("pts", 0)
			"fish":
				ok = e.sp == c.sp and e.get("kg", 0.0) >= c.get("kg", 0.0)
				if ok and c.has("n"):
					j.n = int(j.n) + 1
					ok = j.n >= c.n
					if not ok: inv.save()
			"plate":
				ok = e.d >= c.d
			"lap":
				ok = e.t <= c.t
			"deliver":
				j.n = int(j.n) + int(e.n)
				ok = j.n >= c.n
		if ok: _finish(j)

func _finish(j: Dictionary) -> void:
	var spec: Array = POOL[j.id]
	inv.jobs.erase(j)
	inv.jobs_done += 1
	inv.earn(spec[3])
	if spec[4] != "": inv.gain(spec[4], spec[5])
	done.emit(j, spec[3])
	_draw()

static func title(j: Dictionary) -> String: return POOL[j.id][0]
static func who(j: Dictionary) -> String: return POOL[j.id][1]
static func note(j: Dictionary) -> String: return POOL[j.id][2]
static func reward(j: Dictionary) -> int: return POOL[j.id][3]
static func progress(j: Dictionary) -> String:
	var c: Dictionary = POOL[j.id][7]
	if c.has("n"): return "%d / %d" % [int(j.n), int(c.n)]
	return ""
