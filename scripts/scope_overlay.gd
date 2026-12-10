class_name ScopeOverlay
extends Control
## What you see through the rifle's scope or the rangefinder: the round field of view in black,
## its edge softening, and in it
##  - the scope's mil reticle (first focal plane, so it scales with the magnification and its
##    marks are always true milliradians): fine crosshairs with thick posts at the edges, a mark
##    every mil out to 10 below and 5 to each side, half-mil marks near the middle, numbers every
##    2 mil, a small lit dot at the centre at dusk and night; under it the turrets' readings;
##  - the rangefinder's box, its distance in red LED figures and the angle.
## The field drifts a touch with the wobble (main moves the camera; the eyepiece follows a little).

var gear: Gear
var font: Font
var dope := {}       # the card taped to the stock: range -> [drop m, mil, drift5 m, drift mil, ...]

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = ThemeDB.fallback_font

func _process(_dt: float) -> void:
	visible = gear != null and gear.aim > 0.55 and gear.mode in ["rifle", "rangefinder"]
	if visible: queue_redraw()

func _draw() -> void:
	var sz := size
	var c := sz * 0.5 + gear.sway * Vector2(-1, 1) * 900.0
	var R := sz.y * 0.47
	var k := clampf((gear.aim - 0.55) / 0.45, 0.0, 1.0)
	# the black outside the round field, and a soft dark rim
	var col := Color(0, 0, 0, k)
	var pts := PackedVector2Array()
	var n := 64
	for i in n + 1:
		pts.append(c + Vector2.from_angle(TAU * i / n) * R)
	draw_rect(Rect2(0, 0, sz.x, maxf(0.0, c.y - R)), col)
	draw_rect(Rect2(0, c.y + R, sz.x, sz.y), col)
	draw_rect(Rect2(0, 0, maxf(0.0, c.x - R), sz.y), col)
	draw_rect(Rect2(c.x + R, 0, sz.x, sz.y), col)
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var q := PackedVector2Array([c + Vector2.from_angle(a0) * R, c + Vector2.from_angle(a1) * R,
			c + Vector2.from_angle(a1) * (R + sz.y), c + Vector2.from_angle(a0) * (R + sz.y)])
		draw_colored_polygon(q, col)
	for w in 6:
		draw_arc(c, R - w * 3.0, 0, TAU, 96, Color(0, 0, 0, k * (0.5 - w * 0.08)), 3.5)
	if gear.mode == "rifle": _reticle(c, R, k)
	else: _rangefinder(c, R, k)

## Pixels per milliradian at the current field of view (a mil is a mil at any magnification).
func _px_per_mil() -> float:
	var cam := get_viewport().get_camera_3d()
	return (size.y * 0.5) / tan(deg_to_rad(cam.fov) * 0.5) * 0.001

