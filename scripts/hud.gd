class_name Hud
extends CanvasLayer
## Street-sign HUD: crossed sign blades top-left, island map top-right, hint and time switch along
## the bottom, plus the intro card. Built in code so the whole UI lives in one readable file.

signal start_pressed
signal time_pressed

const SIGN_GREEN := Color("0b6b43")
const CAB := Color("f6c21c")
const INK := Color("f4f0e6")
const MUTED := Color("b3b7bf")
const PANEL := Color(0.06, 0.067, 0.082, 0.74)
const LINE := Color(1, 1, 1, 0.18)

var sign1: Label
var sign2: Label
var heading: Label
var hint: Label
var toast: Label
var time_btn: Button
var intro: Control
var map: MiniMap
var dot: ColorRect
var _toast_t := 0.0
var map_on := true
var fps: Label
var fps_on := false
var _fps_t := 0.0
var _fps_worst := 0.0
var _fps_n := 0
var _fps_sum := 0.0

class MiniMap extends Control:
	## A north-up map that scrolls with you over a pre-drawn picture of the whole world.
	const TEX_M := 4.0     # metres per texture pixel
	const VIEW_M := 3.2    # metres per screen pixel
	var px := 0.0
	var pz := 0.0
	var yaw := 0.0
	var fleet: CarFleet
	var tex: Texture2D
	var markers: Array = []   # [Vector2 world, Color]
	var lines: Array = []     # [Vector2 from, Vector2 to, Color]: the receiver's bearings
	## Out at sea (planet.gd): a radar instead, with home and the islands; those beyond its
	## range sit on its rim, pointing the way, with how far.
	var radar: Array = []     # [Vector2 (chart x, z), name, km]
	var planet_mode := false
	func _draw_radar() -> void:
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(Vector2.ZERO, size), Color("0f2436"))
		var c := size / 2
		var rr := minf(size.x, size.y) * 0.46
		var m_px := 30000.0 / (rr * 2.0)
		for k in [0.33, 0.66, 1.0]:
			draw_arc(c, rr * k, 0, TAU, 48, Color(1, 1, 1, 0.1), 1.0, true)
		for r in radar:
			var rel: Vector2 = (r[0] as Vector2) - Vector2(px, pz)
			var d := rel.length() / m_px
			var on_rim := d > rr
			var q := c + (rel.normalized() * minf(d, rr) if rel.length() > 0.1 else Vector2.ZERO)
			var col := Color("f6c21c") if r[1] != "Home" else Color("7fe0a0")
			if on_rim:
				var dir := rel.normalized()
				var tri := PackedVector2Array([q + dir * 6.0, q - dir * 4.0 + dir.orthogonal() * 5.0, q - dir * 4.0 - dir.orthogonal() * 5.0])
				draw_colored_polygon(tri, col)
			else:
				draw_circle(q, 4.0, col)
			var lab: String = "%s %.0f km" % [r[1], r[2]] if r[2] >= 1.0 else r[1]
			var tw := font.get_string_size(lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var lp := q + Vector2(-tw * 0.5, -8.0)
			lp.x = clampf(lp.x, 2.0, size.x - tw - 2.0)
			lp.y = clampf(lp.y, 10.0, size.y - 2.0)
			draw_string(font, lp, lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.85))
		var xf := Transform2D(-yaw, c)
		var pts := PackedVector2Array([Vector2(0, -9), Vector2(6, 7), Vector2(0, 3.5), Vector2(-6, 7)])
		var wp := PackedVector2Array()
		for p in pts: wp.append(xf * p)
		draw_colored_polygon(wp, Color.WHITE)
		draw_rect(Rect2(Vector2.ZERO, size), LINE, false, 1.0)
	func _p(x: float, z: float) -> Vector2:
		return size / 2 + Vector2(x - px, z - pz) / VIEW_M
	func _draw() -> void:
		if planet_mode:
			_draw_radar()
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color("16324a"))
		if tex:
			var src_size := size * VIEW_M / TEX_M
			var src_c := Vector2(px - City.WORLD_X0, pz - City.WORLD_Z0) / TEX_M
			draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), Rect2(src_c - src_size / 2, src_size))
		if fleet:
			for car in fleet.cars:
				if car.taxi: draw_rect(Rect2(_p(car.x, car.z) - Vector2(1.5, 1.5), Vector2(3, 3)), Color("f6c21c"))
		for ln in lines:
			draw_line(_p(ln[0].x, ln[0].y), _p(ln[1].x, ln[1].y), ln[2], 1.5, true)
		for m in markers:
			var q := _p(m[0].x, m[0].y)
			draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), m[1])
			draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), Color.BLACK, false, 1.0)
		var xf := Transform2D(-yaw, size / 2)
		var pts := PackedVector2Array([Vector2(0, -9), Vector2(6, 7), Vector2(0, 3.5), Vector2(-6, 7)])
		var wp := PackedVector2Array()
		for p in pts: wp.append(xf * p)
		draw_colored_polygon(wp, Color.WHITE)
		wp.append(wp[0])
		draw_polyline(wp, Color.BLACK, 1.5, true)
		draw_string(ThemeDB.fallback_font, Vector2(size.x / 2 - 4, 13), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.8))
		draw_rect(Rect2(Vector2.ZERO, size), LINE, false, 1.0)

