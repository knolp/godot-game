class_name PauseMenu
extends CanvasLayer
## Esc pauses the game and opens this menu: Resume, Map, Settings, Controls, Quit.
## Tab opens straight to the map. The map zooms (wheel), pans (drag), sets a waypoint (click)
## and offers fast travel to the named places when you are on foot.
## Settings are saved to user://settings.cfg and applied immediately.

signal resumed
signal settings_changed(s: Dictionary)
signal travel(to: Vector2)
signal travel_far(name: String)
signal waypoint_set(at: Variant)

const CFG := "user://settings.cfg"
const DEFAULTS := {
	"sensitivity": 1.0, "invert_y": false, "fov": 70.0, "render_scale": 1.0, "shadows": true,
	"effects": true, "fog": true, "snow": true, "minimap": true, "vsync": true, "volume": 0.8,
	"view": 1.0, "msaa": true, "mirror": true, "ssr": false, "fps": false, "messages": false, "look": 0,
}
## Lighter settings for laptops and integrated graphics.
const LOW_END := {"effects": false, "msaa": false, "view": 0.6, "render_scale": 0.85, "mirror": false}
const CAB := Color("f6c21c")
const INK := Color("f4f0e6")
const MUTED := Color("b3b7bf")
const PANEL := Color(0.06, 0.067, 0.082, 0.92)
const LINE := Color(1, 1, 1, 0.18)

var settings := DEFAULTS.duplicate()
var map_tex: Texture2D
var world_map: WorldMap
var pages := {}
var on_foot := true
var in_car := false       # driving: fast travel takes the car along
var _travel_box: VBoxContainer
var _ui := {}