func _reticle(c: Vector2, R: float, k: float) -> void:
	var m := _px_per_mil()
	var ink := Color(0.02, 0.02, 0.02, k)
	# thick posts from the edge in to 6 mil
	var post := 6.0 * m
	draw_line(c + Vector2(-R, 0), c + Vector2(-post, 0), ink, 5.0)
	draw_line(c + Vector2(R, 0), c + Vector2(post, 0), ink, 5.0)
	draw_line(c + Vector2(0, R), c + Vector2(0, post * 2.0), ink, 5.0)
	draw_line(c + Vector2(0, -R), c + Vector2(0, -post), ink, 5.0)
	# fine crosshair
	draw_line(c + Vector2(-post, 0), c + Vector2(post, 0), ink, 1.2)
	draw_line(c + Vector2(0, -post), c + Vector2(0, post * 2.0), ink, 1.2)
	# mil marks: every mil, half mils out to 3, numbers every 2
	for i in range(1, 13):
		var y := i * m
		var L := 7.0 if i % 2 == 0 else 4.5
		draw_line(c + Vector2(-L, y), c + Vector2(L, y), ink, 1.2)
		if i % 2 == 0 and y < R - 10: draw_string(font, c + Vector2(L + 4, y + 5), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
		if i <= 3: draw_line(c + Vector2(-2.5, y - m * 0.5), c + Vector2(2.5, y - m * 0.5), ink, 1.0)
	for i in range(1, 6):
		var x := i * m
		var L := 7.0 if i % 2 == 0 else 4.5
		for sd in [-1.0, 1.0]:
			draw_line(c + Vector2(sd * x, -L), c + Vector2(sd * x, L), ink, 1.2)
			if i <= 3: draw_line(c + Vector2(sd * (x - m * 0.5), -2.5), c + Vector2(sd * (x - m * 0.5), 2.5), ink, 1.0)
			if i % 2 == 0: draw_string(font, c + Vector2(sd * x - 4, -L - 4), str(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, ink)
		draw_line(c + Vector2(-2.5, -x), c + Vector2(2.5, -x), ink, 1.0)
	# the lit dot
	draw_circle(c, 1.6, Color(1.0, 0.15, 0.1, k * 0.9))
	# the turrets, the power, the rounds and the breath: out in the dark beside the field, like
	# glancing at the turret caps
	var tx := c.x + R + 40.0
	var ty := c.y - 70.0
	var dim := Color(0.8, 0.8, 0.75, k * 0.85)
	var hi := Color(1.0, 0.85, 0.4, k)
	draw_string(font, Vector2(tx, ty), "ELEVATION", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	draw_string(font, Vector2(tx, ty + 24), "%+.1f mil" % (gear.elev * 0.1), HORIZONTAL_ALIGNMENT_LEFT, -1, 22, hi)
	draw_string(font, Vector2(tx, ty + 52), "WINDAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	draw_string(font, Vector2(tx, ty + 76), "%+.1f mil %s" % [absf(gear.wind_c * 0.1), "R" if gear.wind_c > 0 else ("L" if gear.wind_c < 0 else "")], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, hi)
	draw_string(font, Vector2(tx, ty + 104), "%d×" % int(gear.zoom), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, dim)
	draw_string(font, Vector2(tx, ty + 128), "%d in, %d left" % [gear.mag, gear.inv.count("ammo")], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, dim)
	if gear.holding_breath or gear.breath < 0.99:
		draw_string(font, Vector2(tx, ty + 156), "BREATH", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
		draw_rect(Rect2(tx, ty + 162, 120, 5), Color(1, 1, 1, k * 0.15))
		draw_rect(Rect2(tx, ty + 162, 120.0 * gear.breath, 5), Color(0.7, 0.85, 1.0, k * 0.8) if gear.recover <= 0.0 else Color(1.0, 0.4, 0.3, k * 0.8))
	if gear.reload_t > 0.0:
		draw_string(font, Vector2(tx, ty + 190), "reloading…", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, dim)
	elif gear.cycle > 0.0:
		draw_string(font, Vector2(tx, ty + 190), "bolt…", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, dim)
	var lx := c.x - R - 230.0
	draw_string(font, Vector2(lx, ty), "↑↓ elevation  ←→ windage", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	draw_string(font, Vector2(lx, ty + 18), "0 zero (100 m)  wheel: power", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	draw_string(font, Vector2(lx, ty + 36), "Shift: hold breath  C: crouch", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	# the dope card taped to the stock: what to dial at each range, and the hold for a 5 m/s
	# full crosswind
	if dope.is_empty(): dope = Ballistics.table([150.0, 200.0, 250.0, 300.0, 350.0, 400.0, 450.0, 500.0])
	var dy := ty + 74.0
	draw_rect(Rect2(lx - 10, dy - 18, 210, 22 + 17 * dope.size() + 6), Color(0.92, 0.88, 0.76, k * 0.13))
	draw_string(font, Vector2(lx, dy), "DOPE · 6.5×55 · zero 100 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hi)
	draw_string(font, Vector2(lx, dy + 17), "  m     up      5 m/s wind", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	var row := 0
	for r in dope:
		var e: Array = dope[r]
		var near: bool = gear.lased > 0.0 and absf(gear.lased - r) < 25.0
		draw_string(font, Vector2(lx, dy + 34 + 17 * row), "%4d    %.1f mil   %.1f mil" % [r, e[1], e[3]], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hi if near else dim)
		row += 1
	if gear.lased > 0.0:
		draw_string(font, Vector2(lx, dy + 40 + 17 * row), "last ranged: %d m" % int(gear.lased), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hi)

func _rangefinder(c: Vector2, R: float, k: float) -> void:
	var red := Color(1.0, 0.18, 0.1, k)
	var b := 14.0
	draw_rect(Rect2(c - Vector2(b, b), Vector2(b, b) * 2.0), red, false, 1.5)
	draw_line(c + Vector2(-b - 10, 0), c + Vector2(-b - 3, 0), red, 1.5)
	draw_line(c + Vector2(b + 3, 0), c + Vector2(b + 10, 0), red, 1.5)
	var txt := "- - -" if gear.lased < 0.0 else "%d m" % int(round(gear.lased))
	if gear.lase_t > 0.0 and fmod(gear.lase_t, 0.2) < 0.1: txt = ""
	draw_string(font, c + Vector2(-120, R * 0.55), txt, HORIZONTAL_ALIGNMENT_CENTER, 240, 30, red)
	draw_string(font, c + Vector2(-120, R * 0.55 + 26), "%+.1f°" % gear.lased_angle if gear.lased >= 0.0 else "click to range", HORIZONTAL_ALIGNMENT_CENTER, 240, 15, red)
	draw_string(font, c + Vector2(-120, -R * 0.7), "7×", HORIZONTAL_ALIGNMENT_CENTER, 240, 14, Color(1.0, 0.18, 0.1, k * 0.6))