func _box(bg: Color, border: Color, bw := 1, radius := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 10; s.content_margin_right = 10
	s.content_margin_top = 4; s.content_margin_bottom = 3
	return s

func _label(text: String, size: int, colr: Color, style: StyleBox = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colr)
	if style: l.add_theme_stylebox_override("normal", style)
	return l

func _ready() -> void:
	var rootc := Control.new()
	rootc.set_anchors_preset(Control.PRESET_FULL_RECT)
	rootc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rootc)

	var signs := VBoxContainer.new()
	signs.position = Vector2(16, 14)
	signs.add_theme_constant_override("separation", 5)
	rootc.add_child(signs)
	var sg := _box(SIGN_GREEN, Color.WHITE, 2, 4)
	sign1 = _label("7th Ave", 20, Color.WHITE, sg)
	signs.add_child(sign1)
	var m2 := MarginContainer.new()
	m2.add_theme_constant_override("margin_left", 22)
	sign2 = _label("W 48th St", 17, Color.WHITE, sg)
	m2.add_child(sign2)
	signs.add_child(m2)
	heading = _label("N 000°", 13, INK, _box(PANEL, LINE))
	signs.add_child(heading)
	for c in [sign1, heading]: c.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sign2.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	map = MiniMap.new()
	map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	map.custom_minimum_size = Vector2(200, 180)
	map.clip_contents = true
	map.size = map.custom_minimum_size
	map.position = Vector2(-206, 14)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rootc.add_child(map)

	hint = _label("", 14, MUTED, _box(PANEL, LINE))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(16, -44)
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	rootc.add_child(hint)

	time_btn = Button.new()
	time_btn.text = "Dusk"
	time_btn.focus_mode = Control.FOCUS_NONE
	time_btn.add_theme_stylebox_override("normal", _box(PANEL, LINE))
	time_btn.add_theme_stylebox_override("hover", _box(PANEL, CAB))
	time_btn.add_theme_stylebox_override("pressed", _box(PANEL, CAB))
	time_btn.add_theme_color_override("font_hover_color", CAB)
	time_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	time_btn.position = Vector2(-96, -48)
	time_btn.custom_minimum_size = Vector2(80, 34)
	time_btn.pressed.connect(func(): time_pressed.emit())
	rootc.add_child(time_btn)

	dot = ColorRect.new()
	dot.color = Color(1, 1, 1, 0.8)
	dot.size = Vector2(4, 4)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rootc.add_child(dot)

	toast = _label("", 20, Color("1a1608"), _box(CAB, CAB))
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.position = Vector2(-100, -240)
	toast.modulate.a = 0
	rootc.add_child(toast)

	fps = _label("", 13, INK, _box(PANEL, LINE))
	fps.visible = false
	rootc.add_child(fps)

	_build_intro(rootc)

