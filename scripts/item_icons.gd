class_name ItemIcons
extends RefCounted
## A 16×16 pixel-art icon for every item, painted here in code (long things lie corner to corner,
## the way a block game shows its tools), outlined in near-black, shown scaled up with no blurring.

static var _cache := {}

static func icon(id: String) -> Texture2D:
	if _cache.has(id): return _cache[id]
	var im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var P := Painter.new(im)
	_paint(id, P)
	P.outline()
	var tex := ImageTexture.create_from_image(im)
	_cache[id] = tex
	return tex

class Painter:
	var im: Image
	func _init(i: Image) -> void: im = i
	func px(x: int, y: int, c: Color) -> void:
		if x >= 0 and y >= 0 and x < 16 and y < 16: im.set_pixel(x, y, c)
	func rect(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1): px(x, y, c)
	## A line, w pixels thick (1 or 2), Bresenham.
	func line(x0: int, y0: int, x1: int, y1: int, c: Color, w := 1) -> void:
		var dx := absi(x1 - x0)
		var dy := -absi(y1 - y0)
		var sx := 1 if x0 < x1 else -1
		var sy := 1 if y0 < y1 else -1
		var err := dx + dy
		while true:
			px(x0, y0, c)
			if w > 1:
				px(x0 + 1, y0, c)
			if x0 == x1 and y0 == y1: break
			var e2 := 2 * err
			if e2 >= dy:
				err += dy
				x0 += sx
			if e2 <= dx:
				err += dx
				y0 += sy
	func circle(cx: float, cy: float, r: float, c: Color, ring := false) -> void:
		for y in 16:
			for x in 16:
				var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
				if (d <= r and not ring) or (ring and absf(d - r) < 0.6): px(x, y, c)
	## The dark edge round everything (what makes it read as an icon).
	func outline() -> void:
		var src := im.duplicate() as Image
		for y in 16:
			for x in 16:
				if src.get_pixel(x, y).a > 0.5: continue
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q: Vector2i = Vector2i(x, y) + o
					if q.x >= 0 and q.y >= 0 and q.x < 16 and q.y < 16 and src.get_pixel(q.x, q.y).a > 0.5:
						im.set_pixel(x, y, Color(0.07, 0.06, 0.06))
						break

