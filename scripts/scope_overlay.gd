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
	# the turrets and the breath, below the field
	var t := gear.turret_text()
	draw_string(font, Vector2(size.x * 0.5 - 220, c.y + R - 26), t, HORIZONTAL_ALIGNMENT_CENTER, 440, 15, Color(0.85, 0.85, 0.8, k * 0.9))
	if gear.holding_breath or gear.breath < 0.99:
		var w := 120.0 * gear.breath
		draw_rect(Rect2(size.x * 0.5 - 60, c.y + R - 14, 120, 4), Color(1, 1, 1, k * 0.15))
		draw_rect(Rect2(size.x * 0.5 - 60, c.y + R - 14, w, 4), Color(0.7, 0.85, 1.0, k * 0.7) if gear.recover <= 0.0 else Color(1.0, 0.4, 0.3, k * 0.7))
	if gear.reload_t > 0.0 or gear.cycle > 0.0:
		draw_string(font, Vector2(size.x * 0.5 - 100, c.y - R + 36), "reloading…" if gear.reload_t > 0.0 else "", HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color(0.9, 0.9, 0.85, k * 0.8))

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
