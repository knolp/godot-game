class_name ShopUI
extends Control
## The counter at Jakt & Fiske (and its noticeboard): three tabs.
##  Köp: the licence, the rifle, cartridges, the rangefinder, the wind meter, a rod.
##  Sälj: what's in your cool box and game bags, priced by the kilo, and the odd find.
##  Anslagstavla: the three jobs pinned up, who wants them and what they pay.
## Your money's at the top. I or Esc closes it.

signal closed
signal bought(id: String)

## id: [price, needs, one only]
const STOCK := {
	"licence": [350, "", true],
	"rifle": [6500, "licence", true],
	"ammo": [450, "rifle", false],
	"carbine": [14900, "licence", true],
	"ammo308": [520, "carbine", false],
	"pistol": [8900, "licence", true],
	"ammo9": [390, "pistol", false],
	"rangefinder": [2400, "", true],
	"windmeter": [700, "", true],
	"rod": [600, "", true],
}
const AMMO_BOX := 20
const BOXES := {"ammo": 20, "ammo308": 20, "ammo9": 50}
## Fish, kronor per kilo
const FISH_PRICE := {"stromming": 40, "abborre": 120, "gadda": 60, "torsk": 90, "havsoring": 160, "flundra": 70, "storgadda": 70,
	"sei": 60, "makrell": 70, "hyse": 80, "laks": 200, "mort": 15, "gos": 220, "braxen": 20, "al": 300, "roding": 250, "sik": 150, "harr": 120}

var inv: Inventory
var jobs: Jobs
var tabs: TabContainer
var money_l: Label
var buy_box: VBoxContainer
var sell_box: VBoxContainer
var job_box: VBoxContainer

