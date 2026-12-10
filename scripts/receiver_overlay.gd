class_name ReceiverOverlay
extends Control
## The receiver's face, bottom right while you hold it: the channel on its little green LCD, the
## S-meter's needle (with the peak hanging on a moment), the attenuator, the aerial's heading; and
## along the top, while the aerial's raised, a compass tape with your bearings marked on it.

var rcv: Receiver
var font: Font

func _ready() -> void:
	font = ThemeDB.fallback_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(_dt: float) -> void:
	visible = rcv != null and rcv.on
	if visible: queue_redraw()

func _draw() -> void:
	if rcv == null: return
	var c: Dictionary = Foxhunt.CH[rcv.ch]
	var W := 300.0
	var H := 178.0
	var o := Vector2(size.x - W - 18.0, size.y - H - 64.0)
	draw_rect(Rect2(o, Vector2(W, H)), Color(0.07, 0.07, 0.08, 0.86))
	draw_rect(Rect2(o, Vector2(W, H)), Color(1, 1, 1, 0.12), false, 1.0)
	# the LCD
	var lcd := Rect2(o + Vector2(12, 10), Vector2(W - 24, 40))
	draw_rect(lcd, Color(0.52, 0.66, 0.42))
	var ink := Color(0.08, 0.12, 0.06)
	draw_string(font, lcd.position + Vector2(8, 27), c.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ink)
	var aerial := "LOOP" if c.f < 30.0 else ("HELIX" if c.f > 1000.0 else "YAGI")
	draw_string(font, lcd.position + Vector2(lcd.size.x - 8 - font.get_string_size(aerial, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 14), aerial, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
	draw_string(font, lcd.position + Vector2(lcd.size.x - 8 - font.get_string_size("ATT -%d" % rcv.att, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 32), "ATT -%d" % rcv.att, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, ink)
	draw_string(font, o + Vector2(12, 66), c.what, HORIZONTAL_ALIGNMENT_LEFT, W - 24, 12, Color(0.8, 0.8, 0.75))
	# the S-meter: an arc S1 .. S9 .. +40
	var mc := o + Vector2(W * 0.5, H - 18.0)
	var mr := 82.0
	var a0 := PI * 1.15
	var a1 := PI * 1.85
	draw_arc(mc, mr, a0, a1, 40, Color(0.9, 0.9, 0.85, 0.6), 2.0, true)
	var s9 := a0 + (a1 - a0) * (9.0 / 15.67)
	draw_arc(mc, mr, s9, a1, 20, Color(1.0, 0.35, 0.25, 0.9), 3.0, true)
	for k in range(1, 10, 2):
		var a := a0 + (a1 - a0) * (k / 15.67)
		var dir := Vector2(cos(a), sin(a))
		draw_line(mc + dir * (mr - 6), mc + dir * mr, Color(0.9, 0.9, 0.85, 0.8), 1.5)
		draw_string(font, mc + dir * (mr - 18) - Vector2(4, -4), str(k), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.9, 0.9, 0.85, 0.85))
	for k in [20, 40]:
		var a: float = a0 + (a1 - a0) * ((9.0 + k / 6.0) / 15.67)
		var dir := Vector2(cos(a), sin(a))
		draw_line(mc + dir * (mr - 6), mc + dir * mr, Color(1.0, 0.4, 0.3), 1.5)
		draw_string(font, mc + dir * (mr - 22) - Vector2(8, -4), "+%d" % k, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.5, 0.4))
	var su := clampf(RadioProp.s_units(rcv.level), 0.0, 15.67)
	var na := a0 + (a1 - a0) * (su / 15.67)
	draw_line(mc, mc + Vector2(cos(na), sin(na)) * (mr - 4), Color(1, 1, 1), 2.0, true)
	var pk := clampf(RadioProp.s_units(rcv.peak), 0.0, 15.67)
	var pa := a0 + (a1 - a0) * (pk / 15.67)
	draw_line(mc + Vector2(cos(pa), sin(pa)) * (mr - 14), mc + Vector2(cos(pa), sin(pa)) * (mr + 4), Color(1.0, 0.8, 0.3), 3.0)
	draw_circle(mc, 4, Color(0.8, 0.8, 0.8))
	draw_string(font, o + Vector2(12, H - 10), "S%s" % Receiver._s_text(rcv.peak), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.85, 0.4))
	var hd := "%03d°" % (int(round(rcv.heading)) % 360)
	draw_string(font, o + Vector2(W - 12 - font.get_string_size(hd, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, H - 10), hd, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.9, 0.9, 0.85))
	if rcv.sky:
		draw_string(font, o + Vector2(W - 92, 84), "SKY WAVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.6, 0.8, 1.0))
	if rcv.snr > 38.0:
		draw_string(font, o + Vector2(12, 84), "OVERLOAD: ↓ attenuate", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.5, 0.4))
	# the compass tape, while the aerial's up
	if rcv.raise > 0.3:
		var k := rcv.raise
		var tw := 560.0
		var tc := Vector2(size.x * 0.5, 34.0)
		draw_rect(Rect2(tc - Vector2(tw * 0.5, 14), Vector2(tw, 30)), Color(0, 0, 0, 0.45 * k))
		var span := 120.0
		for deg in range(int(rcv.heading - span * 0.5) - 1, int(rcv.heading + span * 0.5) + 2):
			var dx := wrapf(deg - rcv.heading, -180.0, 180.0) / span * tw
			if absf(dx) > tw * 0.5: continue
			var dd := posmod(deg, 360)
			var x := tc.x + dx
			if dd % 10 == 0:
				draw_line(Vector2(x, tc.y + 8), Vector2(x, tc.y + 16 if dd % 30 else tc.y + 2), Color(1, 1, 1, 0.7 * k), 1.0)
				if dd % 30 == 0:
					var lab: String = {0: "N", 90: "E", 180: "S", 270: "W"}.get(dd, str(dd))
					draw_string(font, Vector2(x - 8, tc.y + 1), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.9 * k))
		# the bearings you've taken on this channel, from wherever you took them
		for b in rcv.bearings:
			if b.ch != rcv.ch: continue
			var bd := fposmod(rad_to_deg(atan2(b.d.x, -b.d.y)), 360.0)
			var dx := wrapf(bd - rcv.heading, -180.0, 180.0) / span * tw
			if absf(dx) > tw * 0.5: continue
			draw_rect(Rect2(Vector2(tc.x + dx - 2, tc.y - 13), Vector2(4, 8)), (Foxhunt.CH[b.ch].col as Color) * Color(1, 1, 1, k))
		draw_line(Vector2(tc.x, tc.y - 16), Vector2(tc.x, tc.y + 18), Color(1.0, 0.85, 0.3, k), 2.0)
