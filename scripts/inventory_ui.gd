class_name InventoryUI
extends Control
## The backpack (I on foot): what you carry, with Hold / Put away for the things you can hold,
## your catch by species with the heaviest of each, and (once there are any) the specimens you've
## delivered to Area FemtioEtt. Drawn in the HUD's colours.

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
	panel.custom_minimum_size = Vector2(560, 0)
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
	scroll.custom_minimum_size = Vector2(516, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	v.add_child(_lbl("I or Esc closes · 1 takes the rod out or puts it away", 13, Color("b3b7bf")))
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

func refresh() -> void:
	if list == null: return
	for c in list.get_children(): c.queue_free()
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
		txt.add_child(_lbl("%s%s" % [spec[0], (" × %d" % inv.items[id]) if inv.items[id] > 1 else ""], 17, Color("f4f0e6")))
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
		list.add_child(_lbl("Nothing yet. There's a fishing rod left on the pier at Österby harbour, in Skåne.", 15, Color("b3b7bf")))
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