static func _paint(id: String, P: Painter) -> void:
	var dark := Color(0.12, 0.12, 0.13)
	var steel := Color(0.42, 0.44, 0.47)
	var hi := Color(0.75, 0.77, 0.8)
	var wood := Color(0.55, 0.33, 0.16)
	var wood_hi := Color(0.72, 0.48, 0.25)
	var brass := Color(0.85, 0.66, 0.25)
	var copper := Color(0.78, 0.42, 0.22)
	match id:
		"rod":
			P.line(2, 14, 13, 1, Color(0.3, 0.2, 0.12))
			P.line(3, 14, 13, 2, Color(0.45, 0.3, 0.18))
			P.rect(4, 10, 6, 11, steel)
			P.px(5, 10, hi)
			for y in range(2, 9): P.px(14, y, Color(0.9, 0.9, 0.9, 0.85))
			P.rect(13, 9, 14, 9, Color(0.9, 0.1, 0.1))
			P.rect(13, 10, 14, 10, Color(0.95, 0.95, 0.95))
		"rifle":
			P.line(1, 14, 5, 10, wood, 2)
			P.line(1, 13, 4, 10, wood_hi)
			P.rect(0, 13, 2, 15, wood)
			P.line(5, 10, 14, 1, dark)
			P.line(6, 10, 14, 2, steel)
			P.line(6, 7, 10, 3, Color(0.05, 0.05, 0.06), 2)
			P.px(10, 3, Color(0.4, 0.6, 0.8))
			P.line(6, 11, 9, 8, wood_hi)
		"carbine":
			P.line(1, 14, 4, 11, Color(0.55, 0.48, 0.36), 2)
			P.line(4, 11, 14, 1, dark, 2)
			P.line(5, 11, 14, 2, Color(0.25, 0.26, 0.28))
			P.rect(6, 11, 7, 14, Color(0.18, 0.18, 0.2))
			P.px(8, 13, Color(0.18, 0.18, 0.2))
			P.rect(7, 6, 8, 7, dark)
			P.px(8, 6, Color(1.0, 0.15, 0.1))
		"pistol":
			P.rect(3, 5, 14, 7, Color(0.3, 0.31, 0.33))
			P.line(3, 5, 14, 5, hi)
			P.rect(4, 8, 7, 9, dark)
			P.rect(4, 10, 6, 13, dark)
			P.rect(3, 12, 6, 14, dark)
			P.px(8, 9, dark)
			P.px(9, 9, dark)
			P.px(14, 4, hi)
		"ammo", "ammo308":
			var long := 9 if id == "ammo" else 8
			for k in 3:
				var x := 3 + k * 4
				P.rect(x, 14 - long, x + 2, 14, brass)
				P.px(x, 14 - long + 1, Color(1.0, 0.85, 0.45))
				P.rect(x, 13 - long - 2, x + 2, 13 - long, copper if id == "ammo" else Color(0.55, 0.5, 0.45))
				P.px(x + 1, 13 - long - 3, copper if id == "ammo" else Color(0.55, 0.5, 0.45))
				P.rect(x, 14, x + 2, 14, Color(0.6, 0.45, 0.15))
		"ammo9":
			P.rect(1, 9, 14, 14, Color(0.55, 0.12, 0.08))
			P.rect(1, 9, 14, 9, Color(0.75, 0.2, 0.12))
			for k in 3:
				var x := 3 + k * 4
				P.rect(x, 5, x + 2, 9, brass)
				P.rect(x, 3, x + 2, 4, copper)
			P.rect(3, 11, 12, 12, Color(0.95, 0.9, 0.7))
		"bat":
			P.line(2, 14, 5, 11, Color(0.12, 0.1, 0.08), 2)
			P.line(5, 11, 13, 3, Color(0.78, 0.6, 0.38), 2)
			P.line(8, 9, 14, 2, Color(0.78, 0.6, 0.38), 2)
			P.line(9, 7, 13, 3, Color(0.92, 0.78, 0.55))
			P.rect(1, 14, 2, 15, Color(0.2, 0.15, 0.1))
		"klubba":
			P.line(13, 1, 5, 12, Color(0.12, 0.12, 0.15), 2)
			P.rect(12, 1, 14, 2, Color(0.92, 0.92, 0.92))
			P.line(5, 12, 1, 14, Color(0.12, 0.12, 0.15), 2)
			P.rect(0, 13, 4, 15, Color(0.12, 0.12, 0.15))
			P.rect(1, 14, 3, 14, Color(0.92, 0.92, 0.92))
			P.line(7, 9, 11, 4, Color(0.3, 0.3, 0.38))
		"kofot":
			P.line(3, 13, 12, 3, Color(0.7, 0.1, 0.08), 2)
			P.line(4, 13, 12, 4, Color(0.85, 0.2, 0.15))
			P.rect(12, 2, 13, 3, Color(0.7, 0.1, 0.08))
			P.rect(13, 3, 14, 5, Color(0.7, 0.1, 0.08))
			P.px(14, 6, Color(0.7, 0.1, 0.08))
			P.rect(1, 13, 4, 14, Color(0.7, 0.1, 0.08))
			P.px(1, 15, Color(0.5, 0.08, 0.06))
		"rangefinder":
			P.rect(2, 4, 13, 11, Color(0.2, 0.28, 0.2))
			P.rect(2, 4, 13, 4, Color(0.3, 0.4, 0.3))
			P.circle(5.5, 8.0, 2.2, dark)
			P.circle(10.5, 8.0, 2.2, dark)
			P.px(5, 7, Color(0.45, 0.6, 0.85))
			P.px(10, 7, Color(0.45, 0.6, 0.85))
			P.rect(7, 2, 8, 3, Color(0.9, 0.2, 0.1))
		"receiver":
			P.rect(5, 8, 10, 15, Color(0.32, 0.33, 0.3))
			P.rect(6, 9, 9, 11, Color(0.4, 0.8, 0.45))
			P.rect(6, 13, 6, 13, Color(0.9, 0.2, 0.1))
			P.line(7, 8, 7, 2, steel)
			P.line(2, 2, 13, 2, steel)
			P.line(3, 4, 12, 4, steel)
			P.line(4, 6, 11, 6, steel)
		"windmeter":
			P.rect(5, 8, 10, 15, Color(0.85, 0.65, 0.1))
			P.rect(6, 10, 9, 12, Color(0.6, 0.75, 0.6))
			P.line(7, 8, 7, 5, dark)
			P.line(3, 5, 12, 5, dark)
			P.circle(3.0, 4.0, 1.6, Color(0.92, 0.92, 0.95))
			P.circle(12.5, 4.0, 1.6, Color(0.92, 0.92, 0.95))
			P.circle(7.5, 3.0, 1.4, Color(0.92, 0.92, 0.95))
		"licence":
			P.rect(1, 3, 14, 12, Color(0.94, 0.9, 0.78))
			P.rect(1, 3, 14, 4, Color(0.2, 0.45, 0.25))
			P.rect(2, 6, 5, 10, Color(0.55, 0.6, 0.7))
			P.rect(7, 6, 13, 6, Color(0.4, 0.4, 0.4))
			P.rect(7, 8, 12, 8, Color(0.4, 0.4, 0.4))
			P.rect(7, 10, 11, 10, Color(0.4, 0.4, 0.4))
			P.circle(12.0, 10.5, 1.5, Color(0.75, 0.15, 0.15))
		"boot":
			P.rect(4, 2, 9, 11, Color(0.15, 0.17, 0.15))
			P.rect(4, 11, 14, 14, Color(0.15, 0.17, 0.15))
			P.rect(4, 14, 14, 14, Color(0.35, 0.3, 0.2))
			P.line(5, 3, 5, 10, Color(0.3, 0.33, 0.3))
			P.px(12, 9, Color(0.3, 0.5, 0.25))
		"bicycle":
			P.circle(4.0, 10.5, 3.2, Color(0.25, 0.22, 0.2), true)
			P.circle(12.0, 10.5, 3.2, Color(0.25, 0.22, 0.2), true)
			P.line(4, 10, 8, 6, Color(0.6, 0.3, 0.15))
			P.line(8, 6, 12, 10, Color(0.6, 0.3, 0.15))
			P.line(4, 10, 9, 10, Color(0.6, 0.3, 0.15))
			P.line(9, 10, 8, 6, Color(0.6, 0.3, 0.15))
			P.line(11, 4, 12, 10, Color(0.6, 0.3, 0.15))
			P.rect(10, 4, 12, 4, dark)
			P.rect(7, 5, 9, 5, dark)
		"demon_heart":
			var blk := Color(0.25, 0.03, 0.04)
			P.circle(5.5, 6.0, 3.6, blk)
			P.circle(10.5, 6.0, 3.6, blk)
			for y in range(6, 15):
				var hw := int((14 - y) * 0.95)
				P.rect(8 - hw, y, 7 + hw, y, blk)
			P.line(5, 5, 8, 9, Color(1.0, 0.4, 0.05))
			P.line(8, 9, 11, 6, Color(1.0, 0.4, 0.05))
			P.line(8, 9, 8, 12, Color(0.95, 0.25, 0.02))
			P.px(4, 4, Color(0.6, 0.15, 0.15))
			P.px(8, 2, Color(0.3, 0.05, 0.05))
			P.px(8, 3, Color(0.3, 0.05, 0.05))
		"crown":
			P.circle(8.0, 8.0, 6.0, Color(0.62, 0.64, 0.66))
			P.circle(8.0, 8.0, 4.6, Color(0.72, 0.74, 0.76))
			P.circle(8.0, 8.0, 4.6, Color(0.5, 0.52, 0.54), true)
			P.rect(7, 5, 8, 10, Color(0.55, 0.56, 0.58))
			P.rect(5, 7, 10, 8, Color(0.55, 0.56, 0.58))
			P.px(5, 4, Color(0.95, 0.95, 0.95))
		_:
			if id.begins_with("meat_"):
				var red: Color = {"meat_moose": Color(0.62, 0.12, 0.1), "meat_roe": Color(0.7, 0.18, 0.16), "meat_boar": Color(0.5, 0.1, 0.1), "meat_hare": Color(0.75, 0.35, 0.3)}.get(id, Color(0.6, 0.15, 0.12))
				P.circle(8.0, 8.5, 6.2, Color(0.95, 0.9, 0.82))
				P.circle(8.0, 8.5, 5.0, red)
				P.circle(7.0, 7.5, 1.4, red.lightened(0.25))
				P.line(5, 10, 9, 6, Color(0.95, 0.88, 0.8))
			else:
				P.rect(3, 3, 12, 12, Color(0.5, 0.5, 0.52))
				P.rect(3, 3, 12, 3, Color(0.65, 0.65, 0.67))
