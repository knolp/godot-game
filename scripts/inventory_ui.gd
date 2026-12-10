class_name InventoryUI
extends Control
## The backpack (I on foot): your wallet, your two skills with how far to the next level and what
## the levels have given you, what you carry (with Hold / Put away and the number key for the
## things you can hold), your trophies, the game you've taken, your catch by species with the
## heaviest of each, and (once there are any) the specimens you've delivered to Area FemtioEtt.
## Drawn in the HUD's colours.

signal closed

var inv: Inventory
var list: VBoxContainer

func setup(i: Inventory) -> void:
	inv = i
	inv.changed.connect(refresh)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.067, 0.082, 0.94)
	sb.border_color = Color(1, 1, 1, 0.18)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 22; sb.content_margin_right = 22; sb.content_margin_top = 16; sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(600, 0)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := _lbl("Ryggsäck · Backpack", 22, Color("f4f0e6"))
	v.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(556, 540)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	v.add_child(_lbl("I or Esc closes · 1 rod · 2 rifle · 3 rangefinder · 4 wind meter · 5 receiver (takes it out or puts it away) · C crouch", 13, Color("b3b7bf")))
	visible = false
	refresh()

func _lbl(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _section(t: String) -> void:
	var l := _lbl(t.to_upper(), 13, Color("f6c21c"))
	list.add_child(l)

func _bar(frac: float, c: Color) -> Control:
	var back := ColorRect.new()
	back.color = Color(1, 1, 1, 0.1)
	back.custom_minimum_size = Vector2(0, 6)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fill := ColorRect.new()
	fill.color = c
	fill.anchor_right = clampf(frac, 0.0, 1.0)
	fill.anchor_bottom = 1.0
	back.add_child(fill)
	return back

var hunt: Foxhunt
const KEYS := {"rod": "1", "rifle": "2", "rangefinder": "3", "windmeter": "4", "receiver": "5"}

func refresh() -> void:
	if list == null: return
	for c in list.get_children(): c.queue_free()
	# the wallet and the skills
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	var wal := VBoxContainer.new()
	wal.add_child(_lbl("PLÅNBOK", 12, Color("f6c21c")))
	wal.add_child(_lbl("%s kr" % ShopUI._kr(inv.money), 24, Color("f4f0e6")))
	if not inv.cabin:
		wal.add_child(_lbl("The cabin by Åsnen: %s kr" % ShopUI._kr(Stuga.PRICE), 12, Color("b3b7bf")))
	else:
		wal.add_child(_lbl("Owner of Stugan vid Åsnen", 12, Color("9fd89f")))
	wal.custom_minimum_size = Vector2(170, 0)
	top.add_child(wal)
	for sk in [["hunting", "JAKT · HUNTING", Color("e8a050")], ["angling", "FISKE · ANGLING", Color("70b8e8")]]:
		var x: int = inv.xp.get(sk[0], 0)
		var nx := Inventory.next_at(x)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 3)
		box.add_child(_lbl(sk[1], 12, sk[2]))
		box.add_child(_lbl("Level %d%s" % [nx[0], " (max)" if nx[0] >= 10 else ""], 18, Color("f4f0e6")))
		var frac := 1.0 if nx[0] >= 10 else float(x - nx[1]) / float(nx[2] - nx[1])
		box.add_child(_bar(frac, sk[2]))
		var lv: int = nx[0] - 1
		var perk := ""
		if sk[0] == "hunting":
			perk = "%d xp to go · breath +%.1f s, sway −%d%%, meat +%d%%" % [maxi(0, nx[2] - x), 0.4 * lv, 5 * lv, 3 * lv] if nx[0] < 10 else "breath +%.1f s, sway −%d%%, meat +%d%%" % [0.4 * lv, 5 * lv, 3 * lv]
		else:
			perk = "%d xp to go · bites −%d%%, line +%d%%, bigger fish" % [maxi(0, nx[2] - x), 5 * lv, 3 * lv] if nx[0] < 10 else "bites −%d%%, line +%d%%, bigger fish" % [5 * lv, 3 * lv]
		box.add_child(_lbl(perk, 11, Color("b3b7bf")))
		top.add_child(box)
	list.add_child(top)
	_section("Carrying")
	var any := false
	for id in inv.items:
		if inv.items[id] <= 0: continue
		any = true
		var spec: Array = Inventory.ITEMS.get(id, [id, "", false])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var txt := VBoxContainer.new()
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var count := ""
		if id.begins_with("meat_"): count = "  ·  %d kg (sells at %d kr/kg)" % [inv.items[id], spec[3]]
		elif inv.items[id] > 1: count = " × %d" % inv.items[id]
		txt.add_child(_lbl("%s%s%s" % [("[%s]  " % KEYS[id]) if KEYS.has(id) else "", spec[0], count], 17, Color("f6c21c") if inv.held == id else Color("f4f0e6")))
		txt.add_child(_lbl(spec[1], 13, Color("b3b7bf")))
		row.add_child(txt)
		if spec[2]:
			var b := Button.new()
			b.text = "Put away" if inv.held == id else "Hold"
			b.custom_minimum_size = Vector2(96, 32)
			b.pressed.connect(func(): inv.hold("" if inv.held == id else id))
			row.add_child(b)
		list.add_child(row)
	if not any:
		list.add_child(_lbl("Nothing yet. There's a fishing rod left on the pier at Österby harbour, in Skåne, and Jakt & Fiske in Ekeby sells the rest.", 15, Color("b3b7bf")))
	if hunt and inv.marks.has("radio_intro"):
		_section("Radio log · rävjakt")
		for ln in hunt.log_lines():
			list.add_child(_lbl(ln, 14 if not ln.begins_with("Next") else 13, Color("f4f0e6") if not ln.begins_with("Next") else Color("f6c21c")))
	if not inv.trophies.is_empty():
		_section("Trophies")
		var ts := inv.trophies.duplicate()
		ts.sort_custom(func(a, b): return a.score > b.score)
		for t in ts.slice(0, 8):
			var best: bool = inv.best_trophy(t.sp) == t
			list.add_child(_lbl("%s  ·  %s  ·  %s%s" % [t.name, t.label, t.where, "  ★ on the wall" if best and inv.cabin else ("  ★" if best else "")], 16, Color("e8d8b0")))
	if not inv.game.is_empty():
		_section("Game taken")
		var by := {}
		var longest := {}
		for g in inv.game:
			by[g.name] = by.get(g.name, 0) + 1
			if longest.is_empty() or g.d > longest.d: longest = g
		var parts: Array = []
		for k in by: parts.append("%s × %d" % [k, by[k]])
		list.add_child(_lbl("  ·  ".join(parts), 16, Color("f4f0e6")))
		list.add_child(_lbl("Longest shot: %s at %d m (%s). The last: %s, %d m, %s." % [longest.name, longest.d, longest.where, inv.game[-1].name, inv.game[-1].d, inv.game[-1].where], 13, Color("b3b7bf")))
	_section("Catch")
	var fs := inv.fish_summary()
	if fs.is_empty():
		list.add_child(_lbl("No fish yet.", 15, Color("b3b7bf")))
	else:
		var total := 0
		for name in fs:
			var e: Array = fs[name]
			total += e[0]
			list.add_child(_lbl("%s  ·  %d caught  ·  heaviest %.2f kg" % [name, e[0], e[1]], 16, Color("f4f0e6")))
		list.add_child(_lbl("%d fish in all. The last: %s, %.2f kg (%s)" % [total, inv.fish[-1].name, inv.fish[-1].kg, inv.fish[-1].where], 13, Color("b3b7bf")))
	if not inv.delivered.is_empty():
		_section("Delivered to Area FemtioEtt")
		var names := {"sheep": "Sheep", "cow": "Cows", "reindeer": "Reindeer"}
		var tot := 0
		for k in inv.delivered:
			tot += inv.delivered[k]
			list.add_child(_lbl("%s  ·  %d" % [names.get(k, k), inv.delivered[k]], 16, Color("c8a8ff")))
		list.add_child(_lbl("%d specimens. They seem pleased." % tot, 13, Color("b3b7bf")))

func open() -> void:
	refresh()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