class WorldMap extends Control:
	## The whole world, north up. Wheel zooms around the cursor, drag pans, click sets a waypoint.
	var tex: Texture2D
	var scale_px := 1.0             # screen pixels per metre
	var origin := Vector2.ZERO      # world point at the control's top-left
	var markers: Array = []         # [Vector2 world, Color, String label, bool big]
	var lines: Array = []           # [Vector2 from, Vector2 to, Color]: the receiver's bearings
	var player := Vector3.ZERO      # x, z, yaw
	var waypoint: Variant = null
	var fitted := false
	## Out at sea (planet.gd): the whole planet instead, as a disc round home (distance over the
	## surface from the middle of the map, bearing as on the map), with the islands and you.
	var planet_view := false
	var planet_info := {}            # {me: Vector2 (rho, phi), dir: Vector2 (screen heading), islands: [[name, rho, phi]]}
	var _drag := false
	var _moved := 0.0
	signal clicked(world: Vector2)

	func fit() -> void:
		var w := City.WORLD_X1 - City.WORLD_X0
		var h := City.WORLD_Z1 - City.WORLD_Z0
		scale_px = minf(size.x / w, size.y / h) * 0.98
		origin = Vector2(City.WORLD_X0, City.WORLD_Z0) - (size / scale_px - Vector2(w, h)) / 2

	func w2s(p: Vector2) -> Vector2: return (p - origin) * scale_px
	func s2w(p: Vector2) -> Vector2: return p / scale_px + origin

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				var k := 1.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.2
				var before := s2w(e.position)
				scale_px = clampf(scale_px * k, 0.08, 6.0)
				origin = before - e.position / scale_px
				queue_redraw()
			elif e.button_index == MOUSE_BUTTON_LEFT:
				if e.pressed:
					_drag = true; _moved = 0.0
				else:
					_drag = false
					if _moved < 5: clicked.emit(s2w(e.position))
			elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
				waypoint = null
				clicked.emit(Vector2(INF, INF))
		elif e is InputEventMouseMotion and _drag:
			origin -= e.relative / scale_px
			_moved += e.relative.length()
			queue_redraw()

	func _draw_planet() -> void:
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(Vector2.ZERO, size), Color("070b14"))
		var c := size * 0.5
		var full: float = 2.0 * Planet.D0 + PI * Planet.R
		var rad := minf(size.x, size.y) * 0.46
		var k := rad / full
		draw_circle(c, rad, Color("16324a"))
		# rings every 25 km over the surface; the far side's middle at the rim
		var km := 25
		while km * 1000.0 < full:
			draw_arc(c, km * 1000.0 * k, 0, TAU, 96, Color(1, 1, 1, 0.08), 1.0, true)
			draw_string(font, c + Vector2(4, -km * 1000.0 * k - 2), "%d km" % km, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.3))
			km += 25
		draw_arc(c, rad, 0, TAU, 128, Color(1, 1, 1, 0.25), 1.5, true)
		var far_lab := "the far side"
		# home: the map itself, small, in the middle
		if tex:
			var hs := Vector2(City.WORLD_X1 - City.WORLD_X0, City.WORLD_Z1 - City.WORLD_Z0) * k
			var o := c + (Vector2(City.WORLD_X0, City.WORLD_Z0) - Planet.C) * k
			draw_texture_rect(tex, Rect2(o, hs), false)
		draw_string(font, c + Vector2(10, 18), "Home", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.9))
		# continents: their coastlines
		for sh in planet_info.get("shapes", []):
			var mid := Vector2.ZERO
			var nn := 0
			for poly in sh[1]:
				var pts := PackedVector2Array()
				for w in poly:
					pts.append(c + w * k)
				if pts.size() >= 3:
					draw_colored_polygon(pts, Color("c9824a"))
					pts.append(pts[0])
					draw_polyline(pts, Color("f6e7b0"), 1.0, true)
				if nn == 0:
					for q in pts: mid += q
					mid /= pts.size()
				nn += 1
			var tw := font.get_string_size(sh[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			draw_string(font, mid - Vector2(tw * 0.5, -5), sh[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("1a1208"))
		for isl in planet_info.get("islands", []):
			if isl[1] < 0.0: continue
			if isl[1] > full * 0.97:
				# exactly opposite home: that's the whole rim of this map
				draw_arc(c, rad, 0, TAU, 128, Color("f6c21c"), 2.0, true)
				far_lab = isl[0] + ": the far side (all round the rim)"
				continue
			var q: Vector2 = c + Vector2(cos(isl[2]), sin(isl[2])) * isl[1] * k
			draw_circle(q, 5.0, Color("f6c21c"))
			draw_circle(q, 5.0, Color.BLACK, false, 1.0)
			draw_string(font, q + Vector2(8, 5), isl[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("f6e7b0"))
		var fw := font.get_string_size(far_lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, c + Vector2(-fw * 0.5, rad + 18), far_lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("f6e7b0"))
		var me: Vector2 = planet_info.get("me", Vector2.ZERO)
		var mq := c + Vector2(cos(me.y), sin(me.y)) * me.x * k
		var d: Vector2 = planet_info.get("dir", Vector2(0, -1))
		var a := d.angle() + PI * 0.5
		var xf := Transform2D(a, mq)
		var pts := PackedVector2Array([Vector2(0, -11), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)])
		var wp := PackedVector2Array()
		for p in pts: wp.append(xf * p)
		draw_colored_polygon(wp, Color("ff4fd8"))
		draw_string(font, Vector2(16, 26), "The planet, out from home over the surface (%.0f km round). You're %.0f km out." % [full * 2.0 / 1000.0, me.x / 1000.0], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.8))

	func _draw() -> void:
		if planet_view:
			_draw_planet()
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color("16324a"))
		if tex:
			var tl := w2s(Vector2(City.WORLD_X0, City.WORLD_Z0))
			var br := w2s(Vector2(City.WORLD_X1, City.WORLD_Z1))
			draw_texture_rect(tex, Rect2(tl, br - tl), false)
		var font := ThemeDB.fallback_font
		for ln in lines:
			draw_line(w2s(ln[0]), w2s(ln[1]), Color(0, 0, 0, 0.6), 4.0, true)
			draw_line(w2s(ln[0]), w2s(ln[1]), ln[2], 2.0, true)
			draw_circle(w2s(ln[0]), 3.5, ln[2])
		var taken: Array[Rect2] = []
		for m in markers:
			if m[3]: taken.append(Rect2(w2s(m[0]) - Vector2(6, 6), Vector2(12, 12)))
		for m in markers:
			var q := w2s(m[0])
			if m[3]:
				draw_circle(q, 6, Color.BLACK)
				draw_circle(q, 4.5, m[1])
				# put the name right, left, below or above the dot, wherever it does not cover another
				var tw := font.get_string_size(m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
				for off in [Vector2(9, 5), Vector2(-9 - tw, 5), Vector2(-tw / 2, 22), Vector2(-tw / 2, -10)]:
					var r := Rect2(q + off - Vector2(0, 13), Vector2(tw, 16))
					var clash := false
					for t in taken:
						if t.intersects(r) and not t.has_point(q): clash = true; break
					if clash: continue
					taken.append(r)
					draw_string_outline(font, q + off, m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.85))
					draw_string(font, q + off, m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
					break
			else:
				draw_rect(Rect2(q - Vector2(2, 2), Vector2(4, 4)), m[1])
		if waypoint != null:
			var w := w2s(waypoint)
			draw_line(w, w + Vector2(0, -18), Color("ff4fd8"), 2)
			draw_colored_polygon(PackedVector2Array([w + Vector2(0, -18), w + Vector2(11, -14), w + Vector2(0, -10)]), Color("ff4fd8"))
		var pp := w2s(Vector2(player.x, player.y))
		var xf := Transform2D(-player.z, pp)
		var pts := PackedVector2Array()
		for p in [Vector2(0, -11), Vector2(7, 8), Vector2(0, 4), Vector2(-7, 8)]: pts.append(xf * p)
		draw_colored_polygon(pts, Color.WHITE)
		pts.append(pts[0])
		draw_polyline(pts, Color.BLACK, 2.0, true)
		# scale bar and north arrow
		var metres := 500.0 if scale_px < 0.5 else (100.0 if scale_px < 2.5 else 20.0)
		var bar := metres * scale_px
		draw_rect(Rect2(Vector2(16, size.y - 26), Vector2(bar, 4)), INK)
		draw_string(font, Vector2(16, size.y - 32), "%d m" % int(metres), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
		draw_string(font, Vector2(size.x - 28, 26), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)
		draw_rect(Rect2(Vector2.ZERO, size), LINE, false, 1.0)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_load()
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.045, 0.82)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 40; root.offset_top = 40; root.offset_right = -40; root.offset_bottom = -40
	root.add_theme_constant_override("separation", 28)
	add_child(root)
	# sidebar
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(230, 0)
	side.add_theme_constant_override("separation", 10)
	root.add_child(side)
	var title := Label.new()
	title.text = "Paused"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", INK)
	side.add_child(title)
	var sub := Label.new()
	sub.text = "Midtown on Foot"
	sub.add_theme_color_override("font_color", CAB)
	side.add_child(sub)
	side.add_child(_spacer(12))
	for b in [["Resume", resume], ["Map", func(): show_page("map")], ["Settings", func(): show_page("settings")],
			["Controls", func(): show_page("controls")], ["Quit to desktop", func(): get_tree().quit()]]:
		side.add_child(_button(b[0], b[1]))
	var hint := Label.new()
	hint.text = "Esc resumes · Tab opens the map"
	hint.add_theme_color_override("font_color", MUTED)
	hint.add_theme_font_size_override("font_size", 13)
	side.add_child(_spacer(20))
	side.add_child(hint)
	# pages
	var content := PanelContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = LINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(18)
	content.add_theme_stylebox_override("panel", sb)
	root.add_child(content)
	var stack := Control.new()
	content.add_child(stack)
	pages.map = _map_page()
	pages.settings = _settings_page()
	pages.controls = _controls_page()
	for k in pages:
		pages[k].set_anchors_preset(Control.PRESET_FULL_RECT)
		stack.add_child(pages[k])
	visible = false

func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c

func _style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(3)
	s.content_margin_left = 14; s.content_margin_right = 14; s.content_margin_top = 9; s.content_margin_bottom = 7
	return s

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_stylebox_override("normal", _style(Color(0.08, 0.09, 0.11, 0.9), LINE))
	b.add_theme_stylebox_override("hover", _style(Color(0.12, 0.13, 0.15, 0.95), CAB))
	b.add_theme_stylebox_override("pressed", _style(Color(0.16, 0.15, 0.1, 0.95), CAB))
	b.add_theme_stylebox_override("focus", _style(Color(0.08, 0.09, 0.11, 0.9), CAB))
	b.add_theme_color_override("font_hover_color", CAB)
	b.pressed.connect(cb)
	return b

# ---------- map ----------
func _map_page() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	world_map = WorldMap.new()
	world_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	world_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	world_map.clip_contents = true
	world_map.clicked.connect(_on_map_click)
	h.add_child(world_map)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(240, 0)
	side.add_theme_constant_override("separation", 5)
	h.add_child(side)
	side.add_child(_heading("Fast travel"))
	var note := Label.new()
	note.text = "On foot, or in a car (it comes with you). Click the map to set a waypoint; right-click clears it."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", MUTED)
	note.add_theme_font_size_override("font_size", 13)
	side.add_child(note)
	# the destinations scroll, so the list can keep growing with the world
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(sc)
	_travel_box = VBoxContainer.new()
	_travel_box.add_theme_constant_override("separation", 6)
	_travel_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_travel_box)
	for d in [["Midtown, 7th Ave", Vector2(City.ave_x(4) - 6, City.st_z(5))], ["Midtown Central (train)", Vector2(-453.5, -262)], ["Jakt & Fiske, Ekeby (hunting)", Jaktbod.SHOP + Vector2(1.0, 9.0)], ["Stugan vid Åsnen (the cabin)", Stuga.C + Vector2(6.5, 9.0)], ["Ale stenar", Vector2(540, 2985)], ["Ice hotel", Vector2(-1150, -2055)], ["Fire tower", Vector2(-800, 1110)], ["Old copper mine", Vector2(-860, 600)], ["Castle ruin", Vector2(-1080, 1505)], ["Fyrisstad, Domkyrkan", Vector2(-520, 1540)], ["Fyrisstad C (train)", Vector2(-268, 1505)], ["Sunnersta beach", Vector2(-385, 1935)], ["Åbo, Kauppatori", Vector2(714, -893)], ["Åbo, by the cathedral", Vector2(683, -1010)], ["TV mast (Masten radioklubb)", Vector2(650, 1550)], ["Road 51 north", Vector2(52, -380)],
			["Huoltoasema", Vector2(75, -610)], ["Kuusijärvi village", Vector2(40, -985)], ["Kuusijärvi lake (sauna)", Vector2(-175, -1012)],
			["Airfield: helicopter", Vector2(560, -1385)], ["Airfield: Cessna", Vector2(455, -1385)], ["Småland Airport: the 747", Airport.door()],
			["Stadsholmen, old town", Vector2(625, -75)], ["Speedboat jetty", Vector2(580, 60)], ["Gröna Ängen funfair", Vector2(860, 245)],
			["Ytterholm harbour", Vector2(1450, 150)], ["Rödholmen cabins", Vector2(1866, 380)],
			["E16 west into Norway", Vector2(-450, 124)], ["Fjordbu", Vector2(-1400, 322)], ["Trollvegen: Utsikten", Vector2(-1440, -190)],
			["Fjellstua", Vector2(-1535, -470)], ["Reinvik", Vector2(-2200, -1268)], ["Sámi camp", Vector2(-1755, -1955)],
			["E8 border, Finland", Vector2(-1040, -1728)],
			["Ekeby, Småland", Vector2(70, 1000)], ["Österby, Skåne", Vector2(330, 2960)], ["Västerhamn", Vector2(-1360, 2630)],
			["Visby, Gotland", Vector2(2150, 2050)], ["Visby airstrip", Vector2(2195, 2400)],
			["København: Nyhavn", Vector2(-2210, 2541)], ["København: Rådhuspladsen", Vector2(-2393, 2667)], ["København: Tivoli", Vector2(-2440, 2693)],
			["København: Amager Strand", Vector2(-1905, 2760)], ["Øresundsbron", Vector2(-1585, 2638)], ["Storebæltsbroen", Vector2(-3900, 2926)],
			["Helsingør, Kronborg", Vector2(-2275, 1810)], ["Møns Klint", Vector2(-2080, 3770)], ["Odense", Vector2(-4800, 3030)],
			["Egeskov", Vector2(-4935, 3300)], ["Aarhus", Vector2(-5620, 2200)], ["Skagen", Vector2(-5650, 480)], ["Grenen", Vector2(-5525, 285)],
			["Ribe", Vector2(-6750, 4300)], ["Rømø beach", Vector2(-7320, 4730)], ["Rønne, Bornholm", Vector2(540, 4300)],
			["Reykjavík, Hallgrímskirkja", Vector2(-7500, -2803)], ["Reykjavík, by Harpa", Vector2(-7505, -2878)], ["Þingvellir", Vector2(-7246, -2745)],
			["Geysir", Vector2(-6880, -2884)], ["Gullfoss", Vector2(-6788, -2872)], ["Fagradalsfjall (erupting)", Vector2(-7610, -2410)],
			["Vík", Vector2(-6300, -1980)], ["Akureyri", Vector2(-5878, -4123)], ["Húsavík", Vector2(-5563, -4512)], ["Ísafjörður", Vector2(-8124, -4497)]]:
		var to: Vector2 = d[1]
		_travel_box.add_child(_button(d[0], func(): _travel(to)))
	for nm in ["Alice Springs", "Uluru", "Sydney"]:
		var n2: String = nm
		_travel_box.add_child(_button("Australia: " + n2, func():
			if on_foot or in_car:
				travel_far.emit(n2)
				resume()))
	var wb := _button("Travel to waypoint", func(): if world_map.waypoint != null: _travel(world_map.waypoint))
	_travel_box.add_child(wb)
	side.add_child(_spacer(10))
	side.add_child(_heading("Legend"))
	var lg := GridContainer.new()
	lg.columns = 2
	lg.add_theme_constant_override("h_separation", 14)
	side.add_child(lg)
	for l in [["You", Color.WHITE], ["Helicopter", Color("6fd6ff")], ["Cessna", Color("ff9a3c")], ["VX-1 jet", Color("b8c4d0")], ["Vind RS", Color("f28a12")], ["Speedboat", Color("d84aff")], ["Ferry", Color("ffe04a")], ["Snowmobile", Color("ff5a3c")], ["Train", Color("e8742a")], ["Station", Color("c0392b")], ["Landmark", Color("b06ad8")], ["Fuel", Color("3fd07a")], ["Hunting", Color("3a9a4a")], ["747", Color("4a8ad8")], ["Radio", Color("ff8a2a")], ["Taxi", Color("f6c21c")], ["Waypoint", Color("ff4fd8")]]:
		var r := HBoxContainer.new()
		var sw := ColorRect.new()
		sw.color = l[1]
		sw.custom_minimum_size = Vector2(12, 12)
		r.add_child(sw)
		var t := Label.new()
		t.text = "  " + l[0]
		t.add_theme_color_override("font_color", INK)
		r.add_child(t)
		lg.add_child(r)
	return h

func _heading(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", CAB)
	return l

func _on_map_click(w: Vector2) -> void:
	world_map.waypoint = null if w.x == INF else w
	waypoint_set.emit(world_map.waypoint)
	world_map.queue_redraw()

func _travel(to: Vector2) -> void:
	if not on_foot and not in_car:
		return
	travel.emit(to)
	resume()

func update_map(player: Vector3, markers: Array, can_travel: bool, car := false) -> void:
	world_map.tex = map_tex
	world_map.player = player
	world_map.markers = markers
	on_foot = can_travel
	in_car = car
	for b in _travel_box.get_children():
		(b as Button).disabled = not (can_travel or car)
	world_map.queue_redraw()

# ---------- settings ----------
func _settings_page() -> Control:
	var sc := ScrollContainer.new()
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	sc.add_child(v)
	v.add_child(_heading("Settings"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	_slider(grid, "Mouse sensitivity", "sensitivity", 0.3, 3.0, 0.05, "%.2fx")
	_check(grid, "Invert mouse Y", "invert_y")
	_slider(grid, "Field of view", "fov", 55, 100, 1, "%d°")
	_slider(grid, "Render scale", "render_scale", 0.5, 1.0, 0.05, "%d%%", 100)
	_slider(grid, "View distance", "view", 0.4, 1.0, 0.05, "%d%%", 100)
	_choice(grid, "Look", "look", ["Classic", "Film", "Ink", "Nordic", "Painted (costs more)"])
	_check(grid, "Shadows", "shadows")
	_check(grid, "Antialiasing (MSAA)", "msaa")
	_check(grid, "Effects: shading, bloom, grass", "effects")
	_check(grid, "Live rear-view mirror in cars (costly)", "mirror")
	_check(grid, "Shore reflections in water (can show patches on some GPUs)", "ssr")
	_check(grid, "Fog", "fog")
	_check(grid, "Snowfall up north", "snow")
	_check(grid, "Minimap", "minimap")
	_check(grid, "Show FPS counter", "fps")
	_check(grid, "Show info messages (the yellow pop-ups)", "messages")
	_check(grid, "VSync", "vsync")
	_slider(grid, "Volume", "volume", 0.0, 1.0, 0.05, "%d%%", 100)
	v.add_child(_spacer(8))
	var reset := _button("Reset to defaults", func():
		settings = DEFAULTS.duplicate()
		_refresh_controls()
		_changed())
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(reset)
	var low := _button("Optimise for integrated graphics", func():
		for k in LOW_END: settings[k] = LOW_END[k]
		_refresh_controls()
		_changed())
	low.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(low)
	var note := Label.new()
	note.text = "Settings are saved automatically."
	note.add_theme_color_override("font_color", MUTED)
	v.add_child(note)
	return sc

func _row_label(grid: GridContainer, t: String) -> void:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", INK)
	l.add_theme_font_size_override("font_size", 16)
	grid.add_child(l)

func _slider(grid: GridContainer, t: String, key: String, lo: float, hi: float, step: float, fmt: String, mul := 1.0) -> void:
	_row_label(grid, t)
	var s := HSlider.new()
	s.min_value = lo; s.max_value = hi; s.step = step
	s.custom_minimum_size = Vector2(260, 24)
	s.value = settings[key]
	grid.add_child(s)
	var val := Label.new()
	val.add_theme_color_override("font_color", CAB)
	val.custom_minimum_size = Vector2(70, 0)
	val.text = fmt % (settings[key] * mul)
	grid.add_child(val)
	s.value_changed.connect(func(x: float):
		settings[key] = x
		val.text = fmt % (x * mul)
		_changed())
	_ui[key] = s

func _choice(grid: GridContainer, t: String, key: String, names: Array) -> void:
	_row_label(grid, t)
	var o := OptionButton.new()
	for n in names: o.add_item(n)
	o.selected = int(settings[key])
	o.custom_minimum_size = Vector2(260, 28)
	grid.add_child(o)
	grid.add_child(Control.new())
	o.item_selected.connect(func(i: int):
		settings[key] = i
		_changed())
	_ui[key] = o

func _check(grid: GridContainer, t: String, key: String) -> void:
	_row_label(grid, t)
	var c := CheckButton.new()
	c.button_pressed = settings[key]
	grid.add_child(c)
	grid.add_child(Control.new())
	c.toggled.connect(func(on: bool):
		settings[key] = on
		_changed())
	_ui[key] = c

func _refresh_controls() -> void:
	for k in _ui:
		if _ui[k] is HSlider: (_ui[k] as HSlider).set_value_no_signal(settings[k])
		elif _ui[k] is OptionButton: (_ui[k] as OptionButton).selected = int(settings[k])
		else: (_ui[k] as CheckButton).set_pressed_no_signal(settings[k])

func _changed() -> void:
	_save()
	settings_changed.emit(settings)

func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK:
		for k in DEFAULTS:
			settings[k] = cf.get_value("settings", k, DEFAULTS[k])
	elif RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
		# first run on integrated graphics: start light
		for k in LOW_END: settings[k] = LOW_END[k]

func _save() -> void:
	var cf := ConfigFile.new()
	for k in settings: cf.set_value("settings", k, settings[k])
	cf.save(CFG)

# ---------- controls ----------
func _controls_page() -> Control:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.add_theme_color_override("default_color", INK)
	r.add_theme_font_size_override("normal_font_size", 15)
	r.add_theme_font_size_override("bold_font_size", 18)
	r.text = """[b][color=#f6c21c]On foot[/color][/b]
W A S D walk · Shift run · Space jump · Mouse look · F get in / out of anything nearby · Right mouse or Ctrl zoom · T dusk / night / day · Tab map · Esc menu

[b][color=#f6c21c]Car[/color][/b]  (look at any control and click; right-click turns knobs down)
W gas · S brake · A/D steer · hold S + I start · E/Q gear P R N D · P parking brake · Space handbrake
Z/C blinkers · H hazards · L lights · K high beam · X wipers · J washer · B horn · R radio · 1–6 presets · [ ] volume · N seatbelt · O window · M dome light · G refuel at a pump · V view

[b][color=#f6c21c]Helicopter[/color][/b]
I quick start / shut down · Space/Shift collective (≈50% hovers) · H height hold · W/S A/D cyclic · Q/E pedals · L landing light · M cabin light · V cockpit / chase
By hand: BATT, FUEL valve, rotor brake off, throttle IDLE, START, then throttle FLY

[b][color=#f6c21c]Cessna 172[/color][/b]
I quick start / shut down · Space/Shift throttle · W/S pitch · A/D roll · Q/E rudder and nose-wheel steering · B brakes · P parking brake
] flaps down · [ flaps up · , trim nose down · . trim nose up · L landing light · V cockpit / chase
By hand: MASTER, mixture RICH, fuel BOTH, throttle cracked, key to START. Rotate at about 55 kt, approach at 65 kt with flaps, touch down gently.
Landing: line up with the east–west runway from far out, idle power while level until about 80 kt, flaps in stages, then hold 60–65 kt with the nose and the glide with the throttle; flare at the end.

[b][color=#f6c21c]Speedboat[/color][/b]
F aboard at the BÅTPLATS jetty on Stadsholmen · I outboard on / off · W/S throttle (stays where you leave it, S again for astern) · A/D steer
B horn · L nav lights · G refuel at Båtmacken (Ytterholm) · V helm / chase · F ashore when next to land or a jetty

[b][color=#f6c21c]Snowmobile[/color][/b]
F aboard (Kuusijärvi lake, or the Sámi camp in Norway) · I start · W throttle · S brake / reverse · A/D steer · L light · B horn · H heated grips · V view

[b][color=#f6c21c]VX-1 VTOL jet[/color][/b]
F on the VTOL pad at Kuusijärvi airfield · I engine · N nozzle: down = hover, aft = wingborne
Hover: Space/Shift climb/sink (let go to hold height) · W/S tilt forward/back · A/D tilt sideways · Q/E turn
Flight: W/S pitch · A/D roll · Q/E rudder · Space/Shift throttle (full = afterburner) · G gear · B brakes · L lights · V cockpit / chase
Landing: slow down, nozzle down (N), gear down (G), then sink gently onto the ground in hover.

[b][color=#f6c21c]Train[/color][/b]
F at either cab door (Midtown Central, just west of the city) · I raises the pantograph and closes the breaker · W/S move the power–brake lever (it stays put)
Space emergency brake (W when stopped releases it) · J sets the points at Vestdal: Skåne (Österby) or Norway (Fjordbu) · R changes ends when stopped
B horn · L lights · V cab / chase · F gets off when stopped. Kuusijärvi in Finland is north of Central; the junction is just south of it.

[b][color=#f6c21c]Ferry M/S Tärnan[/color][/b]
Runs on its own between Stadsholmen, Lustgården, Granö, Ytterholm and Rödholmen; the jetty signs count down to the next departure.
F by the gangway to board · walk the deck with WASD · F at the bow takes the helm (W/S engine, A/D rudder), F again hands back to the autopilot · F at the jetty side goes ashore
"""
	return r

# ---------- open / close ----------
func open(page := "map") -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show_page(page)

func show_page(p: String) -> void:
	for k in pages: pages[k].visible = k == p
	if p == "map":
		await get_tree().process_frame
		if world_map.size.x > 0 and not world_map.fitted:
			world_map.fit()
			world_map.fitted = true
		world_map.queue_redraw()

func resume() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	resumed.emit()

func _unhandled_input(e: InputEvent) -> void:
	if not visible: return
	if e.is_action_pressed("ui_cancel") or (e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_TAB):
		resume()
		get_viewport().set_input_as_handled()
