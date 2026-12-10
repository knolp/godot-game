class_name NoteUI
extends Control
## A letter or a page of a logbook, on paper, in the middle of the screen. F, Enter, Space or Esc
## puts it away; if more came at once they follow one after another.

var queue: Array = []
var panel: PanelContainer
var title_l: Label
var body_l: Label
var sig_l: Label

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("efe6cf")
	sb.border_color = Color("b8a77e")
	sb.set_border_width_all(1)
	sb.content_margin_left = 34; sb.content_margin_right = 34
	sb.content_margin_top = 26; sb.content_margin_bottom = 22
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 18
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(640, 0)
	cc.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	title_l = _lbl(22, Color("3a2c1a"))
	v.add_child(title_l)
	body_l = _lbl(16, Color("2b2418"))
	v.add_child(body_l)
	sig_l = _lbl(15, Color("5a4a30"))
	v.add_child(sig_l)
	var hint := _lbl(12, Color("8a7a5a"))
	hint.text = "F · Enter · Esc"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(hint)

func _lbl(sz: int, c: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(572, 0)
	return l

func show_note(title: String, body: String, sig: String) -> void:
	queue.append([title, body, sig])
	if not visible: _next()

func _next() -> void:
	if queue.is_empty():
		visible = false
		return
	var n: Array = queue.pop_front()
	title_l.text = n[0]
	body_l.text = n[1]
	sig_l.text = n[2]
	sig_l.visible = n[2] != ""
	visible = true

func close() -> void:
	_next()
