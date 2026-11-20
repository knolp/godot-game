class_name CityTextures
## Procedural facade, shopfront and decal textures, drawn into Images at load time.
## Each facade has a colour map and an emission map whose lit windows glow at night.

const K := 2  # pixel scale: textures are drawn on a 512 grid and stored at 1024

static func _fr(img: Image, x: float, y: float, w: float, h: float, colr: Color) -> void:
	var r := Rect2i(int(x * K), int(y * K), maxi(1, int(w * K)), maxi(1, int(h * K)))
	if colr.a >= 0.999:
		img.fill_rect(r, colr)
		return
	var src := Image.create(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
	src.fill(colr)
	img.blend_rect(src, Rect2i(Vector2i.ZERO, r.size), r.position)

static func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _rgba(r: float, g: float, b: float, a: float) -> Color:
	return Color(r / 255.0, g / 255.0, b / 255.0, a)

## style 0 = limestone, 1 = brick, 2 = glass curtain wall
static func facade(style: int, R: Rng, fr_state: Array) -> Dictionary:
	var S := 512
	var Cc := 64
	var a := Image.create(S * K, S * K, false, Image.FORMAT_RGBA8)
	var e := Image.create(S * K, S * K, false, Image.FORMAT_RGBA8)
	e.fill(Color.BLACK)
	a.fill(Color.html(["#efeae0", "#efe4dc", "#aebfcc"][style]))
	var FR := func() -> float:
		fr_state[0] = (fr_state[0] * 16807) % 2147483647
		return float(fr_state[0] - 1) / 2147483646.0
	if style == 1:
		for y in range(0, S, 4): _fr(a, 0, y, S, 1, _rgba(90, 50, 40, 0.17))
	if style == 0:
		for k in 1400: _fr(a, R.next() * S, R.next() * S, 3, 2, Color(0, 0, 0, R.next() * 0.05))
	var wins: Array
	match style:
		0: wins = [[9, 14, 18, 34], [37, 14, 18, 34]]
		1: wins = [[7, 16, 12, 34], [26, 16, 12, 34], [45, 16, 12, 34]]
		_: wins = [[2, 3, 29, 46], [33, 3, 29, 46]]
	var top_c := Color.html("#7391a9") if style == 2 else Color.html("#3d4d60")
	var bot_c := Color.html("#3d5368") if style == 2 else Color.html("#1c242e")
	for r in 8:
		for cidx in 8:
			var x := cidx * Cc
			var y := r * Cc
			if style == 2: _fr(a, x, y + 50, Cc, 14, Color.html("#5a6d7d"))
			var room_lit := R.next() < (0.5 if style == 2 else 0.36)
			var warm := R.next()
			for w in wins:
				var wx: float = x + w[0]
				var wy: float = y + w[1]
				var ww: float = w[2]
				var wh: float = w[3]
				for row in int(wh):
					_fr(a, wx, wy + row, ww, 1, top_c.lerp(bot_c, row / wh))
				var rr: float = FR.call()
				if rr < 0.28:
					_fr(a, wx, wy, ww, wh * (0.15 + FR.call() * 0.6), _rgba(224, 214, 192, 0.5 + FR.call() * 0.35))
				elif rr < 0.45:
					var cc := _rgba(140 + FR.call() * 60, 100 + FR.call() * 40, 80, 0.5)
					_fr(a, wx, wy, ww * 0.26, wh, cc)
					_fr(a, wx + ww * 0.74, wy, ww * 0.26, wh, cc)
				FR.call()
				if style != 2:
					_fr(a, wx + ww / 2 - 0.75, wy, 1.5, wh, _rgba(230, 226, 216, 0.6))
					_fr(a, wx, wy + wh * 0.36, ww, 1.5, _rgba(230, 226, 216, 0.6))
					_fr(a, wx, wy + wh, ww + 2, 3, Color(0, 0, 0, 0.2))
					_fr(a, wx - 1, wy - 3, ww + 2, 2, Color(1, 1, 1, 0.25))
				else:
					_fr(a, wx + ww / 2 - 0.5, wy, 1, wh, _rgba(200, 215, 225, 0.35))
				if room_lit and R.next() < 0.85:
					var lc := Color8(255, 212, 148) if warm < 0.6 else (Color8(255, 236, 200) if warm < 0.85 else Color8(205, 225, 255))
					var al := 0.55 + R.next() * 0.45
					_fr(e, wx, wy, ww, wh, Color(lc.r * al, lc.g * al, lc.b * al))
					if R.next() < 0.4:
						_fr(e, wx, wy, ww, wh * (0.3 + R.next() * 0.4), Color(lc.r * al * 0.5, lc.g * al * 0.5, lc.b * al * 0.5))
	return {"map": _tex(a), "emis": _tex(e)}

## A strip of eight shopfronts; the browser version lettered the signs, here they carry a block pattern.
static func shops(R: Rng) -> Dictionary:
	var a := Image.create(1024 * K, 128 * K, false, Image.FORMAT_RGBA8)
	var e := Image.create(1024 * K, 128 * K, false, Image.FORMAT_RGBA8)
	e.fill(Color.BLACK)
	var cols := ["#9b2f26", "#1f5a3c", "#23375f", "#1b1b1e", "#8a5a14", "#5a2a52"]
	for s in 8:
		var x := s * 128
		var colr := Color.html(R.pick(cols))
		R.next()  # the word the original drew
		var open := R.next() < 0.82
		_fr(a, x, 0, 128, 128, Color.html("#4a443f"))
		_fr(a, x + 4, 6, 120, 26, colr)
		var letters := 3 + s % 4
		for l in letters:
			_fr(a, x + 64 - letters * 7 + l * 14 + 2, 13, 9, 12, Color(1, 1, 1, 0.9))
		for row in 62:
			_fr(a, x + 8, 42 + row, 76, 1, Color.html("#5a6c80").lerp(Color.html("#2a3440"), row / 62.0))
		_fr(a, x + 4, 104, 84, 24, Color.html("#2f2b28"))
		_fr(a, x + 92, 44, 28, 84, Color.html("#2b2f36"))
		_fr(a, x + 96, 48, 20, 50, Color.html("#4c5c6c"))
		if open:
			var al := 0.6 + R.next() * 0.4
			_fr(e, x + 8, 42, 76, 62, Color(al, (200 + R.next() * 40) / 255.0 * al, (130 + R.next() * 60) / 255.0 * al))
			_fr(e, x + 96, 48, 20, 50, Color(0.35, 0.3, 0.23))
			_fr(e, x + 4, 6, 120, 26, colr * 0.5)
			for l in letters:
				_fr(e, x + 64 - letters * 7 + l * 14 + 2, 13, 9, 12, Color(0.9, 0.9, 0.9))
		else:
			_fr(a, x + 8, 42, 76, 62, Color.html("#6d7076"))
			for yy in range(44, 104, 5): _fr(a, x + 8, yy, 76, 1, Color(0, 0, 0, 0.25))
	return {"map": _tex(a), "emis": _tex(e)}

## Soft radial glow for the pools of light under street lamps.
static func pool() -> ImageTexture:
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x - 63.5, y - 63.5).length() / 64.0
			var a := 0.0
			if d < 0.5: a = lerpf(0.6, 0.2, d / 0.5)
			elif d < 1.0: a = lerpf(0.2, 0.0, (d - 0.5) / 0.5)
			img.set_pixel(x, y, Color(1.0 * a, 0.8 * a, 0.55 * a, 1))
	return _tex(img)
