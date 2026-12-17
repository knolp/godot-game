class_name MapArt
## The paper map of the whole world: every region's own colours (fields, forest, snow, rock, roads,
## lakes), hill shading from the north-west, shallow water paling towards the shore and a dark ink
## line along every coast. 4 m per pixel; cached by main.

static func draw(k := 4.0) -> Image:
	var t0 := Time.get_ticks_msec()
	var w := int((City.WORLD_X1 - City.WORLD_X0) / k)
	var h := int((City.WORLD_Z1 - City.WORLD_Z0) / k)
	var hs := PackedFloat32Array()
	hs.resize(w * h)
	var cs := PackedColorArray()
	cs.resize(w * h)
	var kind := PackedByteArray()      # 0 sea, 1 land (shaded), 2 flat (city, roads, lakes)
	kind.resize(w * h)
	var north: NorthLand = City.north
	for j in h:
		var z := City.WORLD_Z0 + (j + 0.5) * k
		for i in w:
			var x := City.WORLD_X0 + (i + 0.5) * k
			var o := j * w + i
			var gh := -20.0
			var c: Variant = null
			var kd := 1
			if x >= City.XMIN and x <= City.XMAX and z >= City.ZMIN and z <= City.ZMAX:
				c = Color("3a3d44")
				if not (City.ave_band(x) or City.st_band(z)) and x > City.X0 and x < City.X1 and z > City.Z0 and z < City.Z1:
					var bi := int((x - City.X0) / City.PX)
					var bj := int((z - City.Z0) / City.PZ)
					c = Color("4f8a3c") if City.is_park(bi, bj) else Color("8b8f99")
				gh = 0.2; kd = 2
			elif north and north.contains(x, z):
				gh = north.terrain(x, z)
				var m := north.mask_at(x, z)
				var tc: Variant = north.town.map_color(x, z) if north.town else null
				if tc != null:
					c = tc
					if m & NorthLand.M_ROAD or north.town.on_river(x, z): kd = 2
				elif north.lake_q(x, z) < 1.12 and gh < NorthLand.ICE_Y + 0.3:
					c = Color("cfe0ea"); kd = 2
				elif gh < -0.5: c = null
				elif m & NorthLand.M_ROAD:
					c = Color("6c7076"); kd = 2
				elif m & NorthLand.M_PAD: c = Color("c4c8cc")
				else: c = World.map_color(x, z, gh)
			elif City.aland and City.aland.contains(x,z):
				gh = City.aland.terrain(x,z)
				c = City.aland.map_color(x,z)
				if City.aland.mask_at(x,z) & NorwayLand.M_ROAD: kd = 2
			elif City.finland and City.finland.contains(x,z):
				gh = City.finland.terrain(x,z)
				c = City.finland.map_color(x,z)
				if City.finland.mask_at(x,z) & NorwayLand.M_ROAD: kd = 2
			elif City.norway and City.norway.contains(x, z):
				gh = City.norway.terrain(x, z)
				c = City.norway.map_color(x, z)
				if c != null and (City.norway.mask_at(x, z) & NorwayLand.M_ROAD or not City.norway.lake_at(x, z).is_empty()): kd = 2
			elif City.south and City.south.contains(x, z):
				gh = City.south.terrain(x, z)
				c = City.south.map_color(x, z)
				if c != null and (City.south.mask_at(x, z) & NorwayLand.M_ROAD or not City.south.lake_at(x, z).is_empty()): kd = 2
			elif City.denmark and City.denmark.contains(x, z):
				gh = City.denmark.terrain(x, z)
				c = City.denmark.map_color(x, z)
				if c != null and (City.denmark.mask_at(x, z) & NorwayLand.M_ROAD or City.denmark.plan_at(x, z) == 1 or not City.denmark.lake_at(x, z).is_empty()): kd = 2
			elif City.iceland and City.iceland.contains(x, z):
				gh = City.iceland.terrain(x, z)
				c = City.iceland.map_color(x, z)
				if c != null and (City.iceland.mask_at(x, z) & NorwayLand.M_ROAD or City.iceland.plan_at(x, z) == 1 or not City.iceland.lake_at(x, z).is_empty() or not is_nan(City.iceland.river_at(x, z))): kd = 2
			elif City.arch and City.arch.contains(x, z):
				gh = City.arch.terrain(x, z)
				c = City.arch.map_color(x, z)
			if c == null:
				c = Color("1a3d5c")
				kd = 0
			cs[o] = c
			hs[o] = maxf(gh, 0.0)
			kind[o] = kd
	var t1 := Time.get_ticks_msec()
	# sea depth by distance from the nearest shore (chamfer distance in pixels, capped)
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	for o in w * h: dist[o] = 0.0 if kind[o] != 0 else 99.0
	for j in range(1, h):
		for i in range(1, w - 1):
			var o := j * w + i
			if dist[o] == 0.0: continue
			dist[o] = minf(dist[o], minf(minf(dist[o - 1] + 1.0, dist[o - w] + 1.0), minf(dist[o - w - 1], dist[o - w + 1]) + 1.414))
	for j in range(h - 2, -1, -1):
		for i in range(w - 2, 0, -1):
			var o := j * w + i
			if dist[o] == 0.0: continue
			dist[o] = minf(dist[o], minf(minf(dist[o + 1] + 1.0, dist[o + w] + 1.0), minf(dist[o + w + 1], dist[o + w - 1]) + 1.414))
	for o in w * h:
		if kind[o] == 0:
			var t := smoothstep(0.0, 45.0, dist[o])
			cs[o] = Color("4f8eaa").lerp(Color("2a6084"), smoothstep(0.0, 0.2, t)).lerp(Color("16324a"), smoothstep(0.12, 1.0, t))
	# hill shading (light from the north-west) and the coast line
	var data := PackedByteArray()
	data.resize(w * h * 3)
	for j in h:
		for i in w:
			var o := j * w + i
			var c: Color = cs[o]
			var kd := kind[o]
			if kd != 0 and i > 0 and j > 0 and i < w - 1 and j < h - 1:
				if kd == 1 and i > 1 and j > 1 and i < w - 2 and j < h - 2:
					var dx := (hs[o + 2] - hs[o - 2]) / (4.0 * k)
					var dz := (hs[o + 2 * w] - hs[o - 2 * w]) / (4.0 * k)
					var sh := clampf(1.0 - (dx + dz) * 1.1, 0.62, 1.25)
					c = Color(c.r * sh, c.g * sh, c.b * sh)
				if kind[o - 1] == 0 or kind[o + 1] == 0 or kind[o - w] == 0 or kind[o + w] == 0:
					c = c.lerp(Color("2a3a40"), 0.55)
			elif kd == 0 and i > 0 and j > 0 and i < w - 1 and j < h - 1:
				if kind[o - 1] != 0 or kind[o + 1] != 0 or kind[o - w] != 0 or kind[o + w] != 0:
					c = c.lerp(Color("cfe4ec"), 0.35)
			data[o * 3] = clampi(int(c.r * 255.0), 0, 255)
			data[o * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
			data[o * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data)
	if north:
		for i in range(int((NorthLand.AIR.x - 350 - City.WORLD_X0) / k), int((NorthLand.AIR.x + 350 - City.WORLD_X0) / k)):
			for j in range(int((NorthLand.RUNWAY_Z - 15 - City.WORLD_Z0) / k), int((NorthLand.RUNWAY_Z + 15 - City.WORLD_Z0) / k) + 1):
				img.set_pixel(i, j, Color("2c2f33"))
	if City.rail: City.rail.draw_on_map(img, k)
	print("  world map: colours %d ms, shading %d ms" % [t1 - t0, Time.get_ticks_msec() - t1])
	return img
