class_name FlightGauges
extends Control
## Head-down flight instruments drawn on the screen while you fly the VX-1 (in both views):
## an attitude indicator (sky and ground, the horizon rolling and moving with the nose, a pitch
## ladder every 10°, a bank scale with a pointer, the fixed aircraft symbol) and beside it the
## altitude above sea level and above the ground, the climb rate with a little bar, the speed and
## the heading.

var jet: Jet
const R := 78.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5; anchor_right = 0.5; anchor_top = 1.0; anchor_bottom = 1.0
	offset_left = -210.0; offset_right = 210.0; offset_top = -250.0; offset_bottom = -60.0

func _process(_dt: float) -> void:
	visible = jet != null and jet.occupied
	if visible: queue_redraw()

func _draw() -> void:
	if jet == null: return
	var font := ThemeDB.fallback_font
	var c := Vector2(R + 12, R + 14)
	var b := jet.global_basis
	var pitch := rad_to_deg(asin(clampf(b.z.y, -1.0, 1.0)))
	var roll := -jet._bank()                 # screen rotation: banking right tilts the horizon left
	var px_deg := R / 40.0
	# the horizon line: through the centre, shifted down by the pitch, rotated by the bank
	var n := Vector2(sin(roll), -cos(roll))  # points "up" into the sky
	var off := pitch * px_deg                # nose up: horizon moves down
	var sky := Color("3a8fd8")
	var ground := Color("8a5a2b")
	draw_circle(c, R + 4, Color(0.05, 0.06, 0.07, 0.85))
	# ground: the circle points below the horizon, with the crossing points between
	var pts := PackedVector2Array()
	var seg := 64
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var p0 := Vector2(cos(a0), sin(a0)) * R
		var p1 := Vector2(cos(a1), sin(a1)) * R
		var s0 := p0.dot(n) + off
		var s1 := p1.dot(n) + off
		if s0 <= 0.0: pts.append(c + p0)
		if (s0 <= 0.0) != (s1 <= 0.0):
			var t := s0 / (s0 - s1)
			pts.append(c + p0.lerp(p1, t))
	draw_circle(c, R, sky)
	if pts.size() >= 3: draw_colored_polygon(pts, ground)
	elif off < -R: draw_circle(c, R, ground)
	# horizon and the pitch ladder
	var along := Vector2(cos(roll), sin(roll))
	for deg in range(-40, 41, 10):
		var y := (deg - pitch) * px_deg
		var mid := c - n * y
		var half := R * (0.9 if deg == 0 else (0.28 if deg % 20 == 0 else 0.16))
		var a := mid - along * half
		var e := mid + along * half
		if (a - c).length() > R or (e - c).length() > R:
			if deg != 0: continue
			# clip the horizon line to the dial
			var d := (mid - c).dot(along)
			var h2 := R * R - (mid - c).length_squared() + d * d
			if h2 <= 0: continue
			var hw := sqrt(h2)
			a = mid - along * (d + hw)
			e = mid - along * (d - hw)
		draw_line(a, e, Color.WHITE, 2.0 if deg == 0 else 1.2)
		if deg != 0 and deg % 20 == 0:
			draw_string(font, e + along * 4 + Vector2(0, 4), str(absi(deg)), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	# bank scale on top: ticks at 0, 10, 20, 30, 45, 60 each side, a pointer that turns with the bank
	for t in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60]:
		var a := deg_to_rad(t - 90)
		var p0 := c + Vector2(cos(a), sin(a)) * (R + 1)
		var p1 := c + Vector2(cos(a), sin(a)) * (R - (10 if t % 30 == 0 else 6))
		draw_line(p0, p1, Color.WHITE, 1.5)
	var ba := roll - PI / 2
	var tip := c + Vector2(cos(ba), sin(ba)) * (R - 12)
	var side := Vector2(cos(ba + PI / 2), sin(ba + PI / 2)) * 6
	var back := c + Vector2(cos(ba), sin(ba)) * (R - 22)
	draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), Color("ffb020"))
	# the aircraft symbol, fixed
	var orange := Color("ffb020")
	draw_line(c + Vector2(-46, 0), c + Vector2(-16, 0), orange, 4.0)
	draw_line(c + Vector2(16, 0), c + Vector2(46, 0), orange, 4.0)
	draw_line(c + Vector2(-16, 0), c + Vector2(0, 10), orange, 4.0)
	draw_line(c + Vector2(0, 10), c + Vector2(16, 0), orange, 4.0)
	draw_circle(c, 3, orange)
	draw_arc(c, R + 1, 0, TAU, 64, Color(0.75, 0.78, 0.8), 2.0)
	# the numbers: altitude, height above ground, climb, speed, heading
	var x0 := c.x + R + 22
	var box := Rect2(x0 - 8, 6, 222, 2 * R + 14)
	draw_rect(box, Color(0.05, 0.06, 0.07, 0.8))
	var gp := jet.global_position
	var alt := gp.y
	var agl := jet.altitude()
	var vs := jet.vel.y
	var kmh := jet.speed_kmh()
	var fz := jet.global_basis.z
	var hdg := fposmod(rad_to_deg(atan2(fz.x, -fz.z)), 360.0)   # 0 north (-z), 90 east
	var lines := [
		["ALT", "%d m" % int(alt), Color.WHITE],
		["RADAR", "%d m" % int(agl), Color("ff6050") if agl < 30.0 and not jet.on_ground else Color.WHITE],
		["CLIMB", "%+.1f m/s" % vs, Color("8af07a") if vs > 0.5 else (Color("ffb020") if vs < -0.5 else Color.WHITE)],
		["SPEED", "%d km/h" % int(kmh), Color.WHITE],
		["HDG", "%03d°" % int(hdg), Color.WHITE],
		["MODE", ("HOVER" if jet.nozzle_target > 0.5 else "FLIGHT") + ("  AB" if jet.burner else "") + ("  GEAR" if jet.gear else ""), Color("9ad0ff")],
	]
	for i in lines.size():
		var y := 30.0 + i * 25.0
		draw_string(font, Vector2(x0, y), lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.65, 0.68, 0.72))
		draw_string(font, Vector2(x0 + 62, y), lines[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, lines[i][2])
	# climb bar: up to ±20 m/s
	var bx := box.end.x - 14
	var mid_y := box.position.y + box.size.y / 2
	draw_line(Vector2(bx, box.position.y + 10), Vector2(bx, box.end.y - 10), Color(0.4, 0.42, 0.45), 4.0)
	var vy := clampf(vs / 20.0, -1.0, 1.0) * (box.size.y / 2 - 12)
	draw_line(Vector2(bx, mid_y), Vector2(bx, mid_y - vy), Color("8af07a") if vs >= 0 else Color("ffb020"), 6.0)
	draw_line(Vector2(bx - 6, mid_y), Vector2(bx + 6, mid_y), Color.WHITE, 1.5)