func setup(i: Inventory, j: Jobs) -> void:
	inv = i
	jobs = j
	inv.changed.connect(refresh)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.07, 0.05, 0.95)
	sb.border_color = Color(0.85, 0.6, 0.3, 0.4)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 22; sb.content_margin_right = 22; sb.content_margin_top = 16; sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(640, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var title := _lbl("Jakt & Fiske i Ekeby", 22, Color("f4e8d0"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	money_l = _lbl("", 18, Color("f6c21c"))
	money_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	money_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(money_l)
	tabs = TabContainer.new()
	tabs.custom_minimum_size = Vector2(600, 470)
	v.add_child(tabs)
	buy_box = _tab("Köp · Buy")
	sell_box = _tab("Sälj · Sell")
	job_box = _tab("Anslagstavla · Jobs")
	v.add_child(_lbl("I or Esc closes", 13, Color("b3a890")))
	visible = false

func _tab(name: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = name
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var b := VBoxContainer.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_constant_override("separation", 10)
	sc.add_child(b)
	return b

func _lbl(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _row(parent: Node, name: String, desc: String, btn: String, enabled: bool, cb: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var txt := VBoxContainer.new()
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_child(_lbl(name, 17, Color("f4e8d0")))
	if desc != "": txt.add_child(_lbl(desc, 13, Color("b3a890")))
	row.add_child(txt)
	var b := Button.new()
	b.text = btn
	b.custom_minimum_size = Vector2(150, 34)
	b.disabled = not enabled
	b.pressed.connect(cb)
	row.add_child(b)
	parent.add_child(row)

func refresh() -> void:
	if buy_box == null or not visible: return
	money_l.text = "%s kr" % _kr(inv.money)
	for b in [buy_box, sell_box, job_box]:
		for c in b.get_children(): c.queue_free()
	# buy
	for id in STOCK:
		var s: Array = STOCK[id]
		var spec: Array = Inventory.ITEMS[id]
		var owned: bool = s[2] and inv.has(id)
		var need: String = s[1]
		var can: bool = not owned and inv.money >= s[0] and (need == "" or inv.has(need))
		var what: String = spec[0] + (" (box of %d)" % BOXES[id] if BOXES.has(id) else "")
		var why := ""
		if owned: why = "You have one."
		elif need != "" and not inv.has(need): why = "Needs: %s first." % Inventory.ITEMS[need][0]
		elif inv.money < s[0]: why = "Not enough money."
		_row(buy_box, what, spec[1] + ("\n" + why if why != "" else ""), "%s kr" % _kr(s[0]) if not owned else "Owned", can, _buy.bind(id))
	# sell
	var any := false
	var fish := {}
	for f in inv.fish:
		if f.sold: continue
		var e: Array = fish.get(f.sp, [f.name, 0.0, 0])
		e[1] += f.kg
		e[2] += 1
		fish[f.sp] = e
	var total := 0
	for sp in fish:
		var e: Array = fish[sp]
		var kr := maxi(5 * e[2], int(e[1] * FISH_PRICE.get(sp, 40)))
		total += kr
		any = true
		_row(sell_box, "%s × %d" % [e[0], e[2]], "%.2f kg in the cool box · %d kr/kg" % [e[1], FISH_PRICE.get(sp, 40)], "Sell · %s kr" % _kr(kr), true, _sell_fish.bind(sp))
	for id in inv.items:
		var spec: Array = Inventory.ITEMS.get(id, [])
		if spec.is_empty() or spec[3] <= 0: continue
		var n: int = inv.items[id]
		var kr: int = n * spec[3]
		total += kr
		any = true
		var unit := "%d kg · %d kr/kg" % [n, spec[3]] if id.begins_with("meat_") else "× %d" % n
		_row(sell_box, spec[0], unit, "Sell · %s kr" % _kr(kr), true, _sell_item.bind(id))
	if any:
		_row(sell_box, "Everything above", "", "Sell all · %s kr" % _kr(total), true, _sell_all)
	else:
		sell_box.add_child(_lbl("Nothing to sell. Fish keep in the cool box till you sell them; meat comes from field-dressing what you shoot.", 15, Color("b3a890")))
	# jobs
	job_box.add_child(_lbl("%d jobs done for the village." % inv.jobs_done, 13, Color("b3a890")))
	for j in inv.jobs:
		var card := VBoxContainer.new()
		card.add_child(_lbl("%s   ·   %s kr" % [Jobs.title(j), _kr(Jobs.reward(j))], 18, Color("f6c21c")))
		card.add_child(_lbl(Jobs.note(j), 15, Color("f4e8d0")))
		var pr := Jobs.progress(j)
		card.add_child(_lbl(Jobs.who(j) + ("   ·   " + pr if pr != "" else ""), 13, Color("b3a890")))
		job_box.add_child(card)
		job_box.add_child(HSeparator.new())
	job_box.add_child(_lbl("Jobs are paid the moment they're done, wherever you are.", 13, Color("b3a890")))

static func _kr(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out

func _buy(id: String) -> void:
	var s: Array = STOCK[id]
	if not inv.pay(s[0]): return
	inv.add(id, BOXES.get(id, 1))
	var with: String = {"rifle": "ammo", "carbine": "ammo308", "pistol": "ammo9"}.get(id, "")
	if with != "": inv.add(with, BOXES[with])          # a box comes with it
	refresh()
	bought.emit(id)

func _sell_fish(sp: String) -> void:
	var kr := 0
	var n := 0
	var kg := 0.0
	for f in inv.fish:
		if f.sold or f.sp != sp: continue
		f.sold = true
		n += 1
		kg += f.kg
	kr = maxi(5 * n, int(kg * FISH_PRICE.get(sp, 40)))
	inv.earn(kr)
	if jobs: jobs.event({"type": "sell", "sp": sp, "kg": kg})

func _sell_item(id: String) -> void:
	var n := inv.count(id)
	var kr: int = n * Inventory.ITEMS[id][3]
	inv.add(id, -n)
	inv.earn(kr)

func _sell_all() -> void:
	var sps := []
	for f in inv.fish:
		if not f.sold and f.sp not in sps: sps.append(f.sp)
	for sp in sps: _sell_fish(sp)
	for id in inv.items.keys():
		var spec: Array = Inventory.ITEMS.get(id, [])
		if not spec.is_empty() and spec[3] > 0: _sell_item(id)

func open(tab := 0) -> void:
	visible = true
	tabs.current_tab = tab
	refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
