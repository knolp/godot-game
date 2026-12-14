class_name Hotbar
extends Control
## The action bar in the game: ten small slots along the bottom, keys 1 to 9 and 0, what's on
## each, and what you're holding picked out. It shows when you change what's in your hand (or
## open the backpack) and fades away again after a few seconds, so it's not in the way.

const S := 46
var inv: Inventory
var cells: Array = []        # [panel, icon]
var _t := 0.0
var sb_n: StyleBoxFlat
var sb_h: StyleBoxFlat

func setup(i: Inventory) -> void:
	inv = i
	inv.changed.connect(_refresh)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var w := 10 * S + 9 * 3
	anchor_left = 0.5; anchor_right = 0.5; anchor_top = 1.0; anchor_bottom = 1.0
	offset_left = -w * 0.5; offset_right = w * 0.5
	offset_top = -S - 52; offset_bottom = -52
	sb_n = StyleBoxFlat.new()
	sb_n.bg_color = Color(0.08, 0.08, 0.09, 0.55)
	sb_n.border_color = Color(0, 0, 0, 0.7)
	sb_n.set_border_width_all(2)
	sb_n.set_corner_radius_all(2)
	sb_h = sb_n.duplicate()
	sb_h.border_color = Color("f6c21c")
	sb_h.bg_color = Color(0.2, 0.18, 0.1, 0.7)
	sb_h.set_border_width_all(3)
	for k in 10:
		var p := Panel.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.position = Vector2(k * (S + 3), 0)
		p.size = Vector2(S, S)
		p.add_theme_stylebox_override("panel", sb_n)
		add_child(p)
		var ic := TextureRect.new()
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.position = Vector2(6, 6)
		ic.size = Vector2(S - 12, S - 12)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(ic)
		var l := Label.new()
		l.text = str((k + 1) % 10)
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		l.add_theme_constant_override("outline_size", 3)
		l.position = Vector2(4, 1)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(l)
		cells.append([p, ic])
	modulate.a = 0.0
	_refresh()

var _held := ""
func _refresh() -> void:
	for k in 10:
		var id: String = inv.bar[k] if k < inv.bar.size() else ""
		(cells[k][1] as TextureRect).texture = ItemIcons.icon(id) if id != "" else null
		(cells[k][0] as Panel).add_theme_stylebox_override("panel", sb_h if id != "" and id == inv.held else sb_n)
	if inv.held != _held:
		_held = inv.held
		flash()

## Show it for a while.
func flash() -> void:
	_t = 2.8

func _process(dt: float) -> void:
	_t -= dt
	modulate.a = clampf(_t / 0.6, 0.0, 1.0)
