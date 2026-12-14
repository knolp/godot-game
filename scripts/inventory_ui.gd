class_name InventoryUI
extends Control
## The backpack (I on foot), in two tabs.
##  Ryggsäck: everything you carry, an icon to a slot in a 9 × 4 grid (drag them about as you
##  like), and under it the action bar, keys 1 to 9 and 0: drag anything you can hold onto it (drag
##  it back into the grid to take it off). Right-click a thing to hold it or put it away. Point at
##  one to read about it.
##  Loggbok: your wallet, your two skills, trophies, the game you've taken, your catch, the radio
##  log and the specimens delivered to Area FemtioEtt.

signal closed

var inv: Inventory
var list: VBoxContainer

const SLOT := 62
var slots: Array = []           # the grid's Slot controls
var bar_slots: Array = []       # the action bar's
var d_icon: TextureRect
var d_name: Label
var d_desc: Label
var d_count: Label
var d_btn: Button
var money_l: Label
var _shown := ""

func setup(i: Inventory) -> void:
	inv = i
	inv.sync_slots()
	inv.changed.connect(refresh)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.067, 0.082, 0.95)
	sb.border_color = Color(1, 1, 1, 0.18)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 22; sb.content_margin_right = 22; sb.content_margin_top = 16; sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var head := HBoxContainer.new()
	var title := _lbl("Ryggsäck · Backpack", 22, Color("f4f0e6"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	money_l = _lbl("", 20, Color("f6c21c"))
	money_l.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	head.add_child(money_l)
	v.add_child(head)
	var tabs := TabContainer.new()
	v.add_child(tabs)
	# the backpack: the grid, the action bar, and what you're pointing at
	var pack := HBoxContainer.new()
	pack.name = "Ryggsäck"
	pack.add_theme_constant_override("separation", 22)
	tabs.add_child(pack)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	pack.add_child(left)
	var g := GridContainer.new()
	g.columns = 9
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	left.add_child(g)
	for k in Inventory.GRID:
		var sl := Slot.new(self, "grid", k)
		g.add_child(sl)
		slots.append(sl)
	left.add_child(_lbl("ACTION BAR · drag what you can hold here, then 1–9, 0 in the game", 12, Color("f6c21c")))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	left.add_child(hb)
	for k in 10:
		var sl := Slot.new(self, "bar", k)
		hb.add_child(sl)
		bar_slots.append(sl)
	var det := VBoxContainer.new()
	det.custom_minimum_size = Vector2(250, 0)
	det.add_theme_constant_override("separation", 8)
	pack.add_child(det)
	d_icon = TextureRect.new()
	d_icon.custom_minimum_size = Vector2(96, 96)
	d_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	d_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	d_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	det.add_child(d_icon)
	d_name = _lbl("", 18, Color("f4f0e6"))
	det.add_child(d_name)
	d_count = _lbl("", 13, Color("f6c21c"))
	det.add_child(d_count)
	d_desc = _lbl("", 13, Color("b3b7bf"))
	d_desc.custom_minimum_size = Vector2(250, 0)
	det.add_child(d_desc)
	d_btn = Button.new()
	d_btn.custom_minimum_size = Vector2(120, 32)
	d_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	d_btn.pressed.connect(func(): if _shown != "": inv.hold("" if inv.held == _shown else _shown))
	det.add_child(d_btn)
	# the log: everything else, as it was
	var scroll := ScrollContainer.new()
	scroll.name = "Loggbok"
	scroll.custom_minimum_size = Vector2(556, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	v.add_child(_lbl("I or Esc closes · drag to arrange · right-click: hold or put away (on the bar: take it off) · C crouch", 13, Color("b3b7bf")))
	visible = false
	refresh()

## Point at a thing: its picture, name, how many, what it is.
func show_details(id: String) -> void:
	_shown = id
	if id == "":
		d_icon.texture = null
		d_name.text = "Point at something"
		d_desc.text = "Everything you carry is here. Drag things about; drag what you can hold onto the action bar."
		d_count.text = ""
		d_btn.visible = false
		return
	var spec: Array = Inventory.ITEMS.get(id, [id, "", false, 0])
	d_icon.texture = ItemIcons.icon(id)
	d_name.text = spec[0]
	d_desc.text = spec[1]
	var n := inv.count(id)
	d_count.text = ("%d kg (sells at %d kr/kg)" % [n, spec[3]]) if id.begins_with("meat_") else ("× %d" % n if n > 1 else "")
	var k := inv.bar.find(id)
	if k >= 0: d_count.text += ("  ·  " if d_count.text != "" else "") + "on key %d" % ((k + 1) % 10)
	d_btn.visible = spec[2]
	d_btn.text = "Put away" if inv.held == id else "Hold"

## A drop from one slot onto another (dragged data: {kind, i, id}).
func move(from: Dictionary, to_kind: String, to_i: int) -> void:
	var id: String = from.id
	if from.kind == "grid" and to_kind == "grid":
		var t: String = inv.grid[to_i]
		inv.grid[to_i] = id
		inv.grid[from.i] = t
	elif to_kind == "bar":
		if from.kind == "bar":
			var t: String = inv.bar[to_i]
			inv.bar[to_i] = id
			inv.bar[from.i] = t
		else:
			var was := inv.bar.find(id)
			if was >= 0: inv.bar[was] = inv.bar[to_i]
			inv.bar[to_i] = id
	elif from.kind == "bar" and to_kind == "grid":
		inv.bar[from.i] = ""
	inv._changed()

func can_bar(id: String) -> bool: return Inventory.ITEMS.get(id, ["", "", false])[2]

## One slot: a square with the thing's icon and its count, a drag source and a drop target.
class Slot extends Panel:
	const SLOT := 62
	var ui
	var kind: String
	var i: int
	var icon: TextureRect
	var num: Label
	var key: Label
	var sb_n: StyleBoxFlat
	var sb_h: StyleBoxFlat

	func _init(u, k: String, idx: int) -> void:
		ui = u
		kind = k
		i = idx
		custom_minimum_size = Vector2(SLOT, SLOT)
		sb_n = StyleBoxFlat.new()
		sb_n.bg_color = Color(0.16, 0.17, 0.19) if k == "grid" else Color(0.2, 0.19, 0.15)
		sb_n.border_color = Color(0.05, 0.05, 0.06)
		sb_n.set_border_width_all(2)
		sb_n.border_width_top = 3
		sb_n.set_corner_radius_all(2)
		sb_h = sb_n.duplicate()
		sb_h.border_color = Color("f6c21c")
		sb_h.bg_color = sb_n.bg_color.lightened(0.12)
		add_theme_stylebox_override("panel", sb_n)
		icon = TextureRect.new()
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 7; icon.offset_top = 7; icon.offset_right = -7; icon.offset_bottom = -7
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		num = Label.new()
		num.add_theme_font_size_override("font_size", 14)
		num.add_theme_color_override("font_color", Color(1, 1, 1))
		num.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		num.add_theme_constant_override("outline_size", 4)
		num.position = Vector2(SLOT - 40, SLOT - 22)
		num.size = Vector2(36, 20)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(num)
		if k == "bar":
			key = Label.new()
			key.text = str((idx + 1) % 10)
			key.add_theme_font_size_override("font_size", 12)
			key.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
			key.position = Vector2(5, 2)
			key.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(key)
		mouse_entered.connect(func(): ui.show_details(item()))

	func item() -> String:
		var a: Array = ui.inv.grid if kind == "grid" else ui.inv.bar
		return a[i] if i < a.size() and a[i] != null else ""

	func refresh() -> void:
		var id := item()
		icon.texture = ItemIcons.icon(id) if id != "" else null
		var n: int = ui.inv.count(id) if id != "" else 0
		num.text = (str(n) if n < 1000 else "%dk" % (n / 1000)) if n > 1 else ""
		add_theme_stylebox_override("panel", sb_h if id != "" and ui.inv.held == id else sb_n)

	func _get_drag_data(_at: Vector2) -> Variant:
		var id := item()
		if id == "": return null
		var pv := TextureRect.new()
		pv.texture = ItemIcons.icon(id)
		pv.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pv.size = Vector2(SLOT - 14, SLOT - 14)
		pv.position = -pv.size * 0.5
		var c := Control.new()
		c.add_child(pv)
		set_drag_preview(c)
		return {"kind": kind, "i": i, "id": id}

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if typeof(data) != TYPE_DICTIONARY or not data.has("id"): return false
		if kind == "bar": return ui.can_bar(data.id)
		return true

	func _drop_data(_at: Vector2, data: Variant) -> void:
		ui.move(data, kind, i)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			var id := item()
			if id == "": return
			if kind == "bar":
				ui.inv.bar[i] = ""
				ui.inv._changed()
			elif ui.can_bar(id):
				ui.inv.hold("" if ui.inv.held == id else id)
			accept_event()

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

func refresh() -> void:
	if list == null: return
	for sl in slots: sl.refresh()
	for sl in bar_slots: sl.refresh()
	money_l.text = "%s kr" % ShopUI._kr(inv.money)
	if visible: show_details(_shown if inv.has(_shown) else "")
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
	visible = true
	_shown = ""
	refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func close() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()