func _build_intro(rootc: Control) -> void:
	intro = Control.new()
	intro.set_anchors_preset(Control.PRESET_FULL_RECT)
	rootc.add_child(intro)
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.04, 0.043, 0.055, 0.93))
	grad.set_color(1, Color(0.04, 0.043, 0.055, 0.0))
	grad.add_point(0.38, Color(0.04, 0.043, 0.055, 0.72))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0, 1)
	gt.fill_to = Vector2(0, 0.2)
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	intro.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	col.grow_vertical = Control.GROW_DIRECTION_BEGIN
	col.position = Vector2(56, -40)
	col.add_theme_constant_override("separation", 14)
	intro.add_child(col)
	var title := RichTextLabel.new()
	title.bbcode_enabled = true
	title.fit_content = true
	title.custom_minimum_size = Vector2(620, 0)
	title.add_theme_font_size_override("normal_font_size", 64)
	title.text = "Midtown [color=#f6c21c]on Foot[/color]"
	title.scroll_active = false
	col.add_child(title)
	var p := _label("Walk the grid, borrow a parked car and drive it, drive north through the forests to snowy Lapland, west into the fjords of Norway, south through Småland to Skåne, or cross the bridge east into the summer archipelago. Dusk turns to night and back to day at the press of a key.", 16, INK)
	p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	p.custom_minimum_size = Vector2(520, 0)
	col.add_child(p)
	var keys := GridContainer.new()
	keys.columns = 2
	keys.add_theme_constant_override("h_separation", 18)
	keys.add_theme_constant_override("v_separation", 4)
	for kv in [["W A S D", "Walk, or drive"], ["Mouse", "Look around (click to capture, Esc to free)"], ["Shift", "Run"],
			["Space", "Jump, or handbrake in a car"], ["F", "Get in or out of a car"], ["V", "Cockpit or chase view"],
			["In the car", "Hold S + I to start, E/Q gears, P parking brake, click any control"],
			["Helicopter", "At the airfield up north: I start, Space/Shift collective, H height hold, WASD cyclic, Q/E pedals"],
			["Cessna", "Next to the hangar: I start, Space/Shift throttle, WASD yoke, Q/E rudder, ] flaps"],
			["Speedboat", "BÅTPLATS jetty, Stadsholmen: F aboard, I start, W/S throttle, A/D steer"],
			["Ferry", "M/S Tärnan calls at five islands: F at the gangway, F at the bow takes the helm"],
			["Snowmobile", "Isjön northeast of Kiruna · I start, W/S throttle and brake, A/D steer"],
			["VX-1 jet", "VTOL pad at the airfield: I start, Space hover up, N nozzle aft to fly, G gear"],
			["Vind RS", "The orange hypercar on 7th Ave: 340 km/h, mind the corners"],
			["Train", "Midtown Central, west of the city: I pantograph, W/S power-brake lever, J points, R change ends"],
			["Gripen", "Shelter at Småland Airport: I start, full throttle = afterburner, S past 200 km/h to rotate"],
			["Bike / moped", "Copenhagen's racks, Danish farm gates: W pedal (Shift stand up) or I to start, B bell"],
			["IC3", "København H to Aarhus H: I engines, W/S lever, R change ends"],
			["Tab / Esc", "World map / pause menu with settings"],
			["Right mouse / Ctrl", "Zoom"], ["T", "Dusk, night, day"]]:
		keys.add_child(_label(kv[0], 13, INK))
		keys.add_child(_label(kv[1], 14, MUTED))
	col.add_child(keys)
	var go := Button.new()
	go.text = "WAKE UP"
	go.focus_mode = Control.FOCUS_NONE
	go.add_theme_font_size_override("font_size", 18)
	go.add_theme_color_override("font_color", Color("1a1608"))
	go.add_theme_color_override("font_hover_color", Color("1a1608"))
	go.add_theme_color_override("font_pressed_color", Color("1a1608"))
	var gs := _box(CAB, CAB)
	gs.content_margin_left = 22; gs.content_margin_right = 22; gs.content_margin_top = 12; gs.content_margin_bottom = 10
	go.add_theme_stylebox_override("normal", gs)
	var gh := gs.duplicate()
	gh.bg_color = Color("ffd53d")
	go.add_theme_stylebox_override("hover", gh)
	go.add_theme_stylebox_override("pressed", gh)
	go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	go.pressed.connect(func(): start_pressed.emit())
	col.add_child(go)
	set_playing(false)

func set_playing(on: bool) -> void:
	intro.visible = not on
	for c in [hint, time_btn, dot]: c.visible = on

## The yellow pop-ups: off unless they're switched on in the settings (they break the spell).
var messages := false

func show_toast(text: String) -> void:
	if not messages: return
	toast.text = text
	toast.reset_size()
	toast.offset_left = -toast.size.x / 2
	toast.offset_right = toast.size.x / 2
	toast.modulate.a = 1
	_toast_t = 2.2

## Top right, under the minimap (or in its place when it's off).
func _place_fps() -> void:
	var y := 200.0 if map_on else 14.0
	fps.anchor_left = 1.0
	fps.anchor_right = 1.0
	fps.offset_left = -206.0
	fps.offset_right = -6.0
	fps.offset_top = y
	fps.offset_bottom = y + 24.0

## The FPS counter (a setting): frames a second and the average and worst frame times over the last half second.
func set_fps(on: bool) -> void:
	fps_on = on
	fps.visible = on
	_fps_t = 0.0
	if on:
		fps.text = "… fps"
		_place_fps()

func _process(dt: float) -> void:
	if fps_on:
		_fps_t += dt
		_fps_n += 1
		_fps_sum += dt
		_fps_worst = maxf(_fps_worst, dt)
		if _fps_t > 0.5:
			fps.text = "%d fps · %.1f ms (max %.0f)" % [roundi(_fps_n / _fps_sum), _fps_sum / _fps_n * 1000.0, _fps_worst * 1000.0]
			_place_fps()
			_fps_t = 0.0; _fps_n = 0; _fps_sum = 0.0; _fps_worst = 0.0
	if _toast_t > 0:
		_toast_t -= dt
		if _toast_t < 0.25: toast.modulate.a = maxf(0, _toast_t / 0.25)

func set_hint(t: String) -> void:
	if hint.text != t:
		hint.text = t
		hint.reset_size()
		hint.offset_top = -hint.size.y - 14
		hint.offset_bottom = -14

const CARD := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

## Street names from the nearest avenue and street; whichever you are standing on reads first.
## Out of town, the signs show the place you are in instead.
func update_signs(px: float, pz: float, yaw: float, extra: String) -> void:
	# out at sea, round the planet (planet.gd): the nearest island, or open ocean
	if Planet.far:
		sign1.text = "Open ocean"
		sign2.text = "%.0f km from home" % (Planet.where(Vector3(px, 0, pz)).x / 1000.0)
		if Planet.me and Planet.me.islands:
			var t := Planet.to_true(Vector3(px, 0, pz))
			for isl in Planet.me.islands.list:
				if ((isl.pose as Transform3D).origin as Vector3).distance_to(t) < isl.size + 1500.0:
					sign1.text = isl.name
					if isl.has("place"):
						# on a continent: the town or the country, and the state
						var q: Vector2 = (isl.local as Callable).call(t)
						var pn: Array = (isl.place as Callable).call(q.x, q.y)
						sign1.text = pn[0]
						sign2.text = "%s · %s" % [pn[1], isl.name] if pn[1] != "off Australia" else "off " + isl.name
		_heading(yaw, extra)
		map.visible = map_on
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	# off the map: on the Moon
	var off := ""
	if City.on_moon(px, pz):
		var b: Vector3 = City.moon.base_at()
		off = "Månbas Ett" if Vector2(px - b.x, pz - b.z).length() < 300.0 else "Månen"
		sign2.text = "The Moon"
	elif absf(pz) > 20000.0 or absf(px) > 20000.0:
		off = "Rymden"
		sign2.text = "Space"
	if off != "":
		sign1.text = off
		_heading(yaw, extra)
		map.visible = false
		return
	map.visible = map_on
	if City.arch and City.arch.contains(px, pz):
		var an: Array = City.arch.place_name(px, pz)
		sign1.text = an[0]
		sign2.text = an[1]
		_heading(yaw, extra)
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	if City.norway and (City.norway.contains(px, pz) or City.norway.bridge_y(px, pz) > -90):
		var nn: Array = City.norway.place_name(px, pz)
		sign1.text = nn[0]
		sign2.text = nn[1]
		_heading(yaw, extra)
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	var baltic = City.aland if City.aland and City.aland.contains(px,pz) else City.finland
	if baltic and baltic.contains(px,pz):
		var place: Array = baltic.place_name(px,pz)
		sign1.text = place[0]
		sign2.text = place[1]
		_heading(yaw, extra)
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	if City.iceland and City.iceland.contains(px, pz):
		var isn: Array = City.iceland.place_name(px, pz)
		sign1.text = isn[0]
		sign2.text = isn[1]
		_heading(yaw, extra)
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	if City.denmark and (City.denmark.contains(px, pz) or City.denmark.bridge_y(px, pz) > -90.0):
		var dn: Array = City.denmark.place_name(px, pz)
		sign1.text = dn[0]
		sign2.text = dn[1]
		_heading(yaw, extra)
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	if City.south and City.south.contains(px, pz):
		var sn: Array = City.south.place_name(px, pz)
		sign1.text = sn[0]
		sign2.text = sn[1]
		_heading(yaw, extra)
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	if City.north and pz < City.ZMIN - 2:
		var pn: Array = City.north.place_name(px, pz)
		sign1.text = pn[0]
		sign2.text = pn[1]
		_heading(yaw, extra)
		map.px = px; map.pz = pz; map.yaw = yaw
		map.queue_redraw()
		return
	var ia := clampi(roundi((px - City.ave_x(0)) / City.PX), 0, City.NX)
	var js := clampi(roundi((pz - City.st_z(0)) / City.PZ), 0, City.NZ)
	var st := ("W " if px < City.ave_x(6) else "E ") + City.ordinal(52 - js) + " St"
	var av: String = City.AVES[ia]
	var on_st := City.st_band(pz) or (not City.ave_band(px) and absf(pz - City.st_z(js)) / City.PZ < absf(px - City.ave_x(ia)) / City.PX)
	sign1.text = st if on_st else av
	sign2.text = av if on_st else st
	_heading(yaw, extra)
	map.px = px; map.pz = pz; map.yaw = yaw
	map.queue_redraw()

func _heading(yaw: float, extra: String) -> void:
	var deg := fposmod(-rad_to_deg(yaw), 360.0)
	heading.text = "%s %03d°%s" % [CARD[roundi(deg / 45.0) % 8], roundi(deg) % 360, extra]
