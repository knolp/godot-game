extends Node3D
## Midtown on Foot — entry point. Builds the city, the cars, light and sky, then runs the
## on-foot and driving loops and feeds the HUD.

const SKY_SHADER := preload("res://shaders/sky.gdshader")
const SIG_ON := [0xff3020, 0xffc020, 0x30ff70]
const SIG_OFF := [0x2a0d0a, 0x2a220a, 0x0a2a14]
const SIG_CYCLE := 58.0

var col := CityCollision.new()
var city: CityBuilder
var fleet: CarFleet
const Finland = preload("res://scripts/finland.gd")
const Aland = preload("res://scripts/aland.gd")
var player: Player
var tod: TimeOfDay
var hud: Hud
var cam: Camera3D
var env: Environment
var grass: GrassField
var people: People
var post: CanvasLayer        # the camera look (shaders/post.gdshader), off with the effects setting

var playing := false
var driving: Vehicle = null
var chase := false
var interior: CarInterior
var north: NorthLand
var norway: NorwayLand
var south: SouthLand
var denmark: DenmarkLand
var iceland: IcelandLand
var streamer: MeshStreamer
var nordic: NordicTraffic           # cars on the roads out of town (nordic_traffic.gd)
var interiors: Interiors            # the rooms behind the doors, and Svartholet (interiors.gd)
var _door := -1
var cave_at := Vector3.INF
var _fog_was := -1
var pickups: Pickups
var _note := ""
var _note_t := 0.0
var _shadow_d := 260.0
var _shadow_4 := true
var _in_norway := false
var sleds: Array = []
var wheels2: Array = []              # TwoWheelers: the Copenhagen city bikes and the box mopeds
var rail: Railway
var train: Train
var dk_train: Train                   # the IC3 between København H and Aarhus H
var jet: Jet
var gripen: Gripen                   # JAS 39 at Småland Airport's west end
var xf41: XF41                       # the XF-41 Nightjar, at Hrafnsnes on Iceland's north coast
var hrafn: Hrafnsnes                 # its station (hrafnsnes.gd)
var alien: AlienCraft
var landmarks: Landmarks
var heli: Helicopter
var lhg: Helicopter                  # the Icelandic coast guard's, at Reykjavík harbour
var is_rides: IcelandRides          # Iceland's other vehicles: boats, horses, the Norröna... (is_rides.gd)
var plane: Cessna
var jumbo: Jumbo
var air_traffic: AirportTraffic
var aircraft = null          # the Helicopter or Cessna you are in (same interface), or null
var flying := false
var sky: Skydiver                   # you in the air (skydiver.gd): freefall, canopy, the tumble out of a car
var skydiving := false
var avatar: Avatar                  # you, seen from outside (V on foot)
var third := false                  # third-person on foot
var web: WebSlinger                 # Q on foot: web-swinging
var demon: Demon                    # the Demon Heart's form (demon.gd)
var _q_prev := false
var _dev_q := -1                    # (tests: hold Q down without a keyboard)
var _orbit := 3.8                   # how far back the third-person camera sits (the wheel sets it)
var fx: Node3D                      # explosions (kaboom.gd)
var _runaways: Array = []           # cars you bailed out of, rolling on without you
var menu: PauseMenu
var arch: Archipelago
var speedboat: Boat
var ferry: Boat
var camp := preload("res://scripts/strandcamp.gd").new()
var walk := preload("res://scripts/vehicle_walk.gd").new(self)
var on_ferry := false
var ferry_seat := -1
var ferry_local := Vector2.ZERO
var _ferry_yaw := 0.0
var _sign_t := 0.0
var waypoint: Variant = null
var settings := {}
var snow: CPUParticles3D
var drive_look := 0.0
var zoom_k := 1.0
var clock := 3.0
var _space_prev := false
var _frame := 0
var _dev_auto := false

var _loaded := false               # (the world's built: until then _process and input wait)
var _loading: LoadingScreen
var tiler: MeshTiler

## Small things under n (smaller than size m across) stop casting shadows.
func _thin_shadows(n: Node, size: float) -> void:
	var stack: Array = [n]
	var k := 0
	while not stack.is_empty():
		var q: Node = stack.pop_back()
		stack.append_array(q.get_children())
		if q is GeometryInstance3D and not (q is Label3D):
			var g := q as GeometryInstance3D
			if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and g.get_aabb().size.length() < size:
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				k += 1
		elif q is Label3D:
			(q as Label3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## A frame of the loading screen between the steps of building the world.
func _load_step(text: String, frac: float) -> void:
	if _loading == null: return
	_loading.step(text, frac)
	await get_tree().process_frame
	await get_tree().process_frame
	var la := OS.get_cmdline_user_args().find("--loadshot")
	if la >= 0 and frac > 0.5 and not has_meta("loadshot"):
		# (dev: a picture of the loading screen)
		set_meta("loadshot", true)
		var im := get_viewport().get_texture().get_image()
		if im: im.save_png(OS.get_cmdline_user_args()[la + 1])

func _ready() -> void:
	_register_input()
	_loading = LoadingScreen.new()
	add_child(_loading)
	get_viewport().disable_3d = true      # (nothing to see behind the loading screen yet)
	await _load_step("Laying out Midtown's streets", 0.01)
	var t0 := Time.get_ticks_msec()
	city = CityBuilder.new(self, col)
	city.build()
	# the mainland regions first exist as shapes, so the railway can be planned across all of them
	World.init()
	north = NorthLand.new(self, col)
	norway = NorwayLand.new(self, col, null)
	south = SouthLand.new(self, col, null, "South")
	rail = Railway.new()
	rail.plan(func(x: float, z: float) -> float:
		if x >= City.XMIN and x <= City.XMAX and z >= City.ZMIN and z <= City.ZMAX: return City.CURB
		if norway.contains(x, z): return norway._natural(x, z)
		if south.contains(x, z): return south._natural(x, z)
		return World.height(x, z))
	City.rail = rail
	north.water_mat = city.water_mat
	await _load_step("Raising the north: Pohjola, its fells and lakes", 0.06)
	north.build()
	City.north = north
	city.parked.append_array(north.parked)
	await _load_step("Scattering the archipelago", 0.22)
	arch = Archipelago.new(self, col)
	arch.build()
	City.arch = arch
	north.plant_summer(arch)
	city.parked.append_array(arch.parked)
	norway.A = arch
	norway.water_mat = city.water_mat
	await _load_step("Carving Norway's fjords", 0.29)
	norway.build()
	City.norway = norway
	city.parked.append_array(norway.parked)
	north.pumps.append_array(norway.pumps)
	south.A = arch
	south.water_mat = city.water_mat
	await _load_step("Planting Småland's forests and Skåne's fields", 0.55)
	south.build()
	City.south = south
	city.parked.append_array(south.parked)
	north.pumps.append_array(south.pumps)
	denmark = DenmarkLand.new(self, col, arch, "Danmark")
	denmark.water_mat = city.water_mat
	denmark.city_mats = [city.facade_mats[2], city.shop_mat]
	rail.add_dk(denmark.D.get("rail", {}))
	await _load_step("Building Denmark: Copenhagen, the islands, the bridges", 0.66)
	denmark.build()
	City.denmark = denmark
	city.parked.append_array(denmark.parked)
	print("  denmark: %d round bales in the fields" % Bales.scatter(denmark.root, denmark, col))
	if OS.get_cmdline_user_args().has("--balespots"): print("  bale spots: ", Bales.spots.slice(0, 40))
	iceland = IcelandLand.new(self, col, arch, "Island")
	iceland.water_mat = city.water_mat
	iceland.city_mats = [city.facade_mats[2], city.shop_mat]
	await _load_step("Raising Iceland: lava, ice and Reykjavík's tin roofs", 0.74)
	iceland.build()
	City.iceland = iceland
	await _load_step("Planting the birches of Mariehamn", 0.78)
	City.aland = Aland.new(self,col,arch,"Aland")
	City.aland.build()
	city.parked.append_array(City.aland.parked)
	await _load_step("Connecting Norrland to Finland across the Torne river", 0.79)
	City.finland = Finland.new(self,col,arch,"Finland")
	City.finland.build()
	city.parked.append_array(City.finland.parked)
	city.parked.append_array(iceland.parked)
	await _load_step("Laying the railway, parking the cars", 0.8)
	rail.build(self, col)
	nordic = NordicTraffic.new()
	add_child(nordic)
	for rr in [north.roads, norway.roads, south.roads, denmark.roads]: nordic.add_roads(rr)
	nordic.add_roads(iceland.roads, "iceland")
	nordic.build()
	landmarks = Landmarks.new()
	landmarks.build(self, col)
	_place_cave()
	interiors = Interiors.new()
	add_child(interiors)
	interiors.setup(col)
	_place_pickups()
	fleet = CarFleet.new(self, col, city.parked, city.R)
	if denmark.network and denmark.network.towns.has("København"):
		var origin: Vector2 = denmark.network.xy(denmark.network.towns["København"])
		var best_ev: Vehicle
		var best_distance := INF
		for c: Vehicle in fleet.cars:
			if c.model or c.taxi: continue
			if Vector2(c.x,c.z).distance_to(Vector2(-2300,2569.5)) < 12.0: continue
			var distance := Vector2(c.x,c.z).distance_to(origin)
			if distance < best_distance:
				best_ev = c
				best_distance = distance
		if best_ev: fleet.make_electric(best_ev,self)
	if Racetrack.ready:
		var rs := Racetrack.C + Racetrack.SPAWN_LOCAL
		fleet.make_rally(self, rs.x, rs.y, PI / 2)
	# Existing parking bays with a clear trailer footprint and kerb-side entrance.
	for spot in [[Vector2(-2300,2569.5),Color("247574")],[Vector2(-6821.375,4280.38),Color("ad473a")]]:
		var car := fleet.nearest(spot[0].x,spot[0].y)
		if car: preload("res://scripts/caravan.gd").new().setup(self,car,spot[1])
	add_child(camp)
	camp.setup(col)
	player = Player.new(col)
	_setup_view()
	tod = TimeOfDay.new(env, $Sun, env.sky.sky_material, city, fleet)
	hud = Hud.new()
	add_child(hud)
	hud.map.fleet = fleet
	hud.start_pressed.connect(_start)
	hud.time_pressed.connect(_next_time)
	interior = CarInterior.new()
	add_child(interior)
	var continental := preload("res://scripts/scandinavian_roads.gd").new()
	continental.setup(south,denmark)
	interior.ev_display.navigation.register_network("Scandinavia",continental)
	interior.ev_display.navigation.register_network("Åland",City.aland.network)
	interior.ev_display.navigation.register_network("Bothnia",City.finland.network)
	interior.toast.connect(hud.show_toast)
	interior.exit_requested.connect(_exit_car)
	heli = Helicopter.new()
	add_child(heli)
	heli.setup(col, north.heli_spawn)
	heli.toast.connect(hud.show_toast)
	heli.exit_requested.connect(_exit_air)
	plane = Cessna.new()
	add_child(plane)
	plane.setup(col, north.cessna_spot)
	plane.toast.connect(hud.show_toast)
	plane.exit_requested.connect(_exit_air)
	jumbo = Jumbo.new()
	add_child(jumbo)
	jumbo.setup(col, Airport.spawn())
	jumbo.toast.connect(hud.show_toast)
	jumbo.exit_requested.connect(_exit_air)
	air_traffic = AirportTraffic.new()
	add_child(air_traffic)
	air_traffic.setup()
	jet = Jet.new()
	add_child(jet)
	jet.setup(col, north.jet_spawn)
	jet.toast.connect(hud.show_toast)
	gripen = Gripen.new()
	add_child(gripen)
	var gf := -Airport.N
	gripen.setup(col, Transform3D(Basis(Vector3.UP, atan2(gf.x, gf.y)), Airport.w3(-540.0, 160.0, Airport.y0 + 0.08)))
	gripen.toast.connect(hud.show_toast)
	gripen.contacts = _radar_contacts
	alien = AlienCraft.new()
	add_child(alien)
	alien.setup(col, north.alien_spawn)
	alien.toast.connect(hud.show_toast)
	alien.delivered.connect(_on_delivered)
	rocket = Rocket.new()
	add_child(rocket)
	rocket.setup(col, north.rocket_spawn)
	rocket.toast.connect(hud.show_toast)
	# the herds the alien craft comes for; the backpack; the fishing rod
	herds = Herds.new()
	add_child(herds)
	herds.setup(col)
	inv.load_saved()
	hotbar = Hotbar.new()
	hud.add_child(hotbar)
	hotbar.setup(inv)
	inv_ui = InventoryUI.new()
	hud.add_child(inv_ui)
	inv_ui.setup(inv)
	inv.changed.connect(_inv_changed)
	fishing = Fishing.new()
	add_child(fishing)
	fishing.cam = cam
	fishing.water_fn = Callable(self, "_water_at")
	fishing.toast.connect(hud.show_toast)
	fishing.caught.connect(_on_caught)
	if south.rod_spot != Vector3.INF:
		rod_prop = Fishing.prop()
		add_child(rod_prop)
		rod_prop.position = south.rod_spot
		rod_prop.visible = not inv.has("rod")
	# the hunting: game in the woods, the rifle and its friends, the shop's jobs and counter, the
	# scope's view, the cabin
	wildlife = Wildlife.new()
	add_child(wildlife)
	wildlife.setup(col)
	wildlife.toast.connect(hud.show_toast)
	wildlife.killed.connect(_on_kill)
	gear = Gear.new()
	add_child(gear)
	gear.setup(cam, player, col, inv)
	gear.hit_fn = Callable(self, "_bullet_hit")
	gear.toast.connect(hud.show_toast)
	gear.shot_fired.connect(func(at: Vector3): wildlife.heard_shot(at))
	gear.hit.connect(_on_hit)
	jobs = Jobs.new(inv)
	jobs.done.connect(_on_job_done)
	scope_ui = ScopeOverlay.new()
	scope_ui.gear = gear
	hud.add_child(scope_ui)
	hud.move_child(scope_ui, 0)
	shop_ui = ShopUI.new()
	hud.add_child(shop_ui)
	shop_ui.setup(inv, jobs)
	shop_ui.bought.connect(func(id: String):
		var tip: String = {
			"licence": "Jaktkort, stamped. Now Ture will sell you a rifle.",
			"rifle": "The rifle, and a box of 20. Press 2 to take it out. The range is out the back: zeroed at 100 m, plates out to 500. The dope card's taped to the stock.",
			"rangefinder": "Press 3, right mouse to look through it, click to range. Then dial that range's elevation on the rifle (↑↓).",
			"windmeter": "Press 4 to hold it up: the wind's speed and how much of it is across your line. Dial it (←→) or hold off.",
			"rod": "Press 1 to take the rod out, then click at water to cast.",
			"ammo": "Another box of 20.",
			"carbine": "The semi-auto and a box of 20. Press 6. Right mouse puts the red dot up; the range out the back has plates.",
			"pistol": "The pistol and a box of 50. Press 7.",
		}.get(id, "")
		if tip != "": hud.show_toast(tip))
	inv.money_changed.connect(func(d: int): if absi(d) > 0: hud.show_toast(("+" if d > 0 else "−") + ShopUI._kr(absi(d)) + " kr   ·   " + ShopUI._kr(inv.money) + " kr"))
	inv.level_up.connect(func(sk: String, lv: int): hud.show_toast("%s level %d! %s" % ["Hunting" if sk == "hunting" else "Angling", lv, "Steadier hands, longer breath, more meat." if sk == "hunting" else "Quicker bites, kinder lines, bigger fish."]))
	gear.hunter_level = inv.level("hunting")
	fishing.skill = inv.level("angling")
	Stuga.refresh(inv)
	if Stuga.sign_p != Vector3.INF:
		stuga_sign = _sale_sign()
		add_child(stuga_sign)
		stuga_sign.position = Stuga.sign_p
		stuga_sign.visible = not inv.cabin
	if not inv.marks.has("welcome"):
		inv.earn(11000)
		inv.mark("welcome")
		call_deferred("_letter")
	# (the VX-1's flight instruments are on its instrument panel: JetCockpit)
	speedboat = Boat.new()
	add_child(speedboat)
	speedboat.setup_speedboat(col, arch.speedboat_spawn)
	speedboat.toast.connect(hud.show_toast)
	ferry = Boat.new()
	add_child(ferry)
	ferry.setup_ferry(col, arch)
	ferry.toast.connect(hud.show_toast)
	# Park on opposite banks of the winter lake.
	var lake := NorthLand.ICE_LAKE
	for spec in [[Transform3D(Basis(Vector3.UP,-PI/2),Vector3(lake.x+175,0,lake.y+42)),0x16409a],
			[Transform3D(Basis(Vector3.UP,PI/2),Vector3(lake.x-166,0,lake.y-52)),0xc8202a]]:
		var sled := Snowmobile.new()
		add_child(sled)
		sled.setup(col, spec[0], spec[1])
		sled.home_fuel = sled.global_position
		sled.toast.connect(hud.show_toast)
		sleds.append(sled)
	train = Train.new()
	add_child(train)
	train.setup(col, rail)
	train.toast.connect(hud.show_toast)
	if rail.lines.size() > Railway.DK:
		dk_train = Train.new()
		add_child(dk_train)
		dk_train.setup(col, rail, true)
		dk_train.toast.connect(hud.show_toast)
	_place_two_wheelers()
	_place_iceland_rides()
	_place_hrafnsnes()
	Signs.finish(self)
	Props.finish_pools(self)
	people = People.new()
	add_child(people)
	people.setup()
	await _load_step("Drawing the map", 0.84)
	var t1 := Time.get_ticks_msec()
	var map_img := _world_map_image()
	if OS.get_cmdline_user_args().has("--bake-world-map"):
		return # the bake routine has already requested exit
	# (on the GPU in 16-bit colour: half the memory of the RGBA8 it would become, and a map
	# doesn't show the difference; the full image stays here for the grass and the ground colours)
	var map_gpu := map_img.duplicate() as Image
	map_gpu.convert(Image.FORMAT_RGB565)
	hud.map.tex = ImageTexture.create_from_image(map_gpu)
	interior.ev_display.panel.map.base_map = hud.map.tex
	interior.ev_display.panel.map.base_origin = Vector2(City.WORLD_X0,City.WORLD_Z0)
	grass = GrassField.new()
	add_child(grass)
	grass.setup(map_img, col)
	print("  map %d ms" % (Time.get_ticks_msec() - t1))
	# (the Moon is parked for now: MoonLand and the old space.gd stay in the tree for later)
	# rävjakt: the transmitters out in the world and the story they tell, the receiver, its face,
	# and the paper the story comes on
	RadioProp.col = col
	foxhunt = Foxhunt.new()
	add_child(foxhunt)
	foxhunt.setup(inv)
	var tf0 := Time.get_ticks_msec()
	foxhunt.build(col, arch, null)
	print("  foxhunt %d ms" % (Time.get_ticks_msec() - tf0))
	foxhunt.clear_grass()
	foxhunt.lit_fn = func() -> bool: return arch.lighthouse_light != null and arch.lighthouse_light.visible
	foxhunt.toast.connect(hud.show_toast)
	note_ui = NoteUI.new()
	hud.add_child(note_ui)
	foxhunt.note.connect(note_ui.show_note)
	receiver = Receiver.new()
	add_child(receiver)
	receiver.setup(cam, player, inv, foxhunt)
	receiver.toast.connect(hud.show_toast)
	inv_ui.hunt = foxhunt
	rcv_ui = ReceiverOverlay.new()
	rcv_ui.rcv = receiver
	hud.add_child(rcv_ui)
	hud.move_child(rcv_ui, 1)
	print("foxhunt: ", foxhunt.describe())
	_setup_snow()
	fx = Node3D.new()
	fx.name = "fx"
	add_child(fx)
	sky = Skydiver.new()
	add_child(sky)
	sky.setup(col)
	sky.toast.connect(hud.show_toast)
	avatar = Avatar.new()
	avatar.visible = false
	add_child(avatar)
	web = WebSlinger.new()
	add_child(web)
	web.setup(col)
	demon = Demon.new()
	add_child(demon)
	var veil_l := CanvasLayer.new()
	veil_l.layer = 0
	add_child(veil_l)
	demon.setup(col, veil_l)
	gear.heart_used.connect(_demon_begin)
	for v in [heli, plane, jumbo, jet, gripen, rocket]: v.exploded.connect(_on_exploded)
	if xf41: xf41.exploded.connect(_on_exploded)
	# you and what's in your hands are seen inside the rooms too; the rooms only from inside
	Interiors.tag_me(cam)
	Interiors.tag_me(avatar)
	Interiors.tag_me(web)
	interiors.make_lamp(cam)
	cam.cull_mask = 0xFFFFF & ~Interiors.LAYER
	($Sun as DirectionalLight3D).light_cull_mask = 0xFFFFF & ~Interiors.LAYER
	menu = PauseMenu.new()
	add_child(menu)
	menu.map_tex = hud.map.tex
	gripen.map_tex = hud.map.tex
	if xf41: xf41.map_tex = hud.map.tex
	menu.settings_changed.connect(_apply_settings)
	menu.travel.connect(_fast_travel)
	menu.travel_far.connect(_travel_far)
	menu.waypoint_set.connect(func(w): waypoint = w)
	menu.resumed.connect(func(): hud.visible = true)
	# the planet: the ocean all the way round, the islands, the sky as you climb; the map is
	# collected as one piece the first time you leave it
	await _load_step("Rounding off the planet: the ocean, Australia, the airways", 0.87)
	planet = Planet.new()
	add_child(planet)
	planet.setup(env, env.sky.sky_material, tod, city.water_mat)
	planet.toast.connect(hud.show_toast)
	planet.recentered.connect(_on_recentered)
	planet.keep_fn = _planet_keep
	# road trains to drive, parked in Australia: at Alice Springs and at Port Augusta
	var ct: Continent = planet.islands.continent
	if ct:
		for spot in ct.truck_spots():
			var q: Vector2 = spot[0]
			var T: Vector3 = ct.pose * ct._lay(q.x, q.y, ct.height(q.x, q.y))
			var tk := fleet.make_truck(self, T, 0.0)
			tk.set_meta("spot", spot)
			_out_cars.append(tk)
	_apply_settings(menu.settings)
	# the cockpits' knobs, switches, labels and needles cast no shadows: hundreds of little things,
	# each drawn again into every shadow cascade, for shadows nobody would see
	for v in _air_list():
		if v.get("cockpit") is Node: _thin_shadows(v.cockpit, 0.35)
	_thin_shadows(interior, 0.35)
	# the few huge merged meshes, cut into tiles in the background so less is drawn (mesh_tiler.gd)
	tiler = MeshTiler.new()
	add_child(tiler)
	if OS.get_cmdline_user_args().has("--shot"): tiler.budget = 100000000
	tiler.start(self)
	# what's out of sight leaves video memory (streamer.gd): sorted out now, behind the loading
	# screen, from where you start
	streamer = MeshStreamer.new()
	streamer.name = "Streamer"
	streamer.process_mode = Node.PROCESS_MODE_ALWAYS      # (it keeps up through the pause menu's fast travel too)
	add_child(streamer)
	if not OS.get_cmdline_user_args().has("--nostream"):
		var skip := {}
		for j in tiler._jobs: skip[j.node] = true
		streamer.tiler = tiler
		streamer.camera = cam
		streamer.eye = func() -> Vector3: return (free_cam as Transform3D).origin if free_cam != null else cam.global_position
		streamer.far_default = cam.far
		streamer.setup(self, skip)
		await _load_step("Packing away the far country", 0.95)
		var t_st := Time.get_ticks_msec()
		var p_st := Vector3(player.x, player.y, player.z)
		while not streamer.settle(p_st): await get_tree().process_frame
		print("  streamer: %d of %d meshes out of video memory (%.0f of %.0f MB resident), %d ms" % [streamer.unloads, streamer.entries.size(), streamer.resident_bytes / 1048576.0, streamer.total_bytes / 1048576.0, Time.get_ticks_msec() - t_st])
	else:
		streamer.set_process(false)
	_loaded = true
	get_viewport().disable_3d = false
	_loading.finish()
	_loading = null
	print("Midtown built in %d ms: %d boxes, %d trees, %d cars" % [Time.get_ticks_msec() - t0, col.boxes.size() / 6, city.trees.size(), fleet.cars.size()])
	_dev_args()

## Full-world regression for the actual E4 parking bay, controls and drivetrain.
func _ev_drive_test() -> void:
	var car := fleet.electric_car
	if car == null:
		push_error("EV drive test: no vehicle")
		get_tree().quit(1)
		return
	var initial := Vector3(car.x,car.y,car.z)
	var initial_yaw := car.yaw
	print("EV test spawn ", initial, " yaw ", initial_yaw, " ground ", City.ground_y(car.x,car.z), " blocked ", fleet._blocked(car,car.x,car.z,car.yaw), " water ", City.water_surface(car.x,car.z))
	_enter_car(car)
	var failures := 0
	for target: String in ["D","R"]:
		car.x=initial.x; car.y=initial.y; car.z=initial.z; car.yaw=initial_yaw
		car.v=0.0; car.vs=0.0; car.w=0.0; car.steer=0.0; car.air=false; car.vy=0.0
		col.update_car(car)
		car.cab.ign=0; car.cab.gear=0; car.cab.parkbrake=true
		interior.set_pedals(0.0,1.0)
		interior.key(KEY_I,true)
		var count := 3 if target=="D" else 1
		for k in count: interior.key(KEY_E,true)
		# Leave electronic parking brake engaged: throttle should release it in D/R.
		var ready := interior.running()
		var gear := interior.gear()
		var bumps := 0.0
		for k in 120:
			interior.set_pedals(1.0,0.0)
			bumps += fleet.drive(car,0.016,1.0,0.0,0.0,interior.parked_brake(),gear,ready)
			interior.update(0.016,cam)
		var delta := Vector3(car.x,car.y,car.z)-initial
		print("EV test ",target," ready=",ready," gear=",gear," brake=",interior.parked_brake()," speed=",car.v," movement=",delta," bumps=",bumps)
		var signed_distance := delta.dot(Vector3(sin(initial_yaw),0,cos(initial_yaw))) * (1.0 if target=="D" else -1.0)
		if not ready or gear!=target or signed_distance<1.0 or car.drowned or absf(car.v)<0.5 or interior.parked_brake():
			failures+=1
	get_tree().quit(1 if failures>0 else 0)

## Sample the actual car footprint along the two approaches, the coastal
## and inland branches and the international span, including the grid seam.
func _climate_test() -> bool:
	var lake := NorthLand.LAKE
	var ice := NorthLand.ICE_LAKE
	var ok := City.water_depth(lake.x,lake.y)>1.0 and is_nan(City.water_surface(ice.x,ice.y))
	ok = ok and is_equal_approx(City.grip(ice.x,ice.y),0.22)
	ok = ok and World.winter(lake.x,lake.y)<0.1 and World.winter(ice.x,ice.y)>0.8
	for place in City.finland.places:
		var cover := World.winter(place[1],place[2])
		if place[0] in ["Helsinki","Sundsvall","Bodø","Umeå"] and cover>0.15: ok = false
		if place[0] in ["Kiruna","Rovaniemi"] and cover<0.7: ok = false
	for loop in [north.ski_loop,north.sled_loop]:
		if loop.is_empty(): ok = false
		for point in loop:
			if not NorthLand.on_ice(point.x,point.y) or absf(City.ground_y(point.x,point.y)-NorthLand.ICE_Y)>0.01:
				ok = false
	for sled in sleds:
		var p: Vector3 = sled.global_position
		if not sled.snowy(p.x,p.z): ok = false
		if NorthLand.on_ice(p.x,p.z):
			sled.engine = true
			sled.bot = Vector2(1.0,0.0)
			for frame in 240: sled.fly(1.0/60)
			var travel: float = sled.global_position.distance_to(p)
			print("  Isjön snowmobile travel ",travel," m, bumps ",sled.bumps)
			if travel < 10 or sled.bumps: ok = false
			sled.bot = Vector2.INF
			sled.reset()
	print("  Climate test: ",ok," (Kuusijärvi depth ",City.water_depth(lake.x,lake.y),", Isjön grip ",City.grip(ice.x,ice.y),")")
	return ok

func _bothnia_test() -> bool:
	var net = City.finland.network
	var car := Vehicle.new()
	var ok := _climate_test()
	for start in ["Tromsø","Midtown north","Reinvik","Fjordbu","Kiruna","Sundsvall"]:
		var ids: PackedInt64Array = net.route(start,"Helsinki")
		print("  ",start," to Helsinki: ",ids.size()," nodes")
		if ids.is_empty(): ok = false
	var seen := {}
	var hits := 0
	var samples := 0
	for pair in [["Reinvik","Bodø"],["Bodø","Narvik"],["Narvik","Tromsø"],["Narvik","Kiruna"],
			["Bodø","Sundsvall"],["Midtown north","Sundsvall"],["Reinvik","Kiruna"],["Sundsvall","Umeå"],
			["Umeå","Luleå"],["Kiruna","Luleå"],["Luleå","Tornio"],["Tornio","Helsinki"]]:
		var ids: PackedInt64Array = net.route(pair[0],pair[1])
		if ids.is_empty(): ok = false
		for i in range(1,ids.size()):
			var a: Vector2 = net.xy(ids[i-1])
			var b: Vector2 = net.xy(ids[i])
			var steps := ceili(a.distance_to(b))
			for j in steps:
				var p := a.lerp(b,float(j)/steps)
				car.y = City.ground_y(p.x,p.y)
				samples += 1
				if fleet._blocked(car,p.x,p.y,atan2(b.x-a.x,b.y-a.y)):
					hits += 1
					var name: String = net.roads[net.road_id(ids[i-1],ids[i])].name
					if not seen.has(name):
						print("  car obstruction ",name," ",p)
						seen[name] = true
	var seam := absf(City.ground_y(0,-2700.01)-City.ground_y(0,-2699.99))
	seam = maxf(seam,absf(City.ground_y(-2180,-2700.01)-City.ground_y(-2180,-2699.99)))
	print("  Bothnia: ",samples," samples, ",hits," blocked, seam delta ",seam)
	return ok and hits == 0 and seam < 0.05

## Developer helper: `godot --path . -- --shot out.png [--time Night] [--drive] [--high]`
## renders a few seconds, saves a screenshot and quits. Handy for checking changes without playing.
func _dev_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--aland-test") or args.has("--finland-test") or args.has("--bothnia-test"):
		var ok := _bothnia_test() if args.has("--bothnia-test") else true
		for region in [City.aland,City.finland]:
			var start := "Hangon satama" if region == City.finland else "Västerhamn"
			for place in region.places:
				var route: PackedInt64Array = region.network.route(start,place[0])
				print("  ",start," to ",place[0],": ",route.size()," nodes")
				ok = ok and not route.is_empty()
			var blocked := 0
			for road in region.roads:
				if road.kind == "walk": continue
				for p in road.pts:
					if not City.in_world(p.x,p.y,1) or col.hits(p.x,p.y,City.ground_y(p.x,p.y)+0.9,1):
						blocked += 1
			print("  ",region.region_name," blocked samples: ",blocked)
			ok = ok and blocked == 0
		for vehicle in [null,fleet.cars[0]]:
			driving = vehicle
			_fast_travel(Aland.ABO)
			for destination in [Aland.QUAY,Finland.HANKO,Aland.QUAY,Aland.ABO]:
				var port := _aland_destination(destination == Finland.HANKO)
				print("  ferry from ",Vector2(player.x,player.z)," to ",port," car ",driving != null)
				if port != destination:
					ok = false
					break
				_fast_travel(port)
				if Vector2(player.x,player.z).distance_to(port) > 22: ok = false
		print("  Baltic test: ",ok)
		get_tree().quit(0 if ok else 1)
		return
	if args.has("--ev-drive-test"):
		_ev_drive_test()
		return
	var i := args.find("--shot")
	if i < 0:
		if args.has("--ev") and fleet.electric_car:
			_start()
			_enter_car(fleet.electric_car)
			driving.cab.ign = 2
			interior.ev_display.selection = "Skagen"
			interior.ev_display.navigation.set_destination("Skagen")
		return
	var path: String = args[i + 1]
	var ti := args.find("--time")
	if ti >= 0:
		while tod.current_name() != args[ti + 1]: tod.next()
		hud.time_btn.text = tod.current_name()
		tod.step(1.0, true)
	_start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var at := args.find("--at")
	if at >= 0:
		player.x = float(args[at + 1]); player.z = float(args[at + 2])
		player.y = City.ground_y(player.x, player.z) + 0.1
		if args.size() > at + 3 and args[at + 3].is_valid_float(): player.yaw = float(args[at + 3])
		player.pitch = -0.08
	var ci := args.find("--cam")
	if ci >= 0:
		# a fixed camera: --cam X Y Z YAW PITCH (yaw 0 looks toward +Z, pitch negative looks down)
		var cp := Vector3(float(args[ci + 1]), float(args[ci + 2]), float(args[ci + 3]))
		var cb := Basis.from_euler(Vector3(float(args[ci + 5]), float(args[ci + 4]) + PI, 0))
		hud.visible = false
		free_cam = Transform3D(cb, cp)
		cam.far = 4000.0
		if streamer and not streamer.entries.is_empty():
			streamer.settle(cp, 1e9)
			if args.has("--streamdebug"):
				var sd_n := 0
				for e in streamer.entries:
					var smi: MeshInstance3D = e[0]
					if not is_instance_valid(smi) or not "/Island/" in str(smi.get_path()): continue
					if sd_n < 25: printerr("streamdebug %s d=%.0f r=%.0f res=%s rs=%d %s" % [smi.name, streamer._dist(e, cp), streamer._range(e), e[6], 0 if e[1] == null else (e[1] as ArrayMesh).get_surface_count(), smi.get_path()])
					sd_n += 1
				printerr("streamdebug island entries ", sd_n)
	var oi := args.find("--ortho")
	if oi >= 0:
		# a map-like camera straight down, north up: --ortho CX CZ SIZE (SIZE metres across the width)
		var oc := Vector3(float(args[oi + 1]), 320.0, float(args[oi + 2]))
		hud.visible = false
		free_cam = Transform3D(Basis.from_euler(Vector3(-PI / 2, 0, 0)), oc)
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.keep_aspect = Camera3D.KEEP_WIDTH
		cam.size = float(args[oi + 3])
		cam.far = 700.0
	if args.has("--nofog"):
		env.fog_enabled = false
		set_meta("nofog", true)
	if args.has("--high"):
		player.pitch = 0.35
	if args.has("--rally") and fleet.rally_car:
		_enter_car(fleet.rally_car)
		driving.cab.ign = 2; driving.cab.gear = 3; driving.cab.parkbrake = false; driving.cab.lights = 2
		driving.cab.rpm = 6200.0
	if args.has("--rallytest") and fleet.rally_car:
		# round the lap by robot: steer at a point 14 m ahead on the centre line; report the lap
		var rc: Vehicle = fleet.rally_car
		var P: PackedVector2Array = Racetrack.pts
		var k0 := 0
		var bd := INF
		for k in P.size():
			var d := P[k].distance_to(Vector2(Racetrack.C.x + Racetrack.LINE_X - 30.0, Racetrack.C.y - 123.0))
			if d < bd: bd = d; k0 = k
		rc.x = P[k0].x; rc.z = P[k0].y; rc.yaw = PI / 2; rc.y = City.ground_y(rc.x, rc.z); rc.v = 0
		# the armco must keep its distance from the track all the way round
		var close := 0
		for ii in range(0, P.size(), 2):
			var q := P[ii] - Racetrack.nrm[ii] * Racetrack.inside_sign * (Racetrack.HW + 16.0)
			for jj in range(0, P.size(), 3):
				if P[jj].distance_to(q) < Racetrack.HW + 4.0:
					close += 1
					break
		print("rallytest: %d armco points within 4 m of the track" % close)
		var k := k0
		var t := 0.0
		var lap := -1.0
		var bumps := 0
		var top := 0.0
		while t < 240.0:
			var here := Vector2(rc.x, rc.z)
			while P[(k + 1) % P.size()].distance_to(here) < P[k].distance_to(here): k = (k + 1) % P.size()
			var aim := P[(k + 7) % P.size()]
			var want := atan2(aim.x - rc.x, aim.y - rc.z)
			var err := wrapf(want - rc.yaw, -PI, PI)
			# as fast as the corners ahead allow, braking at 7 m/s² for them
			var vmax := 55.0
			for j in range(0, 90, 3):
				var kk: float = absf(Racetrack.kap[(k + j) % P.size()])
				vmax = minf(vmax, sqrt(5.5 / maxf(kk, 0.001) + 2.0 * 5.0 * j * 2.0))
			var acc := 1.0 if rc.v < vmax else 0.0
			var brk := 0.0 if rc.v < vmax + 3.0 else 1.0
			var x0 := rc.x
			var z0 := rc.z
			if fleet.drive(rc, 1.0 / 60.0, acc, brk, clampf(err * 3.0, -1, 1), false, "D", true) > 6.0: bumps += 1
			top = maxf(top, rc.v)
			t += 1.0 / 60.0
			if OS.has_environment("RTDBG") and int(t * 60.0) % 60 == 0: print("  t %.0f at (%.0f, %.0f) local (%.0f, %.0f) v %.1f vmax %.1f k %d err %.2f" % [t, rc.x, rc.z, rc.x - Racetrack.C.x, rc.z - Racetrack.C.y, rc.v, vmax, k, err])
			if Racetrack.crossed(x0, z0, rc.x, rc.z):
				if lap < 0.0: lap = t
				else:
					print("rallytest: lap %.1f s, top %d km/h, %d bumps" % [t - lap, int(top * 3.6), bumps])
					break
		if t >= 240.0: print("rallytest: no lap in 240 s, stuck at (%.0f, %.0f), %d bumps" % [rc.x, rc.z, bumps])
	if args.has("--abducttest") or args.has("--abductshot"):
		# hover over a flock on Gotland with the beam on, then take them home and settle
		var sp := "sheep"
		var flock := herds.nearest(sp, Vector3(2250, 0, 2150))
		alien.powered = true; alien.charge = 1.0; alien.landing = false; alien.on_ground = false; alien.beam = true
		alien.global_position = flock + Vector3(0, 16, 0)
		player.x = flock.x; player.z = flock.z
		inv.save_enabled = false
		var before := herds.count(sp)
		for f in (75 if args.has("--abductshot") else 900):
			# drift over the nearest one still on the ground, then hover
			var tgt := herds.nearest(sp, alien.global_position)
			if tgt != Vector3.INF:
				var to := Vector3(tgt.x - alien.global_position.x, 0, tgt.z - alien.global_position.z)
				alien.global_position += to.limit_length(12.0 / 30.0)
			alien.fly(1.0 / 30.0)
			herds.update(1.0 / 30.0, alien, alien.global_position)
		print("abducttest: %d sheep in view before, %d after; hold %s (%d)" % [before, herds.count(sp), alien.cargo, alien.cargo_n()])
		if args.has("--abductshot"):
			_enter_air(alien)
			chase = true
			alien.set_cockpit(args.has("--cockpit"), cam)
			alien.cargo = {"sheep": 3, "cow": 2}
	if args.has("--abducttest"):
		alien.bot = {}
		alien.beam = false
		alien.global_position = alien.spawn.origin + Vector3(0, 6, 0)
		alien.vel = Vector3.ZERO
		alien.toggle_land()
		for f in 240: alien.fly(1.0 / 30.0)
		print("abducttest: settled %s at home, hold now %d, delivered %s" % [alien.on_ground, alien.cargo_n(), inv.delivered])
	if args.has("--fishtest") or args.has("--fishshot"):
		inv.save_enabled = false
		fishing.toast.connect(func(m): print("  fishing: ", m))
		if not inv.has("rod"): inv.add("rod")
		inv.hold("rod")
		fishing.set_holding(true)
		# from the end of Österby's pier out to sea, from a lake shore, on Isjön, at a fjord
		var spots := [[south.rod_spot + Vector3(0, 0, 9), 0.0]]
		var ls: Dictionary = south.lakes[0]
		spots.append([Vector3(ls.c.x, 0, ls.c.y + ls.rz * 1.18), PI])
		spots.append([Vector3(NorthLand.ICE_LAKE.x, NorthLand.ICE_Y, NorthLand.ICE_LAKE.y), 0.0])
		if args.has("--fishshot"): spots = [spots[0]]
		for spt in spots:
			var pp: Vector3 = spt[0]
			player.x = pp.x; player.z = pp.z; player.y = City.ground_y(pp.x, pp.z); player.yaw = spt[1] + PI; player.pitch = -0.1
			cam.position = Vector3(player.x, player.y + Player.EYE, player.z)
			cam.rotation = Vector3(player.pitch, player.yaw, 0)
			fishing._reset()
			fishing.press(true)
			var tt := 0.0
			var res := ""
			while tt < 60.0:
				if fishing.state == Fishing.WAIT: fishing.bite_in = minf(fishing.bite_in, 0.5)
				if fishing.state == Fishing.BITE and fishing.t > 0.2: fishing.press(true)
				if fishing.state == Fishing.REEL: fishing.reel_held = fishing.tension < 0.72
				fishing.update(1.0 / 30.0)
				tt += 1.0 / 30.0
				if fishing.state == Fishing.SHOW:
					res = "%s %.2f kg (%s)" % [fishing.fish.name, fishing.fish.kg, fishing.fish.where]
					break
				if fishing.state == Fishing.IDLE and tt > 2.0:
					res = "nothing (water %s)" % [fishing.water]
					break
			print("fishtest at (%.0f, %.0f): %s after %.1f s" % [pp.x, pp.z, res, tt])
		if args.has("--fishshot"): fishing.show_time = 99.0
	if args.has("--invshot"):
		inv.save_enabled = false
		inv.items = {"rod": 1, "licence": 1, "rifle": 1, "ammo": 27, "rangefinder": 1, "meat_moose": 186, "boot": 2}
		inv.held = "rifle"
		inv.money = 23450
		inv.xp = {"hunting": 410, "angling": 160}
		inv.trophies = [{"sp": "moose", "name": "Älg", "score": 9, "label": "9-taggare", "where": "Ekeby"}, {"sp": "roe", "name": "Rådjur", "score": 4, "label": "4-punktare", "where": "Bolmen"}]
		inv.game = [{"sp": "moose", "name": "Älg", "d": 152, "where": "Ekeby"}, {"sp": "roe", "name": "Rådjur", "d": 214, "where": "Bolmen"}, {"sp": "hare", "name": "Hare", "d": 88, "where": "Ekeby"}]
		inv.fish = [{"sp": "abborre", "name": "Abborre (perch)", "kg": 0.42, "where": "Åsnen"}, {"sp": "gadda", "name": "Gädda (pike)", "kg": 3.1, "where": "Bolmen"},
			{"sp": "abborre", "name": "Abborre (perch)", "kg": 0.88, "where": "Möckeln"}, {"sp": "roding", "name": "Röding (Arctic char)", "kg": 1.2, "where": "Kuusijärvi"}]
		inv.delivered = {"sheep": 7, "cow": 2}
		inv_ui.open()
	if args.has("--shopshot") or args.has("--boardshot"):
		inv.save_enabled = false
		inv.money = 8000
		inv.items = {"rod": 1, "meat_roe": 14, "boot": 1}
		inv.fish = [{"sp": "gadda", "name": "Gädda (pike)", "kg": 3.1, "where": "Bolmen", "sold": false}, {"sp": "abborre", "name": "Abborre (perch)", "kg": 0.6, "where": "Åsnen", "sold": false}]
		player.x = Jaktbod.SHOP.x; player.z = Jaktbod.SHOP.y + 6.0; player.y = City.ground_y(player.x, player.z); player.yaw = 0.0
		shop_ui.open(2 if args.has("--boardshot") else 0)
	if args.has("--rangetest") or args.has("--hunttest") or args.has("--scopeshot") or args.has("--rfshot"):
		inv.save_enabled = false
		for id in ["licence", "rifle", "rangefinder", "windmeter"]:
			if not inv.has(id): inv.add(id)
		inv.add("ammo", 40)
		inv.hold("rifle")
		gear.set_mode("rifle")
		gear.mag = 5
		var tb := Ballistics.table([100.0, 150.0, 200.0, 250.0, 300.0, 350.0, 400.0, 450.0, 500.0])
		var aim_at := func(target: Vector3, dial: bool) -> void:
			var e := cam.global_position
			var d := e.distance_to(target)
			var to := (target - e).normalized()
			player.yaw = atan2(-to.x, -to.z)
			player.pitch = asin(to.y)
			cam.rotation = Vector3(player.pitch, player.yaw, 0)
			if dial:
				# dial the drop from the table (nearest 50 m row), hold the crosswind measured here
				var row: Array = tb[clampf(snappedf(d, 50.0), 100.0, 500.0)]
				gear.elev = int(round(row[1] * 10.0))
				var w := Wind.at(e.x, e.z)
				var right := (-cam.global_basis.z).cross(Vector3.UP).normalized()
				var cross := w.dot(right)
				gear.wind_c = -int(round(row[3] * cross / 5.0 * 10.0))
			else:
				gear.elev = 0
				gear.wind_c = 0
		var shoot := func() -> Dictionary:
			var got := {}
			var cb := func(r: Dictionary): got.merge(r)
			gear.hit.connect(cb)
			gear.cycle = 0.0
			gear.reload_t = 0.0
			if gear.mag == 0: gear.mag = 5
			gear.aim = 1.0
			gear._fire()
			var t := 0.0
			while t < 3.0 and got.is_empty():
				gear._fly_bullets(1.0 / 60.0)
				t += 1.0 / 60.0
			gear.hit.disconnect(cb)
			return got
		if args.has("--rangetest"):
			player.x = Jaktbod.F.x; player.z = Jaktbod.F.y + 0.5; player.y = City.ground_y(player.x, player.z); player.crouch = false
			cam.position = Vector3(player.x, player.y + Player.EYE, player.z)
			var w0 := Wind.at(player.x, player.z)
			print("rangetest: wind %.1f m/s %s" % [w0.length(), w0])
			for pl in Jaktbod.plates:
				var res := []
				for dial in [false, true]:
					aim_at.call(pl.c, dial)
					var r: Dictionary = shoot.call()
					var what := "nothing"
					if r.get("kind", "") == "plate": what = "DING %dm off (%.2f, %.2f)" % [int(r.plate.d), r.off.x, r.off.y]
					elif r.has("point"): what = "%s at %.0f m (%.2f m low)" % [r.kind, r.dist, (pl.c as Vector3).y - (r.point as Vector3).y]
					res.append(("dialled %+.1f/%+.1f: " % [gear.elev * 0.1, gear.wind_c * 0.1] if dial else "no dial: ") + what)
				print("rangetest %d m: %s" % [int(pl.d), " | ".join(res)])
		if args.has("--scopeshot") or args.has("--rfshot"):
			player.x = Jaktbod.F.x; player.z = Jaktbod.F.y + 0.5; player.y = City.ground_y(player.x, player.z); player.crouch = true
			player.eye_h = 1.05
			cam.position = Vector3(player.x, player.y + 1.05, player.z)
			var pl: Dictionary = Jaktbod.plates[3]
			aim_at.call(pl.c, true)
			if args.has("--rfshot"):
				inv.hold("rangefinder")
				gear.set_mode("rangefinder")
				gear.aiming = true
				gear._lase()
			else:
				gear.zoom = 10.0
				gear.aiming = true
				gear.lased = 401.0
		if args.has("--hunttest"):
			for sp in ["moose", "roe", "boar", "hare"]:
				var an: Dictionary = wildlife.nearest(sp, Vector3(-500, 0, 800))
				if an.is_empty():
					print("hunttest %s: none found" % sp)
					continue
				# stand off broadside at 150 m (90 for a hare), on open-ish ground if we can
				var ap: Vector3 = an.pos
				var side := Vector2(cos(an.yaw), -sin(an.yaw))
				var D := 90.0 if sp == "hare" else 150.0
				var spot := Vector2(ap.x, ap.z) + side * D
				var tgt: Vector3 = (an.node as Node3D).global_transform * Wildlife.ZONES[sp][2 if sp != "hare" else 1][1]
				var found := false
				for dd in [D, D * 0.7, D * 0.45, D * 0.3]:
					for k in 24:
						var q: Vector2 = Vector2(ap.x, ap.z) + side.rotated(k * 0.13 * (1 if k % 2 else -1) + (PI if k % 4 >= 2 else 0.0)) * dd
						if not City.in_world(q.x, q.y, 1.0): continue
						var e := Vector3(q.x, City.ground_y(q.x, q.y) + 1.05, q.y)
						var clear := true
						for m in range(1, 400):
							var pp := e.lerp(tgt, m / 400.0)
							if pp.y < City.ground_y(pp.x, pp.z) + 0.05 or col.solid_at(pp.x, pp.y, pp.z): clear = false; break
						if clear:
							spot = q
							found = true
							break
					if found: break
				player.x = spot.x; player.z = spot.y; player.y = City.ground_y(spot.x, spot.y); player.crouch = true
				cam.position = Vector3(player.x, player.y + 1.05, player.z)
				var xf: Transform3D = (an.node as Node3D).global_transform
				var vit: Vector3 = xf * Wildlife.ZONES[sp][2 if sp != "hare" else 1][1]
				aim_at.call(vit, true)
				var r: Dictionary = shoot.call()
				var what: String = r.get("kind", "nothing")
				if what == "animal": what += " (%s) at %.0f m" % [r.zone, r.dist]
				elif r.has("point"): what += " at %.0f m" % r.dist
				# let it run its last run, then walk up to it
				for f in 600: wildlife.update(1.0 / 60.0, Vector3(player.x, player.y, player.z), 0.0, 0.0, true)
				var st: int = an.state
				var dressed := ""
				if st == Wildlife.DEAD:
					var info := wildlife.dress(an)
					dressed = "dressed %d kg%s" % [info.kg, (", trophy " + info.trophy.label) if not info.trophy.is_empty() else ""]
				print("hunttest %s: shot %s; state %d after 10 s, ran %.0f m; %s" % [sp, what, st, Vector2(an.pos.x - ap.x, an.pos.z - ap.z).length(), dressed])
	if args.has("--radioshot") or args.has("--radiomap") or args.has("--foxshot"):
		inv.save_enabled = false
		inv.mark("radio_intro"); inv.mark("radio_sonde")
		if not inv.has("receiver"): inv.add("receiver")
		var which: String = args[args.find("--foxshot") + 1] if args.has("--foxshot") else "MOE"
		var tr: Dictionary = {}
		for x in foxhunt.tx:
			if x.id == which: tr = x
		var tf: Vector3 = tr.find
		if args.has("--foxshot"):
			var e: Vector2 = Vector2(tf.x, tf.z) + (tr.face * 9.0 + Vector2(tr.face.y, -tr.face.x) * 3.0 if tr.has("face") else Vector2(2.2, 2.2))
			var ey := City.ground_y(e.x, e.y) + (2.0 if tr.has("face") else 1.3)
			free_cam = Transform3D(Basis.looking_at(tf + Vector3(0, 0.4, 0) - Vector3(e.x, ey, e.y), Vector3.UP), Vector3(e.x, ey, e.y))
			player.x = e.x; player.z = e.y
			hud.visible = false
		else:
			inv.hold("receiver")
			receiver.set_on(true)
			receiver.ch = tr.ch
			# two bearings already taken from elsewhere, then stand somewhere a third of the way round
			for a in [0.6, 2.2]:
				var bp := Vector2(tf.x, tf.z) + Vector2(cos(a), sin(a)) * 380.0
				receiver.bearings.append({"p": bp, "d": (Vector2(tf.x, tf.z) - bp).normalized().rotated(0.03), "ch": tr.ch, "t": 0.0})
			var sp := Vector2(tf.x, tf.z) + Vector2(cos(4.0), sin(4.0)) * 260.0
			player.x = sp.x; player.z = sp.y; player.y = City.ground_y(sp.x, sp.y)
			var to := Vector2(tf.x, tf.z) - sp
			player.yaw = atan2(-to.x, -to.y) + 0.12
			player.pitch = 0.0
			receiver.aiming = true
			# keep the fox on the air for the picture
			foxhunt.t = 20.0 * tr.get("slot", 0) + 0.05
			if args.has("--radiomap"):
				call_deferred("_open_map_for_shot")
	if args.has("--shadertest"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1, 0, 0)
		var code := RenderingServer.shader_get_code(m.get_shader_rid())
		print("shadertest code len ", code.length())
		print(code)
		print("shadertest albedo ", RenderingServer.material_get_param(m.get_rid(), "albedo"))
		get_tree().quit()
	if args.has("--noteshot"):
		inv.save_enabled = false
		inv.marks.erase("radio_intro")
		foxhunt.intro()
	if args.has("--foxtest"):
		# the whole story, walked: the intro, each transmitter in order, the notes, the money, the
		# channels as they open up; and the receiver run for a few seconds at each
		inv.save_enabled = false
		var m0 := inv.money
		foxhunt.intro()
		var log := ["intro: receiver %s, channels %s" % [inv.has("receiver"), str(foxhunt.unlocked())]]
		inv.hold("receiver")
		receiver.set_on(true)
		for tr in foxhunt.tx:
			var f: Vector3 = tr.find
			if tr.get("world", "") != "moon":
				player.x = f.x + 1.0; player.z = f.z; player.y = City.ground_y(f.x + 1.0, f.z)
				cam.global_position = Vector3(player.x, player.y + 1.6, player.z)
				receiver.ch = tr.ch
				for k in 30: receiver.update(1.0 / 30.0)
			var me := Vector3(f.x + 1.0, f.y, f.z)
			var what := _interaction(me)
			if what == "fox": _interact("fox", me)
			log.append("%s: interaction '%s', notes queued %d, channels %s, level %.0f dBm" % [tr.id, what, note_ui.queue.size() + (1 if note_ui.visible else 0), str(foxhunt.unlocked()), receiver.level])
		log.append("money +%d; marks %s" % [inv.money - m0, str(inv.marks.keys().filter(func(k): return k.begins_with("fox_") or k.begins_with("radio_")))])
		log.append("lead: " + foxhunt.lead())
		for l in log: print("foxtest ", l)
		get_tree().quit()
	if args.has("--radiotest"):
		# for every transmitter: from rings of points round it, can you hear it, and how far off is
		# the loudest bearing from the true one?
		foxhunt.lit_fn = func() -> bool: return true
		for night in [0.0, 1.0]:
			foxhunt.night = night
			for tr in foxhunt.tx:
				if night > 0.0 and tr.kind != "bunker": continue
				receiver.ch = tr.ch
				receiver._direct.clear(); receiver._refl_pow.clear()
				var line := "radiotest %s%s:" % [tr.id, " (night)" if night > 0.0 else ""]
				var errs := []
				for r in [120.0, 400.0, 900.0, 1600.0, 2600.0]:
					var heard := 0
					var tot := 0
					var esum := 0.0
					for k in 8:
						var a := k * TAU / 8.0
						var q: Vector2 = Vector2(tr.find.x, tr.find.z) + Vector2(cos(a), sin(a)) * r
						if City.ground_y(q.x, q.y) < 0.5: continue
						var rx := Vector3(q.x, City.ground_y(q.x, q.y) + 1.6, q.y)
						tot += 1
						var b: Array = receiver.sweep(rx, tr)
						if args.has("--radiodebug") and r == 400.0 and tr.kind == "fox":
							var pths: Array = receiver._paths(tr, rx)
							var desc := []
							for pth in pths:
								var hh := fposmod(rad_to_deg(atan2(pth[0].x, -pth[0].z)), 360.0)
								desc.append("%03d°:%.0f" % [hh, pth[1]])
							desc.sort_custom(func(x, y): return float(x.split(":")[1]) > float(y.split(":")[1]))
							print("  dbg %s at %s true %03d° best %03d°: %s  losses %s" % [tr.id, str(Vector2i(q)), fposmod(rad_to_deg(atan2(tr.p.x - rx.x, -(tr.p.z - rx.z))), 360.0), b[0], " ".join(desc.slice(0, 6)), str(RadioProp.path_losses(tr.p, rx, tr.f))])
						var snr: float = b[1] - RadioProp.noise(tr.f, night)
						if snr < 3.0: continue
						heard += 1
						var true_h := fposmod(rad_to_deg(atan2(tr.p.x - rx.x, -(tr.p.z - rx.z))), 360.0)
						esum += absf(wrapf(b[0] - true_h, -180.0, 180.0))
					line += "  %dm %d/%d heard%s" % [r, heard, tot, (" err %.0f°" % (esum / heard)) if heard > 0 else ""]
				print(line)
		get_tree().quit()
	if args.has("--towershot") or args.has("--towerview"):
		print("jakttorn: ", Jakttorn.towers.size(), " towers: ", Jakttorn.towers.map(func(t): return t.p))
		var twi := int(args[args.find("--towershot") + 1]) if args.has("--towershot") else int(args[args.find("--towerview") + 1])
		var tw: Dictionary = Jakttorn.towers[twi]
		if args.has("--towerview"):
			_tower = [twi, "up"]
			_interact("tower_up", Vector3.ZERO)
		else:
			var tf: Vector2 = tw.f
			var r := Vector2(tf.y, -tf.x)
			var e: Vector2 = tw.p + tf * 9.0 + r * 7.0
			var ey := City.ground_y(e.x, e.y) + 2.0
			free_cam = Transform3D(Basis.looking_at(Vector3(tw.p.x, tw.y + 3.0, tw.p.y) - Vector3(e.x, ey, e.y), Vector3.UP), Vector3(e.x, ey, e.y))
			player.x = e.x; player.z = e.y
			hud.visible = false
	if args.has("--zoo"):
		# the four species side by side on the mown range lane, broadside
		wildlife.frozen = true
		var xs := {"moose": 0.0, "roe": 4.5, "boar": 8.0, "hare": 10.8}
		for sp in xs:
			var an: Dictionary = {}
			for a in wildlife.animals:
				if a.sp == sp and (an.is_empty() or (a.male and not an.male) or (a.male == an.male and a.pts > an.pts)): an = a
			if an.is_empty(): continue
			var q := Vector2(Jaktbod.F.x - 8.0 + xs[sp], Jaktbod.F.y - 60.0)
			an.pos = Vector3(q.x, City.ground_y(q.x, q.y), q.y)
			an.yaw = PI * 0.5
			wildlife._place(an)
		var cpos := Vector3(Jaktbod.F.x - 2.0, City.ground_y(Jaktbod.F.x, Jaktbod.F.y - 50.0) + 1.3, Jaktbod.F.y - 50.0)
		free_cam = Transform3D(Basis.looking_at(Vector3(Jaktbod.F.x - 2.0, cpos.y - 0.6, Jaktbod.F.y - 60.0) - cpos, Vector3.UP), cpos)
		player.x = cpos.x; player.z = cpos.z
		hud.visible = false
	if args.has("--mooseshot"):
		var an: Dictionary = wildlife.nearest(args[args.find("--mooseshot") + 1] if args.size() > args.find("--mooseshot") + 1 and not args[args.find("--mooseshot") + 1].begins_with("--") else "moose", Vector3(-500, 0, 800))
		if not an.is_empty():
			var ap: Vector3 = an.pos
			# from whichever side is most open, a little above the grass
			var e := Vector2.ZERO
			var best := INF
			for k in 12:
				var side := Vector2(cos(an.yaw + k * TAU / 12.0), -sin(an.yaw + k * TAU / 12.0))
				var q := Vector2(ap.x, ap.z) + side * 11.0
				var f: float = World.forest(q.x, q.y) + World.forest((q.x + ap.x) * 0.5, (q.y + ap.z) * 0.5) + (0.3 if k % 6 != 0 else 0.0)
				if f < best: best = f; e = q
			var ey := City.ground_y(e.x, e.y) + 2.3
			free_cam = Transform3D(Basis.looking_at(ap + Vector3(0, 0.5, 0) - Vector3(e.x, ey, e.y), Vector3.UP), Vector3(e.x, ey, e.y))
			player.x = e.x; player.z = e.y; player.y = City.ground_y(e.x, e.y)
			wildlife.frozen = true
			hud.visible = false
			print("mooseshot ", an.sp, " at ", ap)
	if args.has("--cabinshot") or args.has("--cabinout"):
		inv.save_enabled = false
		inv.cabin = true
		inv.trophies = [{"sp": "moose", "name": "Älg", "score": 12, "label": "12-taggare", "where": "Ekeby"}, {"sp": "roe", "name": "Rådjur", "score": 6, "label": "6-punktare", "where": "Bolmen"},
			{"sp": "boar", "name": "Vildsvin", "score": 22.0, "label": "22 cm tusks", "where": "Skåne"}]
		inv.fish = [{"sp": "gadda", "name": "Gädda (pike)", "kg": 7.4, "where": "Bolmen", "sold": false}]
		inv.marks = {"moon": true, "lap": "1:21.4", "plate500": true, "welcome": true}
		inv.delivered = {"sheep": 5}
		Stuga.refresh(inv)
		stuga_sign.visible = false
		if args.has("--cabinshot"):
			player.x = Stuga.C.x + 1.0; player.z = Stuga.C.y + 2.2; player.y = Stuga.y; player.yaw = 0.0; player.pitch = 0.05
		else:
			player.x = Stuga.C.x + 9.0; player.z = Stuga.C.y + 16.0; player.y = City.ground_y(player.x, player.z); player.yaw = 0.5; player.pitch = -0.05
		cam.position = Vector3(player.x, player.y + Player.EYE, player.z)
	if args.has("--hyper") and fleet.hyper_car:
		_enter_car(fleet.hyper_car)
		driving.cab.ign = 2; driving.cab.gear = 3; driving.cab.parkbrake = false; driving.cab.lights = 2
		driving.cab.rpm = 7600.0
	if args.has("--ev") and fleet.electric_car:
		_enter_car(fleet.electric_car)
		driving.cab.ign = 2
		driving.cab.lights = 2
		interior.ev_display.selection = "Skagen"
		interior.ev_display.navigation.set_destination("Skagen")
		if args.has("--ev-camera"): interior.ev_display.page = 1
		if args.has("--ev-info"): interior.ev_display.page = 2
	if args.has("--drive"):
		var car := fleet.cars[0] as Vehicle
		for c in fleet.cars:
			if Vector2(c.x - player.x, c.z - player.z).length() < Vector2(car.x - player.x, car.z - player.z).length(): car = c
		_enter_car(car)
	var eo := args.find("--eyeoff")
	if eo >= 0 and driving: interior.dev_eye = Vector3(float(args[eo + 1]), float(args[eo + 2]), float(args[eo + 3]))
	if args.has("--ign") and driving:
		driving.cab.ign = 2; driving.cab.lights = 2
	_dev_auto = args.has("--autodrive")
	if _dev_auto:
		driving.cab.ign = 2; driving.cab.gear = 3; driving.cab.parkbrake = false
		driving.cab.lights = 2; driving.cab.blink = 1; driving.cab.radio = true; driving.cab.wiper = 2
	var ha := args.find("--heliat")
	if ha >= 0:
		heli.spawn = Transform3D(Basis(Vector3.UP, float(args[ha + 4])), Vector3(float(args[ha + 1]), float(args[ha + 3]), float(args[ha + 2])))
		heli.reset()
	if args.has("--heli"):
		_enter_air(heli)
		if args.has("--fly"):
			heli.cockpit.instant_run(); heli.rotor = 1.0; heli.collective = 0.62
			heli.global_position.y += 30.0; heli.landed = false
	if args.has("--plane"):
		_enter_air(plane)
		if args.has("--fly"):
			plane.cockpit.instant_run(); plane.throttle = 0.75; plane.park_brake = false
			plane.global_position += Vector3(0, 250, 0); plane.on_ground = false
			plane.vel = plane.global_basis.z * 50.0
	if args.has("--jumbo"):
		_enter_air(jumbo)
		if args.has("--fly"):
			jumbo.cockpit.instant_run()
			for k in 4: jumbo.n1[k] = 0.8; jumbo.thr[k] = 0.75
			jumbo.park_brake = false; jumbo.gear_down = false; jumbo.gear_pos = 0.0
			jumbo.global_transform = Transform3D(Basis(Vector3.UP, atan2(Airport.U.x, Airport.U.y)), Vector3(Airport.C.x - 900.0, 420.0, Airport.C.y - 200.0))
			jumbo.on_ground = false
			jumbo.vel = jumbo.global_basis.z * 125.0
			jumbo.sel_hdg = 94.0; jumbo.sel_alt = 1400.0; jumbo.sel_spd = 250.0
			jumbo.ap = true; jumbo.at = true; jumbo.vert_mode = "ALT HOLD"
	if args.has("--boat"):
		_enter_air(speedboat)
		speedboat.engine = true
		if args.has("--fly"): speedboat.throttle = 0.8
	if args.has("--ferry"):
		_board_ferry()
	if args.has("--ferrytest"):
		# run the timetable at 20 Hz for 40 simulated minutes and report groundings and calls
		var hits := 0
		var calls := []
		ferry.docked.connect(func(i): calls.append(arch.stops[i].name))
		var worst := ""
		var spots := {}
		for f in 48000:
			ferry.fly(0.05)
			var fwd := Vector3(sin(ferry.yaw), 0, cos(ferry.yaw))
			var side := Vector3(cos(ferry.yaw), 0, -sin(ferry.yaw))
			for o in [fwd * 16.5, -fwd * 16.5, side * 4.2, -side * 4.2, fwd * 9 + side * 4, fwd * 9 - side * 4, -fwd * 9 + side * 4, -fwd * 9 - side * 4]:
				var q: Vector3 = ferry.global_position + o
				if ferry.dwell <= 0.0 and City.land_y(q.x, q.z) > City.WATER_Y - 0.95:
					hits += 1
					var key := "(%d,%d)->rp%d" % [int(q.x / 25) * 25, int(q.z / 25) * 25, ferry.ri]
					spots[key] = spots.get(key, 0) + 1
					break
		print("ferrytest: calls %s, %d hull samples over land" % [str(calls), hits])
		for k in spots: print("   ", k, " x", spots[k])
	if args.has("--rocket") or args.has("--rockettest"):
		var rp := rocket.global_position
		player.x = rp.x + 5; player.z = rp.z; player.y = col.floor_y(player.x, player.z, rp.y + 1.0)
		_enter_air(rocket)
		if args.has("--rocketkeys"):
			# the real input path: I, then X, as a player would press them
			for code in ([KEY_X] if args.has("--xonly") else [KEY_I, KEY_X]):
				await get_tree().create_timer(1.5).timeout
				var ev := InputEventKey.new()
				ev.physical_keycode = code; ev.keycode = code; ev.pressed = true
				Input.parse_input_event(ev)
				await get_tree().process_frame
				var up := ev.duplicate(); up.pressed = false
				Input.parse_input_event(up)
				print("rocketkeys after %s: engine %s spool %.2f throttle %.2f flying %s aircraft %s" % [OS.get_keycode_string(code), rocket.engine, rocket.spool, rocket.throttle, flying, aircraft == rocket])
			await get_tree().create_timer(6.0).timeout
			print("rocketkeys 6 s later: alt %.1f v %.1f engine %s spool %.2f throttle %.2f on_ground %s" % [rocket.altitude(), rocket.vel.length(), rocket.engine, rocket.spool, rocket.throttle, rocket.on_ground])
		if args.has("--rockettest") or args.has("--fly"):
			# up off the pad, a pitch-over, and on up, high enough to see the planet curve
			rocket.engine = true; rocket.spool = 1.0
			var t := 0.0
			var out := ""
			rocket.bot = {"throttle": 0.8}
			while t < 160.0 and rocket.altitude() < 40000.0:
				if t > 6.0 and t < 9.0: rocket.bot = {"throttle": 0.8, "p": 0.3}
				elif t >= 9.0: rocket.bot = {"throttle": 1.0}
				rocket.fly(0.05)
				var rp2 := rocket.global_position
				player.x = rp2.x; player.y = rp2.y; player.z = rp2.z
				planet.update(0.05, rp2, cam)
				t += 0.05
				if int(t * 20) % 200 == 0: out += " %ds alt %d v %d;" % [int(t), int(rocket.altitude()), int(rocket.vel.length())]
				if args.has("--fly") and t > 8.0: break
			print("rockettest: lift-off%s; far %s, %.0f km from home" % [out, Planet.far, Planet.where(rocket.global_position).x / 1000.0])
			rocket.bot = {}
	if args.has("--planetshot"):
		# a camera anywhere on the planet: --planetshot rho_km phi alt_m yaw pitch
		var k := args.find("--planetshot")
		var rho := float(args[k + 1]) * 1000.0
		var P := Planet.pose(rho, float(args[k + 2]))
		var B := P.basis * Basis.from_euler(Vector3(float(args[k + 5]), float(args[k + 4]), 0), EULER_ORDER_YXZ)
		free_cam = Transform3D(B, P.origin + P.basis.y * (float(args[k + 3]) - Planet.SEA))
		player.x = free_cam.origin.x; player.y = free_cam.origin.y; player.z = free_cam.origin.z
		hud.visible = false
		if args.has("--noocean"): planet.patch.visible = false
	if args.has("--islandwalk"):
		# land the alien craft on an island, get out, walk up the beach
		var which: String = args[args.find("--islandwalk") + 1]
		var isl: Dictionary = {}
		for il in planet.islands.list:
			if il.name == which: isl = il
		var P: Transform3D = isl.pose
		var spot: Vector3 = P * Islands.lay(P, isl.size * 0.55, 30.0, (isl.height as Callable).call(isl.size * 0.55, 30.0) + 30.0)
		_enter_air(alien)
		alien.powered = true; alien.charge = 1.0; alien.landing = false; alien.on_ground = false
		alien.global_transform = Transform3D(P.basis, spot)
		player.x = spot.x; player.y = spot.y; player.z = spot.z
		planet.update(0.0, spot, cam)
		print("islandwalk: far %s, alien at %s, ground %.1f" % [Planet.far, alien.global_position, City.ground_y(alien.global_position.x, alien.global_position.z)])
		alien.toggle_land()
		for f in 240:
			alien.fly(1.0 / 30.0)
			var ap := alien.global_position
			player.x = ap.x; player.y = ap.y; player.z = ap.z
			planet.update(1.0 / 30.0, ap, cam)
			if alien.on_ground: break
		print("islandwalk: landed %s at %s, ground %.1f" % [alien.on_ground, alien.global_position, City.ground_y(alien.global_position.x, alien.global_position.z)])
		_toggle_car()
		print("islandwalk: on foot %s at (%.1f, %.1f, %.1f), ground %.1f" % [not flying, player.x, player.y, player.z, City.ground_y(player.x, player.z)])
		# face the middle of the island and walk a bit
		var mid: Vector3 = Planet.X * P.origin
		player.yaw = atan2(-(mid.x - player.x), -(mid.z - player.z))
		player.pitch = -0.05
		for f in 90:
			player.update(1.0 / 30.0, 1.0, 0.0, false, false, cam)
			planet.update(1.0 / 30.0, Vector3(player.x, player.y, player.z), cam)
		print("islandwalk: walked to (%.1f, %.1f, %.1f), ground %.1f, far %s" % [player.x, player.y, player.z, City.ground_y(player.x, player.z), Planet.far])
		# what the ocean shader does under the player, worked through here
		var pc := Vector3(player.x, 0, player.z)
		var tp := Planet.Xi * pc
		var ss := Planet.surface(tp)
		var oc: Vector3 = Planet.X * ((ss[0] as Vector3) - (ss[1] as Vector3) * 0.06)
		var lp := P.affine_inverse() * (ss[0] as Vector3)
		var hh: float = (isl.height as Callable).call(lp.x, lp.z)
		var node_y: float = ((isl.node as Node3D).transform * Islands.lay(P, lp.x, lp.z, hh)).y
		print("islanddbg: ocean y %.3f, island h %.2f at local (%.1f, %.1f), island mesh y %.3f, Xi.origin %s" % [oc.y, hh, lp.x, lp.z, node_y, str(Planet.Xi.origin)])
	if args.has("--jetout"):
		# the VX-1 wingborne at 600 m, flat out east across the edge of the map and on 20 km out
		var jp := Vector3(1500, 600, 300)
		player.x = jp.x; player.z = jp.z; player.y = jp.y
		_enter_air(jet)
		jet.engine = true; jet.spool = 1.0; jet.nozzle = 0.0; jet.nozzle_target = 0.0; jet.gear = false; jet.gear_pos = 0.0
		jet.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), jp)
		jet.vel = jet.global_basis.z * 220.0
		jet.throttle = 1.0
		var t := 0.0
		var log := ""
		while t < 120.0:
			jet.bot = {"up": 1.0, "ein": clampf((600.0 - jet.altitude()) * -0.004 + jet.vel.y * 0.02, -0.4, 0.4)}
			jet.fly(1.0 / 30.0)
			var p3 := jet.global_position
			player.x = p3.x; player.y = p3.y; player.z = p3.z
			planet.update(1.0 / 30.0, p3, cam)
			t += 1.0 / 30.0
			if int(t * 30) % 450 == 0: log += " %ds %.1f km alt %.0f v %.0f far %s;" % [int(t), Planet.where(p3).x / 1000.0, jet.altitude(), jet.vel.length(), Planet.far]
		print("jetout:", log, " last chart move %.1f ms" % planet._cost)
	if args.has("--ausshot"):
		# a camera over Australia: --ausshot lon lat alt yaw pitch (yaw 0 looks north)
		var k := args.find("--ausshot")
		var ct: Continent = planet.islands.continent
		var q := Continent.ll(float(args[k + 1]), float(args[k + 2]))
		_aus_cam(float(args[k + 1]), float(args[k + 2]), float(args[k + 3]), float(args[k + 4]), float(args[k + 5]))
		if args.has("--austruck"):
			# bring a road train along the Stuart Highway to just in front of the camera
			var best := 0.0
			var bd := INF
			var L: float = ct.road_len[0][ct.road_len[0].size() - 1]
			var s2 := 0.0
			while s2 < L:
				var dd: float = (ct._along(0, s2)[0] as Vector2).distance_to(q)
				if dd < bd: bd = dd; best = s2
				s2 += 20.0
			ct.trucks[0].road = 0
			ct.trucks[0].s = best - 60.0
			ct.trucks[0].dir = 1.0
			ct.trucks[0].v = 0.0
		hud.visible = args.has("--hudon")
	if args.has("--austravel"):
		_travel_far(args[args.find("--austravel") + 1])
		var ct: Continent = planet.islands.continent
		var lh3 := ct.local(Planet.to_true(Vector3(player.x, player.y, player.z)))
		var lh := Vector3(lh3.x, 0, lh3.y)
		print("austravel: far %s, player (%.1f, %.1f, %.1f) ground %.1f, alien %s ground %.1f, place %s" % [Planet.far, player.x, player.y, player.z,
			City.ground_y(player.x, player.z), alien.global_position, City.ground_y(alien.global_position.x, alien.global_position.z), ct.place(lh.x, lh.z)])
		if args.has("--ausprobe"):
			for tw in ct.towns: print("ausprobe town %s at %s r %.0f h %.1f inland %.0f natural %.1f" % [tw[0], tw[1], tw[2], tw[4], ct.inland(tw[1].x, tw[1].y), ct._natural(tw[1].x, tw[1].y)])
			var sc: Vector2 = ct.towns[0][1]
			for zz in range(-400, 800, 100):
				print("ausprobe syd z %d: inland %.0f sdf %.0f h %.1f" % [zz, ct.inland(sc.x, sc.y + zz), ct._sdf(sc.x, sc.y + zz), ct.height(sc.x, sc.y + zz)])
			var q := ct.arrive("Sydney")
			print("ausprobe sydney arrive ", q, " h ", ct.height(q.x, q.y), " inland ", ct.inland(q.x, q.y))
		if args.has("--auswalk"):
			var y0 := player.y
			for f in 300:
				player.x += 0.1; player.z -= 0.05
				var gy := City.ground_y(player.x, player.z)
				if f % 60 == 0: print("auswalk %d: ground %.2f" % [f, gy])
			print("auswalk: walked 30 m, ground from %.1f to %.1f" % [y0, City.ground_y(player.x, player.z)])
	if args.has("--ausrally"):
		# the rally car to Alice Springs, flat out into the desert, and home again
		if driving == null: _enter_car(fleet.rally_car)
		var car := driving
		interior.press("IGN", 1); interior.press("IGN", 1)
		_travel_far("Alice Springs")
		var ct: Continent = planet.islands.continent
		var t0 := Time.get_ticks_usec()
		var steps := 0
		for f in (240 if args.has("--keep") else 900):
			var st := 0.0 if f < 450 else 0.4
			fleet.drive(car, 1.0 / 30.0, 1.0, 0.0, st, f > 700 and f < 760, "D", true)
			player.x = car.x; player.y = car.y; player.z = car.z
			planet.update(1.0 / 30.0, Vector3(car.x, car.y, car.z), cam)
			steps += 1
			if f % 150 == 0:
				var lq := ct.local(Planet.to_true(Vector3(car.x, car.y, car.z)))
				printerr("ausrally %4.1fs: %.0f km/h, grip %.2f, ground %.2f car y %.2f, air %s, at %s %s" % [f / 30.0, car.v * 3.6, City.grip(car.x, car.z), City.ground_y(car.x, car.z), car.y, car.air, ct.place(lq.x, lq.y), lq])
		printerr("ausrally: %.2f ms per step, far %s" % [(Time.get_ticks_usec() - t0) / 1000.0 / steps, Planet.far])
		if not args.has("--keep"):
			_fast_travel(Vector2(City.ave_x(4) - 6, City.st_z(5)))
			printerr("ausrally home: far %s, driving %s, car at (%.0f, %.1f, %.0f), out cars %d" % [Planet.far, driving == car, car.x, car.y, car.z, _out_cars.size()])
			get_tree().quit()
	var sk := args.find("--skyshots")
	if sk >= 0:
		# pictures: freefall, the canopy, the ejection, a crash (part A or B)
		var dir := path.get_base_dir()
		var snap := func(nm: String) -> void:
			var im := get_viewport().get_texture().get_image()
			if im:
				im.save_png(dir.path_join(nm + ".png"))
				printerr("saved ", nm)
		var frames := func(n: int) -> void:
			for f in n: await get_tree().process_frame
		var part: String = args[sk + 1]
		var base := Vector3(City.ave_x(1), 0.0, City.st_z(2) + 300.0)
		if part == "A":
			sky.start_freefall(base + Vector3(0, 900, 0), Vector3(0, -50, 8), 0.4)
			skydiving = true
			player.pitch = -0.25
			await frames.call(30)
			await snap.call("sky_freefall")
			sky.toggle_view()
			await frames.call(6)
			await snap.call("sky_fpv")
			sky.toggle_view()
			sky.pull()
			await frames.call(14)
			await snap.call("sky_opening")
			await frames.call(30)
			player.pitch = 0.1
			drive_look = 0.6
			await frames.call(4)
			await snap.call("sky_canopy")
		elif part == "B":
			# the VX-1 at 300 m over the airport, out
			_enter_air(jet)
			jet.global_transform = Transform3D(Basis(Vector3.UP, 1.4), Vector3(Airport.C.x - 300.0, 320.0, Airport.C.y + 200.0))
			jet.on_ground = false; jet.engine = true; jet.spool = 1.0; jet.nozzle = 0.0; jet.nozzle_target = 0.0
			jet.vel = jet.global_basis.z * 90.0
			await frames.call(3)
			_exit_air()
			drive_look = 2.6
			player.pitch = 0.25
			await frames.call(5)
			await snap.call("sky_eject")
			await frames.call(12)
			await snap.call("sky_eject2")
			skydiving = false
			sky._finish()
		if part == "B" or part == "C":
			# a Cessna into the ground, in front of us
			var boom_at := Vector3(Airport.C.x + 200.0, 0.0, Airport.C.y + 60.0)
			boom_at.y = City.ground_y(boom_at.x, boom_at.z)
			var off := Vector3(-95, 14, -80) if part == "C" else Vector3(-160, 25, -140)
			free_cam = Transform3D(Basis.looking_at(-off.normalized() + Vector3(0, 0.12, 0), Vector3.UP), boom_at + off)
			await frames.call(3)
			_on_exploded(boom_at, 1.0, Color(0.92, 0.92, 0.9))
			Engine.time_scale = 1.0
			await frames.call(3)
			await snap.call("kaboom1")
			printerr("kaboom age ", (fx.get_child(fx.get_child_count() - 1) as Kaboom).age)
			await frames.call(9)
			await snap.call("kaboom2")
			printerr("kaboom age ", (fx.get_child(fx.get_child_count() - 1) as Kaboom).age)
			Engine.time_scale = 3.0
			await frames.call(14)
			await snap.call("kaboom3")
			printerr("kaboom age ", (fx.get_child(fx.get_child_count() - 1) as Kaboom).age)
		get_tree().quit()
		return
	if args.has("--alientest"):
		_enter_air(alien)
		alien.powered = true; alien.charge = 1.0; alien.landing = false; alien.on_ground = false
		alien.global_position += Vector3(0, 8000, 0)
		alien.bot = {"u": -1.0}
		for f in 6:
			var y0: float = alien.global_position.y
			var ts := 0.0
			while ts < 3.0:
				await get_tree().process_frame
				ts += get_process_delta_time()
			printerr("alientest: y %.0f -> %.0f in %.1f s, vel.y %.1f, far %s" % [y0, alien.global_position.y, ts, alien.vel.y, Planet.far])
		alien.bot = {}
		_exit_air()
		printerr("alientest bail: skydiving %s, alien occupied %s, flying %s" % [skydiving, alien.occupied, flying])
		await get_tree().process_frame
		sky.state = Skydiver.OFF
		skydiving = false
		# the speedboat, out on open water at speed: F gets you over the side
		_enter_air(speedboat)
		speedboat.global_position = Vector3(City.ave_x(1), City.WATER_Y, City.st_z(2) + 900.0)
		var cnt := 0
		while City.land_y(speedboat.global_position.x, speedboat.global_position.z) > City.WATER_Y - 3.0 and cnt < 60:
			speedboat.global_position.z += 50.0; cnt += 1
		speedboat.v = 14.0
		speedboat.throttle = 0.7
		await get_tree().process_frame
		printerr("boattest before: v %.1f land_y %.1f at %s" % [speedboat.v, City.land_y(speedboat.global_position.x, speedboat.global_position.z), speedboat.global_position.round()])
		_exit_air()
		for f in 10: await get_tree().process_frame
		printerr("boattest: flying %s, skydiving %s, swimming %s, player y %.1f" % [flying, skydiving, player.swimming, player.y])
		get_tree().quit()
		return
	if args.has("--transect"):
		var tl := []
		for tx in range(1300, 1640, 20): tl.append("%d:%.1f/%.1f" % [tx, City.land_y(tx, -900.0), City.ground_y(tx, -900.0)])
		printerr("transect z=-900: ", " ".join(tl))
		tl = []
		for tz in range(-1600, -1240, 20): tl.append("%d:%.1f/%.1f" % [tz, City.land_y(1200.0, tz), City.ground_y(1200.0, tz)])
		printerr("transect x=1200: ", " ".join(tl))
		printerr("abo box: ", City.north.town.box if City.north.town else null)
		get_tree().quit()
		return
	var dkv := args.find("--dkviews")
	if dkv >= 0:
		# views of Denmark for checking: --dkviews DIR FIRST LAST [FRAMES]
		var dkv_dir: String = args[dkv + 1]
		var dkv_names: PackedStringArray = String(args[dkv + 2]).split(",")
		var dkv_n := int(args[dkv + 3]) if args.size() > dkv + 3 and args[dkv + 3].is_valid_int() else 14
		hud.visible = false
		cam.far = 4500.0
		var dkv_list := [
			["oresund", Vector3(-1625, 34, 2540), Vector3(-1560, 12, 2640)],
			["nyhavn", Vector3(-2166, 6.5, 2556), Vector3(-2250, 5.0, 2561)],
			["cph_air", Vector3(-1960, 140, 2380), Vector3(-2300, 0, 2640)],
			["stroget", Vector3(-2300, 3.6, 2575), Vector3(-2366, 4.5, 2600)],
			["fyn_cycle", Vector3(-4875, 0, 3232), Vector3(-4965, 0, 3335)],
			["skagen", Vector3(-5500, 35, 300), Vector3(-5660, 0, 500)],
			["storebaelt", Vector3(-3880, 45, 2790), Vector3(-3910, 12, 2925)],
			["funen_isles", Vector3(-4480, 45, 3660), Vector3(-4660, 0, 3860)],
			["mons_klint", Vector3(-1880, 25, 3760), Vector3(-2040, 15, 3760)],
			["tivoli", Vector3(-2400, 45, 2830), Vector3(-2462, 5, 2745)],
			["copenhill", Vector3(-1880, 60, 2620), Vector3(-1965, 40, 2525)],
			["westcoast", Vector3(-7180, 25, 2400), Vector3(-7050, 5, 2600)],
			["odense", Vector3(-4740, 60, 2930), Vector3(-4800, 0, 3030)],
			["roskilde_fields", Vector3(-2760, 22, 2600), Vector3(-2900, 5, 2520)],
			["bornholm", Vector3(470, 70, 3950), Vector3(600, 20, 4100)],
			["vesterbro", Vector3(-2640, 0, 2694), Vector3(-2560, 0, 2686)],
			["midtown", Vector3(City.ave_x(4) - 6.0, 0, City.st_z(5) + 2.0), Vector3(City.ave_x(4) - 6.0, 0, City.st_z(5) - 80.0)],
			["farm", Vector3(0, 0, 0), Vector3(0, 0, 0)],
			["kronborg", Vector3(-2140, 30, 1700), Vector3(-2215, 10, 1745)],
			["romo", Vector3(-7050, 25, 4650), Vector3(-7250, 3, 4725)],
			["aarhus", Vector3(-5520, 45, 2120), Vector3(-5620, 5, 2200)],
			["summer", Vector3(0, 0, 0), Vector3(0, 0, 0)],
		]
		for dkv_v: Array in dkv_list:
			if not dkv_v[0] in dkv_names and dkv_names[0] != "all": continue
			if dkv_v[0] == "farm" or dkv_v[0] == "summer":
				# look at the first farm / summer house from 40 m off
				for f in denmark.D.features:
					if f.k == ("farm" if dkv_v[0] == "farm" else "summerhouse"):
						dkv_v[2] = Vector3(f.x, 0, f.z)
						dkv_v[1] = Vector3(f.x + 45.0, 18.0, f.z + 35.0)
						break
			var dkv_p: Vector3 = dkv_v[1]
			var dkv_t: Vector3 = dkv_v[2]
			if dkv_p.y < 1.0: dkv_p.y = City.ground_y(dkv_p.x, dkv_p.z) + 2.2
			if dkv_t.y < 1.0: dkv_t.y = City.ground_y(dkv_t.x, dkv_t.z) + 1.0
			if dkv_v[0] == "map": cam.far = 6000.0
			free_cam = Transform3D(Basis.looking_at(dkv_t - dkv_p, Vector3.UP), dkv_p)
			player.x = dkv_p.x; player.z = dkv_p.z; player.y = City.ground_y(dkv_p.x, dkv_p.z) + 0.1
			var dkv_t0 := 0
			for dkv_f in dkv_n:
				if dkv_f == dkv_n - 4: dkv_t0 = Time.get_ticks_msec()
				await get_tree().process_frame
			print("  view %s: %.0f ms a frame" % [dkv_v[0], (Time.get_ticks_msec() - dkv_t0) / 4.0])
			var dkv_img := get_viewport().get_texture().get_image()
			if dkv_img: dkv_img.save_png(dkv_dir.path_join("dk_%s.png" % dkv_v[0]))
			print("  view ", dkv_v[0], " saved")
		get_tree().quit()
		return
	var lk := args.find("--looks")
	if lk >= 0:
		# the same views in each of the four looks, for choosing
		var lk_dir := path.get_base_dir()
		var lk_mat := (post.get_child(0) as ColorRect).material as ShaderMaterial
		post.visible = true
		var lk_views := [["norway", -1150.0, -985.0, 1.9, 0.02], ["midtown", City.ave_x(3) + 6.0, City.st_z(5) + 2.0, PI, -0.03], ["fyrisstad", -560.0, 1420.0, 2.4, 0.0]]
		for vw in lk_views:
			player.x = vw[1]; player.z = vw[2]; player.y = col.floor_y(vw[1], vw[2], 400.0)
			player.yaw = vw[3]; player.pitch = vw[4]
			for f in 25: await get_tree().process_frame
			for look in 5:
				lk_mat.set_shader_parameter("look", look)
				for f in 3: await get_tree().process_frame
				var lim := get_viewport().get_texture().get_image()
				if lim: lim.save_png(lk_dir.path_join("look_%s_%d.png" % [vw[0], look]))
			printerr("looks: ", vw[0])
		get_tree().quit()
		return
	var dmt := args.find("--demontest")
	if dmt >= 0:
		var dm_dir := path.get_base_dir()
		var dm_wait := func(sec: float) -> void:
			var t0 := 0.0
			while t0 < sec:
				await get_tree().process_frame
				t0 += get_process_delta_time()
		var dm_shot := func(nm: String) -> void:
			if not args.has("shots"): return
			var im := get_viewport().get_texture().get_image()
			if im: im.save_png(dm_dir.path_join(nm + ".png"))
		inv.add("demon_heart")
		player.x = City.ave_x(3) + 6.0; player.z = City.st_z(5) + 2.0; player.y = City.CURB
		player.yaw = PI; player.pitch = -0.05
		inv.hold("demon_heart")
		await dm_wait.call(0.6)
		await dm_shot.call("demon_hold")
		gear.press(MOUSE_BUTTON_LEFT, true)
		await dm_wait.call(0.8)
		printerr("demontest: active %s, held '%s', t %.0f" % [demon.active, inv.held, demon.t_left])
		await dm_shot.call("demon_ground")
		Input.action_press("jump")
		await dm_wait.call(3.0)
		printerr("demontest climb: flying %s, y %.1f, vy %.1f" % [demon.flying, player.y, demon.vel.y])
		await dm_shot.call("demon_climb")
		Input.action_release("jump")
		Input.action_press("forward")
		player.pitch = 0.0
		await dm_wait.call(3.0)
		printerr("demontest glide: y %.1f, vy %.1f, speed %.1f" % [player.y, demon.vel.y, Vector2(demon.vel.x, demon.vel.z).length()])
		await dm_shot.call("demon_glide")
		player.pitch = -0.7
		await dm_wait.call(1.5)
		printerr("demontest dive: y %.1f, speed %.1f" % [player.y, demon.vel.length()])
		player.pitch = 0.6
		await dm_wait.call(1.2)
		printerr("demontest pull up: y %.1f, vy %.1f" % [player.y, demon.vel.y])
		Input.action_release("forward")
		player.pitch = 0.0
		_demon_claw()
		await dm_wait.call(0.15)
		await dm_shot.call("demon_claw")
		demon.t_left = 0.05
		Input.action_press("jump")
		await dm_wait.call(0.3)
		Input.action_release("jump")
		printerr("demontest end: active %s, skydiving %s, heart recharge %.0f, y %.1f" % [demon.active, skydiving, demon.recharge, player.y])
		get_tree().quit()
		return
	var ivt := args.find("--invtest")
	if ivt >= 0:
		for k in ["rod", "licence", "rifle", "rangefinder", "windmeter", "carbine", "pistol", "bat", "klubba", "kofot", "receiver", "boot", "crown", "bicycle"]: inv.add(k)
		inv.add("ammo", 27); inv.add("ammo308", 40); inv.add("ammo9", 51); inv.add("meat_moose", 186); inv.add("meat_hare", 4)
		printerr("invtest bar: %s" % [inv.bar])
		printerr("invtest grid: %s" % [inv.grid.slice(0, 20)])
		inv_ui.open()
		# drag the boot onto key 3 (refused: you can't hold it), the bat onto key 1, key 2 back into the grid
		var bi := inv.grid.find("boot")
		printerr("invtest boot on bar allowed: %s" % inv_ui.can_bar("boot"))
		inv_ui.move({"kind": "grid", "i": inv.grid.find("bat"), "id": "bat"}, "bar", 0)
		inv_ui.move({"kind": "bar", "i": 1, "id": inv.bar[1]}, "grid", 30)
		inv_ui.move({"kind": "grid", "i": bi, "id": "boot"}, "grid", 35)
		printerr("invtest after: bar %s, boot at %d" % [inv.bar, inv.grid.find("boot")])
		inv.hold("bat")
		inv_ui.show_details("carbine")
		for f in 20: await get_tree().process_frame
		var im0 := get_viewport().get_texture().get_image()
		if im0: im0.save_png(path.get_base_dir().path_join("inv.png"))
		inv_ui.close()
		hotbar.flash()
		hotbar._t = 1000.0
		for f in 10: await get_tree().process_frame
		var im1 := get_viewport().get_texture().get_image()
		if im1: im1.save_png(path.get_base_dir().path_join("hotbar.png"))
		get_tree().quit()
		return
	var gw := args.find("--gearwing")
	if gw >= 0:
		var g_dir := path.get_base_dir()
		var g_wait := func(sec: float) -> void:
			var t0 := 0.0
			while t0 < sec:
				await get_tree().process_frame
				t0 += get_process_delta_time()
		var g_shot := func(nm: String) -> void:
			if not args.has("shots"): return
			var im := get_viewport().get_texture().get_image()
			if im: im.save_png(g_dir.path_join(nm + ".png"))
		inv.add("licence"); inv.add("carbine"); inv.add("ammo308", 40); inv.add("pistol"); inv.add("ammo9", 50)
		player.x = City.ave_x(3) + 5.0; player.z = City.st_z(4) + 3.0; player.y = City.CURB
		player.yaw = PI * 0.5; player.pitch = 0.05
		var g_hits := []
		gear.hit.connect(func(r: Dictionary): g_hits.append([r.get("kind", ""), snappedf(r.get("dist", 0.0), 0.1)]))
		for gun in ([] if args.has("wing") else ["carbine", "pistol"]):
			inv.hold(gun)
			await g_wait.call(0.5)
			await g_shot.call("gun_%s_hip" % gun)
			gear.aiming = true
			await g_wait.call(0.6)
			await g_shot.call("gun_%s_aim" % gun)
			for k in 6:
				gear.press(MOUSE_BUTTON_LEFT, true)
				await g_wait.call(0.15)
				if k == 0: await g_shot.call("gun_%s_fire" % gun)
			await g_wait.call(0.6)
			printerr("gearwing %s: mag %d, hits %s, hint '%s'" % [gun, gear.mag, g_hits, ""])
			g_hits.clear()
			gear.aiming = false
			gear.key(KEY_R)
			await g_wait.call(2.0)
			printerr("gearwing %s reloaded: mag %d, box %d" % [gun, gear.mag, inv.count(Gear.GUNS[gun].ammo)])
		inv.hold("")
		await g_wait.call(0.3)
		# the wingsuit: out at 2500 m over Norway, wings out, hands off, then a dive and a swoop
		var wp := Vector3(-1800.0, 2500.0, -400.0)
		sky.start_freefall(wp, Vector3(0, -10, 0), PI * 0.5)
		skydiving = true
		await g_wait.call(2.0)
		sky.toggle_wings()
		await g_wait.call(6.0)
		await g_shot.call("wingsuit_glide")
		var a0 := sky.pos
		await g_wait.call(8.0)
		var a1 := sky.pos
		var hd := Vector2(a1.x - a0.x, a1.z - a0.z).length()
		printerr("gearwing wingsuit glide: %.0f m across, %.0f m down in 8 s: %.2f:1, %d km/h" % [hd, a0.y - a1.y, hd / maxf(a0.y - a1.y, 0.1), int(sky.vel.length() * 3.6)])
		Input.action_press("forward")
		await g_wait.call(5.0)
		Input.action_release("forward")
		await g_shot.call("wingsuit_dive")
		printerr("gearwing wingsuit dive: %d km/h, sink %d km/h" % [int(sky.vel.length() * 3.6), int(-sky.vel.y * 3.6)])
		Input.action_press("back")
		await g_wait.call(3.0)
		Input.action_release("back")
		printerr("gearwing wingsuit swoop: %d km/h, climbing %.1f m/s, alt %d m" % [int(sky.vel.length() * 3.6), sky.vel.y, int(sky.agl())])
		sky.pull()
		await g_wait.call(4.0)
		printerr("gearwing pulled: state %d, %d km/h" % [sky.state, int(sky.vel.length() * 3.6)])
		get_tree().quit()
		return
	var rt := args.find("--roomtest")
	if rt >= 0:
		# every room: in by a door of its kind, a look round, a walk, out again
		var r_dir := path.get_base_dir()
		var r_counts := {}
		for d in Interiors.doors: r_counts[d.kind] = r_counts.get(d.kind, 0) + 1
		printerr("roomtest: doors %s, cave at %s" % [r_counts, cave_at.round()])
		var r_only: String = args[rt + 1] if rt + 1 < args.size() and not args[rt + 1].begins_with("--") else ""
		var r_wait := func(sec: float) -> void:
			var t0 := 0.0
			while t0 < sec:
				await get_tree().process_frame
				t0 += get_process_delta_time()
		var r_views := {"flat0": [[1.0, 1.4, PI + 0.35, -0.1], [6.0, 7.5, PI * 0.5 + 0.4, -0.15]], "flat1": [[1.2, 1.2, PI + 0.5, -0.12]],
			"bar": [[1.5, 1.5, PI + 0.6, -0.08], [7.5, 9.5, 0.4, -0.1]], "villa0": [[1.2, 1.2, PI + 0.55, -0.12], [3.5, 4.5, PI * 1.5 - 0.3, -0.1]],
			"villa1": [[1.2, 1.4, PI + 0.6, -0.1]], "sauna": [[3.0, 2.5, PI + 0.9, -0.1], [7.6, 6.0, PI * 0.5 + 0.2, -0.3]], "cave": [[0.0, 1.6, PI, -0.05]]}
		for kind in ["flat0", "flat1", "bar", "villa0", "villa1", "sauna", "cave"]:
			if r_only != "" and kind not in r_only.split(","): continue
			var di := -1
			for r_i in Interiors.doors.size():
				if Interiors.doors[r_i].kind == kind: di = r_i; break
			if di < 0:
				printerr("roomtest: no door for ", kind)
				continue
			var dd: Dictionary = Interiors.doors[di]
			if args.has("shots") and kind in ["bar", "villa0", "sauna", "cave"]:
				var bk: Vector3 = (dd.p as Vector3) + (dd.out as Vector3) * (6.0 if kind == "cave" else 3.5)
				player.x = bk.x; player.z = bk.z; player.y = col.floor_y(bk.x, bk.z, dd.p.y + 2.0)
				player.yaw = atan2((dd.out as Vector3).x, (dd.out as Vector3).z)
				player.pitch = 0.08
				await r_wait.call(1.2)
				var dim := get_viewport().get_texture().get_image()
				if dim: dim.save_png(r_dir.path_join("door_%s.png" % kind))
			player.x = dd.p.x; player.z = dd.p.z; player.y = col.floor_y(dd.p.x, dd.p.z, dd.p.y + 1.5)
			await r_wait.call(0.2)
			var r_near := interiors.door_near(Vector3(player.x, player.y, player.z))
			_door = di
			_interact("door", Vector3(player.x, player.y, player.z))
			await r_wait.call(0.6)
			var rr: Dictionary = interiors.rooms[kind]
			var o: Vector3 = rr.o
			var r_k := 0
			for vw in r_views[kind]:
				if kind == "cave":
					# walk the tunnel to the chamber: put you near its end, looking in
					var cpt: Vector3 = rr.chamber
					var pth: PackedVector2Array = rr.path
					var last: Vector2 = pth[pth.size() - 3]
					player.x = last.x; player.z = last.y
					player.yaw = atan2(-(cpt.x - last.x), -(cpt.z - last.y))
					player.pitch = -0.12
				else:
					player.x = o.x + vw[0]; player.z = o.z + vw[1]
					player.yaw = vw[2]; player.pitch = vw[3]
				player.y = col.floor_y(player.x, player.z, o.y + 1.0)
				await r_wait.call(0.5)
				if rt + 2 < args.size() and args.has("shots"):
					var im := get_viewport().get_texture().get_image()
					if im: im.save_png(r_dir.path_join("room_%s_%d.png" % [kind, r_k]))
				r_k += 1
			for pk in pickups.list:
				if pk.room != kind: continue
				var pp: Vector3 = pk.p
				player.x = pp.x - 2.2; player.z = pp.z - 1.2; player.y = col.floor_y(player.x, player.z, pp.y + 1.0)
				player.yaw = atan2(-(pp.x - player.x), -(pp.z - player.z)); player.pitch = -0.25
				await r_wait.call(0.6)
				if args.has("shots"):
					var pim := get_viewport().get_texture().get_image()
					if pim: pim.save_png(r_dir.path_join("pickup_%s.png" % pk.kind))
				player.x = pp.x; player.z = pp.z
				await r_wait.call(0.3)
				printerr("roomtest pickup %s in %s: have it %s, note '%s'" % [pk.kind, kind, inv.has(pk.kind), _note])
				if pk.kind == "bat":
					inv.hold("bat")
					await r_wait.call(0.3)
					player.x = o.x + 13.0; player.z = o.z + 10.4; player.yaw = atan2(0.0, -1.0) + PI; player.pitch = 0.0
					await r_wait.call(0.3)
					gear.press(MOUSE_BUTTON_LEFT, true)
					await r_wait.call(0.25)
					if args.has("shots"):
						var sim := get_viewport().get_texture().get_image()
						if sim: sim.save_png(r_dir.path_join("swing.png"))
					await r_wait.call(0.6)
					printerr("roomtest swing: mode %s, swing %.2f" % [gear.mode, gear.swing])
					inv.hold("")
			# walk straight ahead for a second: the walls must hold
			var p0 := Vector3(player.x, player.y, player.z)
			Input.action_press("forward")
			await r_wait.call(1.5)
			Input.action_release("forward")
			var p1 := Vector3(player.x, player.y, player.z)
			var inside_ok: bool = absf(p1.y - o.y) < 1.5
			printerr("roomtest %s: door seen %s, in at %s, walked %.1f m, still inside %s, hint '%s'" % [kind, r_near == di, (p0 - o).round(), p0.distance_to(p1), inside_ok, interiors.hint(p1)])
			if kind == "cave":
				var rd: Dictionary = interiors.rooms["cave"].reads[1]
				player.x = rd.p.x; player.z = rd.p.z
				var r_w := _interaction(Vector3(player.x, player.y, player.z))
				printerr("roomtest cave: by the altar F does '%s'" % r_w)
			var ex: Vector3 = rr.exit
			player.x = ex.x; player.z = ex.z
			var w2 := _interaction(Vector3(player.x, player.y, player.z))
			_interact(w2, Vector3(player.x, player.y, player.z))
			await r_wait.call(0.3)
			printerr("roomtest %s: '%s' -> outside at %s (door %s), inside '%s', cull %d" % [kind, w2, Vector3(player.x, player.y, player.z).round(), (dd.p as Vector3).round(), interiors.inside, cam.cull_mask])
		get_tree().quit()
		return
	if args.has("--istest") and iceland and iceland.ok:
		# Iceland's vehicles: a Super Jeep and an ordinary car through the same F-road ford; a trilla
		# out of her harbour; the snowmobile on Vatnajökull; the humpbacks over ten minutes
		var ford := []
		for r in iceland.roads:
			if r.kind != "track" or not ford.is_empty(): continue
			var pts: PackedVector2Array = r.pts
			for k in range(20, pts.size() - 20):
				var rv := iceland.river_at(pts[k].x, pts[k].y)
				if not is_nan(rv) and City.water_depth(pts[k].x, pts[k].y) > 0.6:
					ford = [r, k]
					break
		if not ford.is_empty():
			var fr: Dictionary = ford[0]
			var fk: int = ford[1]
			var fp: PackedVector2Array = fr.pts
			printerr("istest: the ford on %s at %s, %.2f m deep" % [fr.name, fp[fk], City.water_depth(fp[fk].x, fp[fk].y)])
			var testers := []
			for c in fleet.own_models:
				if c.jeep: testers.append(c); break
			testers.append(fleet.cars[0])
			for car in testers:
				car.x = fp[fk - 18].x; car.z = fp[fk - 18].y
				car.yaw = atan2(fp[fk - 17].x - fp[fk - 18].x, fp[fk - 17].y - fp[fk - 18].y)
				car.y = City.ground_y(car.x, car.z); car.v = 0.0; car.vs = 0.0; car.w = 0.0
				var run := true
				var drowned_at := -1.0
				var maxd := 0.0
				var tgt := fk - 16
				for f in 1200:
					while tgt < fp.size() - 1 and fp[tgt].distance_to(Vector2(car.x, car.z)) < 6.0: tgt += 1
					var want := atan2(fp[tgt].x - car.x, fp[tgt].y - car.z)
					var err := wrapf(want - car.yaw, -PI, PI)
					fleet.drive(car, 1.0 / 30.0, 0.6 if car.v < 7.0 else 0.0, 0.0, clampf(err * 3.0, -1, 1), false, "D", run)
					var ws := City.water_surface(car.x, car.z)
					if not is_nan(ws): maxd = maxf(maxd, ws - car.y)
					if car.drowned and run:
						run = false
						drowned_at = f / 30.0
					if tgt >= fk + 16: break
				printerr("istest: %s: got %s the ford (%d of %d points), deepest %.2f m, %s" % ["Super Jeep" if car.jeep else "sedan", "through" if tgt >= fk + 16 else "stuck in", tgt - (fk - 18), 34, maxd,
					("engine drowned after %.1f s" % drowned_at) if drowned_at >= 0.0 else "engine still running"])
		for bus in fleet.own_models:
			if not bus.bus: continue
			var b0 := Vector2(bus.x, bus.z)
			var bumps := 0
			for f in 450:
				if fleet.drive(bus, 1.0 / 30.0, 1.0, 0.0, 0.0, false, "D", true) > 2.0: bumps += 1
			printerr("istest: the Strætó went %.0f m in 15 s, %.0f km/h, %d bumps" % [Vector2(bus.x, bus.z).distance_to(b0), absf(bus.v) * 3.6, bumps])
		if is_rides:
			for b in is_rides.rides:
				if not b is Boat: continue
				var p0: Vector3 = b.global_position
				b.engine = true
				b.bot = Vector2(1.0, 0.0)
				for f in 900: b.fly(1.0 / 30.0)
				printerr("istest: %s (%s) went %.0f m in 30 s, %.1f kn, fuel %.2f" % [b.title_s, b.kind, Vector2(b.global_position.x - p0.x, b.global_position.z - p0.z).length(), b.knots(), b.fuel])
				b.bot = Vector2.INF
				b.engine = false
				b.v = 0.0
			var states := {}
			var dives := 0
			var breaches := 0
			var cam_p := Vector3.ZERO
			for f in 6000:
				var w0: Dictionary = is_rides.whales[0]
				cam_p = Vector3(w0.pos.x, 0, w0.pos.y)
				var before := []
				for w in is_rides.whales: before.append(w.state)
				is_rides._whale_step(0.1, cam_p)
				for wi in is_rides.whales.size():
					var w: Dictionary = is_rides.whales[wi]
					states[w.state] = states.get(w.state, 0) + 1
					if w.state != before[wi] and w.state == "dive": dives += 1
					if w.state != before[wi] and w.state == "breach": breaches += 1
			printerr("istest: whales over 10 min: %s, %d dives, %d breaches" % [states, dives, breaches])
			for am in is_rides.rides:
				if not am is Amphibian: continue
				var p0: Vector3 = am.global_position
				am.engine = true
				am.bot = Vector2(1.0, 0.0)
				var floated := -1.0
				var turn_t := 0.0
				var nb := 0
				for f in 1800:
					# (a helmsman of sorts: back off and turn away when it bumps a berg)
					if am.bumps > nb:
						nb = am.bumps
						turn_t = 3.0
					turn_t -= 1.0 / 30.0
					am.bot = Vector2(-0.6, 1.0) if turn_t > 1.5 else (Vector2(0.8, 1.0) if turn_t > 0.0 else Vector2(1.0, 0.0))
					am.fly(1.0 / 30.0)
					if am.afloat and floated < 0.0: floated = f / 30.0
				printerr("istest: amphibian: afloat after %.1f s, %.0f m out in 60 s, %.1f km/h, %d bumps (%s), y %.2f (water %.2f), from %s" % [floated, Vector2(am.global_position.x - p0.x, am.global_position.z - p0.z).length(), am.speed_kmh(), am.bumps, am.why, am.global_position.y, City.WATER_Y, p0])
				am.bot = Vector2(-1.0, 0.0)
				for f in 300: am.fly(1.0 / 30.0)
				am.bot = Vector2.INF
		if is_rides:
			for h in is_rides.rides:
				if not h is Horse: continue
				printerr("istest: horse %s: animations %s" % [h.horse_name, h.anim.get_animation_list() if h.anim else "none"])
				for lv in [Horse.WALK, Horse.MID, Horse.CANTER, Horse.PACE]:
					h.reset()
					var p0: Vector3 = h.global_position
					h.bot = Vector2(lv, 0.0)
					h.breath = 1.0
					for f in 300: h.fly(1.0 / 30.0)
					printerr("istest:   %s: %.0f m in 10 s (%.1f km/h), playing %s at x%.2f, %d refusals" % [h.gait, Vector2(h.global_position.x - p0.x, h.global_position.z - p0.z).length(), h.speed_kmh(), h.anim.current_animation if h.anim else "-", h.anim.speed_scale if h.anim else 0.0, h.refusals])
				h.bot = Vector2.INF
				h.reset()
			var fold: Rettir = is_rides.rettir
			var skj = null
			for h in is_rides.rides:
				if h is Horse and h.horse_name == "Skjóni": skj = h
			if fold and skj:
				# a scripted rider: round behind the flock, then push it at the gate
				var t_in := -1.0
				for f in 9000:
					var mid := Vector2.ZERO
					var out := 0
					for sh in fold.sheep:
						if not sh.penned: mid += sh.p; out += 1
					if out == 0:
						t_in = f / 30.0
						break
					mid /= out
					var gate: Vector2 = fold.c + fold.gate_dir * Rettir.RING
					var away: Vector2 = (mid - gate).normalized()
					var spread := 0.0
					for sh in fold.sheep:
						if not sh.penned: spread = maxf(spread, sh.p.distance_to(mid))
					var target: Vector2 = mid + away * (16.0 + spread * 0.6)
					var hp := Vector2(skj.global_position.x, skj.global_position.z)
					# (go round them, not through: if the flock's between, swing out to the side)
					if (hp - mid).dot(away) < 0.0 and hp.distance_to(mid) < 40.0:
						target = mid + Vector2(-away.y, away.x) * 35.0 * signf(Vector2(-away.y, away.x).dot(hp - mid) + 0.01)
					var to := target - hp
					var err := wrapf(atan2(to.x, to.y) - skj.yaw, -PI, PI)
					var lv := Horse.CANTER if to.length() > 40.0 else (Horse.MID if to.length() > 8.0 else Horse.WALK)
					skj.bot = Vector2(lv, clampf(-err * 2.0, -1.0, 1.0) * -1.0)
					skj.fly(1.0 / 30.0)
					fold.update(1.0 / 30.0, [hp], Vector3(hp.x, 0, hp.y), false)
					if f % 600 == 0: printerr("istest:   round-up t=%d s: %d of %d in, flock middle %.0f m from the gate, spread %.0f m; rider %.0f m from the flock, %.0f from its mark, %s, %d refusals (%s) at %s" % [f / 30, fold.penned, Rettir.N, mid.distance_to(gate), spread, hp.distance_to(mid), to.length(), skj.gait, skj.refusals, skj.last_why, hp])
				printerr("istest: round-up: %d of %d sheep in the réttir%s" % [fold.penned, Rettir.N, (" after %.0f s" % t_in) if t_in >= 0.0 else " after 5 min"])
				skj.bot = Vector2.INF
				skj.reset()
		if is_rides and is_rides.norrona:
			var nr: Norrona = is_rides.norrona
			var t_sea := 0.0
			var arrivals := []
			var minw := INF
			for f in 30 * 60 * 25:
				var was: String = nr.state
				nr.fly(1.0 / 30.0)
				if nr.state == "sea":
					t_sea += 1.0 / 30.0
					if f % 30 == 0:
						var gp := nr.global_position
						minw = minf(minw, City.water_depth(gp.x, gp.z))
				if was != "port" and nr.state == "port": arrivals.append("%s after %.0f s at sea" % [nr.ports[nr.at].name, t_sea])
				if arrivals.size() >= 2: break
			printerr("istest: Norröna: %s; the shallowest water under her %.1f m" % [arrivals, minw])
		if planet and planet.airliners:
			for pl in planet.airliners.planes:
				if pl.get("liv", "") != "ÍSFLUG": continue
				var cumv: PackedFloat32Array = pl.cum
				var best := INF
				var near_at := Vector3.ZERO
				for k in 400:
					pl.s = cumv[cumv.size() - 1] * k / 400.0
					var xf: Transform3D = planet.airliners.true_xf(pl)
					var d := Vector2(xf.origin.x + 7500.0, xf.origin.z + 2650.0).length()
					if d < best: best = d; near_at = xf.origin
				printerr("istest: the Icelandic airliner: a %.0f km round, %.0f min; nearest Reykjavík %.0f m off at %.0f m up" % [cumv[cumv.size() - 1] / 1000.0, cumv[cumv.size() - 1] / pl.v / 60.0, best, near_at.y])
		if is_rides:
			# through main's own way in and out, as F does
			if is_rides.norrona:
				for f in 30 * 60 * 30:
					if is_rides.norrona.state == "port": break
					is_rides.norrona.fly(1.0 / 30.0)
			for r in is_rides.rides:
				if not (r is Horse or r is Norrona): continue
				var at_p: Vector3 = r.global_position if r is Horse else Vector3(r.ports[r.at].gang.x, 0, r.ports[r.at].gang.y)
				player.x = at_p.x; player.z = at_p.z; player.y = City.ground_y(at_p.x, at_p.z)
				var me := Vector3(player.x, player.y, player.z)
				var found = is_rides.near(me)
				if found != r:
					printerr("istest: F by %s finds %s" % [r.get("horse_name") if r is Horse else "the Norröna", found])
					continue
				_enter_air(r)
				var ct: Transform3D = r.camera_transform(false, 0.0, 0.0)
				var eye_up := ct.origin.y - City.ground_y(ct.origin.x, ct.origin.z)
				chase = true
				_exit_air()
				printerr("istest: %s: mounted %s, first-person eye %.2f m up, got off: %s" % [r.get("horse_name") if r is Horse else "Norröna", r.occupied == false, eye_up, aircraft == null])
		for sl in sleds:
			if not iceland.contains(sl.global_position.x, sl.global_position.z): continue
			var p0: Vector3 = sl.global_position
			sl.engine = true
			sl.bot = Vector2(1.0, 0.0)
			for f in 300:
				sl.fly(1.0 / 30.0)
			printerr("istest: snowmobile on Vatnajökull went %.0f m in 10 s (on snow: %s), %.0f km/h" % [Vector2(sl.global_position.x - p0.x, sl.global_position.z - p0.z).length(), sl.snowy(sl.global_position.x, sl.global_position.z), sl.speed_kmh()])
			sl.bot = Vector2.INF
		get_tree().quit()
		return
	var trt := args.find("--traffictest")
	if trt >= 0:
		# two minutes of the Nordic traffic round x z: how often two cars' bodies overlap, how many
		# turn onto another road, how many are left standing
		var trf_at := Vector3(float(args[trt + 1]), 0.0, float(args[trt + 2]))
		var trf_far := Vector3(1e6, 0.0, 1e6)
		var trf_over := 0
		var trf_pairs := {}
		var trf_steps := int(args[trt + 3]) if args.size() > trt + 3 and args[trt + 3].is_valid_int() else 1200
		var trf_roads := PackedInt32Array()
		for c in nordic.cars: trf_roads.append(c.road)
		var trf_turns := 0
		var trf_wait := PackedFloat32Array()
		trf_wait.resize(nordic.cars.size())
		var trf_wmax := 0.0
		var trf_t0 := Time.get_ticks_msec()
		printerr("traffictest: start, %d cars" % nordic.cars.size())
		for step in trf_steps:
			nordic.animate(1.0 / 30.0, trf_far, trf_at)
			if step == 30: printerr("traffictest: 30 steps in %d ms" % (Time.get_ticks_msec() - trf_t0))
			for trf_ci in nordic.cars.size():
				var trf_c: Dictionary = nordic.cars[trf_ci]
				if trf_c.near and trf_c.v < 0.5:
					trf_wait[trf_ci] += 1.0 / 30.0
					trf_wmax = maxf(trf_wmax, trf_wait[trf_ci])
				else: trf_wait[trf_ci] = 0.0
				if trf_roads[trf_ci] != nordic.cars[trf_ci].road:
					trf_turns += 1
					trf_roads[trf_ci] = nordic.cars[trf_ci].road
			if step % 3 != 0: continue
			var vis := []
			for c in nordic.cars:
				var cp: Vector3 = (c.node as Node3D).global_position
				if c.near and Vector2(cp.x - trf_at.x, cp.z - trf_at.z).length() < 500.0: vis.append(c)
			for a in vis.size():
				for b in range(a + 1, vis.size()):
					# (two passing each other in their own lanes of one road aren't touching)
					if vis[a].road == vis[b].road and vis[a].dir != vis[b].dir: continue
					var pa: Vector3 = (vis[a].node as Node3D).global_position
					var pb: Vector3 = (vis[b].node as Node3D).global_position
					var lim: float = (vis[a].len + vis[b].len) * 0.25 + 1.0
					if Vector2(pa.x - pb.x, pa.z - pb.z).length() < lim and absf(pa.y - pb.y) < 2.5:
						trf_over += 1
						var pk := "%d/%d" % [vis[a].node.get_instance_id(), vis[b].node.get_instance_id()]
						trf_pairs[pk] = Vector3(pa.x, pa.y, pa.z).round()
		var trf_near := 0
		var trf_still := 0
		for c in nordic.cars:
			if c.near and Vector2((c.node as Node3D).global_position.x - trf_at.x, (c.node as Node3D).global_position.z - trf_at.z).length() < 500.0:
				trf_near += 1
				if c.v < 0.5: trf_still += 1
		printerr("traffictest at %s: %d cars within 500 m, %d standing at the end, %d turns onto another road (all), %d overlapping frames (%d pairs), longest wait %.1f s" % [trf_at, trf_near, trf_still, trf_turns, trf_over, trf_pairs.size(), trf_wmax])
		for pk in trf_pairs.keys().slice(0, 8): printerr("    overlap at %s" % trf_pairs[pk])
		get_tree().quit()
		return
	var nt := args.find("--nordictest")
	if nt >= 0:
		# where the Nordic cars ride compared with the ground under them; then a look along a road
		var n_errs := []
		var n_worst := 0.0
		for k in range(0, nordic.cars.size(), 3):
			var n_c: Dictionary = nordic.cars[k]
			var n_r: Dictionary = nordic.roads[n_c.road]
			var n_i := nordic._seek(n_r.cum, n_c.s, 0)
			var n_at := nordic._at(n_r, n_c.s, n_i)
			var n_p2: Vector2 = n_at[0]
			var n_gy := col.floor_y(n_p2.x, n_p2.y, float(n_at[2]) + 2.0)
			var n_e: float = float(n_at[2]) - n_gy
			n_errs.append(n_e)
			n_worst = maxf(n_worst, absf(n_e))
		n_errs.sort()
		printerr("nordictest: %d cars, %d roads; height above floor: median %.2f, 5%% %.2f, 95%% %.2f, n_worst %.1f" % [nordic.cars.size(), nordic.roads.size(), n_errs[n_errs.size() / 2], n_errs[n_errs.size() / 20], n_errs[n_errs.size() * 19 / 20], n_worst])
		var n_pick: int = int(args[nt + 1]) if nt + 1 < args.size() and args[nt + 1].is_valid_int() else 0
		var n_c0: Dictionary = nordic.cars[n_pick]
		var n_r0: Dictionary = nordic.roads[n_c0.road]
		var n_at0 := nordic._at(n_r0, n_c0.s, nordic._seek(n_r0.cum, n_c0.s, 0))
		var n_q0: Vector2 = n_at0[0]
		var n_d0: Vector2 = n_at0[1]
		var n_side := Vector2(-n_d0.y, n_d0.x)
		var n_stand: Vector2 = n_q0 - n_d0 * 30.0 * n_c0.dir + n_side * 9.0
		player.x = n_stand.x; player.z = n_stand.y; player.y = col.floor_y(n_stand.x, n_stand.y, float(n_at0[2]) + 3.0)
		player.yaw = atan2(-n_d0.x * float(n_c0.dir), -n_d0.y * float(n_c0.dir)) + 0.35
		player.pitch = -0.08
		for f in 40: await get_tree().process_frame
		# look at the nearest car that's a good distance off
		var n_best: Node3D = null
		var n_bd := 1e9
		for n_cc in nordic.cars:
			var n_nd: Node3D = n_cc.node
			if not n_nd.visible: continue
			var n_dd := n_nd.global_position.distance_to(Vector3(player.x, player.y, player.z))
			if n_dd > 14.0 and n_dd < n_bd: n_bd = n_dd; n_best = n_nd
		if n_best:
			# stand at the verge ahead of it, and look back at it coming
			var n_fw := n_best.global_basis.z
			var n_rt := n_best.global_basis.x
			var n_sp := n_best.global_position + n_fw * 16.0 - n_rt * 6.5
			player.x = n_sp.x; player.z = n_sp.z; player.y = col.floor_y(n_sp.x, n_sp.z, n_best.global_position.y + 3.0)
			var n_rel := n_best.global_position - Vector3(player.x, player.y + 1.7, player.z)
			player.yaw = atan2(-n_rel.x, -n_rel.z)
			player.pitch = atan2(n_rel.y, Vector2(n_rel.x, n_rel.z).length())
			printerr("nordictest: looking at a car %.0f m off" % n_bd)
		await get_tree().process_frame
		await get_tree().process_frame
		printerr("nordictest: %d near you, at %s" % [nordic.near_count, Vector3(player.x, player.y, player.z).round()])
		var n_im := get_viewport().get_texture().get_image()
		if n_im: n_im.save_png(path)
		get_tree().quit()
		return
	var wt := args.find("--webtest")
	if wt >= 0:
		# Q held in Midtown: lines, swings, flying, landing; and pictures in third person
		var dir2 := path.get_base_dir()
		var wsnap := func(nm: String) -> void:
			if not (wt + 1 < args.size() and args[wt + 1] == "shots"): return
			var im := get_viewport().get_texture().get_image()
			if wt + 1 < args.size() and args[wt + 1] == "shots" and im:
				im.save_png(dir2.path_join(nm + ".png"))
				printerr("saved ", nm)
		var wwait := func(sec: float) -> void:
			var t0 := 0.0
			while t0 < sec:
				await get_tree().process_frame
				t0 += get_process_delta_time()
		player.x = City.ave_x(2) + 6.0; player.z = City.st_z(3) + 1.0; player.y = City.CURB
		player.yaw = PI * 0.5; player.pitch = 0.05
		third = true
		await wwait.call(2.5)
		await wsnap.call("third_idle")
		Input.action_press("forward")
		Input.action_press("run")
		await wwait.call(0.9)
		await wsnap.call("third_run")
		Input.action_release("run")
		player.pitch = 0.25
		_dev_q = 1
		var hi := 0.0
		for k in 8:
			await wwait.call(0.5)
			hi = maxf(hi, player.y)
			printerr("webtest %.1fs: state %d y %.1f v %.1f anchor %s lines %d" % [k * 0.5 + 0.5, web.state, player.y, web.vel.length(), web.anchor.round(), web.lines_shot])
			if k == 3: await wsnap.call("web_swing")
		_dev_q = 0
		await wwait.call(0.3)
		await wsnap.call("web_fly")
		_dev_q = 1
		await wwait.call(1.2)
		_dev_q = 0
		var tt := 0.0
		while web.active() and tt < 15.0:
			await get_tree().process_frame
			tt += get_process_delta_time()
		Input.action_release("forward")
		printerr("webtest: top %.1f m/s, highest %.0f m, landed %s at %s after %.1f s, freefall %s" % [web.top_speed, hi, not web.active(), Vector3(player.x, player.y, player.z).round(), tt, skydiving])
		get_tree().quit()
		return
	if args.has("--skytest"):
		# 1: a jump from 1500 m with hands off (the AAD has to save it); 2: out of the Cessna in
		# flight, which flies on and crashes; 3: the VX-1's seat; 4: out of a car at 90 km/h
		var booms := []
		for v in [heli, plane, jumbo, jet]: v.exploded.connect(func(p, sz, _tn): booms.append([p, sz]))
		var run := func(label: String, secs: float) -> void:
			var last := -1
			var tt := 0.0
			while tt < secs and skydiving:
				await get_tree().process_frame
				tt += get_process_delta_time()
				if sky.state != last:
					printerr("skytest %s %5.1fs: state %d at alt %.0f agl %.0f, v %.1f (down %.1f)" % [label, tt, sky.state, sky.pos.y, sky.agl(), sky.vel.length(), -sky.vel.y])
					last = sky.state
			printerr("skytest %s: %s after %.1f s, at %s" % [label, "down and up" if not skydiving else "STILL GOING", tt, Vector3(player.x, player.y, player.z).round()])
		Engine.time_scale = 4.0
		var p0 := Vector3(City.ave_x(2) + 60.0, 1500.0, City.st_z(3) + 400.0)
		sky.start_freefall(p0, Vector3(0, 0, 0), 0.0)
		skydiving = true
		await run.call("jump", 120.0)
		# the Cessna, in the air
		_enter_air(plane)
		plane.cockpit.instant_run(); plane.throttle = 0.75; plane.park_brake = false
		plane.global_position += Vector3(0, 300, 0); plane.on_ground = false
		plane.vel = plane.global_basis.z * 50.0
		for f in 10: await get_tree().process_frame
		_exit_air()
		printerr("skytest bail: skydiving %s, plane occupied %s" % [skydiving, plane.occupied])
		await run.call("bail", 120.0)
		var tw := 0.0
		while tw < 60.0 and booms.is_empty():
			await get_tree().process_frame
			tw += get_process_delta_time()
		printerr("skytest cessna: %s" % ("KABOOM at %s" % str(booms[0][0].round()) if not booms.is_empty() else "no crash yet, at %s v %.0f" % [plane.global_position.round(), plane.vel.length()]))
		# the VX-1's seat
		booms.clear()
		_enter_air(jet)
		jet.global_transform = Transform3D(Basis(), jet.global_position + Vector3(0, 400, 0))
		jet.on_ground = false; jet.engine = true; jet.spool = 1.0; jet.nozzle = 0.0; jet.nozzle_target = 0.0
		jet.vel = jet.global_basis.z * 120.0
		for f in 5: await get_tree().process_frame
		_exit_air()
		await run.call("eject", 120.0)
		tw = 0.0
		while tw < 60.0 and booms.is_empty():
			await get_tree().process_frame
			tw += get_process_delta_time()
		printerr("skytest vx-1: %s" % ("KABOOM at %s" % str(booms[0][0].round()) if not booms.is_empty() else "no crash yet, at %s" % jet.global_position.round()))
		# out of a car at 90
		var car := fleet.cars[0] as Vehicle
		_enter_car(car)
		car.v = 25.0
		_exit_car()
		await run.call("car", 30.0)
		tw = 0.0
		while tw < 20.0 and not _runaways.is_empty():
			await get_tree().process_frame
			tw += get_process_delta_time()
		printerr("skytest runaway car: %s, v %.1f" % ["stopped" if _runaways.is_empty() else "still rolling", car.v])
		Engine.time_scale = 1.0
		get_tree().quit()
		return
	if args.has("--airtest"):
		var A := air_traffic
		printerr("airtest: loop %.0f s, %d points, second jumbo %.0f s behind" % [A.period, A.pts.size(), A.planes[1].off])
		var last := ""
		var t := 0.0
		while t < A.period:
			var st := A._at(t)
			var p: Vector3 = st[0]
			var tag := "air" if p.y > 0.5 else ("stand" if Vector2(p.x, p.z).distance_to(A.STAND2) < 3.0 else ("runway" if absf(p.z) < 5.0 else "taxi"))
			if st[2] == 1: tag = "pushback"
			if st[3] == 1: tag = "hidden"
			if tag != last:
				printerr("airtest   %4.0f s: %s at u %.0f v %.0f alt %.0f" % [t, tag, p.x, p.z, p.y])
				last = tag
			t += 1.0
		var near := 1e9
		t = 0.0
		while t < A.period:
			var a := A._at(t)
			var b := A._at(fmod(t + A.planes[1].off, A.period))
			if a[0].y < 60.0 and b[0].y < 60.0 and a[3] == 0 and b[3] == 0:
				near = minf(near, Vector2(a[0].x, a[0].z).distance_to(Vector2(b[0].x, b[0].z)))
			t += 0.5
		for tt in [121.0, 132.0, 250.0]:
			A._t = tt
			A._place(0.0)
			printerr("airtest   at %.0f s the first is at %s (runway frame %s), the second at %s" % [tt, A.planes[0].node.global_position, Airport.local(A.planes[0].node.global_position.x, A.planes[0].node.global_position.z), Airport.local(A.planes[1].node.global_position.x, A.planes[1].node.global_position.z)])
		printerr("airtest: closest the two come on the ground: %.0f m; %s" % [near, "PASS" if near > 70.0 else "FAIL"])
		var L := planet.airliners
		var tot := 0.0
		for pl in L.planes: tot += (pl.cum as PackedFloat32Array)[(pl.cum as PackedFloat32Array).size() - 1]
		printerr("airtest: %d airliners on the airways, routes %.0f km in all" % [L.planes.size(), tot / 1000.0])
		for pl in L.planes:
			var T: Transform3D = L.true_xf(pl)
			printerr("airtest   liner at rho %.0f alt %.0f" % [Planet.surface(T.origin)[2], pl.alt])
		get_tree().quit()
		return
	if args.has("--jumbotest"):
		var J := jumbo
		J.toast.connect(func(t): printerr("jumbotest   [toast] ", t, " at ", Airport.local(J.global_position.x, J.global_position.z)))
		var lg := func(tag: String): printerr("jumbotest %s: %s, IAS %d kt, alt %d ft, hdg %03d trk %03d, bank %.0f, vs %+d fpm, n1 %.2f, gear %.1f flaps %d, ap %s %s/%s, at %s" % [tag,
			"ground" if J.on_ground else "air", int(J.ias_kt()), int(J.altitude_ft()), int(J.hdg()), int(J.track()), rad_to_deg(J._bank()), int(J.vs_fpm()), J.n1[0], J.gear_pos, Jumbo.FLAPS[J.flap_i], J.ap, J.lat_mode, J.vert_mode, J.at])
		var step := func(n: int):
			for f in n:
				J.fly(1.0 / 30.0)
				planet.update(1.0 / 30.0, J.global_position, cam)
		# taxi out to 09's threshold, lined up
		var th := Airport.w(-Airport.HL + 40.0, 0.0)
		J.global_transform = Transform3D(Basis(Vector3.UP, atan2(Airport.U.x, Airport.U.y)), Vector3(th.x, Airport.y0, th.y))
		_enter_air(J)
		J.cockpit.instant_run()
		J.park_brake = false; J.flap_i = 4
		for k in 4: J.n1[k] = 0.25
		J.bot = {"t": 1.0}
		var x0 := J.global_position
		var lifted := 0.0
		var rot_t := 0.0
		for f in 1800:
			if J.ias_kt() > 138.0 or rot_t > 0.0:
				rot_t += 1.0 / 30.0
				J.bot["e"] = -0.6 if rot_t < 4.0 else (-0.12 if J.vs_fpm() < 2000.0 else 0.0)     # keep it climbing
			step.call(1)
			if not J.on_ground and lifted == 0.0:
				lifted = Vector2(J.global_position.x - x0.x, J.global_position.z - x0.z).length()
				lg.call("lift-off after %d m" % int(lifted))
			if not J.on_ground and J.altitude() > 120.0 and J.gear_down: J.gear_down = false
			if J.altitude() > 300.0 and f % 30 == 0 and J.flap_i > 0: J.flap_i -= 1
			if J.altitude() > 400.0: break
		J.bot = {"t": 0.9}
		step.call(300)
		lg.call("climbing")
		# the autopilot: heading 180, 8000 ft, 280 kt
		J.bot = {"x": 1}
		J.sel_hdg = 180.0; J.sel_alt = 8000.0; J.sel_vs = 2500.0; J.sel_spd = 280.0
		J.cockpit.press("AT", 1); J.sel_spd = 280.0
		J.cockpit.press("AP", 1)
		for k in 8:
			step.call(30 * 20)
			lg.call("A/P t+%ds" % ((k + 1) * 20))
		# hands off with the stabiliser: knock it into a bank, let go
		J.ap = false
		J.bot = {"a": 0.8}
		step.call(90)
		lg.call("rolled")
		J.bot = {"x": 1}
		step.call(30 * 15)
		lg.call("stab, 15 s hands off")
		step.call(30 * 30)
		lg.call("stab, 45 s hands off")
		# the take-off case: climbing hard, full thrust, let go: it should level off
		J.bot = {"e": -0.5, "t": 1.0}
		step.call(30 * 6)
		lg.call("pulled up")
		J.bot = {"t": 1.0}
		step.call(30 * 40)
		lg.call("let go at full thrust, 40 s")
		J.stab = false
		J.flap_i = 0
		J.bot = {"t": 0.6}
		step.call(30 * 40)
		lg.call("stab off, flaps up, 40 s")
		J.stab = true
		# an approach to 27: 3 km out on the centre line, 160 m up, gear down, flaps 30
		planet.go_home()
		J.bot = {"x": 1}
		var ap0 := Airport.w(Airport.HL + 2500.0, 0.0)
		var yaw27 := atan2(-Airport.U.x, -Airport.U.y)
		J.global_transform = Transform3D(Basis(Vector3.UP, yaw27) * Basis(Vector3.RIGHT, -0.05), Vector3(ap0.x, Airport.y0 + 133.0, ap0.y))
		J.vel = -Vector3(Airport.U.x, 0, Airport.U.y) * 74.0 + Vector3(0, -3.5, 0)
		J.gear_down = true; J.gear_pos = 1.0; J.flap_i = 6; J.flap_pos = 1.0; J.spoiler_arm = true; J.autobrake = 4
		J.sel_hdg = fposmod(Airport.runway_hdg() + 180.0, 360.0); J.lat_mode = "HDG SEL"
		J.sel_alt = -2000.0; J.sel_vs = 750.0; J.vert_mode = "V/S"; J.ap = true
		J.at = true; J.sel_spd = 145.0
		J.cockpit.press("AP", 1); J.cockpit.press("AP", 1)
		J.ap = true
		var landed := false
		var t27 := Airport.w(Airport.HL, 0.0)
		for f in 30 * 90:
			var ag: float = J.altitude()
			if not J.on_ground and ag < 11.0 and J.ap:
				J.ap = false; J.at = false
				J.bot = {"t": 0.0, "e": 0.0}
			if not J.on_ground and not J.ap and J.bot.has("e"):
				# the flare: ease the sink to about 200 fpm
				J.bot["e"] = -clampf((-1.0 - J.vel.y) * 0.35, -0.6, 0.6)
			step.call(1)
			if f % 150 == 0 and not landed:
				var tp := Planet.to_true(J.global_position)
				var dl := Airport.local(tp.x, tp.z)
				lg.call("approach %d m from 27, %d m off, %d m up" % [int(dl.x - Airport.HL), int(dl.y), int(J.altitude())])
			if J.on_ground and not landed:
				landed = true
				var tp2 := Planet.to_true(J.global_position)
				var d := Airport.local(tp2.x, tp2.z)
				lg.call("touchdown %d m past 27's threshold, %d m off the centre line" % [int(Airport.HL - d.x), int(d.y)])
				J.bot = {"t": 0.0}
				J.reverse = true
				for k in 4: J.thr[k] = 0.6
			if landed and J.vel.length() < 15.0 and J.reverse:
				J.reverse = false
				for k in 4: J.thr[k] = 0.0
			if landed and J.vel.length() < 0.5: break
		var tp3 := Planet.to_true(J.global_position)
		var dd := Airport.local(tp3.x, tp3.z)
		lg.call("stopped %d m past 27's threshold (runway %d m)" % [int(Airport.HL - dd.x), int(2 * Airport.HL)])
		get_tree().quit()
	if args.has("--austrucktest"):
		var ct: Continent = planet.islands.continent
		printerr("austrucktest: %d solids, %d landmarks" % [ct.n_solids, ct.landmarks.size()])
		_travel_far("Alice Springs")
		var tk: Vehicle = _out_cars[0]
		printerr("austrucktest: truck at (%.1f, %.1f, %.1f), me at (%.1f, %.1f), ground there %.1f" % [tk.x, tk.y, tk.z, player.x, player.z, City.ground_y(tk.x, tk.z)])
		_enter_car(tk)
		var bumps := 0
		for f in 1200:
			var st := 0.0 if f < 450 else (0.5 if f < 700 else 0.0)
			var b := fleet.drive(tk, 1.0 / 30.0, 1.0, 0.0, st, false, "D", true)
			if b > 0.0: bumps += 1
			player.x = tk.x; player.y = tk.y; player.z = tk.z
			planet.update(1.0 / 30.0, Vector3(tk.x, tk.y, tk.z), cam)
			if f % 150 == 0:
				var last: Vector3 = tk.t_pos[2]
				var lq := ct.local(Planet.to_true(Vector3(tk.x, tk.y, tk.z)))
				printerr("austrucktest %4.1fs: %.0f km/h, yaw %.0f, trailer yaws %.0f/%.0f/%.0f, last trailer %.1f m behind, ground %.1f y %.1f, at %s" % [f / 30.0, tk.v * 3.6,
					rad_to_deg(tk.yaw), rad_to_deg(tk.t_yaw[0]), rad_to_deg(tk.t_yaw[1]), rad_to_deg(tk.t_yaw[2]), Vector2(last.x - tk.x, last.z - tk.z).length(), City.ground_y(tk.x, tk.z), tk.y, ct.place(lq.x, lq.y)])
		printerr("austrucktest: %d bumps" % bumps)
		# a building in town: is it solid?
		var hit := 0
		var tries := 0
		for lm in ct.landmarks:
			if lm[0] == "Telegraph Station" or lm[0] == "Parliament House" or lm[0] == "Sydney Opera House":
				var c: Vector2 = lm[1]
				tries += 1
				if ct.solid_true(ct.pose * ct._lay(c.x, c.y, ct.height(c.x, c.y) + 1.0), 1.0, 0.3): hit += 1
		printerr("austrucktest: landmark buildings solid %d of %d" % [hit, tries])
		get_tree().quit()
	if args.has("--sighttest"):
		var ct: Continent = planet.islands.continent
		for I in AusLand.ISLES:
			var c: Vector2 = I[0]
			printerr("sighttest island %s: height %.1f in the middle, inland %.0f" % [I[4], ct.height(c.x, c.y), ct.inland(c.x, c.y)])
		var bc: Vector2 = AusLand.BAYS[0][0]
		printerr("sighttest Wineglass Bay: height %.1f in the middle" % ct.height(bc.x, bc.y))
		for nm in [["Wilpena ring", AusLand.WILPENA + Vector2(1050, 0)], ["Wilpena floor", AusLand.WILPENA], ["Kings plateau", AusLand.KINGS + Vector2(500, -300)], ["Bungle", AusLand.BUNGLE], ["Mitchell top", AusLand.MITCHELL + Vector2(0, -300)], ["Mitchell foot", AusLand.MITCHELL + Vector2(0, 400)], ["Sisters plateau", AusLand.SISTERS + Vector2(0, -200)], ["Jamison Valley", AusLand.SISTERS + Vector2(0, 500)], ["Hazards", AusLand.HAZARDS]]:
			var q: Vector2 = nm[1]
			printerr("sighttest %s: height %.0f, called %s" % [nm[0], ct.height(q.x, q.y), ct.place(q.x, q.y)])
		printerr("sighttest: %d pois, %d landmarks, %d animals" % [ct.pois.size(), ct.landmarks.size(), ct.sights.animals.size()])
		get_tree().quit()
	if args.has("--groundbench"):
		# how long a ground lookup costs: at home, out at sea, on the continent
		var ct: Continent = planet.islands.continent
		for wh in [["home", Vector3(100, 0, 100)], ["sea", Planet.at(60000.0, 2.0)[0]], ["australia", ct.pose * ct._lay(0.0, 0.0, 0.0)]]:
			var T: Vector3 = wh[1]
			planet.go_home()
			player.x = T.x; player.y = T.y; player.z = T.z
			planet.update(0.0, T, cam)
			var t0 := Time.get_ticks_usec()
			for gi in 1000: City.ground_y(player.x + gi * 0.37, player.z - gi * 0.21)
			printerr("groundbench %s: %.1f us per lookup (far %s)" % [wh[0], (Time.get_ticks_usec() - t0) / 1000.0, Planet.far])
		get_tree().quit()
	if args.has("--planettest"):
		# round the world in the alien craft's warp: out east from the map, all the way round,
		# home again from the west; the chart's moves, the islands' ground, the sun
		_enter_air(alien)
		alien.powered = true; alien.charge = 1.0; alien.landing = false; alien.on_ground = false
		alien.global_position = Vector3(1500, 300, 300)
		alien.yaw = PI * 0.5
		alien.warp = true; alien.warp_k = 1.0
		var t := 0.0
		var moves := 0
		planet.recentered.connect(func(_d): moves += 1)
		var log := []
		var was_far := false
		var left := false
		while t < 3000.0:
			alien.bot = {"f": 1.0}
			alien.fly(0.1)
			var ap := alien.global_position
			player.x = ap.x; player.y = ap.y; player.z = ap.z
			planet.update(0.1, ap, cam)
			tod.step(0.1)
			t += 0.1
			if Planet.far != was_far:
				was_far = Planet.far
				log.append("%.0fs %s at %s" % [t, "out" if was_far else "home", str(Vector2i(Planet.where(ap)))])
				if was_far: left = true
				elif left: break
			if int(t * 10) % 600 == 0:
				var w := Planet.where(ap)
				log.append("%.0fs rho %.1f km phi %.2f, chart (%d, %d, %d), alt %.0f, sun %.2f" % [t, w.x / 1000.0, w.y, ap.x, ap.y, ap.z, planet.alt, tod.sun.global_basis.z.y])
		for l in log: print("planettest ", l)
		print("planettest: %d chart moves in %.0f s; home %s at (%.0f, %.0f)" % [moves, t, not Planet.far, alien.global_position.x, alien.global_position.z])
		get_tree().quit()
	if args.has("--alien"):
		var ap := alien.global_position
		player.x = ap.x + 12; player.z = ap.z; player.y = City.ground_y(player.x, player.z)
		_enter_air(alien)
		if args.has("--fly"):
			alien.powered = true; alien.charge = 1.0
			alien.bot = {"u": 1.0}      # Space alone lifts it off
			for f in 20: alien.fly(1.0 / 30.0)
			alien.bot = {"u": 0.3}
			for f in 30: alien.fly(1.0 / 30.0)
			alien.bot = {"f": 0.5}
			for f in 180:
				alien.fly(1.0 / 30.0)
				if f % 30 == 0: print("  alien out: alt %.1f at (%.0f, %.0f)" % [alien.altitude(), alien.global_position.x, alien.global_position.z])
			alien.bot = {"u": 1.0, "f": 1.0}
			for f in 150: alien.fly(1.0 / 30.0)
			if args.has("--warp"):
				alien.toggle_warp()
				print("alien dev warp: ", alien.warp)
				alien.bot = {"f": 1.0}
				for f in 60: alien.fly(1.0 / 30.0)
			alien.bot = {}
			print("alien dev fly: alt %.0f, speed %.0f, at (%.0f, %.0f)" % [alien.altitude(), alien.vel.length(), alien.global_position.x, alien.global_position.z])
	if args.has("--jet"):
		var jp := jet.global_position
		player.x = jp.x + 4; player.z = jp.z; player.y = City.ground_y(player.x, player.z)
		_enter_air(jet)
		if args.has("--fly"):
			jet.engine = true; jet.spool = 1.0
			jet.bot = {"up": 1.0}
			for f in 300: jet.fly(1.0 / 30.0)
			jet.bot = {"ain": 0.7, "ein": 0.5}
			for f in 60: jet.fly(1.0 / 30.0)
			print("jet dev fly: alt %.0f, bank %.2f, on ground %s" % [jet.altitude(), jet._bank(), jet.on_ground])
	if args.has("--hypertest") and fleet.hyper_car:
		# straight up 7th Ave and on up Road 51: full throttle, report the speed every 2 s
		var hc: Vehicle = fleet.hyper_car
		hc.x = City.ave_x(4) - 4.0; hc.z = City.ZMAX - 20.0; hc.yaw = PI
		var out := ""
		for f in 900:
			fleet.drive(hc, 1.0 / 60.0, 1.0, 0.0, 0.0, false, "D", true)
			if f % 120 == 119: out += "%ds %d km/h  " % [(f + 1) / 60, int(hc.v * 3.6)]
		print("hypertest: ", out, " at (%.0f, %.0f)" % [hc.x, hc.z])
	if args.has("--jettest"):
		_jet_test()
	if args.has("--train"):
		player.x = -453.5; player.z = -262.0; player.y = City.ground_y(player.x, player.z)
		_enter_air(train)
		if args.has("--fly"):
			train.pant_up = true; train.pant = 1.0; train.breaker = true; train.lights = true
			train.bot = 0.8
			for f in 600: train.fly(1.0 / 30.0)
	if xf41 and args.has("--xf41apron"):
		# (pictures: out on the apron, facing the runway)
		var ap := Hrafnsnes.at(Hrafnsnes.JA, 120.0)
		var nn := Hrafnsnes.n()
		xf41.global_transform = Transform3D(Basis(Vector3.UP, atan2(-nn.x, -nn.y)), Vector3(ap.x, City.ground_y(ap.x, ap.y), ap.y))
	if xf41 and (args.has("--xf41") or args.has("--xf41test")):
		_enter_air(xf41)
		if args.has("--xf41test"):
			_xf41_test()
		elif args.has("--fly"):
			var uu := Hrafnsnes.u()
			var p0 := Hrafnsnes.at(-120.0, 0.0)
			xf41.global_transform = Transform3D(Basis(Vector3.UP, atan2(uu.x, uu.y)), Vector3(p0.x, Hrafnsnes.ry + 380.0, p0.y))
			xf41.engine = true; xf41.power = true; xf41.boot_t = 9.0; xf41.spool = 1.0; xf41.throttle = 0.7
			xf41.vel = xf41.global_basis.z * 170.0; xf41.on_ground = false; xf41.gear = false; xf41.gear_pos = 0.0
		elif args.has("--power"):
			xf41.power = true; xf41.boot_t = 9.0; xf41.engine = true; xf41.spool = 1.0
		if args.has("--xf41clicks"):
			# every switch in the cockpit: can the eye reach it past the others, and does it do something
			var ck: XF41Cockpit = xf41.cockpit
			ck.visible = true
			var eye: Vector3 = ck.global_transform * XF41Cockpit.PILOT_EYE
			var reach := 0
			var hidden := []
			var acts := {}
			for c in ck.controls:
				var tgt: Vector3 = (c.node as Node3D).global_transform * (c.center as Vector3)
				var h := ck.pick(eye, (tgt - eye).normalized(), 1.4)
				if not h.is_empty() and h.act == c.act: reach += 1
				else: hidden.append(c.act)
				acts[c.act] = true
			var before := [xf41.assist, xf41.lights, xf41.landing_on, ck.night, ck.page, xf41.weapon, xf41.cam_mode, ck.int_lt, xf41.canopy_want]
			for a in acts.keys():
				if a in ["PWR", "START", "FIRE", "GEAR"]: continue
				ck.press(a, 1)
			var after := [xf41.assist, xf41.lights, xf41.landing_on, ck.night, ck.page, xf41.weapon, xf41.cam_mode, ck.int_lt, xf41.canopy_want]
			var changed := 0
			for k in before.size(): if before[k] != after[k]: changed += 1
			print("xf41clicks: %d controls (%d kinds), %d reachable from the seat%s; pressing them changed %d of %d watched states" % [ck.controls.size(), acts.size(), reach, (", not: %s" % [hidden]) if hidden.size() else "", changed, before.size()])
	if args.has("--gripen") or args.has("--gripentest"):
		var gp := gripen.global_position
		player.x = gp.x + 4.0; player.z = gp.z; player.y = City.ground_y(player.x, player.z)
		_enter_air(gripen)
		if args.has("--gripentest") or args.has("--fly"):
			# lined up on 09, full afterburner, rotate at 220 km/h, climb out
			gripen.global_transform = Transform3D(Basis(Vector3.UP, atan2(Airport.U.x, Airport.U.y)), Airport.w3(-Airport.HL + 40.0, 0.0, City.ground_y(Airport.w(-Airport.HL + 40.0, 0.0).x, Airport.w(-Airport.HL + 40.0, 0.0).y)))
			gripen.engine = true; gripen.spool = 1.0; gripen.throttle = 1.0
			var gt := 0.0
			var g_rot := -1.0
			var g_off := -1.0
			var g_roll := 0.0
			var g0 := gripen.global_position
			while gt < 40.0:
				var kmh := gripen.speed_kmh()
				var ein := 0.0
				if kmh > 220.0 and gripen.on_ground: ein = -0.8
				if not gripen.on_ground: ein = clampf((0.2 - asin(gripen.global_basis.z.y)) * -3.0, -1.0, 1.0)
				if gt > 22.0: gripen.gear = false
				gripen.bot = {"up": 1.0, "ein": ein}
				gripen.fly(1.0 / 30.0)
				gt += 1.0 / 30.0
				if g_rot < 0.0 and ein < 0.0: g_rot = gt
				if g_off < 0.0 and not gripen.on_ground:
					g_off = gt
					g_roll = Vector2(gripen.global_position.x - g0.x, gripen.global_position.z - g0.z).length()
				if args.has("--fly") and not args.has("--gripentest") and gt > 14.0: break
			print("gripentest: rotate at %.1f s, airborne at %.1f s after %.0f m, after %.0f s: %.0f km/h, %.0f m up, %.1f G, gear %s, burner %s" % [g_rot, g_off, g_roll, gt, gripen.speed_kmh(), gripen.altitude(), gripen.gload, "down" if gripen.gear else "up", gripen.burner])
			gripen.bot = {}
	if args.has("--assetview"):
		# every model in assets/models/iceland in a row on a Danish field, for a look at them
		var av_x := -3112.0
		var av_names := ["turf_house", "fish_rack", "horse_chestnut", "horse_black", "horse_grey", "sheep_white", "sheep_black", "cairn", "lava_moss_0", "lava_moss_1", "lava_moss_2", "lava_bare", "basalt_columns", "geyser_rim", "iceberg_0", "iceberg_1",
			"puffin", "lupines", "fishing_boat", "fishing_boat_red", "sun_voyager", "iron_house_0", "iron_house_1", "iron_house_2", "iron_house_3", "dc3_wreck", "humpback"]
		for av_n in av_names:
			var av_mesh := ModelLib.asset("res://assets/models/iceland/%s.glb" % av_n)
			if av_mesh == null: continue
			var av_w := av_mesh.get_aabb().size.x
			var av_mi := MeshInstance3D.new()
			av_mi.mesh = av_mesh
			av_mi.material_override = ModelLib.asset_mat()
			add_child(av_mi)
			av_mi.global_position = Vector3(av_x + av_w * 0.5, City.ground_y(av_x + av_w * 0.5, 2020.0), 2020.0)
			av_mi.rotation.y = PI
			av_x += av_w + 1.5
		print("assetview: %d models, row ends at x %.0f" % [av_names.size(), av_x])
	if args.has("--dktrain") or args.has("--dktraintest"):
		var dst: Dictionary = {}
		for d in rail.stations:
			if d.line == Railway.DK:
				dst = d
				break
		if dk_train and not dst.is_empty():
			var dq: Vector2 = dst.a + dst.u * dst.len * 0.85 + dst.n * dst.side * 3.5
			player.x = dq.x; player.z = dq.y; player.y = City.ground_y(dq.x, dq.y)
			_enter_air(dk_train)
			if args.has("--dktraintest"): _dk_train_test()
			elif args.has("--fly"):
				dk_train.pant_up = true; dk_train.pant = 1.0; dk_train.breaker = true; dk_train.lights = true
				dk_train.bot = 0.8
				for f in 600: dk_train.fly(1.0 / 30.0)
	if args.has("--ride") and is_rides:
		# into the nearest of Iceland's rides (a trilla, a horse...)
		var best = null
		var bd := INF
		for r in is_rides.rides:
			var d := Vector2(r.global_position.x - player.x, r.global_position.z - player.z).length()
			if d < bd: bd = d; best = r
		if best != null:
			_enter_air(best)
			print("ride: %s at %s yaw %.2f" % [best.get("title_s"), best.global_position, best.get("yaw") if best.get("yaw") != null else 0.0])
			if args.has("--engine") and best.get("engine") != null:
				best.engine = true
				if best.get("cockpit") != null and best.cockpit.get("nav") != null: best.cockpit.nav = true; best.cockpit.deck = true
	if args.has("--cabview") and flying:
		chase = false
		aircraft.set_cockpit(true, cam)
		var pli := args.find("--pitch")
		if pli >= 0: player.pitch = float(args[pli + 1])
	if args.has("--traintest"):
		_train_test()
	if args.has("--sled") or args.has("--sledtest"):
		var best: Snowmobile = sleds[0]
		for sl in sleds:
			if Vector2(sl.global_position.x - player.x, sl.global_position.z - player.z).length() < Vector2(best.global_position.x - player.x, best.global_position.z - player.z).length(): best = sl
		_enter_air(best)
		best.start_engine()
		if args.has("--fly"): best.bot = Vector2(1.0, 0.0)
	if args.has("--sledtest"):
		# both sleds: full throttle for 8 s, a turn, then brakes; and one on bare ground
		for sl in sleds:
			sl.engine = true
			sl.bot = Vector2(1.0, 0.0)
			var p0: Vector3 = sl.global_position
			var ahead: Vector3 = p0 + Vector3(sin(sl.yaw), 0, cos(sl.yaw)) * 0.5
			print("sledtest start (%.0f, %.0f) yaw %.2f: hits %s, in_world %s, ground %.1f, y %.1f" % [p0.x, p0.z, sl.yaw, col.hits(ahead.x, ahead.z, maxf(p0.y, City.ground_y(ahead.x, ahead.z)) + 0.45, 0.6), City.in_world(ahead.x, ahead.z, 0.4), City.ground_y(ahead.x, ahead.z), p0.y])
			for f in 480: sl.fly(1.0 / 60.0)
			var v8: float = sl.speed_kmh()
			sl.bot = Vector2(1.0, 0.6)
			var y0: float = sl.yaw
			for f in 120: sl.fly(1.0 / 60.0)
			var turned: float = rad_to_deg(absf(wrapf(sl.yaw - y0, -PI, PI)))
			sl.bot = Vector2(-1.0, 0.0)
			for f in 240: sl.fly(1.0 / 60.0)
			print("sledtest: %.0f km/h after 8 s, turned %.0f° in 2 s, %.0f km/h after braking, travelled %.0f m, on snow %s, %d blocked frames, at (%.0f, %.0f)" % [v8, turned, sl.speed_kmh(), Vector2(sl.global_position.x - p0.x, sl.global_position.z - p0.z).length(), sl.snowy(sl.global_position.x, sl.global_position.z), sl.bumps, sl.global_position.x, sl.global_position.z], " ", sl.why)
			sl.bot = Vector2.INF
	if args.has("--biketest") or args.has("--mopedtest") or args.has("--bike") or args.has("--moped"):
		# the nearest bike (or moped) to where you stand: get on; the tests ride it hard
		var want_k := TwoWheeler.BIKE if args.has("--biketest") or args.has("--bike") else TwoWheeler.MOPED
		var tb: TwoWheeler = null
		for tw in wheels2:
			if tw.kind != want_k: continue
			if tb == null or Vector2(tw.global_position.x - player.x, tw.global_position.z - player.z).length() < Vector2(tb.global_position.x - player.x, tb.global_position.z - player.z).length(): tb = tw
		if tb:
			_enter_air(tb)
			if want_k == TwoWheeler.MOPED: tb.press("KEY")
			if args.has("--biketest") or args.has("--mopedtest"):
				if args.has("--here"):
					tb.global_position = Vector3(player.x, City.ground_y(player.x, player.z), player.z)
					tb.yaw = player.yaw + PI
				var tw0: Vector3 = tb.global_position
				tb.bot = Vector2(1.0, 0.0)
				for f in 360: tb.fly(1.0 / 60.0)
				var tw6: float = tb.speed_kmh()
				tb.bot_stand = true
				for f in 240: tb.fly(1.0 / 60.0)
				var tw10: float = tb.speed_kmh()
				tb.bot_stand = false
				tb.bot = Vector2(1.0, 0.7)
				var twy: float = tb.yaw
				for f in 120: tb.fly(1.0 / 60.0)
				var twroll: float = rad_to_deg(tb.roll)
				var twturn: float = rad_to_deg(absf(wrapf(tb.yaw - twy, -PI, PI)))
				tb.bot = Vector2(-1.0, 0.0)
				for f in 180: tb.fly(1.0 / 60.0)
				print("%s from (%.0f, %.0f): %.0f km/h after 6 s, %.0f after 4 more%s, turned %.0f° in 2 s leaning %.0f°, %.1f km/h after braking, top %.0f, %.0f m, %d bumps" % ["biketest" if want_k == TwoWheeler.BIKE else "mopedtest", tw0.x, tw0.z, tw6, tw10, " standing" if want_k == TwoWheeler.BIKE else "", twturn, twroll, tb.speed_kmh(), tb.vmax * 3.6, Vector2(tb.global_position.x - tw0.x, tb.global_position.z - tw0.z).length(), tb.bumps])
				tb.bot = Vector2.INF
			elif args.has("--here"):
				tb.global_position = Vector3(player.x, City.ground_y(player.x, player.z), player.z)
				tb.yaw = player.yaw + PI
				tb.fly(0.016)
			if args.has("--fly"): tb.bot = Vector2(1.0, 0.0)
	if args.has("--boattest"):
		_enter_air(speedboat)
		speedboat.engine = true
		speedboat.throttle = 1.0
		for f in 600: speedboat.fly(1.0 / 60.0)
		print("boattest: speedboat at %.0f kn after 10 s, at (%.0f, %.0f)" % [speedboat.knots(), speedboat.global_position.x, speedboat.global_position.z])
	if args.has("--planetest") and flying:
		# by the book on the ground, then a take-off run with the real flight model
		var pc := plane.cockpit
		pc.press("KEY", 1)
		var no_master := not pc.running
		for f in 120: plane.fly(0.016)
		no_master = no_master and not pc.running
		pc.press("KEY", -4); pc.press("MASTER", 1); pc.mixture = 1.0; plane.throttle = 0.1
		pc.press("KEY", 1); pc.press("KEY", 1); pc.press("KEY", 1); pc.press("KEY", 1)
		for f in 150: plane.fly(0.016)
		var ran := pc.running
		for c in pc.controls:
			if c.act in ["EXIT", "KEY", "MIXTURE", "MASTER", "FUEL", "PARK"]: continue
			pc.press(c.act, 1); pc.press(c.act, -1)
		plane.toast.connect(func(t): print("  [cessna] ", t))
		var rz: float = NorthLand.RUNWAY_Z
		plane.global_transform = Transform3D(Basis(Vector3.UP, PI / 2), Vector3(NorthLand.AIR.x - 340, City.ground_y(NorthLand.AIR.x - 340, rz), rz))
		plane.park_brake = false; plane.throttle = 1.0; plane.flaps = 1
		var t_lift := -1.0
		var max_alt := 0.0
		var p0 := plane.global_position
		for f in 2400:
			plane.elev = -0.35 if plane.vel.length() > 27 else 0.0
			plane.fly(0.016)
			if t_lift < 0 and not plane.on_ground: t_lift = f * 0.016
			max_alt = maxf(max_alt, plane.global_position.y - p0.y)
		print("planetest: %d controls, start blocked without master=%s, engine=%s, rpm=%d, lift-off after %.1f s, climbed %.0f m, speed %.0f kt" % [pc.controls.size(), no_master, ran, int(pc.rpm), t_lift, max_alt, plane.vel.length() * 1.944])
	if args.has("--tricount"):
		# where do the triangles live? (whole world, before any culling)
		var tally := {}
		var stack: Array = [self]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			var tris := 0
			if n is MeshInstance3D and n.mesh:
				for si in n.mesh.get_surface_count():
					var arr: Array = n.mesh.surface_get_arrays(si)
					tris += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] else arr[Mesh.ARRAY_VERTEX].size()) / 3
			elif n is MultiMeshInstance3D and n.multimesh and n.multimesh.mesh:
				var mm: MultiMesh = n.multimesh
				var per := 0
				for si in mm.mesh.get_surface_count():
					var arr: Array = mm.mesh.surface_get_arrays(si)
					per += (arr[Mesh.ARRAY_INDEX].size() if arr[Mesh.ARRAY_INDEX] else arr[Mesh.ARRAY_VERTEX].size()) / 3
				tris = per * mm.instance_count
			if tris == 0: continue
			var top: Node = n
			while top.get_parent() != self and top.get_parent() != null: top = top.get_parent()
			var key := "%s/%s" % [top.name, n.get_class()]
			tally[key] = tally.get(key, 0) + tris
		var keys := tally.keys()
		keys.sort_custom(func(a, b): return tally[a] > tally[b])
		for k in keys.slice(0, 40): print("tricount %-40s %9d" % [k, tally[k]])
	if args.has("--norwaytest") or args.has("--roadtest"):
		# drive every road in Norway and the south: is it in the world, is the ground where the road
		# is drawn, is anything solid in the way, and how steep does it get?
		for r in norway.roads + south.roads + north.roads:
			if not r.has("name"): r["name"] = "Finland"
			var pts: PackedVector2Array = r.pts
			var rh: PackedFloat32Array = r.h
			var bad := []
			var steep := 0.0
			var off := 0.0
			for k in pts.size():
				var p := pts[k]
				var gy := City.ground_y(p.x, p.y)
				off = maxf(off, absf(gy - (rh[k] + 0.12)))
				if not City.in_world(p.x, p.y, 0.6): bad.append("%d,%d noworld" % [p.x, p.y])
				elif col.hits(p.x, p.y, gy + 0.2, 0.45, null): bad.append("%d,%d hit%s" % [p.x, p.y, _what_hits(p, gy + 0.2)])
				if k > 0:
					var gr := absf(rh[k] - rh[k - 1]) / maxf(0.1, pts[k].distance_to(pts[k - 1]))
					if gr > 0.25: bad.append("%d,%d grade %.0f%% (%.1f->%.1f over %.2f m)" % [p.x, p.y, gr * 100, rh[k - 1], rh[k], pts[k].distance_to(pts[k - 1])])
					steep = maxf(steep, gr)
				var dgy := absf(gy - (rh[k] + 0.12))
				if dgy > 0.5: bad.append("%d,%d ground %.1f vs road %.1f" % [p.x, p.y, gy, rh[k]])
			print("norwaytest %s: %d pts, %.0f m, max grade %.0f%%, ground off by %.2f m, %d blocked %s" % [r.name, pts.size(), pts.size() * 3.0, steep * 100, off, bad.size(), str(bad.slice(0, 8))])
	var pi := args.find("--probe")
	if pi >= 0:
		var o := Vector2(float(args[pi + 1]), float(args[pi + 2]))
		var dir := Vector2.from_angle(float(args[pi + 3]))
		var line := ""
		for k in 60:
			var q := o + dir * k * 25.0
			line += "%d:%.0f " % [k * 25, City.ground_y(q.x, q.y)]
		print("probe ", line)
	var hd := args.find("--hdebug")
	if hd >= 0:
		var x := float(args[hd + 1])
		var z := float(args[hd + 2])
		for cq in range(0, col.circles.size(), 5):
			if Vector2(col.circles[cq] - x, col.circles[cq + 1] - z).length() < 12.0: print("  circle ", col.circles.slice(cq, cq + 5))
		for bi in range(0, col.boxes.size(), 6):
			var bx := col.boxes.slice(bi, bi + 6)
			if bx[0] < x + 12 and bx[2] > x - 12 and bx[1] < z + 12 and bx[3] > z - 12: print("  box ", bx)
		print("hdebug world.height %.2f land %.1f norway.natural %.2f norway.terrain %.2f contains %s mask %d" % [World.height(x, z), World.land(x, z), norway._natural(x, z), norway.terrain(x, z), norway.contains(x, z), norway.mask_at(x, z)])
	if args.has("--roadpts"):
		# every road's line, every 15th point with its height (for placing cameras)
		for reg in [norway, south]:
			for r in reg.roads:
				var line := ""
				for k in range(0, r.pts.size(), 15): line += "(%d,%d,%.1f) " % [r.pts[k].x, r.pts[k].y, r.h[k]]
				print("roadpts %s: %s" % [r.name, line])
	var gi := args.find("--groundat")
	if gi >= 0:
		var out := ""
		var k := gi + 1
		while k + 1 < args.size() and args[k].is_valid_float():
			out += "(%s,%s)=%.2f/land %.2f " % [args[k], args[k + 1], City.ground_y(float(args[k]), float(args[k + 1])), City.land_y(float(args[k]), float(args[k + 1]))]
			k += 2
		print("groundat ", out)
	if args.has("--norwaydrive"):
		# a robot driver from Midtown out along the E16, up Trollvegen, over the vidda into Finland
		var rpath := PackedVector2Array()
		var bz: float = City.st_z(City.BRIDGE_WST)
		var bx := City.XMIN + 30.0
		while bx > City.XMIN:
			rpath.append(Vector2(bx, bz)); bx -= 3.0
		for nm in ["E16", "Trollvegen", "E8"]:
			for r in norway.roads:
				if r.name == nm: rpath.append_array(r.pts)
		var car := fleet.cars[0] as Vehicle
		car.x = rpath[0].x; car.z = rpath[0].y; car.y = City.ground_y(car.x, car.z); car.yaw = -PI / 2; car.v = 0.0; car.vs = 0.0; car.w = 0.0
		var idx := 0
		var t := 0.0
		var bumps := 0
		var worst := 0.0
		var stuck := 0.0
		var dt := 1.0 / 60.0
		while t < 900.0 and idx < rpath.size() - 12:
			# nearest point ahead, then aim 12 m further on
			var best := INF
			for k in range(idx, mini(idx + 40, rpath.size())):
				var d := rpath[k].distance_squared_to(Vector2(car.x, car.z))
				if d < best: best = d; idx = k
			worst = maxf(worst, sqrt(best))
			var look := rpath[mini(idx + 5, rpath.size() - 1)]
			var want := atan2(look.x - car.x, look.y - car.z)
			var err := wrapf(want - car.yaw, -PI, PI)
			var bend := absf(wrapf(atan2(rpath[mini(idx + 14, rpath.size() - 1)].x - look.x, rpath[mini(idx + 14, rpath.size() - 1)].y - look.y) - want, -PI, PI))
			var vt := 16.0 - 11.0 * clampf(bend / 1.2, 0, 1)
			var acc := 1.0 if car.v < vt else 0.0
			var brk := 0.5 if car.v > vt + 1.5 else 0.0
			var b := fleet.drive(car, dt, acc, brk, clampf(err * 3.0, -1, 1), false, "D", true)
			if b > 0.5: bumps += 1
			stuck = stuck + dt if absf(car.v) < 0.5 else 0.0
			if stuck > 6.0: break
			t += dt
			if int(t / 20.0) != int((t - dt) / 20.0):
				print("  t=%.0f idx %d/%d at (%.0f,%.0f) v %.1f off %.1f" % [t, idx, rpath.size(), car.x, car.z, car.v, sqrt(best)])
		print("norwaydrive: reached point %d of %d (%.0f%%) in %.0f s, at (%.0f, %.0f) y %.1f, %d bumps, max off-line %.1f m%s" % [idx, rpath.size(), 100.0 * idx / rpath.size(), t, car.x, car.z, car.y, bumps, worst, " STUCK" if stuck > 6.0 else ""])
	if args.has("--dkdrive"):
		# robot drives over Denmark's bridges: Väg 9 onto the Öresund bridge into Copenhagen, and the
		# E20 west from Copenhagen over the Great Belt and the Little Belt
		var dd_routes := []
		var dd_p := PackedVector2Array()
		for r in south.roads:
			if r.name == "Väg 9":
				var v9: PackedVector2Array = r.pts
				dd_p.append_array(v9.slice(maxi(0, v9.size() - 60)))
		for r in denmark.roads:
			if r.name == "Øresundsbron": dd_p.append_array(r.pts)
		for r in denmark.roads:
			if r.name == "Knippelsbrogade":
				var kp: PackedVector2Array = r.pts
				kp.reverse()
				dd_p.append_array(kp)
		dd_routes.append(["Öresund", dd_p])
		for r in denmark.roads:
			if r.name == "E20":
				var ep: PackedVector2Array = r.pts
				dd_routes.append(["E20", ep])
		for dd_rt in dd_routes:
			var rpath: PackedVector2Array = dd_rt[1]
			var car := fleet.cars[0] as Vehicle
			car.x = rpath[0].x; car.z = rpath[0].y; car.y = City.ground_y(car.x, car.z)
			car.yaw = atan2(rpath[3].x - rpath[0].x, rpath[3].y - rpath[0].y); car.v = 0.0; car.vs = 0.0; car.w = 0.0
			var idx := 0
			var t := 0.0
			var bumps := 0
			var worst := 0.0
			var stuck := 0.0
			var low := 99.0
			var dt := 1.0 / 60.0
			while t < 700.0 and idx < rpath.size() - 12:
				var best := INF
				for k in range(idx, mini(idx + 40, rpath.size())):
					var d := rpath[k].distance_squared_to(Vector2(car.x, car.z))
					if d < best: best = d; idx = k
				worst = maxf(worst, sqrt(best))
				var look := rpath[mini(idx + 5, rpath.size() - 1)]
				var want := atan2(look.x - car.x, look.y - car.z)
				var err := wrapf(want - car.yaw, -PI, PI)
				var bend := absf(wrapf(atan2(rpath[mini(idx + 14, rpath.size() - 1)].x - look.x, rpath[mini(idx + 14, rpath.size() - 1)].y - look.y) - want, -PI, PI))
				var vt := 22.0 - 15.0 * clampf(bend / 1.2, 0, 1)
				var b := fleet.drive(car, dt, 1.0 if car.v < vt else 0.0, 0.5 if car.v > vt + 1.5 else 0.0, clampf(err * 3.0, -1, 1), false, "D", true)
				if b > 0.5: bumps += 1
				low = minf(low, car.y)
				stuck = stuck + dt if absf(car.v) < 0.5 else 0.0
				if stuck > 6.0: break
				t += dt
				if int(t / 20.0) != int((t - dt) / 20.0):
					print("  %s t=%.0f idx %d/%d at (%.0f,%.0f) y %.1f v %.1f" % [dd_rt[0], t, idx, rpath.size(), car.x, car.z, car.y, car.v])
			print("dkdrive %s: reached %d of %d (%.0f%%) in %.0f s at (%.0f, %.0f) y %.1f, lowest y %.1f, %d bumps, max off-line %.1f m%s" % [dd_rt[0], idx, rpath.size(), 100.0 * idx / rpath.size(), t, car.x, car.z, car.y, low, bumps, worst, " STUCK" if stuck > 6.0 else ""])
			if stuck > 6.0:
				for dd_ci in col.circles.size() / 5:
					var cx: float = col.circles[dd_ci * 5]
					var cz: float = col.circles[dd_ci * 5 + 1]
					if Vector2(cx - car.x, cz - car.z).length() < 7.0: print("   circle ", Vector2(cx, cz), " r ", col.circles[dd_ci * 5 + 2], " y ", col.circles[dd_ci * 5 + 3], "..", col.circles[dd_ci * 5 + 4])
				for dd_bi in col.boxes.size() / 6:
					var bx0: float = col.boxes[dd_bi * 6]
					var bz0: float = col.boxes[dd_bi * 6 + 1]
					var bx1: float = col.boxes[dd_bi * 6 + 2]
					var bz1: float = col.boxes[dd_bi * 6 + 3]
					if car.x > bx0 - 6 and car.x < bx1 + 6 and car.z > bz0 - 6 and car.z < bz1 + 6: print("   box ", [bx0, bz0, bx1, bz1, col.boxes[dd_bi * 6 + 4], col.boxes[dd_bi * 6 + 5]])
	if args.has("--dkmem"):
		# where Denmark's vertices are: by the name of each top-level node under its root
		var dm_v := {}
		var dm_stack: Array = []
		for ch in denmark.root.get_children(): dm_stack.append([ch, String(ch.name).get_slice("_", 0)])
		for ch in arch.root.get_children():
			var cn := String(ch.name)
			if cn.begins_with("Huse") or cn.begins_with("Land") or cn in ["Broer", "Kajer", "Gader", "København_Landmarks"]: dm_stack.append([ch, "A:" + cn.get_slice("_", 0)])
		while not dm_stack.is_empty():
			var e: Array = dm_stack.pop_back()
			var nd: Node = e[0]
			for ch in nd.get_children(): dm_stack.append([ch, e[1]])
			var cnt := 0
			if nd is MeshInstance3D and (nd as MeshInstance3D).mesh:
				var m: Mesh = (nd as MeshInstance3D).mesh
				for si in m.get_surface_count():
					var arr := m.surface_get_arrays(si)
					cnt += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			elif nd is MultiMeshInstance3D and (nd as MultiMeshInstance3D).multimesh:
				cnt += (nd as MultiMeshInstance3D).multimesh.instance_count
			var key: String = e[1] + (" (multimesh instances)" if nd is MultiMeshInstance3D else "")
			dm_v[key] = dm_v.get(key, 0) + cnt
		for k in dm_v: print("dkmem %-40s %8d" % [k, dm_v[k]])
	if args.has("--rocktest"):
		# walk out along Prekestolen and Trollstunga from the hillside behind them to the edge:
		# you must be able to stand all the way (ground continuous, nothing blocking)
		for spec in [["Prekestolen", Vector2(-2082, 481), Vector2(-1, 0), 28.5], ["Trollstunga", Vector2(-2400, -1058), Vector2(0, -1), 19.5]]:
			var a: Vector2 = spec[1]
			var d: Vector2 = spec[2]
			var bad := []
			var prev := City.ground_y(a.x, a.y)
			var line := ""
			var t := 0.0
			while t <= float(spec[3]):
				var p := a + d * t
				var gy := City.ground_y(p.x, p.y)
				var hit := col.hits(p.x, p.y, gy, 0.3, null)
				if hit or absf(gy - prev) > 0.6: bad.append("%.0f m: y %.1f%s" % [t, gy, " hit" if hit else " step %.1f" % (gy - prev)])
				if int(t) % 5 == 0: line += "%d:%.1f " % [t, gy]
				prev = gy
				t += 0.5
			print("rocktest %s: %d bad samples %s | %s" % [spec[0], bad.size(), str(bad.slice(0, 8)), line])
	if args.has("--bridgetest"):
		# walk and drive the line of every archipelago bridge and report where you'd be stopped
		for br in arch.bridges:
			var a: Vector2 = br.a
			var b: Vector2 = br.b
			var d := (b - a).normalized()
			var bad := []
			var t := -25.0
			while t < a.distance_to(b) + 25.0:
				var p := a + d * t
				var walk := City.in_world(p.x, p.y, 0.8)
				var drive := City.in_world(p.x, p.y, 0.6)
				var hit := col.hits(p.x, p.y, City.ground_y(p.x, p.y), 0.45, null)
				if not walk or not drive or hit: bad.append("%d,%d%s%s" % [p.x, p.y, "" if walk else " noworld", " hit" if hit else ""])
				t += 0.5
			print("bridgetest %s: %d blocked samples %s" % [br.name, bad.size(), str(bad.slice(0, 12))])
	if args.has("--selftest") and driving:
		# press every control both ways and run the systems, to catch errors without a player
		for c in interior.controls:
			if c.act == "EXIT": continue
			interior.set_pedals(0.0, 1.0)
			interior.press(c.act, 1)
			interior.update(0.016, cam)
			interior.press(c.act, -1)
			interior.release()
			interior.update(0.016, cam)
		for code in [KEY_I, KEY_E, KEY_Q, KEY_P, KEY_Z, KEY_C, KEY_H, KEY_X, KEY_J, KEY_L, KEY_K, KEY_B, KEY_R, KEY_1, KEY_6, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_N, KEY_O, KEY_M]:
			interior.key(code, true)
			interior.update(0.016, cam)
			interior.key(code, false)
		print("selftest: %d controls pressed, ignition=%d gear=%s" % [interior.controls.size(), driving.cab.ign, interior.gear()])
		# a full start-up and drive-away through the real controls
		driving.cab.ign = 0; driving.cab.gear = 0; driving.cab.parkbrake = true; driving.cab.radio = false
		interior.set_pedals(0.0, 1.0)
		interior.press("START", 1)
		for f in 70: interior.update(0.016, cam)
		var ok_start: bool = interior.running()
		interior.press("GEAR", 1); interior.press("GEAR", 1); interior.press("GEAR", 1)
		var g_after := interior.gear()
		interior.press("PARKBRAKE", 1)
		interior.press("STALK_L", -1)
		for f in 120:
			interior.set_pedals(1.0, 0.0)
			fleet.drive(driving, 0.016, 1.0, 0.0, 0.0, interior.parked_brake(), interior.gear(), interior.running())
			interior.update(0.016, cam)
		print("selftest drive: started=%s gear=%s speed=%.1f km/h rpm=%d blink=%d fuel=%.3f" % [ok_start, g_after, driving.v * 3.6, int(driving.cab.rpm), driving.cab.blink, driving.cab.fuel])
	if args.has("--helitest") and aircraft == heli:
		var ck := heli.cockpit
		for c in ck.controls:
			if c.act in ["EXIT", "START", "THROTTLE"]: continue
			ck.press(c.act, 1); ck.press(c.act, -1)
		ck.update(0.016, 0, 0, 0)
		# by the book: battery, fuel, brake off, idle, start; then throttle to fly
		ck.batt = false; ck.fuel_valve = false; ck.rotor_brake = true; ck.throttle_fly = false
		ck.press("START", 1)
		var blocked := not ck.starting
		ck.press("BATT", 1); ck.press("FUEL", 1); ck.press("RBRAKE", 1); ck.press("START", 1)
		for f in 400: heli.fly(0.016)
		var ran := heli.engine
		ck.press("THROTTLE", 1)
		for f in 700: heli.fly(0.016)
		var rotor_full := heli.rotor
		heli.collective = 0.65
		for f in 300: heli.fly(0.016)
		print("helitest: %d controls, start blocked without switches=%s, engine=%s, rotor=%.2f, airborne=%s at %.1f m" % [ck.controls.size(), blocked, ran, rotor_full, not heli.landed, heli.global_position.y])
		heli.hover_hold = true
		heli.collective = 0.65
		var y0 := heli.global_position.y
		for f in 600: heli.fly(0.016)
		var y1 := heli.global_position.y
		for f in 900: heli.fly(0.016)
		print("helitest: height hold from %.1f m: %.1f m after 10 s, %.1f m after 25 s, climb %.2f m/s, collective %.2f" % [y0, y1, heli.global_position.y, heli.vel.y, heli.collective])
	var li := args.find("--look")
	if li >= 0:
		player.pitch = float(args[li + 1]); drive_look = float(args[li + 2])
	if args.has("--cockpit") and flying:
		chase = false; aircraft.set_cockpit(true, cam); cam.near = 0.03
		if li < 0: player.pitch = -0.25
	if args.has("--chase") and driving:
		chase = true; interior.set_cockpit(false, cam)
	var cl := args.find("--cams")
	if cl >= 0:
		# several fixed cameras in one run: a text file of "name x y z yaw pitch [time]" lines;
		# each is saved next to the --shot path as <name>.png
		hud.visible = false
		cam.far = 4000.0
		var f := FileAccess.open(args[cl + 1], FileAccess.READ)
		while f and not f.eof_reached():
			var w := f.get_line().strip_edges().split(" ", false)
			if w.size() < 6 or w[0].begins_with("#"): continue
			if w.size() > 6:
				while tod.current_name() != w[6]: tod.next()
				tod.step(1.0, true)
			if w.size() > 7:
				# the airport's jumbos at this time of their loop
				air_traffic._t = float(w[7])
				air_traffic.set_process(false)
				air_traffic._place(0.0)
			# a height written as gN means N metres above the ground there
			var cy := City.ground_y(float(w[1]), float(w[3])) + float(w[2].substr(1)) if w[2].begins_with("g") else float(w[2])
			free_cam = Transform3D(Basis.from_euler(Vector3(float(w[5]), float(w[4]) + PI, 0)), Vector3(float(w[1]), cy, float(w[3])))
			player.x = float(w[1]); player.z = float(w[3]); player.y = City.ground_y(player.x, player.z)
			grass.fill(free_cam.origin)
			Flora.set_view(free_cam.origin)
			people.update(0.5, free_cam.origin)
			await get_tree().create_timer(2.5).timeout
			var shot := get_viewport().get_texture().get_image()
			if shot:
				shot.save_png(path.get_base_dir().path_join(w[0] + ".png"))
				print("saved ", w[0])
		get_tree().quit()
		return
	var wait := 7.0 if _dev_auto else 3.0
	if _dev_auto:
		var t := get_tree().create_timer(wait - 0.2)
		t.timeout.connect(func(): print("autodrive: car at (%.1f, %.1f) speed %.1f km/h" % [driving.x, driving.z, driving.v * 3.6]))
	var mi := args.find("--menu")
	if mi >= 0:
		await get_tree().create_timer(1.0).timeout
		menu.open(args[mi + 1])
		_feed_menu()
	await get_tree().create_timer(wait).timeout
	var vk := args.find("--view")
	if vk >= 0:
		City.set_view(float(args[vk + 1]))
		await get_tree().create_timer(0.5).timeout
	if planet and planet.islands.continent and Planet.far:
		var t0 := Time.get_ticks_msec()
		await _aus_settle()
		printerr("continent settled in %d ms" % (Time.get_ticks_msec() - t0))
		if args.has("--ausdbg"): planet.islands.continent.debug()
	var ak := args.find("--ausshots")
	if ak >= 0:
		# several cameras in one run, one per line: lon lat alt yaw pitch name
		hud.visible = false
		for line in FileAccess.get_file_as_string(args[ak + 1]).split("\n", false):
			var w := line.split(" ", false)
			if (w.size() < 5 and not (line.begins_with("stats") or line.begins_with("auslook") or line.begins_with("road"))) or line.begins_with("#"): continue
			var ctn: Continent = planet.islands.continent
			if w[0] == "stats":
				var vp := get_viewport().get_viewport_rid()
				for f in 4: await get_tree().process_frame
				var t0 := Time.get_ticks_usec()
				for f in 10: await get_tree().process_frame
				printerr("stats %s: %d triangles, %d draw calls, %d objects, %.1f ms/frame (this machine)" % [w[1],
					RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
					RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
					RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
					(Time.get_ticks_usec() - t0) / 10000.0])
				continue
			if w[0] == "road":
				# on highway ri, s metres along, UP above it, looking along it
				var ra: Array = ctn._along(int(w[1]), float(w[2]))
				var rp: Vector2 = ra[0]
				var rd: Vector2 = ra[1]
				_aus_cam(rp.x / Continent.KM_DEG + Continent.LON0, rp.y / Continent.KM_DEG + Continent.LAT0, float(w[3]), atan2(-rd.x, -rd.y), float(w[4]))
				await _aus_settle()
				for f in 3: await get_tree().process_frame
				var im5 := get_viewport().get_texture().get_image()
				if im5:
					im5.save_png(path.get_base_dir().path_join(w[w.size() - 1] + ".png"))
					printerr("saved ", w[w.size() - 1])
				continue
			if w[0] == "auslook":
				# from the ground in Australia, off to the side of an airliner's track, looking up at it
				var pl3: Dictionary = planet.airliners.planes[int(w[1])]
				pl3.v = 0.0
				var T3: Transform3D = planet.airliners.true_xf(pl3)
				var lq := ctn.local(T3.origin)
				var side := Vector2((ctn.pose.affine_inverse().basis * T3.basis.x).x, (ctn.pose.affine_inverse().basis * T3.basis.x).z).normalized() * float(w[2])
				var g := lq + side
				_aus_cam(g.x / Continent.KM_DEG + Continent.LON0, g.y / Continent.KM_DEG + Continent.LAT0, 2.0, 0.0, 0.0)
				await _aus_settle()
				var eye3: Vector3 = free_cam.origin
				var tgt: Vector3 = Planet.X * T3.origin
				free_cam = Transform3D(Basis.looking_at(tgt - eye3, free_cam.basis.y), eye3)
				for f in 8: await get_tree().process_frame
				var im4 := get_viewport().get_texture().get_image()
				if im4:
					im4.save_png(path.get_base_dir().path_join(w[w.size() - 1] + ".png"))
					printerr("saved %s (liner alt %.0f, drawn %s, at %s)" % [w[w.size() - 1], pl3.alt, (pl3.node as Node3D).visible, (pl3.node as Node3D).global_position.distance_to(cam.global_position)])
				continue
			if w[0] == "liner":
				# beside an airliner: k, distance behind, to the side, above
				var pl: Dictionary = planet.airliners.planes[int(w[1])]
				pl.v = 0.0
				var T: Transform3D = planet.airliners.true_xf(pl)
				var eye: Vector3 = T.origin - T.basis.z * float(w[2]) + T.basis.x * float(w[3]) + T.basis.y * float(w[4])
				free_cam = Planet.X * Transform3D(Basis.looking_at(T.origin - eye, T.basis.y), eye)
				player.x = free_cam.origin.x; player.y = free_cam.origin.y; player.z = free_cam.origin.z
				for f in 3: await get_tree().process_frame
				await get_tree().create_timer(1.0).timeout
				var im2 := get_viewport().get_texture().get_image()
				if im2:
					im2.save_png(path.get_base_dir().path_join(w[w.size() - 1] + ".png"))
					printerr("saved ", w[w.size() - 1])
				continue
			if w[0] == "ship":
				# beside an ocean ship: k, distance, height
				var sh: Dictionary = planet.shipping.ships[int(w[1])]
				sh.v = 0.0
				var T: Transform3D = planet.shipping.true_xf(sh)
				var eye: Vector3 = T.origin + T.basis.x * float(w[2]) + T.basis.y * float(w[3]) + T.basis.z * 80.0
				free_cam = Planet.X * Transform3D(Basis.looking_at(T.origin - eye, T.basis.y), eye)
				player.x = free_cam.origin.x; player.y = free_cam.origin.y; player.z = free_cam.origin.z
			elif w[0] == "boat" or w[0] == "hwcar":
				# looking north at a harbour boat or a highway car: k, distance south, height
				var list: Array = ctn.traffic.boats if w[0] == "boat" else ctn.traffic.hw_cars
				var it: Dictionary = list[int(w[1])]
				var q := Vector2.ZERO
				if w[0] == "boat":
					var cum: PackedFloat32Array = it.cum
					var P: PackedVector2Array = it.pts
					var bi := 0
					while bi < cum.size() - 2 and cum[bi + 1] < it.s: bi += 1
					q = P[bi].lerp(P[bi + 1], (it.s - cum[bi]) / maxf(cum[bi + 1] - cum[bi], 0.1))
				else:
					q = ctn._along(it.road, it.s)[0]
					it.v = 0.0
				it.v = 0.0
				_aus_cam(q.x / Continent.KM_DEG + Continent.LON0, (q.y + float(w[2])) / Continent.KM_DEG + Continent.LAT0, float(w[3]), 0.0, float(w[4]))
			else:
				_aus_cam(float(w[0]), float(w[1]), float(w[2]), float(w[3]), float(w[4]))
			for f in 3: await get_tree().process_frame
			await _aus_settle()
			var im := get_viewport().get_texture().get_image()
			if im:
				im.save_png(path.get_base_dir().path_join(w[w.size() - 1] + ".png"))
				printerr("saved ", w[w.size() - 1])
		get_tree().quit()
		return
	if args.has("--roadcheck"):
		var rpi := args.find("--roadprof")
		if rpi >= 0:
			# one road's whole profile: every 8th point, its height, the land, fixed or not
			for R in [denmark, iceland]:
				for r in R.roads:
					if r.name != args[rpi + 1]: continue
					var pts: PackedVector2Array = r.pts
					for k in range(0, pts.size(), 8):
						printerr("roadprof %s k=%d at %.0f, %.0f  h %.1f  fixed %d  land %.1f" % [r.name, k, pts[k].x, pts[k].y, r.h[k], r.fixed[k], R.terrain(pts[k].x, pts[k].y)])
		var di := args.find("--roaddump")
		if di >= 0:
			# every road point within 60 m of x z: its height, whether it's fixed, the land under it
			var dp := Vector2(float(args[di + 1]), float(args[di + 2]))
			for R in [denmark, iceland]:
				for r in R.roads:
					var pts: PackedVector2Array = r.pts
					for k in pts.size():
						if pts[k].distance_to(dp) < 60.0:
							printerr("roaddump %s (%s) k=%d at %.1f, %.1f  h %.2f  fixed %d  land %.2f  river %.2f" % [r.name, r.kind, k, pts[k].x, pts[k].y, r.h[k], r.fixed[k] if r.has("fixed") else -1, R.terrain(pts[k].x, pts[k].y), iceland.river_at(pts[k].x, pts[k].y, 3.0) if R == iceland else NAN])
		RoadCheck.run(denmark, col, "denmark")
		RoadCheck.run(iceland, col, "iceland")
		get_tree().quit()
		return
	if args.has("--vram"):
		await VramReport.run(self)
		get_tree().quit()
		return
	if args.has("--cpuprof"):
		# the CPU's share of a frame here (scripts, physics), averaged over 200 frames
		for cf in 60: await get_tree().process_frame
		var cp_p := 0.0
		var cp_ph := 0.0
		var cp_worst := 0.0
		_prof_on = true
		_pt = {}
		for cf in 200:
			await get_tree().process_frame
			var a1 := Performance.get_monitor(Performance.TIME_PROCESS)
			cp_p += a1
			cp_ph += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			cp_worst = maxf(cp_worst, a1)
		# every other node's _process, timed by calling it 20 times, by script
		var by := {}
		var stk: Array = [get_tree().root]
		while not stk.is_empty():
			var nd: Node = stk.pop_back()
			stk.append_array(nd.get_children())
			if nd == self or not nd.is_processing() or not nd.has_method("_process") or nd.get_script() == null: continue
			var t1 := Time.get_ticks_usec()
			for rr in 20: nd._process(0.016)
			var sp: String = (nd.get_script() as Script).resource_path.get_file()
			if not by.has(sp): by[sp] = [0, 0]
			by[sp][0] += Time.get_ticks_usec() - t1
			by[sp][1] += 1
		var bk := by.keys()
		bk.sort_custom(func(a, b): return by[a][0] > by[b][0])
		for k in bk.slice(0, 15): printerr("cpuprof   node %-22s %.2f ms (%d nodes)" % [k, by[k][0] / 20000.0, by[k][1]])
		var pk := _pt.keys()
		pk.sort_custom(func(a, b): return _pt[a] > _pt[b])
		for k in pk: printerr("cpuprof   main %-18s %.2f ms" % [k, _pt[k] / 200000.0])
		printerr("cpuprof: process %.2f ms (worst %.2f), physics %.2f ms per frame, %d nodes, %d objects" % [cp_p / 200.0 * 1000.0, cp_worst * 1000.0, cp_ph / 200.0 * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT)])
	if args.has("--perfab"):
		# what costs the frame here: hide one kind of thing at a time and time the frames
		for pa_f in 20: await get_tree().process_frame
		var pa_groups := {"shadow-only": [], "shadows of plants": [], "card trees": [], "ground clutter": [], "far trees": [], "near trees": [], "grass": [], "other mm": []}
		var pa_stack: Array = [get_tree().root]
		while not pa_stack.is_empty():
			var pa_n: Node = pa_stack.pop_back()
			pa_stack.append_array(pa_n.get_children())
			if pa_n is MultiMeshInstance3D and (pa_n as MultiMeshInstance3D).multimesh and (pa_n as MultiMeshInstance3D).multimesh.mesh:
				var pa_mi := pa_n as MultiMeshInstance3D
				var pa_t: int = pa_mi.multimesh.mesh.get_faces().size() / 3
				if pa_mi.get_parent() is Node3D and pa_mi.get_parent().get_script() != null and (pa_mi.get_parent().get_script() as Script).resource_path.ends_with("grass.gd"): pa_groups["grass"].append(pa_mi)
				elif pa_mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY: pa_groups["shadow-only"].append(pa_mi)
				elif pa_mi.visibility_range_end >= 1000.0: pa_groups["far trees"].append(pa_mi)
				elif pa_t >= 100: pa_groups["near trees"].append(pa_mi)
				elif pa_mi.visibility_range_end > 300.0 and pa_mi.visibility_range_end < 500.0: pa_groups["card trees"].append(pa_mi)
				elif pa_mi.visibility_range_end > 0.0: pa_groups["ground clutter"].append(pa_mi)
				else: pa_groups["other mm"].append(pa_mi)
			elif pa_n is MeshInstance3D and (pa_n.get_parent() == norway.root or (pa_n.get_parent() is MeshInstance3D and pa_n.get_parent().get_parent() == norway.root)):
				pass
		var pa_time := func() -> float:
			for pa_f in 2: await get_tree().process_frame
			var t0 := Time.get_ticks_usec()
			for pa_f in 4: await get_tree().process_frame
			return (Time.get_ticks_usec() - t0) / 4000.0
		var vp_rid := get_viewport().get_viewport_rid()
		printerr("perfab memory: video %.0f MB (textures %.0f, buffers %.0f) · this view %d primitives, %d draws, %d objects" % [
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0,
			RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME)])
		printerr("perfab shadows: %d primitives, %d draws" % [
			RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)])
		if args.has("--memdetail"):
			# vertices by where they come from (all meshes in the tree, shown or not)
			var md_v := {}
			var md_seen := {}
			var md_stack: Array = [get_tree().root]
			while not md_stack.is_empty():
				var md_n: Node = md_stack.pop_back()
				md_stack.append_array(md_n.get_children())
				var md_mesh: Mesh = null
				var md_inst := 1
				if md_n is MeshInstance3D: md_mesh = (md_n as MeshInstance3D).mesh
				elif md_n is MultiMeshInstance3D and (md_n as MultiMeshInstance3D).multimesh:
					md_mesh = (md_n as MultiMeshInstance3D).multimesh.mesh
					md_inst = (md_n as MultiMeshInstance3D).multimesh.instance_count
				if md_mesh == null or not (md_mesh is ArrayMesh): continue
				var md_top: Node = md_n
				while md_top.get_parent() != null and md_top.get_parent() != self and md_top.get_parent() != get_tree().root and md_top.get_parent() != planet: md_top = md_top.get_parent()
				var md_key: String = md_top.name
				if not md_v.has(md_key): md_v[md_key] = [0, 0]
				if not md_seen.has(md_mesh):
					md_seen[md_mesh] = true
					for si in md_mesh.get_surface_count(): md_v[md_key][0] += (md_mesh as ArrayMesh).surface_get_array_len(si)
				md_v[md_key][1] += md_inst * 64
			var md_keys := md_v.keys()
			md_keys.sort_custom(func(a, b): return md_v[a][0] > md_v[b][0])
			var md_sum := 0
			for k in md_keys: md_sum += md_v[k][0]
			printerr("memdetail vertices: %.1f M in all" % (md_sum / 1e6))
			for k in md_keys.slice(0, 18): printerr("memdetail verts %-28s %7.2f M  (~%.0f MB)  instances %.1f MB" % [k, md_v[k][0] / 1e6, md_v[k][0] * 40.0 / 1048576.0, md_v[k][1] / 1048576.0])
		if args.has("--memonly"):
			get_tree().quit()
			return
		var pa_base: float = await pa_time.call()
		printerr("perfab baseline: %.0f ms/frame (shadows %.0f m, mode %d, in norway %s)" % [pa_base, ($Sun as DirectionalLight3D).directional_shadow_max_distance, ($Sun as DirectionalLight3D).directional_shadow_mode, _in_norway])
		for g in pa_groups:
			var lst: Array = pa_groups[g]
			if lst.is_empty() or (args.has("--pashort") and g != "other mm" and g != "grass") or args.has("--pafx"): continue
			for n in lst: (n as Node3D).visible = false
			var pa_ms: float = await pa_time.call()
			printerr("perfab without %-13s (%3d nodes): %.0f ms/frame (%+.0f%%)" % [g, lst.size(), pa_ms, (pa_ms / pa_base - 1.0) * 100.0])
			for n in lst: (n as Node3D).visible = true
		var pa_sh: Array = []
		for g in pa_groups:
			for n in pa_groups[g]:
				if (n as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and g != "far trees": pa_sh.append(n)
		for n in pa_sh: (n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pa_ms3: float = 0.0 if args.has("--pashort") or args.has("--pafx") else await pa_time.call()
		printerr("perfab without plant shadows (%d): %.0f ms/frame (%+.0f%%)" % [pa_sh.size(), pa_ms3, (pa_ms3 / pa_base - 1.0) * 100.0])
		for n in pa_sh: (n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if args.has("--pafx"):
			for fx in ["ssao_enabled", "ssr_enabled", "glow_enabled", "fog_enabled"]:
				var was: bool = env.get(fx)
				env.set(fx, false)
				var fms: float = await pa_time.call()
				printerr("perfab without %s (was %s): %.0f ms/frame (%+.0f%%)" % [fx, was, fms, (fms / pa_base - 1.0) * 100.0])
				env.set(fx, was)
			var msaa_was := get_viewport().msaa_3d
			get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			var fms2: float = await pa_time.call()
			printerr("perfab without msaa (was %d): %.0f ms/frame (%+.0f%%)" % [msaa_was, fms2, (fms2 / pa_base - 1.0) * 100.0])
			get_viewport().msaa_3d = msaa_was
			post.visible = false
			var fms3: float = await pa_time.call()
			printerr("perfab without post shader: %.0f ms/frame (%+.0f%%)" % [fms3, (fms3 / pa_base - 1.0) * 100.0])
			post.visible = true
			get_viewport().scaling_3d_scale = 0.75
			var fms4: float = await pa_time.call()
			printerr("perfab render scale 0.75: %.0f ms/frame (%+.0f%%)" % [fms4, (fms4 / pa_base - 1.0) * 100.0])
			get_tree().quit()
			return
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW)
		var pa_ms4: float = await pa_time.call()
		printerr("perfab shadow filter very low: %.0f ms/frame (%+.0f%%)" % [pa_ms4, (pa_ms4 / pa_base - 1.0) * 100.0])
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		var pa_ms5: float = await pa_time.call()
		printerr("perfab + atlas 2048: %.0f ms/frame (%+.0f%%)" % [pa_ms5, (pa_ms5 / pa_base - 1.0) * 100.0])
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		var pa_ms6: float = await pa_time.call()
		printerr("perfab + hard shadows: %.0f ms/frame (%+.0f%%)" % [pa_ms6, (pa_ms6 / pa_base - 1.0) * 100.0])
		var sun_ab := $Sun as DirectionalLight3D
		sun_ab.shadow_enabled = false
		var pa_ms2: float = await pa_time.call()
		printerr("perfab without sun shadows: %.0f ms/frame (%+.0f%%)" % [pa_ms2, (pa_ms2 / pa_base - 1.0) * 100.0])
		sun_ab.shadow_enabled = true
	if args.has("--perfmap"):
		# what this view draws, by where it comes from: everything visible, in range and in the
		# frustum, its triangles and draw calls (a surface each), and what casts shadows near by
		for pm_f in 6: await get_tree().process_frame
		var pm_cp := cam.global_position
		var shadow_d := 0.0
		var sun_l := $Sun as DirectionalLight3D
		if sun_l and sun_l.shadow_enabled: shadow_d = sun_l.directional_shadow_max_distance
		var tri_cache := {}
		var pm_mm := {}
		var pm_tally := {}
		var pm_stack: Array = [get_tree().root]
		var pm_tot := [0, 0, 0, 0]
		while not pm_stack.is_empty():
			var pm_n: Node = pm_stack.pop_back()
			if pm_n is Node3D and not (pm_n as Node3D).visible: continue
			if pm_n is CanvasItem or pm_n is SubViewport: continue
			pm_stack.append_array(pm_n.get_children())
			if not (pm_n is GeometryInstance3D): continue
			var gq := pm_n as GeometryInstance3D
			var pm_mesh: Mesh = null
			var pm_count := 1
			if gq is MeshInstance3D: pm_mesh = (gq as MeshInstance3D).mesh
			elif gq is MultiMeshInstance3D and (gq as MultiMeshInstance3D).multimesh:
				pm_mesh = (gq as MultiMeshInstance3D).multimesh.mesh
				pm_count = (gq as MultiMeshInstance3D).multimesh.visible_instance_count
				if pm_count < 0: pm_count = (gq as MultiMeshInstance3D).multimesh.instance_count
			if pm_mesh == null: continue
			var pm_ab := gq.global_transform * gq.get_aabb()
			var pm_d := pm_ab.get_center().distance_to(pm_cp)
			if gq.visibility_range_end > 0.0 and pm_d > gq.visibility_range_end + gq.visibility_range_end_margin: continue
			if pm_d < gq.visibility_range_begin: continue
			if pm_d - pm_ab.size.length() * 0.5 > cam.far: continue
			var pm_seen := false
			if pm_ab.has_point(pm_cp): pm_seen = true
			else:
				for pm_ci in 8:
					if cam.is_position_in_frustum(pm_ab.get_endpoint(pm_ci)): pm_seen = true; break
				if not pm_seen and cam.is_position_in_frustum(pm_ab.get_center()): pm_seen = true
			var pm_shad := gq.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and pm_d - pm_ab.size.length() * 0.5 < shadow_d
			if not pm_seen and not pm_shad: continue
			if not tri_cache.has(pm_mesh):
				var pm_t := 0
				for pm_si in pm_mesh.get_surface_count():
					if pm_mesh is ArrayMesh:
						var il: int = (pm_mesh as ArrayMesh).surface_get_array_index_len(pm_si)
						pm_t += (il if il > 0 else (pm_mesh as ArrayMesh).surface_get_array_len(pm_si)) / 3
					else:
						var pm_arr: Array = pm_mesh.surface_get_arrays(pm_si)
						pm_t += (pm_arr[Mesh.ARRAY_INDEX].size() if pm_arr[Mesh.ARRAY_INDEX] else pm_arr[Mesh.ARRAY_VERTEX].size()) / 3
				tri_cache[pm_mesh] = [pm_t, pm_mesh.get_surface_count()]
			var pm_tc: Array = tri_cache[pm_mesh]
			var pm_top: Node = pm_n
			while pm_top.get_parent() != null and pm_top.get_parent() != self and pm_top.get_parent() != get_tree().root and pm_top.get_parent() != planet: pm_top = pm_top.get_parent()
			var pm_key := "%s %s" % [pm_top.name, pm_n.get_class()]
			if args.has("--perfdetail") and pm_tc[0] * pm_count > 20000:
				printerr("perfbig %s %s: %d x %d tris, vis %.0f, shadow %s, d %.0f, aabb %s, mesh %s" % [pm_top.name, pm_n.name, pm_count, pm_tc[0], gq.visibility_range_end, pm_shad, pm_d, pm_ab.size.round(), pm_mesh.resource_name if pm_mesh.resource_name != "" else str(pm_tc)])
			if args.has("--perfmm") and gq is MultiMeshInstance3D and pm_seen:
				var mk := "%d tris/inst, %s, vis %.0f, shadow %s, mat %s" % [pm_tc[0], pm_top.name, gq.visibility_range_end, gq.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, gq.material_override.resource_path.get_file() if gq.material_override else (pm_mesh.surface_get_material(0).get_class() if pm_mesh.surface_get_material(0) else "-")]
				if not pm_mm.has(mk): pm_mm[mk] = [0, 0, 0]
				pm_mm[mk][0] += pm_count; pm_mm[mk][1] += pm_count * pm_tc[0]; pm_mm[mk][2] += 1
			if not pm_tally.has(pm_key): pm_tally[pm_key] = [0, 0, 0, 0]
			var pm_e: Array = pm_tally[pm_key]
			if pm_seen:
				pm_e[0] += pm_tc[0] * pm_count; pm_e[1] += pm_tc[1]; pm_tot[0] += pm_tc[0] * pm_count; pm_tot[1] += pm_tc[1]
			if pm_shad:
				pm_e[2] += pm_tc[0] * pm_count; pm_e[3] += pm_tc[1]; pm_tot[2] += pm_tc[0] * pm_count; pm_tot[3] += pm_tc[1]
		var pm_keys := pm_tally.keys()
		pm_keys.sort_custom(func(a, b): return pm_tally[a][0] + pm_tally[a][2] > pm_tally[b][0] + pm_tally[b][2])
		printerr("perfmap: in view %d triangles, %d draws; shadow casters %d triangles, %d draws (x cascades)" % pm_tot)
		var mmk := pm_mm.keys()
		mmk.sort_custom(func(a, b): return pm_mm[a][1] > pm_mm[b][1])
		for k in mmk.slice(0, 25): printerr("perfmm %7d inst %8d tris %4d draws  %s" % [pm_mm[k][0], pm_mm[k][1], pm_mm[k][2], k])
		for pm_k in pm_keys.slice(0, 30):
			printerr("perfmap %-46s view %8d tris %5d draws | shadow %8d tris %5d draws" % [pm_k, pm_tally[pm_k][0], pm_tally[pm_k][1], pm_tally[pm_k][2], pm_tally[pm_k][3]])
	if args.has("--stats"):
		var vp := get_viewport().get_viewport_rid()
		var t0 := Time.get_ticks_usec()
		for f in 30: await get_tree().process_frame
		print("stats: %d triangles, %d draw calls, %d objects, %.1f ms/frame (this machine)" % [
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
			(Time.get_ticks_usec() - t0) / 30000.0])
	var img := get_viewport().get_texture().get_image()
	if img:   # null in --headless runs, which are only for the tests
		img.save_png(path)
		printerr("saved ", path)
	get_tree().quit()

func _register_input() -> void:
	var binds := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT], "jump": [KEY_SPACE], "use": [KEY_F], "camera": [KEY_V], "time": [KEY_T], "zoom": [KEY_CTRL],
	}
	for a in binds:
		if InputMap.has_action(a): continue
		InputMap.add_action(a)
		for k in binds[a]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(a, ev)
	if not InputMap.has_action("zoom_mouse"):
		InputMap.add_action("zoom_mouse")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("zoom_mouse", mb)

func _setup_view() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = SKY_SHADER
	sky.sky_material = sm
	env.sky = sky
	# light from the sky as well as the sun: shadows pick up the blue of the sky above them
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.0
	env.adjustment_contrast = 1.04
	# haze that takes the colour of the sky behind it (aerial perspective), warmer toward the sun
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.4
	env.fog_sun_scatter = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.ssao_detail = 0.6
	env.ssil_enabled = false
	# water mirrors the mountains and shores (screen-space reflections, with the effects setting)
	env.ssr_enabled = true
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = 1.4
	sun.shadow_normal_bias = 1.2
	add_child(sun)
	post = CanvasLayer.new()
	post.layer = -1
	var pr := ColorRect.new()
	pr.set_anchors_preset(Control.PRESET_FULL_RECT)
	pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = preload("res://shaders/post.gdshader")
	pr.material = pm
	post.add_child(pr)
	add_child(post)
	cam = Camera3D.new()
	cam.fov = 70
	cam.near = 0.15
	cam.far = 3800
	cam.rotation_order = EULER_ORDER_YXZ
	add_child(cam)
	cam.current = true
	cam.position = Vector3(player.x, player.y + Player.EYE, player.z)
	cam.rotation = Vector3(player.pitch, player.yaw, 0)

func _start() -> void:
	playing = true
	hud.set_playing(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _next_time() -> void:
	hud.time_btn.text = tod.next()

# ---------- input ----------
func _unhandled_input(event: InputEvent) -> void:
	if not _loaded: return
	if not playing: return
	var on_foot: bool = driving == null and not flying and not on_ferry and not skydiving
	if skydiving and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE:
			sky.pull()
			return
		if event.physical_keycode == KEY_V:
			sky.toggle_view()
			return
		if event.physical_keycode == KEY_E:
			sky.toggle_wings()
			return
	if note_ui.visible:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_F, KEY_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_KP_ENTER]:
			note_ui.close()
			get_viewport().set_input_as_handled()
		return
	for ui in [inv_ui, shop_ui]:
		if ui.visible:
			if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_I, KEY_ESCAPE]:
				ui.close()
				get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_Y,KEY_U]:
		var port := _aland_destination(event.physical_keycode == KEY_U)
		if port != Vector2.INF:
			_fast_travel(port)
			return
	if walk.aboard and not walk.driving and walk.vehicle is Train and event.is_action_pressed("jump"):
		walk.vehicle.cockpit.press("EMERG",1)
		return
	if (on_foot or (on_ferry and not ferry.helm)) and event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_I:
			inv_ui.open()
			return
		# the action bar: 1..9 and 0 take out what's on that slot, or put it away
		var keys := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
		var ki := keys.find(event.physical_keycode)
		if ki >= 0 and not (gear.mode == "rifle" and ki == 9):
			var id: String = inv.bar[ki] if ki < inv.bar.size() else ""
			hotbar.flash()
			if id != "" and inv.has(id): inv.hold("" if inv.held == id else id)
			elif id == "" and inv.held != "": inv.hold("")
			return
		if not walk.aboard and not on_ferry and event.physical_keycode == KEY_C:
			player.crouch = not player.crouch
			return
		if not walk.aboard and not on_ferry and event.physical_keycode == KEY_E:
			# E: the door (or whatever's to hand, inside)
			var ew := _interaction(Vector3(player.x, player.y, player.z))
			if ew != "" and (interiors.inside != "" or ew == "door"):
				_interact(ew, Vector3(player.x, player.y, player.z))
				return
		if gear.mode in ["rifle", "carbine", "pistol"] and gear.key(event.physical_keycode):
			return
		if receiver.on and receiver.key(event.physical_keycode):
			return
	if (on_foot or (on_ferry and not ferry.helm)) and fishing.holding and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		fishing.press(event.pressed)
		return
	if on_foot and demon.active and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_demon_claw()
		return
	if on_foot and gear.mode != "" and event is InputEventMouseButton and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		gear.press(event.button_index, event.pressed)
		return
	if on_foot and receiver.on and event is InputEventMouseButton and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		receiver.press(event.button_index, event.pressed)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		menu.open("map")
		_feed_menu()
		return
	if event.is_action_pressed("ui_cancel"):
		menu.open("map")
		_feed_menu()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var s: float = settings.get("sensitivity", 1.0)
		_look(event.relative.x * s, event.relative.y * s * (-1.0 if settings.get("invert_y", false) else 1.0), 0.0022)
	elif event is InputEventMouseButton and driving and not chase and not interior.hover.is_empty() \
			and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		if event.pressed: interior.press(interior.hover.act, 1 if event.button_index == MOUSE_BUTTON_LEFT else -1)
		else: interior.release()
	elif event is InputEventMouseButton and flying and not chase and aircraft.get("cockpit") != null and not aircraft.cockpit.hover.is_empty() \
			and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		if event.pressed: aircraft.cockpit.press(aircraft.cockpit.hover.act, 1 if event.button_index == MOUSE_BUTTON_LEFT else -1)
	elif event is InputEventMouseButton and not event.pressed:
		if driving: interior.release()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and driving and not event.echo and interior.key(event.physical_keycode, event.pressed):
		pass
	elif event is InputEventKey and flying and not event.echo and aircraft.key(event.physical_keycode, event.pressed):
		pass
	elif event.is_action_pressed("use"):
		_toggle_car()
	elif event.is_action_pressed("camera") and driving:
		chase = not chase
		drive_look = 0.0
		player.pitch = 0.0 if chase else -0.12
		interior.set_cockpit(not chase, cam)
	elif event.is_action_pressed("camera") and flying:
		chase = not chase
		drive_look = 0.0
		player.pitch = 0.0 if chase else -0.15
		aircraft.set_cockpit(not chase, cam)
		cam.near = 0.15 if chase else 0.03
	elif event.is_action_pressed("camera") and on_foot and not walk.aboard:
		third = not third
		hud.show_toast("Third person: you can see yourself now. V again for your own eyes. Mouse wheel: nearer / further." if third else "First person.")
	elif third and on_foot and event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_orbit = clampf(_orbit * (0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14), 1.8, 12.0)
	elif event.is_action_pressed("time"):
		_next_time()

## The Heart takes you: the hands go empty (claws now), the wings and horns come.
func _demon_begin() -> void:
	if not demon.ready_to_use(): return
	inv.hold("")
	demon.begin()
	avatar.set_demon(true)
	avatar.facing = player.yaw + PI
	_note = "The Heart takes you. Space to take to the air."
	_note_t = 2.5

## The minute's up (or you got into something): the wings wither. Up in the air, you fall, and
## your parachute's still on your back.
func _demon_end(timed_out: bool) -> void:
	var was_flying := demon.flying
	var v := demon.vel
	demon.end()
	avatar.set_demon(false)
	if was_flying and timed_out:
		var p := Vector3(player.x, player.y, player.z)
		if p.y - col.floor_y(p.x, p.z, p.y) > 12.0 and interiors.inside == "":
			sky.start_freefall(p, v, player.yaw + PI)
			skydiving = true
			drive_look = 0.0
			player.pitch = 0.0
			_note = "The wings wither. You fall. (Space: the parachute.)"
			_note_t = 3.0
			return
	player.vx = v.x; player.vz = v.z; player.vy = minf(v.y, 0.0)
	player.ground = false

## In the air on the demon's wings (demon.gd does the flying).
func _demon_fly(dt: float, space: bool) -> void:
	var p := Vector3(player.x, player.y, player.z)
	if not demon.flying: demon.take_off(p, Vector3(player.vx, 0, player.vz))
	var np := demon.fly(dt, p, _look_dir(), Input.get_axis("back", "forward"), Input.get_axis("left", "right"), space)
	player.x = np.x; player.y = np.y; player.z = np.z
	player.vx = demon.vel.x; player.vy = demon.vel.y; player.vz = demon.vel.z
	player.ground = not demon.flying
	if player.ground: player.vy = 0.0
	cam.position = Vector3(player.x, player.y + Player.EYE, player.z)
	cam.rotation = Vector3(player.pitch, player.yaw, 0)
	player.fov = lerpf(player.fov, player.base_fov + clampf((demon.vel.length() - 12.0) * 0.5, 0.0, 24.0), minf(1.0, dt * 3.0))

## The claws: a rake at whatever's in front of you, out to 2.6 m.
func _demon_claw() -> void:
	if avatar.swipe > 0.2: return
	avatar.swipe = 1.0
	demon.synth.play("tock")
	var f := Vector3(sin(avatar.facing), 0, cos(avatar.facing))
	var lf := _look_dir()
	if Vector2(lf.x, lf.z).length() > 0.1: f = Vector3(lf.x, lf.y * 0.5, lf.z).normalized()
	var p := Vector3(player.x, player.y + 1.3, player.z)
	avatar.facing = atan2(f.x, f.z)
	for k in 9:
		var a := p + f * (0.3 + k * 0.26)
		var b := a + f * 0.26
		var r: Dictionary = gear.hit_fn.call(a, b) if gear.hit_fn.is_valid() else {}
		if not r.is_empty() and r.get("kind", "") == "animal":
			var at := a.lerp(b, r.t)
			r["point"] = at; r["dist"] = at.distance_to(p); r["v"] = 30.0; r["tof"] = 0.0
			gear.last_shot = {"from": p, "gun": "claws"}
			demon.synth.play("thwack")
			gear._impact(at, "animal")
			gear.hit.emit(r)
			return
		if col.solid_at(b.x, b.y, b.z):
			demon.synth.play("thunk")
			gear._impact(b, "ground")
			return

## Where you're looking, on foot.
func _look_dir() -> Vector3:
	var cp := cos(player.pitch)
	return Vector3(-sin(player.yaw) * cp, sin(player.pitch), -cos(player.yaw) * cp)

## Swinging (web.gd does the physics; you're carried along).
func _web_swing(dt: float, q: bool, jump_tap: bool) -> void:
	if web.state == WebSlinger.SWING and (jump_tap or not q):
		web.release(jump_tap)
	elif web.state == WebSlinger.AIR and q and not _q_prev:
		web.fire(web.pos, web.vel, _look_dir())
	var landed := web.update(dt, Input.get_axis("back", "forward"), Input.get_axis("left", "right"), _look_dir())
	player.x = web.pos.x; player.y = web.pos.y; player.z = web.pos.z
	player.vx = web.vel.x; player.vy = web.vel.y; player.vz = web.vel.z
	player.ground = landed
	if landed:
		player.vy = 0.0
	cam.position = Vector3(player.x, player.y + Player.EYE, player.z)
	cam.rotation = Vector3(player.pitch, player.yaw, 0)
	player.fov = lerpf(player.fov, player.base_fov + clampf((web.vel.length() - 10.0) * 0.6, 0.0, 22.0), minf(1.0, dt * 3.0))

## Third person on foot (V), and always while swinging: the camera stands back over your shoulder,
## pulled in when there's a wall in the way. The rifle, the rod, the receiver and a zoom take you
## back to your own eyes.
func _third_cam(dt: float) -> void:
	var swinging := web.active()
	var on := (third or swinging or demon.active) and gear.mode == "" and not fishing.holding and not receiver.on and player.zoom <= 1.01
	if on and not avatar.visible: avatar.facing = player.yaw + PI
	avatar.visible = on
	if not on: return
	var feet := Vector3(player.x, player.y + (1.3 if player.swimming else 0.0), player.z)
	var rope := Vector3.ZERO
	if web.state == WebSlinger.SWING: rope = web.anchor - (feet + Vector3(0, 1.6, 0))
	avatar.animate(dt, feet, Vector3(player.vx, player.vy, player.vz), player.ground or player.swimming, player.crouch, player.swimming, rope)
	if web.state == WebSlinger.SWING: web.draw_line(avatar.hand())
	var look := _look_dir()
	var right := Vector3(cos(player.yaw), 0, -sin(player.yaw))
	var dist := _orbit * (1.6 if swinging or demon.flying else (1.25 if demon.active else 1.0))
	if demon.active:
		avatar.fly = demon.flying
		avatar.wing = move_toward(avatar.wing, 1.0 if demon.flying else 0.0, dt * 3.0)
		avatar.flap = 1.0 if demon.flying and Input.is_action_pressed("jump") else maxf(0.0, avatar.flap - dt * 2.0)
	var head := Vector3(player.x, player.y + (1.25 if player.crouch else 1.65), player.z)
	var want := head - look * dist + right * 0.55 + Vector3(0, 0.3, 0)
	# pull in in front of walls (and keep out of the ground)
	var steps := 14
	var best := want
	for i in steps + 1:
		var t := float(i) / steps
		var q := head.lerp(want, t)
		if col.hits(q.x, q.z, q.y, 0.25):
			best = head.lerp(want, maxf(0.0, t - 1.0 / steps))
			break
	var fl := col.floor_y(best.x, best.z, best.y) + 0.3
	if best.y < fl: best.y = fl
	if not Planet.far: best.y = maxf(best.y, City.WATER_Y + 0.25)
	cam.position = best
	cam.look_at(head + look * 4.0 + right * 0.3, Vector3.UP)

func _look(dx: float, dy: float, k: float) -> void:
	k *= zoom_k
	if walk.aboard and not walk.driving:
		walk.yaw -= dx*k
		player.pitch = clampf(player.pitch-dy*k,-1.45,1.45)
		return
	if skydiving:
		drive_look -= dx * k
		player.pitch = clampf(player.pitch - dy * k, -1.2, 1.2)
	elif driving or flying:
		drive_look = drive_look - dx * k if chase else clampf(drive_look - dx * k, -2.6, 2.6)
		player.pitch = clampf(player.pitch - dy * k, -1.45, 1.45)
	else:
		player.look(dx, dy, k)

# ---------- cars ----------
func _toggle_car() -> void:
	if skydiving: return
	if walk.aboard:
		walk.use()
		return
	if interiors.inside != "":
		var w := _interaction(Vector3(player.x, player.y, player.z))
		if w != "": _interact(w, Vector3(player.x, player.y, player.z))
		return
	if driving:
		_exit_car()
		return
	if flying:
		_exit_air()
		return
	if on_ferry:
		_ferry_use()
		return
	var me := Vector3(player.x, player.y, player.z)
	if not web.active() and not demon.active and walk.outside_use(): return
	var here := _interaction(me)
	if here != "":
		_interact(here, me)
		return
	if rod_prop and rod_prop.visible and me.distance_to(rod_prop.position) < 2.6:
		rod_prop.visible = false
		inv.add("rod")
		inv.hold("rod")
		hud.show_toast("A fishing rod! Click to cast into the water. 1 puts it away, I opens your backpack.")
		return
	if ferry.at_stop >= 0 and Vector2(player.x, player.z).distance_to(arch.stops[ferry.at_stop].gang) < 10.0:
		_board_ferry()
		return
	if speedboat.near(me, 3.5):
		walk.board_boat(speedboat)
		return
	for sled in sleds:
		if sled.near(me):
			_enter_air(sled)
			return
	for tw in wheels2:
		if tw.near(me):
			_enter_air(tw)
			return
	if heli.near(me):
		_enter_air(heli)
		return
	if lhg and lhg.near(me):
		_enter_air(lhg)
		return
	if is_rides:
		var r = is_rides.near(me)
		if r != null:
			if r is Boat: walk.board_boat(r)
			else: _enter_air(r)
			return
	if plane.near(me):
		_enter_air(plane)
		return
	if jumbo.near(me):
		_enter_air(jumbo)
		return
	if jet.near(me):
		_enter_air(jet)
		return
	if gripen.near(me):
		_enter_air(gripen)
		return
	if xf41 and xf41.near(me):
		_enter_air(xf41)
		return
	if alien.near(me):
		_enter_air(alien)
		return
	if rocket.near(me):
		_enter_air(rocket)
		return
	var car := _near_car()
	if car == null or car.bus: return
	_enter_car(car)
	if car.jeep:
		hud.show_toast("Super Jeep: 38-inch tyres and a snorkel. It fords the glacier rivers (up to about 1.1 m) that drown an ordinary car.")
		return
	hud.show_toast("Road train: a prime mover and three trailers, 53 m of it. Keep left." if car.truck else "Vind RS: 340 km/h, careful" if car.hyper else ("Ulv R4 rally car · Space: handbrake" if car.rally else ("Taxi" if car.taxi else "Sedan")))

## What the Gripen's radar sees: everything else that flies, and the trains.
func _radar_contacts() -> Array:
	var out := []
	for v in [heli, plane, jumbo, jet, alien] + ([lhg] if lhg else []):
		if v != aircraft and v.visible: out.append([v.global_position, "air"])
	for pl in air_traffic.planes:
		var nd: Node3D = pl.node
		if nd.visible: out.append([nd.global_position, "air"])
	for t in [train, dk_train]:
		if t: out.append([t.global_position, "ground"])
	return out

## Tests: the XF-41 from the runway's end: take-off, climb, top speed, roll rate, the assist's
## wings-levelling, the gun and the rockets at a target, the canopy and gear; printed.
func _xf41_test() -> void:
	var x := xf41
	var uu := Hrafnsnes.u()
	var p0 := Hrafnsnes.at(-Hrafnsnes.HL + 20.0, 0.0)
	x.global_transform = Transform3D(Basis(Vector3.UP, atan2(uu.x, uu.y)), Vector3(p0.x, City.ground_y(p0.x, p0.y), p0.y))
	x.engine = true; x.power = true; x.spool = 1.0; x.throttle = 1.0
	var dt := 1.0 / 30.0
	var t := 0.0
	var t_rot := -1.0
	var t_off := -1.0
	var roll_m := 0.0
	var g0 := x.global_position
	while t < 60.0:
		t += dt
		var ein := 0.0
		if x.on_ground and x.speed_kmh() > 175.0: ein = -0.8
		if x.on_ground and ein < 0 and t_rot < 0: t_rot = t
		if not x.on_ground: ein = clampf((0.22 - asin(x.global_basis.z.y)) * -3.0, -1.0, 1.0)
		if not x.on_ground and t_off < 0:
			t_off = t
			roll_m = Vector2(x.global_position.x - g0.x, x.global_position.z - g0.z).length()
		if t_off > 0 and t > t_off + 4.0: x.gear = false
		x.bot = {"up": 1.0, "ein": ein}
		x.fly(dt)
	print("xf41test: rotate %.1f s, airborne %.1f s after %.0f m (runway %.0f m); after 60 s %.0f km/h, %.0f m up, gear %s" % [t_rot, t_off, roll_m, Hrafnsnes.HL * 2.0, x.speed_kmh(), x.altitude(), "up" if not x.gear else "down"])
	# level at full afterburner for 40 s: the top speed
	var vmax := 0.0
	for i in int(40.0 / dt):
		var ein2 := clampf(x.vel.y * 0.05 + (asin(x.global_basis.z.y)) * 2.0, -0.6, 0.6)
		x.bot = {"up": 1.0, "ein": ein2}
		x.fly(dt)
		vmax = maxf(vmax, x.speed_kmh())
	print("xf41test: level flat out: %.0f km/h (Mach %.2f), %.0f m up" % [vmax, vmax / 3.6 / 340.0, x.altitude()])
	# roll rate: full stick for a second
	var b0 := x._bank()
	var turned := 0.0
	var last := b0
	for i in 30:
		x.bot = {"up": 0.6, "ain": 1.0}
		x.fly(dt)
		var bk := x._bank()
		turned += absf(wrapf(bk - last, -PI, PI))
		last = bk
	print("xf41test: roll rate about %.0f°/s" % rad_to_deg(turned / 1.0))
	# the assist: banked, then let go
	for i in 20:
		x.bot = {"up": 0.6, "ain": 0.6}
		x.fly(dt)
	var bank_in := rad_to_deg(x._bank())
	for i in int(4.0 / dt):
		var st := x.assisted(0.0, 0.0)
		x.bot = {"up": 0.6, "ein": st.x, "ain": st.y}
		x.fly(dt)
	print("xf41test: assist: banked %.0f°, let go 4 s: %.0f° bank, %.1f m/s climb" % [bank_in, rad_to_deg(x._bank()), x.vel.y])
	# the training kit: a target 900 m dead ahead, the gun then a rocket
	var tg: Node3D = x.targets[0]
	var home_t: Vector3 = tg.global_position
	tg.global_position = x.global_position + x.global_basis.z * 900.0
	x.weapon = 0
	x.trigger = true
	var sc0 := x.score
	for i in int(1.5 / dt):
		x.bot = {"up": 0.6}
		tg.global_position = x.global_position + x.global_basis.z * 700.0
		x.fly(dt)
	x.trigger = false
	var gun_hit := x.score > sc0
	for i in 60:
		x.bot = {"up": 0.6}
		x.fly(dt)
	tg.visible = true
	tg.global_position = x.global_position + x.global_basis.z * 1200.0 + x.global_basis.x * 120.0
	x.tgt_i = 0
	var sc1 := x.score
	x.fire_rocket()
	for i in int(5.0 / dt):
		x.bot = {"up": 0.6}
		x.fly(dt)
	print("xf41test: gun %s (%d rounds left), rocket %s (%d left), score %d" % ["hit" if gun_hit else "MISSED", x.gun_rounds, "hit" if x.score > sc1 else "MISSED", x.rockets, x.score])
	tg.global_position = home_t
	tg.visible = true
	x.bot = {}

## Hrafnsnes: the station, the XF-41 in its hangar, the targets and gates for it, somebody's bike.
func _place_hrafnsnes() -> void:
	if iceland == null or not iceland.ok or is_nan(Hrafnsnes.ry): return
	hrafn = Hrafnsnes.new()
	hrafn.build(iceland, col)
	xf41 = XF41.new()
	add_child(xf41)
	xf41.setup(col, hrafn.spawn)
	xf41.toast.connect(hud.show_toast)
	xf41.targets = hrafn.targets
	xf41.gates = hrafn.gates
	xf41.wpts = hrafn.waypoints()
	if hrafn.bike_at != Vector2.INF:
		_add_two_wheeler(hrafn.bike_at, Hrafnsnes.YAW, TwoWheeler.BIKE, 0x2a6a4a)
	print("  XF-41 in its hangar at %s" % xf41.global_position)

## The rideable bikes in Copenhagen's racks and the box mopeds at Danish farm gates.
func _place_two_wheelers() -> void:
	if denmark == null or not denmark.ok: return
	var bikes := [Vector2(-2382, 2662), Vector2(-2286, 2578), Vector2(-2244, 2592), Vector2(-2606, 2700), Vector2(-2058, 2660), Vector2(-2100, 2860), Vector2(-1916, 2700), Vector2(-2468, 2690), Vector2(-2728, 2626), Vector2(-2560, 2667)]
	var cols := [0x1f3a2a, 0x1c2a4a, 0x7a1e22, 0x1a1a1c, 0xd8d4c8, 0x2a6a8a, 0x3a3a3c, 0x8a6a2a, 0x1f3a2a, 0x7a1e22]
	for i in bikes.size():
		var q := _free_spot(bikes[i], 0.5)
		if q == Vector2.INF: continue
		_add_two_wheeler(q, 0.4 + i * 1.3, TwoWheeler.BIKE, cols[i])
	# mopeds: by the gate of a farm, where its track meets the road
	var gates := []
	for r in denmark.D.roads:
		if not str(r.n).begins_with("Markvej"): continue
		var a := Vector2(r.p[0][0], r.p[0][1])
		var b := Vector2(r.p[r.p.size() - 1][0], r.p[r.p.size() - 1][1])
		var d := (a - b).normalized()
		gates.append([b + d * 9.0 + Vector2(-d.y, d.x) * 3.0, atan2(-d.x, -d.y)])
	gates.sort_custom(func(g1, g2): return g1[0].x < g2[0].x)
	var mcols := [0xc8202a, 0xe8dcb0, 0x2a8a8a, 0xd8642a, 0x2a5aa8, 0xc8202a, 0x6a8a3a, 0xc8202a]
	var n := mini(8, gates.size())
	for i in n:
		var g: Array = gates[int((i + 0.5) * gates.size() / n)]
		var q := _free_spot(g[0], 0.6)
		if q == Vector2.INF: continue
		_add_two_wheeler(q, g[1] + 1.4, TwoWheeler.MOPED, mcols[i])
	# and one outside Nyborg's station, over the Great Belt from Sjælland
	var rq := _free_spot(Vector2(-4400, 2884), 0.6)
	if rq != Vector2.INF: _add_two_wheeler(rq, 1.6, TwoWheeler.MOPED, 0xc8202a)
	print("  two wheels: %d bikes, %d mopeds" % [wheels2.filter(func(t): return t.kind == TwoWheeler.BIKE).size(), wheels2.filter(func(t): return t.kind == TwoWheeler.MOPED).size()])

func _add_two_wheeler(q: Vector2, yaw: float, k: int, hex: int) -> void:
	var tw := TwoWheeler.new()
	add_child(tw)
	tw.setup(col, Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, City.ground_y(q.x, q.y), q.y)), k, hex)
	tw.toast.connect(hud.show_toast)
	wheels2.append(tw)

## The nearest open bit of ground (no wall, not in the water) within 14 m of p, or INF.
## Iceland's vehicles: the Super Jeeps, the yellow bus, a snowmobile up on Vatnajökull, the coast
## guard's helicopter; and the rest (boats, horses, the Norröna...) in IcelandRides.
func _place_iceland_rides() -> void:
	if iceland == null or not iceland.ok: return
	var jeeps := [[Vector2(-7470, -2730), Color(0.92, 0.92, 0.9)], [Vector2(-6915, -2395), Color(0.5, 0.08, 0.06)]]
	for j in jeeps:
		var at := _roadside(iceland, j[0], 1.7, 2.6, 1.15)
		if at.is_empty(): continue
		var car := fleet.make_jeep(self, at[0].x, at[0].y, at[1], j[1])
		print("  super jeep at (%.0f, %.0f)" % [car.x, car.z])
	var bs := _roadside(iceland, Vector2(-7520, -2800), 1.9, 6.1, 1.35)
	if not bs.is_empty():
		var bus := fleet.make_bus(self, bs[0].x, bs[0].y, bs[1], "14", "Hlemmur")
		print("  strætó at (%.0f, %.0f)" % [bus.x, bus.z])
	# the snowmobile: from Jökulsárlón up towards the middle of Vatnajökull, 40 m onto the ice
	var ice_c := Vector2(-5318, -2936)
	var from := Vector2(-5550, -2700)      # (up from Skaftafell: the cap is gentlest that way)
	var d := (ice_c - from).normalized()
	# (on the ice, past its steep snout: where the cap lies gentlest over the next 60 m)
	var best_q := Vector2.INF
	var best_g := 0.25
	for k in 200:
		var q := from.lerp(ice_c, k / 200.0)
		if iceland.kind_at(q.x, q.y) != IcelandLand.I_ICE: continue
		var gmax := 0.0
		for o: float in [0.0, 30.0, 60.0]:
			var a: Vector2 = q + d * o
			gmax = maxf(gmax, Vector2(iceland.terrain(a.x + 20, a.y) - iceland.terrain(a.x - 20, a.y), iceland.terrain(a.x, a.y + 20) - iceland.terrain(a.x, a.y - 20)).length() / 40.0)
		if gmax < best_g:
			best_g = gmax
			best_q = q
	if best_q != Vector2.INF:
		var q := best_q
		var sled := Snowmobile.new()
		add_child(sled)
		sled.setup(col, Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(q.x, City.ground_y(q.x, q.y), q.y)), 0x2a6ab8)
		sled.home_fuel = sled.global_position
		sled.toast.connect(hud.show_toast)
		sleds.append(sled)
		print("  snowmobile on Vatnajökull at (%.0f, %.0f), the ice %.0f %% steep" % [q.x, q.y, best_g * 100.0])
	# the coast guard's helicopter, on the hard standing by the harbour
	var hp := _free_spot(Vector2(-7585, -2715), 7.5)
	if hp != Vector2.INF:
		lhg = Helicopter.new()
		lhg.livery = "lhg"
		lhg.reg = "TF-LHG"
		add_child(lhg)
		lhg.setup(col, Transform3D(Basis(Vector3.UP, 0.8), Vector3(hp.x, City.ground_y(hp.x, hp.y), hp.y)))
		lhg.toast.connect(hud.show_toast)
		lhg.exit_requested.connect(_exit_air)
		lhg.exploded.connect(_on_exploded)
		print("  coast guard helicopter at (%.0f, %.0f)" % [hp.x, hp.y])
	is_rides = IcelandRides.new()
	add_child(is_rides)
	is_rides.setup(self)

## Beside a road near p (a street or main road within 400 m, the nearest stretch that has room):
## [spot, yaw along the road], off the carriageway by its width plus off, the whole footprint
## (half_len by half_w) clear down at bumper height, or [] if none.
func _roadside(L: NorwayLand, p: Vector2, off: float, half_len := 2.6, half_w := 1.15) -> Array:
	var cands := []
	for r in L.roads:
		if not r.kind in ["street", "main", "road"]: continue
		var pts: PackedVector2Array = r.pts
		for k in range(0, pts.size() - 1, 2):
			var d := pts[k].distance_to(p)
			if d < 400.0: cands.append([d, pts[k], (pts[k + 1] - pts[k]).normalized(), float(r.w), r])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	for c in cands.slice(0, 60):
		var u: Vector2 = c[2]
		var n := Vector2(-u.y, u.x)
		for side: float in [1.0, -1.0]:
			var q: Vector2 = c[1] + n * side * (float(c[3]) + off)
			if L is IcelandLand and L._at_junction(q, c[4]): continue
			var ok := true
			var y := City.ground_y(q.x, q.y)
			var a := -half_len
			while a <= half_len and ok:
				for b: float in [-half_w, 0.0, half_w]:
					var s := q + u * a + n * b
					if not City.in_world(s.x, s.y, 0.3) or col.hits(s.x, s.y, City.ground_y(s.x, s.y) + 0.25, 0.1) or absf(City.ground_y(s.x, s.y) - y) > 0.8:
						ok = false
						break
				a += 1.0
			# (and room to drive off along the road)
			for e in 6:
				var s := q + u * (half_len + 2.0 + e * 1.5)
				if col.hits(s.x, s.y, City.ground_y(s.x, s.y) + 0.25, half_w): ok = false
			if ok: return [q, atan2(u.x, u.y)]
	return []

func _free_spot(p: Vector2, r: float) -> Vector2:
	for ring in 15:
		var n := maxi(1, ring * 6)
		for k in n:
			var a := TAU * k / n
			var q := p + Vector2(cos(a), sin(a)) * ring
			if not City.in_world(q.x, q.y, 0.3): continue
			var y := City.ground_y(q.x, q.y)
			if City.land_y(q.x, q.y) < City.WATER_Y + 0.1 and y < City.WATER_Y + 0.5: continue
			if col.hits(q.x, q.y, y + 0.5, r + 0.4) or col.hits(q.x, q.y, y + 1.2, r + 0.4): continue
			return q
	return Vector2.INF

func _enter_air(a) -> void:
	aircraft = a
	flying = true
	chase = true
	drive_look = 0.0
	player.pitch = 0.0
	a.enter()
	a.set_cockpit(false, cam)
	if a is TwoWheeler:
		hud.show_toast("Cykel: W pedal, Shift stand on the pedals, B bell" if a.kind == TwoWheeler.BIKE else "Knallert: I starts it, 45 km/h flat out")
		return
	if a == lhg:
		hud.show_toast("Landhelgisgæslan TF-LHG: the coast guard's helicopter")
		return
	if a is Node and a.has_method("title"):
		hud.show_toast(a.title())
		return
	hud.show_toast("Helicopter OH-HKJ" if a == heli else ("Cessna 172 OH-CSK" if a == plane else ("Boeing 747 SE-LNA \"Linnéa\" · I quick start, V flight deck" if a == jumbo else ("Snowmobile" if a is Snowmobile else (("DSB IC3 · København H – Aarhus H" if a.dk else "SJ Rc6 and InterCity coaches") if a is Train else (("XF-41 Nightjar · Hrafnsnes · I powers up, V for the cockpit" if a is XF41 else ("JAS 39 Gripen E · F 17 · I starts it, V for the cockpit" if a is Gripen else "VX-1 VTOL fighter")) if a is Jet else ("…" if a is AlienCraft else ("Nordstjärnan · Kiruna rymdbas" if a is Rocket else "Speedboat"))))))))

func _exit_air() -> void:
	if aircraft == null: return
	if aircraft in _air_list() and _airborne(aircraft):
		_bail_out()
		return
	if not aircraft.leave():
		# it won't let you out tidily (moving, nowhere to step): out you go anyway
		_force_exit()
		return
	aircraft.set_cockpit(false, cam)
	var p: Vector3 = aircraft.exit_point()
	player.x = p.x; player.z = p.z
	player.y = col.floor_y(p.x, p.z, aircraft.global_position.y + 0.5)
	player.vx = 0; player.vy = 0; player.vz = 0; player.ground = true
	player.yaw = aircraft.heading_yaw() + PI
	cam.near = 0.15
	chase = false
	flying = false
	aircraft = null

## Out of a boat, a train or a snowmobile that won't let you out tidily: over the side into the
## water (you swim), or off a moving one with a tumble, or just out beside it.
func _force_exit() -> void:
	var a = aircraft
	var yaw: float = a.heading_yaw() if a.has_method("heading_yaw") else (a.get("yaw") if a.get("yaw") != null else atan2(a.global_basis.z.x, a.global_basis.z.z))
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var side := Vector3(cos(yaw), 0, -sin(yaw))
	var v: Vector3 = a.vel if a.get("vel") is Vector3 else fwd * float(a.get("v") if a.get("v") != null else 0.0)
	var half: float = a.get("beam") * 0.5 + 1.2 if a.get("beam") != null else 2.5
	var base: Vector3 = a.global_position
	if a is Train: base = (a.bodies[0] if a.cab_end == 0 else a.bodies[a.bodies.size() - 1]).global_position
	var p: Vector3 = base + side * (3.0 if a is Train else half)
	a.set_cockpit(false, cam)
	a.occupied = false
	if a.get("synth") != null: a.synth.active = false
	if a.get("throttle") != null: a.throttle = 0.0
	if a is Train: a.lever = -0.6
	cam.near = 0.15
	chase = false
	flying = false
	aircraft = null
	if not Planet.far and City.land_y(p.x, p.z) < City.WATER_Y - 1.3:
		player.x = p.x; player.z = p.z; player.y = City.WATER_Y - 2.0
		player.vx = 0; player.vy = 0; player.vz = 0; player.ground = false
		player.yaw = yaw + PI + PI / 2
		hud.show_toast("Over the side! You're swimming (Shift to swim faster).")
		return
	if v.length() > 3.0:
		sky.start_tumble(p + Vector3(0, 1.0, 0), v + side * 2.5 + Vector3(0, 2.0, 0), yaw)
		skydiving = true
		drive_look = 0.0
		player.pitch = 0.0
		return
	player.x = p.x; player.z = p.z
	player.y = col.floor_y(p.x, p.z, a.global_position.y + 2.0)
	player.vx = 0; player.vy = 0; player.vz = 0; player.ground = true
	player.yaw = yaw + PI

## Everything that flies (and so can explode, be bailed out of, and has its own loop).
func _air_list() -> Array:
	return [heli, plane, jumbo, jet, gripen, alien, rocket] + ([lhg] if lhg else []) + ([xf41] if xf41 else [])

## In the air (or moving fast on the runway's not enough: in the air).
func _airborne(a) -> bool:
	if a is Helicopter: return not a.landed
	return not a.on_ground

## F in flight: out you go. From the VX-1 that's the ejection seat; from anything else you jump,
## and it flies on without you (not for long).
func _bail_out() -> void:
	var a = aircraft
	var b: Basis = a.global_basis
	var v: Vector3 = a.vel
	var facing := atan2(b.z.x, b.z.z)
	a.set_cockpit(false, cam)
	a.occupied = false
	a.synth.active = false
	if a is Jet:
		a.engine = false
		a.ejected = true
		var glass: MeshInstance3D = a.canopy_mi
		var eye_l: Vector3 = a.eye_local()
		var seat_p: Vector3 = a.cockpit.global_transform * Vector3(0, eye_l.y - 0.9, eye_l.z)
		sky.start_eject(seat_p, v, facing, b.y, glass)
		if glass: glass.visible = false
		hud.show_toast("EJECT! EJECT! EJECT!")
	else:
		if a == rocket and (rocket.zone == 1 or rocket.global_position.y > 15000.0):
			# out in space: the escape capsule brings you home, and drops you over the city
			rocket.occupied = false
			rocket.reset()
			cam.near = 0.1
			flying = false
			aircraft = null
			chase = false
			var home := Vector3(City.ave_x(3), 2600.0, City.st_z(4))
			if Planet.far: planet.go_home()
			sky.start_freefall(home, Vector3(0, -30, 0), 0.0)
			skydiving = true
			drive_look = 0.0
			player.pitch = 0.0
			hud.show_toast("The escape capsule brings you home, 2.6 km over Midtown. Space opens your parachute.")
			return
		if a is Helicopter:
			a.engine = false
			a.collective = 0.0
		elif a == alien:
			pass        # (it hovers where you left it)
		elif a == rocket:
			rocket.throttle = 0.0
			rocket.engine = false
		elif a == plane:
			plane.throttle = 0.0
		elif a == jumbo:
			jumbo.ap = false
			jumbo.at = false
			jumbo.stab = false
			for k in 4: jumbo.thr[k] = 0.15
		var off := 6.5 if a == jumbo else 3.0
		var p: Vector3 = a.global_position + b.y * 0.5 - b.x * off
		sky.start_freefall(p, v - b.x * 2.5, facing)
		hud.show_toast("You jumped! Space opens your parachute.")
	cam.near = 0.1
	flying = false
	aircraft = null
	chase = false
	skydiving = true
	drive_look = 0.0
	player.pitch = 0.0

## You, in the air: the skydiver flies, and when you're down and up again you're back on your feet.
func _skydive(dt: float) -> void:
	sky.update(dt, cam, drive_look, player.pitch, player.base_fov)
	player.x = sky.pos.x; player.y = sky.pos.y; player.z = sky.pos.z
	if sky.done:
		skydiving = false
		sky.done = false
		player.y = col.floor_y(player.x, player.z, sky.pos.y + 0.5)
		player.vx = 0; player.vy = 0; player.vz = 0; player.ground = true
		player.yaw = sky.yaw + PI
		player.pitch = 0.0
		player.fov = player.base_fov
		cam.near = 0.15
		drive_look = 0.0
		cam.fov = player.base_fov

## The cars you jumped out of roll on, slowing, till they stop.
func _roll_runaways(dt: float) -> void:
	var k := 0
	while k < _runaways.size():
		var car: Vehicle = _runaways[k]
		if car == driving:
			_runaways.remove_at(k)
			continue
		fleet.drive(car, dt, 0.0, 0.08, 0.0, false, "N", false)
		if absf(car.v) < 0.25:
			car.v = 0.0
			fleet.place(car)
			_runaways.remove_at(k)
			continue
		k += 1

func _on_exploded(p: Vector3, size: float, tint: Color) -> void:
	Kaboom.spawn(fx, p, size, tint, cam.global_position)

func _enter_car(car: Vehicle) -> void:
	driving = car
	if car.caravan: car.caravan.set_open(false)
	car.set_meta("touched", true)
	drive_look = 0.0
	lap_t = -1.0
	fleet.adopt(car)
	player.pitch = 0.0 if chase else -0.12
	interior.attach(car)
	interior.fit_lamps(fleet.body_box(car))
	interior.set_cockpit(not chase, cam)
	fleet.place(car)

func _exit_car() -> void:
	if walk.driving:
		walk.stand()
		return
	var car := driving
	if absf(car.v) > 3:
		# out of a moving car: the door, the road, a lot of rolling; the car rolls on without you
		var p := Vector3(car.x, car.y + 0.7, car.z) - car.right() * 1.4
		var v := car.forward() * car.v - car.right() * 2.5 + Vector3(0, 2.0, 0)
		car.cab.lock = false
		interior.detach()
		_runaways.append(car)
		driving = null
		cam.near = 0.15
		drive_look = 0.0
		player.pitch = 0.0
		sky.start_tumble(p, v, car.yaw)
		skydiving = true
		return
	# step out on the driver's side, or the other side if that is blocked
	for side in [1.0, -1.0]:
		var p: Vector3 = Vector3(car.x, 0, car.z) - car.right() * side * 2.0
		if City.in_world(p.x, p.z, 0.8) and not col.hits(p.x, p.z, car.y, 0.45, car):
			player.x = p.x; player.z = p.z
			player.y = col.floor_y(p.x, p.z, car.y + 0.5)
			player.vx = 0; player.vy = 0; player.vz = 0; player.ground = true
			player.yaw = car.yaw + PI
			car.v = 0; car.vs = 0; car.w = 0
			car.cab.lock = false
			interior.detach()
			fleet.place(car)
			cam.near = 0.15
			driving = null
			return
	hud.show_toast("No room to get out")

func _drive(dt: float) -> void:
	var car := driving
	var accel := Input.get_action_strength("forward")
	var brake := Input.get_action_strength("back")
	var st := Input.get_axis("right", "left")
	if _dev_auto:  # scripted test drive from --autodrive
		accel = 1.0
		st = 0.35 if clock > 5.0 else 0.0
	interior.set_pedals(accel, brake)
	var x0 := car.x
	var z0 := car.z
	var bump := fleet.drive(car, dt, accel, brake, st, Input.is_action_pressed("jump") or interior.parked_brake() or (car.bus and (car.cab.d1>0 or car.cab.d2>0 or car.cab.d1_t or car.cab.d2_t)),
			interior.gear(), interior.running())
	_lap_timer(car, x0, z0, dt)
	if car.drowned and interior.running():
		interior.st.ign = 1
		interior.synth.play("clunk")
		hud.show_toast("High-voltage protection shut down the drive: water too deep." if car.electric else "Water over the air intake: the engine's drowned. Too deep for this one (a Super Jeep breathes through its snorkel).")
	player.x = car.x; player.z = car.z; player.y = car.y
	if chase:
		var H := car.yaw + drive_look
		var el := clampf(0.3 - player.pitch, -0.08, 1.4)
		var D := 16.5 if car.caravan else 22.0 if car.truck else (16.0 if car.bus else (9.0 if car.jeep else 7.5))
		var ty := car.y + (2.3 if car.caravan else 3.2 if car.truck else (2.6 if car.bus else (1.6 if car.jeep else Vehicle.HEIGHT * 0.6)))
		var p := Vector3(car.x - sin(H) * cos(el) * D, ty + sin(el) * D, car.z - cos(H) * cos(el) * D)
		p.y = maxf(p.y, City.ground_y(p.x, p.z) + 0.6)
		cam.position = p
		cam.look_at(Vector3(car.x, ty, car.z))
		player.yaw = H + PI
	else:
		cam.global_transform = interior.eye_transform(player.pitch, drive_look)
		player.yaw = car.yaw + PI + drive_look
	player.fov = player.base_fov + 2
	interior.update(dt, cam)
	if bump > 6: hud.show_toast("Bump")

# ---------- the backpack, fishing, the herds ----------
func _inv_changed() -> void:
	var on_foot: bool = driving == null and not flying and not on_ferry
	fishing.set_holding(inv.held == "rod" and on_foot)
	gear.set_mode(inv.held if inv.held in ["rifle", "rangefinder", "windmeter", "carbine", "pistol", "bat", "klubba", "kofot", "demon_heart"] and on_foot and not walk.aboard else "")
	gear.hunter_level = inv.level("hunting")
	fishing.skill = inv.level("angling")
	Stuga.refresh(inv)

# ---------- the hunting life ----------
# ---------- the planet ----------
## For the planet map and the radar: where you are, which way you're heading, the islands.
func _planet_info() -> Dictionary:
	var me3 := Vector3(player.x, player.y, player.z)
	var w := Planet.where(me3)
	var t := Planet.to_true(me3)
	var f := Planet.Xi.basis * (-cam.global_basis.z)
	var a0: Vector3 = Planet.at(w.x, w.y)[0]
	var ur := ((Planet.at(w.x + 5.0, w.y)[0] as Vector3) - a0).normalized()
	var up := ((Planet.at(w.x, w.y + 0.001)[0] as Vector3) - a0).normalized()
	var dr := f.dot(ur)
	var dp := f.dot(up)
	var dir := Vector2(cos(w.y), sin(w.y)) * dr + Vector2(-sin(w.y), cos(w.y)) * dp
	var isl := []
	for i in planet.islands.list:
		if i.has("place"): continue      # a continent: drawn by its coast instead
		var o: Vector3 = (i.pose as Transform3D).origin
		var s := Planet.surface(o)
		isl.append([i.name, s[2], s[3]])
	if _aus_shape.is_empty() and planet.islands.continent: _aus_shape = planet.islands.continent.outline_map()
	return {"me": w, "dir": dir.normalized() if dir.length() > 0.01 else Vector2(0, -1), "islands": isl, "true": t,
		"shapes": [["Australia", _aus_shape]] if not _aus_shape.is_empty() else []}

var _aus_shape: Array = []

## Does this vehicle's flight model run? At home, all but any left out at sea; out at sea, only
## the ones out there with you (and near enough for the chart to be flat under them).
func _runs(v) -> bool:
	if not Planet.far: return not v in _out
	if not v in _out: return false
	var p: Vector3 = v.global_position
	return Vector2(p.x, p.z).length() < 3000.0

## What isn't part of the map when the chart moves: you, your vehicles out at sea, the camera,
## the UI, the things in your hands.
func _planet_keep() -> Array:
	if flying and aircraft and not aircraft in _out: _out.append(aircraft)
	var cars := []
	for c in _out_cars:
		if c.model: cars.append(c.model)
		if c.solo: cars.append(c.solo)
		cars.append_array(c.trailers)
	return [cam, $Sun, planet, gear, receiver, fishing, hud, menu, sky, fx, avatar, web] + _out + cars

## The parked road trains, set down on their spots in the chart (until someone drives one away).
func _seat_trucks() -> void:
	var ct: Continent = planet.islands.continent
	if ct == null or not Planet.far: return
	for c in _out_cars:
		if not c.truck or c.has_meta("touched") or not c.has_meta("spot"): continue
		var sp: Array = c.get_meta("spot")
		var q: Vector2 = sp[0]
		var d: Vector2 = sp[1]
		var P := Planet.X * (ct.pose * ct._lay(q.x, q.y, ct.height(q.x, q.y)))
		var d3 := Planet.X.basis * (ct.pose.basis * Vector3(d.x, 0.0, d.y))
		c.x = P.x; c.z = P.z
		c.y = City.ground_y(P.x, P.z)
		c.yaw = atan2(d3.x, d3.z)
		var f := Vector3(sin(c.yaw), 0, cos(c.yaw))
		for k in c.t_pos.size():
			c.t_pos[k] = Vector3(c.x, c.y, c.z) - f * (2.6 + 12.0 + 14.6 * k)
		c.v = 0.0
		fleet.place(c)

## The car within reach to get into: at home the street grid knows; out round the planet only
## the cars you brought out are there.
func _near_car() -> Vehicle:
	if not Planet.far: return fleet.nearest(player.x, player.z)
	for c in _out_cars:
		if c.contains(player.x, player.z, 1.6): return c
	return null

## The chart moved (planet.gd): carry you and everything with you across to the new one.
func _on_recentered(D: Transform3D) -> void:
	var yaw_d := atan2(-D.basis.x.z, D.basis.x.x)
	var p := D * Vector3(player.x, player.y, player.z)
	player.x = p.x; player.y = p.y; player.z = p.z
	player.yaw += yaw_d
	var pv := D.basis * Vector3(player.vx, player.vy, player.vz)
	player.vx = pv.x; player.vy = pv.y; player.vz = pv.z
	for c in _out_cars:
		var cp := D * Vector3(c.x, c.y, c.z)
		c.x = cp.x; c.y = cp.y; c.z = cp.z
		c.yaw += yaw_d
		for k in c.t_pos.size(): c.t_pos[k] = D * (c.t_pos[k] as Vector3)
		fleet.place(c)
	for v in _out:
		if v.has_method("planet_move"): v.planet_move(D)
		else:
			v.global_transform = D * v.global_transform
			if "vel" in v: v.vel = D.basis * v.vel
	cam.global_transform = D * cam.global_transform
	if free_cam != null: free_cam = D * free_cam
	if sky: sky.planet_move(D)
	if web: web.planet_move(D)
	if fx:
		for k in fx.get_children(): (k as Node3D).global_transform = D * (k as Node3D).global_transform
	if Planet.far and not _far_seen:
		call_deferred("_seat_trucks")      # (once the chart has finished moving)
	_far_seen = Planet.far
	if not Planet.far:
		# home: anything that came back inside the map's circle is part of the map again
		_out = _out.filter(func(v): return Planet.rho_of(v.global_position) > Planet.D0)

func _open_map_for_shot() -> void:
	await get_tree().create_timer(1.0).timeout
	menu.open("map")
	_feed_menu()
	var c := Vector2(player.x, player.z)
	menu.world_map.scale_px = 0.9
	menu.world_map.origin = c - menu.world_map.size / 0.9 * 0.5
	menu.world_map.queue_redraw()

func _letter() -> void:
	hud.show_toast("A letter from your great-aunt Signe's lawyer: 11 000 kr, and a note in her hand: \"Go and see Ture at Jakt & Fiske in Ekeby. And buy the cabin by Åsnen if you ever can.\"")

## What's here to use with F, on foot: "carcass", "counter", "board", "sign", "bed" or "".
## Svartholet: the mouth of an old mine in a steep Norwegian hillside, a little way up from a
## road, so you see it driving by. The hill rises behind it; it faces down to the road.
func _place_cave() -> void:
	var best_s := 0.0
	var n_cand := 0
	var mouth := Vector2.ZERO
	var out2 := Vector2.ZERO
	for r in norway.roads:
		if not (r is Dictionary) or not r.has("pts") or r.get("kind", "") in ["street", "track"]: continue
		var pts: PackedVector2Array = r.pts
		for k in range(2, pts.size() - 2, 5):
			var q := pts[k]
			if not norway.contains(q.x, q.y) or south.contains(q.x, q.y): continue
			var h0 := City.ground_y(q.x, q.y)
			if h0 < 25.0: continue
			var d := (pts[k + 1] - pts[k - 1]).normalized()
			var n := Vector2(-d.y, d.x)
			for e in [-1.0, 1.0]:
				for off in [14.0, 20.0, 28.0, 38.0]:
					var c: Vector2 = q + n * e * off
					var hc := City.ground_y(c.x, c.y)
					var hb := City.ground_y(c.x + n.x * e * 8.0, c.y + n.y * e * 8.0)
					var slope := (hb - hc) / 8.0
					if hc - h0 < 0.3 or hc - h0 > 20.0 or norway.mask_at(c.x, c.y) & NorwayLand.M_ROAD: continue
					# a level apron to stand on in front, the rock rising behind
					var hf := City.ground_y(c.x - n.x * e * 3.0, c.y - n.y * e * 3.0)
					if absf(hf - hc) > 0.9: continue
					slope = minf(slope, 2.5)
					n_cand += 1
					if slope > best_s:
						best_s = slope
						mouth = c
						out2 = -n * e
	if best_s <= 0.15:
		print("  Svartholet: no hillside found (%d candidates, best %.2f, %d roads)" % [n_cand, best_s, norway.roads.size()])
		return
	var gy := City.ground_y(mouth.x, mouth.y)
	var out := Vector3(out2.x, 0, out2.y)
	var right := out.cross(Vector3.UP).normalized()
	var m := Vector3(mouth.x, gy, mouth.y)
	cave_at = m
	var g := GeoBuilder.new()
	var e := GeoBuilder.new()
	var R := RandomNumberGenerator.new()
	R.seed = 666
	# the dark inside: the arch's opening and a short dark throat back into the hill
	for k in 8:
		var a0 := PI * k / 8.0
		var a1 := PI * (k + 1) / 8.0
		var A := m + right * cos(a0) * 1.6 + Vector3(0, sin(a0) * 2.9, 0) - out * 0.2
		var B := m + right * cos(a1) * 1.6 + Vector3(0, sin(a1) * 2.9, 0) - out * 0.2
		e.face([A, B, m - out * 0.2 + Vector3(0, 0.6, 0)], out, Color(0.015, 0.012, 0.01))
		g.face([A, B, B - out * 6.0, A - out * 6.0], -(A + B) * 0.5 + (m + Vector3(0, 1.2, 0)) * 1.0, Color(0.07, 0.065, 0.06))
	e.face([m - right * 1.6 - out * 0.2 + Vector3(0, 0.02, 0), m + right * 1.6 - out * 0.2 + Vector3(0, 0.02, 0), m + right * 1.6 - out * 6.0 + Vector3(0, 0.02, 0), m - right * 1.6 - out * 6.0 + Vector3(0, 0.02, 0)], Vector3.UP, Color(0.03, 0.025, 0.02))
	# a rocky outcrop round it: big rough rocks piled up the slope and over the mouth
	for k in 34:
		var a := R.randf_range(-0.25, PI + 0.25)
		var rr := R.randf_range(2.2, 4.2)
		var c := m + right * cos(a) * rr * 1.1 + Vector3(0, sin(a) * rr * 1.15 - 0.3, 0) - out * R.randf_range(0.3, 2.5)
		var sz := R.randf_range(0.8, 1.9)
		Interiors.rock(g, c, Vector3(sz * R.randf_range(0.9, 1.4), sz * R.randf_range(0.6, 0.9), sz), R.randf() * TAU, City.finish(Color(0.2, 0.19, 0.18).lerp(Color(0.29, 0.27, 0.25), R.randf()), "rock"), R)
	for k in 14:
		var c := m - out * R.randf_range(3.0, 7.0) + right * R.randf_range(-6.0, 6.0) + Vector3(0, R.randf_range(3.0, 6.0), 0)
		var sz := R.randf_range(1.5, 2.8)
		Interiors.rock(g, c, Vector3(sz * 1.3, sz, sz * 1.1), R.randf() * TAU, City.finish(Color(0.19, 0.18, 0.17).lerp(Color(0.27, 0.25, 0.23), R.randf()), "rock"), R)
	# a red mark painted on the rock beside it: an inverted star in a ring
	var mc := m - right * 2.9 + Vector3(0, 1.9, 0) + out * 0.9
	var mline := func(a: Vector2, b: Vector2) -> void:
		var A: Vector3 = mc + right * a.x * 0.55 + Vector3(0, a.y * 0.55, 0)
		var B: Vector3 = mc + right * b.x * 0.55 + Vector3(0, b.y * 0.55, 0)
		var w: Vector3 = (B - A).cross(out).normalized() * 0.035
		e.face([A - w, A + w, B + w, B - w], out, Color(0.38, 0.03, 0.02))
	for k in 20: mline.call(Vector2(sin(TAU * k / 20.0), cos(TAU * k / 20.0)), Vector2(sin(TAU * (k + 1) / 20.0), cos(TAU * (k + 1) / 20.0)))
	for k in 5:
		var a0 := PI + TAU * k / 5.0
		var a1 := PI + TAU * (k + 2) / 5.0
		mline.call(Vector2(sin(a0), cos(a0)), Vector2(sin(a1), cos(a1)))
	# the old timber frame, a half-open iron gate, a warning sign; a red mark on the rock
	var wood := City.finish(Color(0.34, 0.25, 0.16), "wood")
	for sx in [-1.35, 1.35]:
		var p: Vector3 = m + right * sx + out * 0.1
		g.box(p.x - 0.13, gy, p.z - 0.13, p.x + 0.13, gy + 2.7, p.z + 0.13, wood)
	var l0 := m - right * 1.6 + out * 0.1 + Vector3(0, 2.7, 0)
	var l1 := m + right * 1.6 + out * 0.1 + Vector3(0, 2.7, 0)
	g.face([l0, l1, l1 + Vector3(0, 0.25, 0), l0 + Vector3(0, 0.25, 0)], out, wood)
	g.face([l0 + Vector3(0, 0.25, 0), l1 + Vector3(0, 0.25, 0), l1 + Vector3(0, 0.25, 0) - out * 0.3, l0 + Vector3(0, 0.25, 0) - out * 0.3], Vector3.UP, wood)
	var hinge := m - right * 1.3 + out * 0.15
	var gdir := (right * 0.5 + out * 0.85).normalized()
	for k in 7:
		var b := hinge + gdir * (0.15 + k * 0.2)
		g.box(b.x - 0.025, gy, b.z - 0.025, b.x + 0.025, gy + 2.1, b.z + 0.025, Color(0.35, 0.18, 0.1))
	var sp := m + right * 2.8 + out * 1.6
	g.box(sp.x - 0.05, gy, sp.z - 0.05, sp.x + 0.05, gy + 1.5, sp.z + 0.05, wood)
	var sb := sp + out * 0.07 + Vector3(0, gy - sp.y, 0)
	g.face([sb - right * 0.55 + Vector3(0, 1.38, 0), sb + right * 0.55 + Vector3(0, 1.38, 0), sb + right * 0.55 + Vector3(0, 1.92, 0), sb - right * 0.55 + Vector3(0, 1.92, 0)], out, Color(0.12, 0.1, 0.08))
	var mi := MeshInstance3D.new()
	mi.mesh = g.to_mesh()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/city.gdshader")
	mat.set_shader_parameter("grime_mode", 2)
	mi.material_override = mat
	add_child(mi)
	var dm := MeshInstance3D.new()
	dm.mesh = e.to_mesh()
	var dmat := StandardMaterial3D.new()
	dmat.vertex_color_use_as_albedo = true
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.material_override = dmat
	add_child(dm)
	var sign := Label3D.new()
	sign.text = "INGEN ADGANG\nFare for ras"
	sign.font_size = 48
	sign.pixel_size = 0.005
	sign.modulate = Color(0.95, 0.9, 0.2)
	sign.outline_modulate = Color(0.1, 0.05, 0.0)
	sign.outline_size = 10
	add_child(sign)
	sign.global_position = sp + Vector3(0, gy + 1.65 - sp.y, 0) + out * 0.1
	sign.look_at(sign.global_position - out, Vector3.UP)
	for sx in [-1.0, 1.0]:
		var c: Vector3 = m + right * sx * 2.4 - out * 0.4
		col.add_box(c.x - 0.9, c.z - 0.9, c.x + 0.9, c.z + 0.9, gy - 1.0, gy + 4.0)
	var dq := m + out * 0.95
	Interiors.add_door(Vector3(m.x, City.ground_y(dq.x, dq.z), m.z) + out * 0.2, out, "cave", "Svartholet, an old mine")
	print("  Svartholet: at %s (slope %.1f)" % [m.round(), best_s])

## Things lying about to pick up, Vice City style (pickups.gd): a bat in the bar, a hockey stick
## in the Åbo flat, rounds under a Midtown bed, a crowbar at Svartholet's mouth, and a pistol for
## whoever gets as far as the altar.
func _place_pickups() -> void:
	pickups = Pickups.new()
	add_child(pickups)
	var R: Dictionary = interiors.rooms
	pickups.add("bat", (R.bar.o as Vector3) + Vector3(7.4, 0, 3.2), "bar")
	pickups.add("klubba", (R.sauna.o as Vector3) + Vector3(5.6, 0, 4.4), "sauna")
	pickups.add("ammo9", (R.flat1.o as Vector3) + Vector3(9.2, 0, 3.4), "flat1")
	pickups.add("ammo308", (R.villa0.o as Vector3) + Vector3(3.6, 0, 5.2), "villa0")
	var ch: Vector3 = R.cave.chamber
	var pth: PackedVector2Array = R.cave.path
	var lastp := pth[pth.size() - 1]
	var dirc := (Vector2(ch.x, ch.z) - lastp).normalized()
	pickups.add("demon_heart", Vector3(ch.x, Interiors.Y, ch.z) + Vector3(dirc.x, 0, dirc.y) * 4.6 + Vector3(dirc.y, 0, -dirc.x) * 1.8, "cave")
	if cave_at != Vector3.INF:
		var d: Dictionary = Interiors.doors.filter(func(e): return e.kind == "cave")[0]
		var cp: Vector3 = (d.p as Vector3) + (d.out as Vector3) * 1.4 + (d.out as Vector3).cross(Vector3.UP) * 1.6
		pickups.add("kofot", Vector3(cp.x, City.ground_y(cp.x, cp.z), cp.z))

func _interaction(me: Vector3) -> String:
	if interiors.inside != "": return interiors.interaction(me)
	if iceland and iceland.nearby_logbook(me) >= 0: return "is_log"
	if iceland and not iceland.nearby_card(me).is_empty(): return "is_card"
	if hrafn and hrafn.nearby_doc(me) >= 0: return "hr_doc"
	_carcass = wildlife.carcass_near(me)
	if not _carcass.is_empty(): return "carcass"
	if me.distance_to(arch.summer.market)<2.4: return "isle_shop"
	if me.distance_to(arch.summer.board)<2.35: return "board"
	if Jaktbod.counter != Vector3.INF and me.distance_to(Jaktbod.counter) < 2.6: return "counter"
	if Jaktbod.board != Vector3.INF and me.distance_to(Jaktbod.board) < 2.2: return "board"
	if stuga_sign and stuga_sign.visible and me.distance_to(Stuga.sign_p) < 2.6: return "sign"
	if inv.cabin and Stuga.bed != Vector3.INF and me.distance_to(Stuga.bed) < 1.6: return "bed"
	_tower = Jakttorn.near(me)
	if not _tower.is_empty(): return "tower_" + _tower[1]
	_fox = foxhunt.near(me)
	if not _fox.is_empty(): return "fox"
	_door = interiors.door_near(me)
	if _door >= 0: return "door"
	return ""

func _interact(what: String, me: Vector3) -> void:
	if what == "hr_doc":
		var d: Array = hrafn.docs[hrafn.nearby_doc(me)]
		note_ui.show_note(d[1], d[2], d[3])
		return
	if what == "is_card":
		var site := iceland.nearby_card(me)
		if site.is_empty(): return
		var key: String = "is_card_" + site[4]
		if not inv.marks.has(key): inv.mark(key)
		var total := 0
		for stop in IcelandLand.Roadside.SITES:
			if inv.marks.has("is_card_" + stop[4]): total += 1
		var sig := "Summer tour   ·   %d / %d postcards" % [total,IcelandLand.Roadside.SITES.size()]
		note_ui.show_note(site[0],IcelandLand.Roadside.CARDS[site[4]],sig)
		return
	if what == "is_log":
		var i := iceland.nearby_logbook(me)
		if i < 0: return
		var stop: Array = IcelandLand.STOPS[i]
		var key := "is_log_" + str(i)
		if not inv.marks.has(key): inv.mark(key)
		var total := 0
		for k in IcelandLand.STOPS.size():
			if inv.marks.has("is_log_" + str(k)): total += 1
		var sig := "The red mitten   ·   %d / %d" % [total,IcelandLand.STOPS.size()]
		note_ui.show_note(stop[2],stop[3],sig)
		return
	if what == "door":
		third = false
		_fog_was = 1 if env.fog_enabled else 0
		interiors.enter(_door, player, cam)
		hud.show_toast(interiors.rooms[interiors.inside].name + (". It's cold, and it smells of wax and old smoke. Your head torch comes on." if interiors.inside == "cave" else "."))
		return
	if what == "exit":
		interiors.leave(player, cam)
		return
	if what.begins_with("read:"):
		var rd := interiors.read(int(what.substr(5)))
		note_ui.show_note(rd.title.capitalize(), rd.body, rd.sig)
		return
	if what == "loyly":
		interiors.loyly()
		hud.show_toast("Löylyä! The steam rolls up off the stones and hits you like a wall.")
		return
	match what:
		"carcass":
			var info := wildlife.dress(_carcass, 1.0 + 0.03 * (inv.level("hunting") - 1))
			var meat: String = {"moose": "meat_moose", "roe": "meat_roe", "boar": "meat_boar", "hare": "meat_hare"}[info.sp]
			inv.add(meat, info.kg)
			var where := _where(me)
			inv.game.append({"sp": info.sp, "name": info.name, "d": int(info.d), "where": where})
			var msg := "Field-dressed: %d kg of %s." % [info.kg, Inventory.ITEMS[meat][0].split(" (")[0].to_lower()]
			if not info.trophy.is_empty():
				var t: Dictionary = info.trophy
				t["where"] = where
				inv.trophies.append(t)
				msg += " And a trophy: %s%s." % [t.label, " (the best yet, it goes on the cabin wall)" if inv.best_trophy(t.sp) == t else ""]
			inv.save()
			Stuga.refresh(inv)
			hud.show_toast(msg)
		"counter", "isle_shop": shop_ui.open(0)
		"board": shop_ui.open(2)
		"sign":
			if inv.money < Stuga.PRICE:
				hud.show_toast("TILL SALU: the cabin by Åsnen, %s kr. You have %s kr." % [ShopUI._kr(Stuga.PRICE), ShopUI._kr(inv.money)])
			elif inv.pay(Stuga.PRICE):
				inv.cabin = true
				inv.save()
				stuga_sign.visible = false
				hud.show_toast("Signed! The cabin by Åsnen is yours. The key's under the mat. The bed's made, and there's a whole wall waiting for trophies.")
		"fox":
			foxhunt.find(_fox)
			Stuga.refresh(inv)
		"tower_up", "tower_down":
			var tw: Dictionary = Jakttorn.towers[_tower[0]]
			var tf: Vector2 = tw.f
			if what == "tower_up":
				player.x = tw.p.x - tf.x * 0.2; player.z = tw.p.y - tf.y * 0.2; player.y = tw.py
				player.yaw = atan2(-tf.x, -tf.y); player.pitch = -0.05
				player.vx = 0.0; player.vy = 0.0; player.vz = 0.0; player.ground = true
				hud.show_toast("Up in the tower, four metres above the grass. Your scent goes over their heads up here; keep still and watch the field.")
			else:
				var ft: Vector3 = tw.foot
				player.x = ft.x; player.z = ft.z; player.y = City.ground_y(ft.x, ft.z)
				player.vx = 0.0; player.vy = 0.0; player.vz = 0.0; player.ground = true
		"bed":
			while tod.current_name() != "Day": tod.next()
			tod.step(0.0, true)
			inv.save()
			hud.show_toast("You sleep like a log. Morning: the lake's like glass. (Saved.)")

func _where(p: Vector3) -> String:
	var n: Array = []
	for R in [south, norway, arch]:
		if R and R.contains(p.x, p.z) and R.has_method("place_name"):
			n = R.place_name(p.x, p.z)
			break
	if n.is_empty() and north.contains(p.x, p.z): n = ["Kuusijärvi"]
	return n[0] if not n.is_empty() else "the wilds"

## A sale sign by the cabin's path.
func _sale_sign() -> Node3D:
	var n := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.24, 0.14)
	for sx in [-0.6, 0.6]:
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 1.6, 0.08)
		post.mesh = bm
		post.material_override = wood
		post.position = Vector3(sx, 0.8, 0)
		n.add_child(post)
	var board := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(1.5, 0.7, 0.04)
	board.mesh = bb
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.95, 0.93, 0.88)
	board.material_override = bmat
	board.position = Vector3(0, 1.3, 0)
	n.add_child(board)
	var l := Label3D.new()
	l.text = "TILL SALU\nStugan vid Åsnen\n%s kr" % ShopUI._kr(Stuga.PRICE)
	l.font_size = 64
	l.pixel_size = 0.0035
	l.modulate = Color(0.7, 0.08, 0.06)
	l.position = Vector3(0, 1.3, 0.03)
	n.add_child(l)
	return n

## What a bullet's path a..b hits among living things and targets.
func _bullet_hit(a: Vector3, b: Vector3) -> Dictionary:
	var r := wildlife.hit(a, b)
	var t := Jaktbod.hit(a, b)
	if r.is_empty(): return t
	if t.is_empty() or r.t <= t.t: return r
	return t

func _on_hit(r: Dictionary) -> void:
	match r.get("kind", ""):
		"animal":
			wildlife.struck(r, gear.last_shot.get("from", cam.global_position))
		"plate":
			var pl: Dictionary = r.plate
			Jaktbod.ring(pl, r.v)
			var off: Vector2 = r.off
			hud.show_toast("Ding! %d m. (%.0f cm %s, %.0f cm %s of centre; %.2f s)" % [int(pl.d), absf(off.y) * 100.0, "high" if off.y > 0 else "low", absf(off.x) * 100.0, "right" if off.x > 0 else "left", r.tof])
			if pl.d >= 300.0: inv.gain("hunting", int(pl.d / 50.0))
			if pl.d >= 500.0 and not inv.marks.has("plate500"):
				inv.mark("plate500")
				Stuga.refresh(inv)
			jobs.event({"type": "plate", "d": pl.d})
		"target":
			hud.show_toast("Hit the moose target at 150 m: %s" % ("heart and lungs. A clean kill." if r.vitals else "outside the vitals. It would have run."))
		"miss":
			pass

func _on_kill(info: Dictionary) -> void:
	var name: String = Wildlife.SPECIES[info.sp].name
	var how: String = {"head": "a head shot", "neck": "through the neck", "vitals": "through the heart and lungs"}.get(info.zone, "on the second shot")
	hud.show_toast("%s down at %d m, %s. Walk up and press F to field-dress it." % [name, int(info.d), how])
	var xp: int = Wildlife.SPECIES[info.sp].xp + int(info.d / 10.0)
	if not info.clean: xp = xp / 2
	inv.gain("hunting", xp)
	var an := {}
	for a in wildlife.animals:
		if a.state in [Wildlife.FALLING, Wildlife.DEAD] and a.sp == info.sp and absf(a.shot_d - info.d) < 0.01: an = a
	jobs.event({"type": "kill", "sp": info.sp, "d": info.d, "pts": an.get("pts", 0), "zone": info.zone})

func _on_job_done(j: Dictionary, kr: int) -> void:
	hud.show_toast("Job done: %s. %s kr paid. (A new note's gone up on the board.)" % [Jobs.title(j), ShopUI._kr(kr)])

func _on_caught(f: Dictionary) -> void:
	if f.sp in Fishing.JUNK:
		inv.add(f.sp)
		return
	var best := 0.0
	for g in inv.fish:
		if g.sp == f.sp: best = maxf(best, g.kg)
	inv.add_fish(f)
	inv.gain("angling", 8 + int(f.kg * 6.0))
	jobs.event({"type": "fish", "sp": f.sp, "kg": f.kg})
	if best > 0.0 and f.kg > best: hud.show_toast("%s · %.2f kg · your heaviest yet!" % [f.name, f.kg])

func _on_delivered(c: Dictionary) -> void:
	var n := 0
	for k in c: n += c[k]
	inv.add_delivered(c)
	jobs.event({"type": "deliver", "n": n})
	Stuga.refresh(inv)
	var tot := 0
	for k in inv.delivered: tot += inv.delivered[k]
	hud.show_toast("Pale hands take the %d specimen%s away. %d delivered in all." % [n, "" if n == 1 else "s", tot])

## The water under (x, z), if any: [surface height, kind of water, where], else []. The kinds
## decide what bites (Fishing.FISH): sea, fjord, lake, ice (a frozen lake) or harbour.
func _water_at(x: float, z: float) -> Array:
	# lakes first (frozen ones you can stand on)
	if north.contains(x, z) and north.lake_q(x, z) < 0.98: return [NorthLand.ICE_Y, "lake", "Kuusijärvi"]
	if NorthLand.on_ice(x,z): return [NorthLand.ICE_Y,"ice","Isjön"]
	for R in [norway, south, denmark, iceland]:
		if R.contains(x, z):
			var l: Dictionary = R.lake_at(x, z)
			if not l.is_empty(): return [l.level, "ice" if l.frozen else "lake", l.name]
	if iceland.contains(x, z):
		var rv := iceland.river_at(x, z)
		if not is_nan(rv) and iceland.terrain(x, z) < rv - 0.3: return [rv - 0.2, "lake", "the river"]
	# dry land, roads, quays and bridges
	if City.in_world(x, z, 0.0) and City.ground_y(x, z) > City.WATER_Y - 0.2: return []
	if City.land_y(x, z) > City.WATER_Y - 0.3: return []
	if norway.contains(x, z): return [City.WATER_Y, "fjord", "the fjord"]
	if south.contains(x, z): return [City.WATER_Y, "sea", "Gotland" if south.on_gotland(x, z) else "the Skåne coast"]
	if north.contains(x, z): return [City.WATER_Y, "sea", "the Pohjola coast"]
	if denmark.contains(x, z): return [City.WATER_Y, "harbour" if denmark.in_cph(x, z) else "sea", "Københavns Havn" if denmark.in_cph(x, z) else "the Danish waters"]
	if iceland.contains(x, z): return [City.WATER_Y, "sea", "the waters off Iceland"]
	var dc := Vector2(maxf(maxf(City.XMIN - x, x - City.XMAX), 0.0), maxf(maxf(City.ZMIN - z, z - City.ZMAX), 0.0)).length()
	if dc < 220.0: return [City.WATER_Y, "harbour", "Midtown harbour"]
	return [City.WATER_Y, "sea", "the archipelago"]



## Lap timing at Skåneringen: crossing the line starts the clock, every lap after shows its time
## (and the best) when you cross again. The rally car's display shows it running.
var lap_t := -1.0
var inv := Inventory.new()
var inv_ui: InventoryUI
var hotbar: Hotbar
var fishing: Fishing
var herds: Herds
var gear: Gear
var wildlife: Wildlife
var jobs: Jobs
var shop_ui: ShopUI
var scope_ui: ScopeOverlay
var stuga_sign: Node3D
var _tower: Array = []
var foxhunt: Foxhunt
var receiver: Receiver
var rcv_ui: ReceiverOverlay
var note_ui: NoteUI
var _fox: Dictionary = {}
var _intro_t := 30.0
var _carcass := {}
var rocket: Rocket
var planet: Planet
var _out: Array = []          # vehicles out at sea, beyond the map (they go with the chart)
var _far_seen := false
var _out_cars: Array = []     # cars taken out round the planet (Vehicle data, moved with the chart)
var rod_prop: Node3D
var lap_best := INF
func _lap_timer(car: Vehicle, x0: float, z0: float, dt: float) -> void:
	if lap_t >= 0.0:
		lap_t += dt
		if not Racetrack.inside(car.x, car.z, 60.0): lap_t = -1.0
	if Racetrack.crossed(x0, z0, car.x, car.z):
		if lap_t > 20.0:
			var fresh := lap_t < lap_best
			lap_best = minf(lap_best, lap_t)
			hud.show_toast("Lap %s%s" % [_laptime(lap_t), "  · best lap!" if fresh else "  · best %s" % _laptime(lap_best)])
			jobs.event({"type": "lap", "t": lap_t})
			if lap_t < 100.0 and (not inv.marks.has("lap") or fresh):
				inv.mark("lap", _laptime(lap_best))
				Stuga.refresh(inv)
		lap_t = 0.0
	interior.lap_text = _laptime(lap_t) if lap_t >= 0.0 else "--:--.-"

static func _laptime(t: float) -> String:
	return "%d:%04.1f" % [int(t / 60.0), fmod(t, 60.0)]

# ---------- frame ----------
var free_cam = null
## (road test) what is solid at p: circles by radius, boxes by size
func _what_hits(p: Vector2, y: float) -> String:
	var out := ""
	for cq in range(0, col.circles.size(), 5):
		var dx: float = p.x - col.circles[cq]
		var dz: float = p.y - col.circles[cq + 1]
		var rr: float = col.circles[cq + 2] + 0.45
		if dx * dx + dz * dz < rr * rr and y < col.circles[cq + 4] and y + 1.8 > col.circles[cq + 3]: out += " c%.2f@%d,%d" % [col.circles[cq + 2], col.circles[cq], col.circles[cq + 1]]
	for bi in range(0, col.boxes.size(), 6):
		var b := col.boxes.slice(bi, bi + 6)
		if p.x > b[0] - 0.45 and p.x < b[2] + 0.45 and p.y > b[1] - 0.45 and p.y < b[3] + 0.45 and y < b[5] - 0.25 and y + 1.8 > b[4]: out += " b%dx%d" % [b[2] - b[0], b[3] - b[1]]
	return out

func _apply_free_cam() -> void:
	cam.global_transform = free_cam

## The world map takes a few seconds to draw, so it is cached on disk and redrawn only when a
## script that shapes the land has changed.
## Fly the VX-1 by script: start, hover up to ~60 m, nozzle aft and accelerate, climb, turn,
## slow down again, back to hover and land. Prints the state at each stage.
func _jet_test() -> void:
	var j := jet
	var st := func(label: String) -> void:
		var hv := Vector2(j.vel.x, j.vel.z)
		var hf := Vector2(j.global_basis.z.x, j.global_basis.z.z)
		print("  slip %.0f°, track %.0f°, nose %.0f°" % [rad_to_deg(absf(hv.angle_to(hf))) if hv.length() > 1 else 0.0, rad_to_deg(atan2(hv.x, hv.y)), rad_to_deg(atan2(hf.x, hf.y))])
		print("jettest %s: alt %.0f m, %.0f km/h, vs %.1f, nozzle %.2f, ground %s, nose %.2f bank %.2f, at (%.0f, %.0f)" % [label, j.altitude(), j.speed_kmh(), j.vel.y, j.nozzle, j.on_ground, j._nose(), j._bank(), j.global_position.x, j.global_position.z])
	var run := func(n: int, b: Dictionary) -> void:
		j.bot = b
		for f in n: j.fly(1.0 / 30.0)
	j.engine = true
	run.call(150, {})
	st.call("spooled")
	run.call(270, {"up": 1.0})
	st.call("hover climb 9 s")
	run.call(150, {})
	st.call("hover hold 5 s")
	j.toggle_nozzle(); j.throttle = 1.0
	for q in 6:
		run.call(50, {"up": 1.0, "ein": 0.25 if j.nozzle > 0.5 else (-0.1 if j._nose() < 0.05 else 0.0)})
		st.call("  transition %d" % q)
	st.call("transition 10 s")
	j.gear = false
	run.call(45, {"ein": -0.2})
	run.call(30, {"ein": 0.2})
	run.call(200, {})
	st.call("climb, level off, cruise")
	run.call(15, {"ain": 0.6})
	run.call(240, {"ein": -0.45})
	run.call(15, {"ain": -0.6})
	st.call("bank and turn 8 s")
	run.call(180, {"rin": 1.0, "up": 1.0})
	st.call("rudder only 6 s")
	run.call(60, {"up": 1.0})
	st.call("then 2 s straight")
	run.call(300, {"dn": 1.0})
	st.call("throttle back 10 s")
	j.gear = true
	j.toggle_nozzle()
	run.call(600, {"ein": -0.2})
	st.call("back to hover 20 s")
	run.call(1200, {"dn": 1.0})
	st.call("descend 40 s")
	j.bot = {}

## Drive the train over every line: north to Kuusijärvi, south through the points to Österby,
## back past the junction, then the Norway line to Fjordbu. Prints times, top speeds, stops.
## Drive the IC3 from København H to Aarhus H, stopping at every station, then back a little.
func _dk_train_test() -> void:
	var t := dk_train
	t.pant_up = true; t.pant = 1.0; t.breaker = true
	var tt := 0.0
	var vmax := 0.0
	var y_lo := INF
	var y_hi := -INF
	var stops := []
	var t0 := Time.get_ticks_msec()
	while tt < 900.0:
		var nx := t._next_station()
		if nx.is_empty():
			t.bot = -0.6 if t.v > 8.0 else 0.15
			if t.v < 0.05 and tt > 20.0 and t._lead()[1] > rail.length(Railway.DK) - 40.0: break
		else:
			# brake for the station: v^2 = 2 a d, with a margin
			var d: float = nx.dist
			var need := sqrt(maxf(0.0, 2.0 * 0.75 * maxf(d - 8.0, 0.0)))
			t.bot = 1.0 if t.v < need - 1.0 else (-1.0 if t.v > need + 0.3 else 0.0)
			if d < 16.0: t.bot = -1.0
			if d < 16.0 and t.v < 0.05:
				stops.append([nx.name, int(tt)])
				t.bot = -1.0
				for f in 40: t.fly(0.05)
				tt += 2.0
				# away again: past the platform's middle
				t.bot = 1.0
				for f in 60: t.fly(0.05)
				tt += 3.0
		t.fly(0.05)
		tt += 0.05
		vmax = maxf(vmax, t.speed_kmh())
		var lp: Vector3 = t.bodies[0].global_position
		y_lo = minf(y_lo, lp.y); y_hi = maxf(y_hi, lp.y)
	var lp2: Vector3 = t.bodies[0].global_position
	print("dktraintest: %.0f s, top %.0f km/h, stops %s, now at (%.0f, %.0f) y %.1f [%.1f..%.1f], s %.0f of %.0f (%d ms)" % [tt, vmax, stops, lp2.x, lp2.z, lp2.y, y_lo, y_hi, t.s, rail.length(Railway.DK), Time.get_ticks_msec() - t0])
	t.bot = NAN

func _train_test() -> void:
	var t := train
	t.pant_up = true; t.pant = 1.0; t.breaker = true
	var run := func(label: String, until: Callable, limit: float) -> void:
		var tt := 0.0
		var vmax := 0.0
		var y_lo := INF
		var y_hi := -INF
		while tt < limit and not until.call():
			t.fly(0.05)
			tt += 0.05
			vmax = maxf(vmax, t.speed_kmh())
			var lp: Vector3 = t.bodies[0].global_position
			y_lo = minf(y_lo, lp.y); y_hi = maxf(y_hi, lp.y)
		var lp2: Vector3 = t.bodies[0].global_position
		print("traintest %s: %.0f s, top %.0f km/h, now %.0f km/h, loco at (%.0f, %.0f) y %.1f [%.1f..%.1f], line %d s %.0f, points %s, next %s" % [label, tt, vmax, t.speed_kmh(), lp2.x, lp2.z, lp2.y, y_lo, y_hi, t.line, t.s, "Norway" if rail.sw_branch else "Skåne", t._next_station()])
	# north to Kuusijärvi: full power, into the buffer stop gently? no: brake when close
	t.bot = 1.0
	run.call("to Kuusijärvi (power)", func(): return t._lead()[1] < 260.0, 200.0)
	t.bot = -0.6
	run.call("  braking", func(): return t.v < 0.05, 120.0)
	t.bot = 0.25
	run.call("  creep to the buffer", func(): return t.v < 0.05 and t._lead()[1] < 6.0, 200.0)
	t.change_ends()
	rail.sw_branch = false
	t.bot = 1.0
	run.call("to Österby (power)", func(): return t._lead()[0] == 0 and t._lead()[1] > rail.length(0) - 600.0, 400.0)
	t.bot = -1.0
	run.call("  braking", func(): return t.v < 0.05, 120.0)
	t.bot = 0.3
	run.call("  creep to the buffer", func(): return t.v < 0.05 and t._lead()[1] > rail.length(0) - 10.0, 300.0)
	t.change_ends()
	t.bot = 1.0
	run.call("north past the junction", func(): return t._at(t.span)[0] == 0 and t._at(t.span)[1] < rail.sJ - 20.0, 400.0)
	t.bot = -1.0
	run.call("  stop", func(): return t.v < 0.05, 120.0)
	t.change_ends()
	t.toggle_points()
	t.bot = 1.0
	run.call("to Fjordbu", func(): return t.v < 0.05 and t.line == 1 and t.s > 600.0, 300.0)
	t.bot = NAN
	t.reset()

func _world_map_image() -> Image:
	# keyed on the contents of the scripts that shape the land, so a copy drawn before shipping
	# (maps/worldmap_<key>.mapcache) is used as long as none of them has changed
	var key := ""
	for f in ["city", "north", "archipelago", "summer_isles", "norway", "south", "denmark", "iceland", "world", "map_art", "railway"]:
		key += FileAccess.get_md5("res://scripts/%s.gd" % f)
	# the planned towns: their builders and their plans
	for f in ["scripts/landmarks.gd", "scripts/baltic_land.gd", "scripts/finland.gd", "data/finland.json", "data/nordland.json", "scripts/aland.gd", "data/aland.json", "data/denmark.json", "data/denmark.bin", "data/iceland.json", "data/iceland.bin", "scripts/area_femtioett.gd", "scripts/space_center.gd", "scripts/racetrack.gd", "scripts/airport.gd", "scripts/fyrisstad.gd", "scripts/abo.gd", "data/fyrisstad.json", "data/abo.json", "scripts/jaktbod.gd", "scripts/stuga.gd", "scripts/jakttorn.gd"]:
		key += FileAccess.get_md5("res://" + f)
	key = key.md5_text().substr(0, 12)
	var w := int((City.WORLD_X1 - City.WORLD_X0) / 4.0)
	var shipped := "res://maps/worldmap_%s.mapcache" % key
	# Developer packaging mode: produces the same image as normal startup, directly in
	# the repository, without depending on a user's Godot data directory.
	if OS.get_cmdline_user_args().has("--bake-world-map"):
		print("  baking world map ", key)
		var baked := MapArt.draw()
		var result := baked.save_png(shipped)
		if result == OK:
			print("  baked ", shipped)
		else:
			push_error("Cannot save map cache: " + error_string(result))
		get_tree().quit(0 if result == OK else 1)
		return baked
	for path in ["user://worldmap_%s.png" % key, shipped]:
		if FileAccess.file_exists(path):
			var cached := Image.new()
			if cached.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK and cached.get_width() == w:
				print("  world map cache hit: ", path)
				return cached
	if OS.get_cmdline_user_args().has("--nomap"): return Image.create(w, int((City.WORLD_Z1 - City.WORLD_Z0) / 4.0), false, Image.FORMAT_RGB8)
	print("  world map cache miss: generating ", key)
	var img := MapArt.draw()
	img.save_png("user://worldmap_%s.png" % key)
	print("  map key ", key)
	return img

## A rough profile of main's frame (--cpuprof): microseconds spent since the last mark, by name.
var _prof_on := false
var _pt := {}
var _pt0 := 0

func _tk(nm: String) -> void:
	if not _prof_on: return
	var t := Time.get_ticks_usec()
	_pt[nm] = _pt.get(nm, 0) + t - _pt0
	_pt0 = t

func _process(delta: float) -> void:
	if not _loaded: return
	if _prof_on: _pt0 = Time.get_ticks_usec()
	if free_cam != null: call_deferred("_apply_free_cam")
	var home := not Planet.far          # out at sea the map sleeps (planet.gd)
	if home and grass and settings.get("effects", true): grass.update(cam.global_position)
	_tk("grass")
	if home: Flora.set_view(cam.global_position)
	if home and people: people.update(delta, cam.global_position)
	_tk("people")
	var dt := minf(0.05, delta)
	clock += dt
	_frame += 1
	for v in _air_list():
		if _runs(v): v.fly(dt)
	if hrafn: hrafn.update(dt, xf41)
	_tk("aircraft")
	if home:
		speedboat.fly(dt)
		ferry.fly(dt)
		for sled in sleds: sled.fly(dt)
		for tw in wheels2: tw.fly(dt)
		if is_rides: is_rides.fly(dt, cam.global_position)
		train.fly(dt)
		if dk_train: dk_train.fly(dt)
		_tk("boats, train")
		landmarks.animate(dt, tod.night)
		rail.animate(dt, train.points() + (dk_train.points() if dk_train else []))
		arch.animate(dt)
		norway.animate(dt, clock)
		south.animate(dt, clock)
		denmark.animate(dt, clock)
		iceland.animate(dt, clock)
		_tk("regions animate")
		herds.update(dt, alien, cam.global_position)
		_tk("herds")
		var me3 := Vector3(player.x, player.y, player.z)
		if driving != null: me3 = Vector3(driving.x, driving.y, driving.z)
		nordic.animate(dt, me3, cam.global_position)
		_tk("nordic traffic")
	# the mountain air is clearer: thin the haze while the camera is over Norway
	var cp := cam.global_position
	var in_no := norway.contains(cp.x, cp.z) and not south.contains(cp.x, cp.z) and not Planet.far
	var fog_t := 0.3 if in_no else (0.55 if south.contains(cp.x, cp.z) else 1.0)
	if in_no != _in_norway:
		# the mountains' forests are the heaviest thing to draw: there the sun's shadows reach less
		# far, in two cascades
		_in_norway = in_no
		var sun_n := $Sun as DirectionalLight3D
		sun_n.directional_shadow_max_distance = _shadow_d * (0.6 if in_no else 1.0)
		sun_n.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if in_no or not _shadow_4 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		# and a smaller shadow map, filtered more cheaply (most of what the shadows cost there)
		RenderingServer.directional_shadow_atlas_set_size(2048 if in_no or not _shadow_4 else 4096, true)
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW if in_no else RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		# and the two full-screen effects that cost the most there: ambient occlusion (the
		# mountains are too far off for it to show) and the glow (Norway has few lights)
		var fx_on: bool = settings.get("effects", true) if settings else true
		env.ssao_enabled = fx_on and not in_no
		env.glow_enabled = fx_on and not in_no
	tod.fog_mult = fog_t if free_cam != null else lerpf(tod.fog_mult, fog_t, 1.0 - exp(-dt * 0.8))
	_sign_t -= dt
	if _sign_t <= 0:
		_sign_t = 0.5
		for i in arch.stops.size(): arch.stops[i].sign.text = ferry.status_for(i)
	if playing:
		walk.tick(dt)
		camp.tick(dt,cam.global_position)
		if on_ferry:
			_ride_ferry(dt)
			if not ferry.helm: fishing.update(dt)
		elif skydiving:
			_skydive(dt)
		elif flying:
			# burning wreck: the camera stands off and circles it
			var wrecked: bool = aircraft.get("_wreck_t") != null and aircraft._wreck_t > 0.0
			if wrecked: drive_look += dt * 0.3
			cam.global_transform = aircraft.camera_transform(chase or wrecked, drive_look, player.pitch)
			if not chase and not wrecked and (aircraft == jet or aircraft == xf41):
				aircraft.cockpit.aim_at_panel()
			var hp: Vector3 = aircraft.global_position
			player.x = hp.x; player.z = hp.z; player.y = hp.y
			player.yaw = cam.rotation.y if chase else aircraft.heading_yaw() + PI + drive_look
			player.fov = player.base_fov + 2
		elif driving:
			_drive(dt)
			_tk("drive")
		if walk.aboard and not walk.driving:
			avatar.visible = false
			fishing.update(dt)
			gear.update(dt,0.0)
		elif driving != null or flying or on_ferry or skydiving:
			avatar.visible = false
			if web.active(): web.stop()
			if demon.active: _demon_end(false)
		else:
			var space := Input.is_action_pressed("jump")
			var q := Input.is_physical_key_pressed(KEY_Q) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			if _dev_q >= 0: q = _dev_q == 1
			var hands_free := gear.mode == "" and not fishing.holding and not receiver.on and interiors.inside == ""
			if not web.active() and q and not _q_prev and hands_free and not player.swimming:
				if web.fire(Vector3(player.x, player.y, player.z), Vector3(player.vx, maxf(player.vy, 0.0), player.vz), _look_dir()):
					player.ground = false
					if web.lines_shot == 1: hud.show_toast("Thwip! Hold Q to swing, W to pump, let go at the bottom to fly. Space: let go with a jump. Q again in the air for the next line.")
			if web.active():
				_web_swing(dt, q, space and not _space_prev)
			elif demon.active and (demon.flying or (space and not _space_prev)):
				_demon_fly(dt, space)
			else:
				player.update(dt, Input.get_axis("back", "forward"), Input.get_axis("left", "right"),
						Input.is_action_pressed("run"), space and not _space_prev, cam)
			_space_prev = space
			_q_prev = q
			_third_cam(dt)
			# off something high: that's a freefall now (and you've a parachute)
			if not web.active() and not demon.active and not player.ground and player.vy < -20.0:
				sky.start_freefall(Vector3(player.x, player.y, player.z), Vector3(player.vx, player.vy, player.vz), player.yaw + PI)
				skydiving = true
				drive_look = 0.0
				player.pitch = 0.0
				hud.show_toast("Falling! Space opens your parachute.")
			fishing.update(dt)
			# the rifle's wobble and kick move the view itself
			gear.set_breath(Input.is_action_pressed("run"))
			gear.update(dt, player.speed())
			cam.rotation.x += gear.sway.y + gear.recoil * gear.recoil * 0.035
			cam.rotation.y += gear.sway.x
			# the cabin's door is locked till it's yours
			if not inv.cabin and Stuga.inside(player.x, player.z, 0.3):
				player.z = Stuga.C.y + Stuga.D * 0.5 + 0.6
				player.vz = 0.0
				if _frame % 60 == 0: hud.show_toast("Locked. The sign by the path says it's for sale.")
		var free_hands := driving == null and not flying and not on_ferry and not skydiving
		fishing.set_holding(inv.held == "rod" and ((free_hands and (not walk.aboard or walk.vehicle is Boat)) or (on_ferry and not ferry.helm)))
		gear.set_mode(inv.held if inv.held in ["rifle", "rangefinder", "windmeter", "carbine", "pistol", "bat", "klubba", "kofot", "demon_heart"] and free_hands and not walk.aboard else "")
		receiver.set_on(inv.held == "receiver" and free_hands)
		foxhunt.night = {"Night": 1.0, "Dusk": 0.5}.get(tod.current_name(), 0.0)
		_tk("player")
		foxhunt.update(dt)
		receiver.update(dt)
		if not inv.marks.has("radio_intro"):
			_intro_t -= dt
			if _intro_t <= 0.0 and not note_ui.visible and not inv_ui.visible and not shop_ui.visible: foxhunt.intro()
		if driving != null or flying or on_ferry:
			player.zoom = 1.0
		# the game hears you: running carries far, creeping crouched hardly at all; engines further
		var noise := 0.0
		if driving != null or flying: noise = 300.0
		elif player.speed() > 6.0: noise = 140.0
		elif player.speed() > 0.6: noise = 18.0 if player.crouch else 50.0
		if home:
			wildlife.elevated = driving == null and not flying and Jakttorn.up(Vector3(player.x, player.y, player.z))
			wildlife.update(dt, Vector3(player.x, player.y, player.z) if driving == null and not flying else cam.global_position, noise, player.speed(), player.crouch)
			Jaktbod.animate(dt)
		_tk("wildlife")
		Wind.tick(dt)
	else:
		player.yaw -= dt * 0.035
		cam.position = Vector3(player.x, player.y + Player.EYE, player.z)
		cam.rotation = Vector3(player.pitch, player.yaw, 0)
	if home: _update_signals(clock)
	_tk("signals")
	tod.step(dt)
	_tk("time of day")
	interiors.night = tod.night
	demon.tick(dt, inv.held == "demon_heart")
	if demon.active and demon.t_left <= 0.0: _demon_end(true)
	if driving == null and not flying and not skydiving and not on_ferry and not walk.aboard:
		var got := pickups.update(dt, Vector3(player.x, player.y, player.z), interiors.inside, inv)
		if got != "":
			_note = "Picked up %s%s" % [got, "  ·  it's on your action bar (I to rearrange)" if got in ["a baseball bat", "an ice hockey stick", "a crowbar"] or got.begins_with("a pistol") else ""]
			_note_t = 3.0
	_note_t -= dt
	interiors.update(dt, cam, Vector3(player.x, player.y, player.z))
	if interiors.inside != "":
		env.ambient_light_energy = 0.04 if interiors.inside == "cave" else 0.14
		env.fog_enabled = false
	elif _fog_was != -1:
		env.fog_enabled = _fog_was == 1
		_fog_was = -1
	planet.update(dt, Vector3(player.x, player.y, player.z) if free_cam == null else free_cam.origin, cam)
	_tk("planet")
	_roll_runaways(dt)
	# explosions near by shake the view
	var shk := Kaboom.shake(cam.global_position) if Kaboom.live.size() > 0 else 0.0
	if shk > 0.01:
		cam.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shk * 0.35
		cam.rotate_object_local(Vector3.BACK, randf_range(-1, 1) * shk * 0.02)
	var zoom_held: bool = playing and gear.mode == "" and not receiver.on and (Input.is_action_pressed("zoom") or (Input.is_action_pressed("zoom_mouse") and (driving == null or interior.hover.is_empty()) and not (flying and aircraft.get("cockpit") != null and not aircraft.cockpit.hover.is_empty())))
	zoom_k += ((0.36 if zoom_held else 1.0) - zoom_k) * minf(1, dt * 9)
	var zf := player.fov * zoom_k
	if absf(cam.fov - zf) > 0.04 and not skydiving: cam.fov = zf
	_update_snow()
	if _frame % 3 == 0:
		# speed and height are read off the vehicle's own instruments (speedometer, airspeed,
		# altimeter, the VX-1's display), not printed over the view
		var extra := ""
		if on_ferry: extra = " · M/S Tärnan"
		var mk := [[Vector2(heli.global_position.x, heli.global_position.z), Color("6fd6ff")],
			[Vector2(plane.global_position.x, plane.global_position.z), Color("ff9a3c")], [north.pumps[0], Color("3fd07a")],
			[Vector2(speedboat.global_position.x, speedboat.global_position.z), Color("d84aff")], [Vector2(ferry.global_position.x, ferry.global_position.z), Color("ffe04a")]]
		if waypoint != null: mk.append([waypoint, Color("ff4fd8")])
		hud.map.markers = mk
		hud.map.lines = receiver.lines()
		hud.map.planet_mode = Planet.far
		if Planet.far:
			# the radar: home and the islands, how far over the surface
			var here := Planet.to_true(Vector3(player.x, player.y, player.z))
			var rd := []
			var targets := [["Home", Vector3(Planet.C.x, Planet.SEA, Planet.C.y)]]
			for i in planet.islands.list: targets.append([i.name, (i.pose as Transform3D).origin])
			var ct: Continent = planet.islands.continent
			if ct and here.distance_to(ct.pose.origin) < 60000.0:
				# the towns nearby (the nearest few: the radar is small)
				var lh := ct.local(here)
				var near := []
				for tw in ct.towns: near.append([tw[0], tw[1]])
				near.append(["Uluru", Continent.ll(131.04, 25.34)])
				for po in ct.pois: near.append([po[0], po[1]])
				near.sort_custom(func(a, b): return (a[1] as Vector2).distance_to(lh) < (b[1] as Vector2).distance_to(lh))
				for j in mini(4, near.size()):
					var tp: Vector2 = near[j][1]
					if tp.distance_to(lh) < 12000.0: targets.append([near[j][0], ct.pose * ct._lay(tp.x, tp.y, 0.0)])
			for tg in targets:
				var tcp: Vector3 = Planet.X * (tg[1] as Vector3)
				var chord := (Planet.surface(here)[0] as Vector3).distance_to(tg[1])
				var arc := 2.0 * Planet.R * asin(clampf(chord / (2.0 * Planet.R), 0.0, 1.0))
				rd.append([Vector2(tcp.x, tcp.z), tg[0], arc / 1000.0])
			hud.map.radar = rd
		if interiors.inside != "":
			hud.update_signs(interiors.came_from.p.x, interiors.came_from.p.z, player.yaw, extra)
		else:
			hud.update_signs(player.x, player.z, player.yaw, extra)
		_update_hint()
	_tk("hud")

func _aland_destination(east := false) -> Vector2:
	if flying or on_ferry or skydiving or walk.aboard or interiors.inside != "" or Planet.far: return Vector2.INF
	if driving and absf(driving.v) > 1.0: return Vector2.INF
	var p := Vector2(driving.x,driving.z) if driving else Vector2(player.x,player.z)
	if east: return Finland.HANKO if p.distance_to(Aland.QUAY) < 23 else Vector2.INF
	if p.distance_to(Finland.HANKO) < 23: return Aland.QUAY
	if p.distance_to(Aland.ABO) < 23: return Aland.QUAY
	if p.distance_to(Aland.QUAY) < 23: return Aland.ABO
	return Vector2.INF

func _update_hint() -> void:
	var port := _aland_destination()
	if port != Vector2.INF:
		hud.set_hint("Y  •  Ferry to " + ("Mariehamn" if port == Aland.QUAY else "Åbo     U  •  Ferry to Hanko"))
		return
	var t: String
	if walk.aboard and not walk.driving:
		hud.set_hint(walk.hint())
		return
	if not flying and not driving and not on_ferry and not skydiving and interiors.inside=="":
		var boarding := walk.exterior_hint()
		if boarding!="":
			hud.set_hint(boarding)
			return
	if _note_t > 0.0:
		hud.set_hint(_note)
		return
	if demon.active:
		hud.set_hint(demon.hint())
		return
	if gear.mode == "demon_heart":
		hud.set_hint("Left mouse: let the Heart take you (a minute as the demon)" if demon.ready_to_use() else "The Heart is gathering itself: %d s" % ceili(demon.recharge))
		return
	if interiors.inside != "" and gear.is_melee():
		hud.set_hint("Left mouse: swing  ·  " + interiors.hint(Vector3(player.x, player.y, player.z)))
		return
	if interiors.inside != "":
		t = interiors.hint(Vector3(player.x, player.y, player.z))
		if gear.mode in ["carbine", "pistol"]:
			t = "Right mouse: sights · left: fire · R reload · %d+%d" % [gear.mag, inv.count(Gear.GUNS[gear.mode].ammo)] + "  ·  " + t
		hud.set_hint(t)
		return
	if skydiving:
		t = sky.hint()
	elif on_ferry:
		t = _ferry_hint()
	elif flying:
		t = aircraft.hint()
		if aircraft in _air_list() and aircraft != gripen and _airborne(aircraft):
			t += "  ·  F: " + ("EJECT" if aircraft is Jet else ("escape capsule" if aircraft == rocket and (rocket.zone == 1 or rocket.global_position.y > 15000.0) else "jump (you've a parachute)"))
	elif driving:
		t = interior.hint()
		if driving.caravan:
			var bend := roundi(rad_to_deg(angle_difference(driving.yaw,driving.caravan.angle)))
			t = "Caravan  %d°  ·  " % bend + ("Pull forward to straighten" if absi(bend)>55 else t)
	elif heli.near(Vector3(player.x, player.y, player.z)):
		t = "Press F to board the helicopter."
	elif lhg and lhg.near(Vector3(player.x, player.y, player.z)):
		t = "Press F to board the coast guard's helicopter."
	elif is_rides and is_rides.board_hint(Vector3(player.x, player.y, player.z)) != "":
		t = is_rides.board_hint(Vector3(player.x, player.y, player.z))
	elif plane.near(Vector3(player.x, player.y, player.z)):
		t = "Press F to board the Cessna."
	elif xf41 and xf41.near(Vector3(player.x, player.y, player.z)):
		t = "Press F to climb into the XF-41 Nightjar."
	elif jumbo.near(Vector3(player.x, player.y, player.z)):
		t = "Press F to board Linnéa, the 747 (up the airstairs to the flight deck)."
	elif ferry.at_stop >= 0 and Vector2(player.x, player.z).distance_to(arch.stops[ferry.at_stop].gang) < 10.0:
		t = "M/S Tärnan is at the jetty: press F to board."
	elif speedboat.near(Vector3(player.x, player.y, player.z), 3.5):
		t = "F: board the speedboat"
	elif _interaction(Vector3(player.x, player.y, player.z)) != "":
		var w := _interaction(Vector3(player.x, player.y, player.z))
		match w:
			"is_log": t = "F: read the red logbook"
			"is_card": t = "F: read the postcard"
			"hr_doc": t = "F: read it"
			"carcass": t = "F: field-dress the %s" % Wildlife.SPECIES[_carcass.sp].name.split(" (")[0].to_lower()
			"door": t = interiors.door_hint(_door)
			"isle_shop": t = "F: Rönnviks handel (buy and sell)"
			"counter": t = "F: Jakt & Fiske, the counter (buy, sell)"
			"board": t = "F: the noticeboard (jobs)"
			"sign": t = "F: buy the cabin, %s kr (you have %s)" % [ShopUI._kr(Stuga.PRICE), ShopUI._kr(inv.money)]
			"bed": t = "F: sleep till morning"
			"tower_up": t = "F: climb the hunting tower"
			"fox": t = "F: look at the transmitter"
			"tower_down": t = "F: climb down"
	elif gear.mode == "rifle":
		t = "Right mouse: scope (wheel: power) · left: fire · C crouch · Shift hold breath · ↑↓ elevation, ←→ windage (0 zero) · R reload · %d+%d" % [gear.mag, inv.count("ammo")]
	elif gear.is_melee():
		t = "Left mouse: swing"
	elif gear.mode in ["carbine", "pistol"]:
		t = "Right mouse: sights · left: fire · R reload · %d+%d" % [gear.mag, inv.count(Gear.GUNS[gear.mode].ammo)]
	elif gear.mode == "rangefinder":
		t = "Right mouse: look through it · left: range"
	elif gear.mode == "windmeter":
		t = "The wind meter: speed, where from, and the crosswind part · C crouch"
	elif receiver.on:
		t = "Right mouse: raise the aerial and turn · left: take a bearing · ←→ channel · ↑↓ / wheel attenuator · X clear bearings · Tab map"
	elif rod_prop and rod_prop.visible and Vector3(player.x, player.y, player.z).distance_to(rod_prop.position) < 2.6:
		t = "A fishing rod, left on a crate: press F to pick it up."
	elif fishing.holding and fishing.busy():
		t = fishing.hint()
	elif _near_car() != null:
		t = "Press F to get in the car."
	elif fishing.holding:
		t = fishing.hint()
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		t = "Click to look around with the mouse."
	else:
		t = "WASD walks, Shift runs, Space jumps. Find a parked car and press F. Tab: map, Esc: menu."
	hud.set_hint(t)

func _update_signals(t: float) -> void:
	t = fmod(t, SIG_CYCLE)
	var a := 2 if t < 24 else (1 if t < 27 else 0)
	var s := 2 if (t >= 29 and t < 53) else (1 if (t >= 53 and t < 56) else 0)
	for k in 3:
		city.sig_mats_ave[k].albedo_color = City.hexc(SIG_ON[k] if k == a else SIG_OFF[k])
		city.sig_mats_st[k].albedo_color = City.hexc(SIG_ON[k] if k == s else SIG_OFF[k])

# ---------- falling snow over the northern countryside ----------
func _setup_snow() -> void:
	snow = CPUParticles3D.new()
	snow.amount = 1800
	snow.lifetime = 7.0
	snow.preprocess = 7.0
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(45, 1, 45)
	snow.direction = Vector3(0.2, -1, 0)
	snow.spread = 15.0
	snow.gravity = Vector3(0.4, -0.9, 0.1)
	snow.initial_velocity_min = 0.6
	snow.initial_velocity_max = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0.85)
	q.material = m
	snow.mesh = q
	snow.emitting = false
	add_child(snow)

func _update_snow() -> void:
	var cp := cam.global_position
	var on: bool = World.winter(cp.x, cp.z) > 0.5 and settings.get("snow", true)
	if on != snow.emitting: snow.emitting = on
	snow.global_position = cp + Vector3(0, 14, 0)

# ---------- pause menu: map, settings, fast travel ----------
func _feed_menu() -> void:
	hud.visible = false
	var mk := []
	for p in City.finland.places:
		mk.append([Vector2(p[1],p[2]),Color("f4f0e6"),p[0],true])
	for p in City.aland.places:
		mk.append([Vector2(p[1],p[2]),Color("f4f0e6"),p[0],true])
	mk.append([Aland.ABO, Color("98daf5"), "Åbo – Ålandsfärjan", true])
	for p in north.places:
		if p[0] != "Kuusijärvi church": mk.append([Vector2(p[1], p[2]), Color("f4f0e6"), p[0], true])
	mk.append([Vector2(City.ave_x(4), City.st_z(5)), Color("f4f0e6"), "Midtown", true])
	mk.append([Vector2(heli.global_position.x, heli.global_position.z), Color("6fd6ff"), "Helicopter", true])
	mk.append([Vector2(plane.global_position.x, plane.global_position.z), Color("ff9a3c"), "Cessna", true])
	mk.append([Vector2(jumbo.global_position.x, jumbo.global_position.z), Color("4a8ad8"), "747 Linnéa", true])
	mk.append([Vector2(jet.global_position.x, jet.global_position.z), Color("b8c4d0"), "VX-1", true])
	mk.append([Vector2(gripen.global_position.x, gripen.global_position.z), Color("b8c4d0"), "Gripen", true])
	if xf41:
		mk.append([Vector2(xf41.global_position.x, xf41.global_position.z), Color("2ad8ff"), "XF-41", true])
		mk.append([Hrafnsnes.C, Color("f4f0e6"), "Hrafnsnes", true])
		if xf41.mission_i >= 0:
			for k in range(xf41.mission_i, xf41.gates.size()):
				var gp: Vector3 = (xf41.gates[k] as Node3D).global_position
				mk.append([Vector2(gp.x, gp.z), Color("e070ff"), "Gate %d" % (k + 1), true])
	mk.append([north.pumps[0], Color("3fd07a"), "Fuel", true])
	mk.append([Vector2(speedboat.global_position.x, speedboat.global_position.z), Color("d84aff"), "Speedboat", true])
	mk.append([Vector2(ferry.global_position.x, ferry.global_position.z), Color("ffe04a"), "M/S Tärnan", true])
	for sled in sleds: mk.append([Vector2(sled.global_position.x, sled.global_position.z), Color("ff5a3c"), "Snowmobile", true])
	for tw in wheels2: mk.append([Vector2(tw.global_position.x, tw.global_position.z), Color("e8e030") if tw.kind == TwoWheeler.BIKE else Color("e04a3a"), tw.label, false])
	for st in arch.stops: mk.append([st.gang, Color("0062a3"), "", false])
	for p in arch.places:
		if p[4] in ["Old town", "Park island", "Harbour village", "Red cabins", "Lighthouse", "Handel & gästhamn", "Sommarstugor"]: mk.append([Vector2(p[1], p[2]), Color("f4f0e6"), p[0], true])
	for p in norway.places:
		if p[0] in ["Fjordbu", "Urnes stavkyrkje", "Utsikten", "Fjellstua", "Reinvik", "Sieiddevárri", "Systrene"]: mk.append([Vector2(p[1], p[2]), Color("f4f0e6"), p[0], true])
	for p in south.places:
		if p[0] in ["Ekeby", "Glasbruket", "Österby", "Borgholms slott", "Visby", "Visby domkyrka", "Visby flygfält", "Raukar på Fårö", "Västerhamn", "Åsnen", "Bolmen"]: mk.append([Vector2(p[1], p[2]), Color("f4f0e6"), p[0], true])
	for st in rail.stations:
		var sc: Vector2 = st.a + st.u * st.len * 0.5 + st.n * st.side * 14.0
		mk.append([sc, Color("c0392b"), "Midtown C" if st.name == "Midtown Central" else "", true])
	for lp in landmarks.places: mk.append([lp[1], Color("b06ad8"), lp[2], true])
	if fleet.hyper_car: mk.append([Vector2(fleet.hyper_car.x, fleet.hyper_car.z), Color("f28a12"), "Vind RS", true])
	if fleet.rally_car: mk.append([Vector2(fleet.rally_car.x, fleet.rally_car.z), Color("2a5ad8"), "Ulv R4", true])
	for site in IcelandLand.Roadside.SITES:
		var collected := inv.marks.has("is_card_" + site[4])
		mk.append([site[1], Color("68b99b" if collected else "e9ab53"), site[0], true])
	for i in IcelandLand.STOPS.size():
		var stop: Array = IcelandLand.STOPS[i]
		var read := inv.marks.has("is_log_" + str(i))
		mk.append([stop[1],Color("68b99b" if read else "ea573c"),stop[0],true])
	# Iceland's vehicles
	for c in fleet.own_models:
		mk.append([Vector2(c.x, c.z), Color("f2c418") if c.bus else Color("e8e8e4"), "Strætó" if c.bus else "Super Jeep", true])
	if lhg: mk.append([Vector2(lhg.global_position.x, lhg.global_position.z), Color("e8641c"), "TF-LHG", true])
	if is_rides:
		for r in is_rides.rides:
			var rp := Vector2(r.global_position.x, r.global_position.z)
			if r is Horse: mk.append([rp, Color("a8642a"), r.horse_name, true])
			elif r is Boat: mk.append([rp, Color("d84aff"), r.title_s, true])
			elif r is Amphibian: mk.append([rp, Color("f2c418"), "Amphibious boat", true])
			elif r is Norrona: mk.append([rp, Color("1c2c5c"), "Norröna", true])
		if is_rides.rettir: mk.append([is_rides.rettir.c, Color("6a8a3a"), "Réttir", true])
	if Racetrack.ready: mk.append([Racetrack.C, Color("d0201a"), "Skåneringen", true])
	# the hunting life: the shop and its range, your cabin (or the one for sale), the towers
	mk.append([Jaktbod.SHOP, Color("3a9a4a"), "Jakt & Fiske", true])
	mk.append([Stuga.C, Color("3a9a4a"), "Stugan" if inv.cabin else "Stuga till salu", true])
	for tw in Jakttorn.towers: mk.append([tw.p, Color("3a9a4a"), "", false])
	# rävjakt: the club at the mast, and the transmitters you've found
	if inv.marks.has("radio_intro"):
		mk.append([Vector2(650, 1550), Color("ff8a2a"), "Masten radioklubb", true])
		for tr in foxhunt.tx:
			if tr.get("world", "") == "moon": continue
			if inv.marks.has(("fox_" + tr.id) if tr.kind == "fox" else ("radio_" + tr.kind)):
				mk.append([Vector2(tr.find.x, tr.find.z), Color("ff8a2a"), "", false])
	var site := camp.to_global(Vector3(16,0,5))
	mk.append([Vector2(site.x,site.z),Color("54b88c"),"Strandcamp",true])
	for van in col.vans:
		mk.append([Vector2(van.position.x,van.position.z),Color("42caba"),"Caravan",true])
	var tp: Vector2 = train.points()[0]
	mk.append([tp, Color("e8742a"), "Train", true])
	if dk_train: mk.append([dk_train.points()[0], Color("e8742a"), "IC3", true])
	for car in fleet.cars:
		if car.taxi: mk.append([Vector2(car.x, car.z), Color("f6c21c"), "", false])
	menu.world_map.waypoint = waypoint
	menu.world_map.lines = receiver.lines()
	menu.world_map.planet_view = Planet.far
	if Planet.far: menu.world_map.planet_info = _planet_info()
	menu.update_map(Vector3(player.x, player.z, player.yaw), mk, not walk.aboard and driving == null and not flying and not on_ferry, driving != null)

func _fast_travel(to: Vector2) -> void:
	if driving and driving.caravan:
		hud.show_toast("Unhitch the caravan before fast travel")
		return
	if walk.aboard: return
	if walk.vehicle: walk.abandon()
	planet.go_home()
	if not City.in_world(to.x, to.y, 0.5):
		hud.show_toast("You can't travel into the water")
		return
	if driving:
		# the car comes along: find it a clear spot near there, facing any way that's free
		var car := driving
		for r in [0.0, 4.0, 8.0, 12.0, 18.0, 26.0, 36.0]:
			for k in (1 if r == 0.0 else 12):
				var a: float = k * TAU / 12.0
				var p: Vector2 = to + Vector2(cos(a), sin(a)) * r
				if not City.in_world(p.x, p.y, 2.5): continue
				for yw in [0.0, PI * 0.5, PI, -PI * 0.5]:
					if fleet._blocked(car, p.x, p.y, yw): continue
					_out_cars.erase(car)
					car.x = p.x; car.z = p.y; car.yaw = yw
					car.y = City.ground_y(p.x, p.y)
					car.v = 0; car.vs = 0; car.w = 0; car.vy = 0; car.air = false
					col.update_car(car)
					fleet.place(car)
					player.x = car.x; player.y = car.y; player.z = car.z
					hud.show_toast("Travelled (the car came too)")
					return
		hud.show_toast("No room for the car there")
		return
	var y := City.ground_y(to.x, to.y)
	if col.hits(to.x, to.y, y + 0.1):
		to += Vector2(4, 4)
		y = City.ground_y(to.x, to.y)
	player.x = to.x; player.z = to.y
	player.y = col.floor_y(to.x, to.y, y + 0.5)
	player.vx = 0; player.vy = 0; player.vz = 0; player.ground = true
	hud.show_toast("Travelled")

## Dev shots: a free camera over Australia (yaw 0 looks north).
func _aus_cam(lon: float, lat: float, alt: float, yaw: float, pitch: float) -> void:
	var ct: Continent = planet.islands.continent
	var q := Continent.ll(lon, lat)
	var world := ct.pose * ct.site_xf(q.x, q.y)
	var B := world.basis * Basis.from_euler(Vector3(pitch, yaw, 0), EULER_ORDER_YXZ)
	free_cam = Planet.X * Transform3D(B, world * Vector3(0, maxf(ct.height(q.x, q.y), 0.0) + alt, 0))
	player.x = free_cam.origin.x; player.y = free_cam.origin.y; player.z = free_cam.origin.z

## Wait until the continent has built the detail it wants for where the camera is.
func _aus_settle() -> void:
	var ct: Continent = planet.islands.continent
	var t0 := Time.get_ticks_msec()
	var calm := 0
	while calm < 8 and Time.get_ticks_msec() - t0 < 60000:
		await get_tree().process_frame
		ct.refresh()
		calm = 0 if ct.busy() else calm + 1

## Fast travel to the other side of the world: you, on foot, beside the town, with the alien
## craft parked next to you so you can get about once you're there.
func _travel_far(name: String) -> void:
	if driving and driving.caravan:
		hud.show_toast("Unhitch the caravan before fast travel")
		return
	if walk.aboard: return
	if walk.vehicle: walk.abandon()
	var ct: Continent = planet.islands.continent
	if ct == null: return
	planet.go_home()
	var q := ct.arrive(name)
	var T: Vector3 = ct.pose * ct._lay(q.x, q.y, ct.height(q.x, q.y) + 1.0)
	var car := driving
	if car:
		# the car comes too: it leaves the map's street grid and goes with the chart from now on
		car.v = 0; car.vs = 0; car.w = 0; car.vy = 0; car.air = false
		car.x = T.x; car.y = T.y; car.z = T.z
		if not car in _out_cars: _out_cars.append(car)
	player.x = T.x; player.y = T.y; player.z = T.z
	player.vx = 0; player.vy = 0; player.vz = 0
	if not alien in _out: _out.append(alien)
	alien.global_transform = Transform3D(Basis.IDENTITY, T + Vector3(0, 30, 0))
	planet.update(0.0, T, cam)
	# now in the chart round you: up is up
	player.y = City.ground_y(player.x, player.z) + 0.05
	player.ground = true
	var ap := Vector3(player.x + 14.0, 0.0, player.z + 6.0)
	ap.y = City.ground_y(ap.x, ap.z)
	alien.global_transform = Transform3D(Basis(Vector3.UP, player.yaw), ap)
	alien.vel = Vector3.ZERO
	alien.landing = true
	alien.on_ground = true
	_seat_trucks()
	# not inside a house: walk out to the street if need be
	var k := 0
	while Planet.solid(player.x, player.z, player.y + 0.5, 1.5 if car else 0.5) and k < 40:
		var a := k * 2.4
		player.x += cos(a) * 3.0 * (1.0 + k * 0.2); player.z += sin(a) * 3.0 * (1.0 + k * 0.2)
		player.y = City.ground_y(player.x, player.z) + 0.05
		k += 1
	if car:
		car.x = player.x; car.z = player.z
		car.y = City.ground_y(car.x, car.z)
		player.y = car.y
		fleet.place(car)
	hud.show_toast("Travelled: %s, Australia%s" % [name, " (the car came too)" if car else ""])

func _apply_settings(s: Dictionary) -> void:
	settings = s
	player.base_fov = s.fov
	$Sun.shadow_enabled = s.shadows
	env.ssao_enabled = s.effects
	env.glow_enabled = s.effects
	post.visible = s.effects or int(s.get("look", 0)) != 0
	((post.get_child(0) as ColorRect).material as ShaderMaterial).set_shader_parameter("look", int(s.get("look", 0)))
	# screen-space reflections: the shore mirrored in the water, but on some GPUs (and at a reduced
	# render scale) they break up over open water into pale blocky patches, so they're their own
	# setting, off unless asked for
	env.ssr_enabled = s.effects and s.get("ssr", false)
	if grass: grass.visible = s.effects
	interior.set_mirror(s.get("mirror", true))
	Flora.terrain_mat().set_shader_parameter("grass", 1.0 if s.effects else 0.0)
	env.fog_enabled = s.fog and not has_meta("nofog")
	City.set_view(s.view)
	Flora.set_detail(s.view)
	if planet and planet.islands and planet.islands.continent: planet.islands.continent.set_detail(s.view)
	cam.far = lerpf(1600.0, 3800.0, clampf((s.view - 0.4) / 0.6, 0.0, 1.0))
	if planet: planet.base_far = cam.far
	get_viewport().msaa_3d = Viewport.MSAA_2X if s.msaa else Viewport.MSAA_DISABLED
	# shorter view distance also means cheaper shadows: fewer cascades, not as far
	var vq := clampf((s.view - 0.4) / 0.6, 0.0, 1.0)
	_shadow_d = lerpf(140.0, 260.0, vq)
	_shadow_4 = s.view >= 0.75
	# (and a smaller sun shadow map: 8 MB of video memory instead of 32)
	RenderingServer.directional_shadow_atlas_set_size(4096 if s.view >= 0.75 else 2048, true)
	$Sun.directional_shadow_max_distance = _shadow_d
	$Sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if _shadow_4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_in_norway = false
	hud.map.visible = s.minimap
	hud.map_on = s.minimap
	hud.set_fps(s.get("fps", false))
	hud.messages = s.get("messages", false)
	get_viewport().scaling_3d_scale = s.render_scale
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if s.vsync else DisplayServer.VSYNC_DISABLED)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, s.volume)))

# ---------- the ferry: board at a jetty, walk the deck, take the helm ----------
func _board_ferry() -> void:
	if ferry.at_stop < 0:
		hud.show_toast("The ferry is not at a jetty")
		return
	var g := ferry.gangway_local()
	var lx := clampf(g.x, -3.6, 3.6)
	var lz := clampf(g.z, -14.0, 9.0)
	if not ferry.deck_ok(lx, lz): lx = 3.6 * signf(g.x if g.x != 0 else 1.0)
	ferry_local = Vector2(lx, lz)
	on_ferry = true
	ferry.aboard = true
	ferry.synth.active = true
	_ferry_yaw = ferry.yaw
	hud.show_toast("Welcome aboard M/S Tärnan")

func _near_ferry_bench() -> int:
	if absf(ferry_local.x)<2.9:
		for i in 3:
			if absf(ferry_local.y+9+i*1.8)<0.88: return i
	return -1

func _ferry_use() -> void:
	if ferry_seat>=0:
		ferry_seat = -1
		return
	if not ferry.helm and _near_ferry_bench()>=0:
		ferry_seat = _near_ferry_bench()
		player.yaw = ferry.yaw+PI
		return
	if ferry.helm:
		ferry.helm = false
		ferry_local = Vector2(0, 11.0)
		hud.show_toast("Autopilot: on to the next jetty")
		return
	if ferry.at_stop >= 0:
		var g := ferry.gangway_local()
		if Vector2(g.x, g.z).distance_to(ferry_local) < 9.0:
			var st: Dictionary = arch.stops[ferry.at_stop]
			var p: Vector2 = st.gang - st.dir * 3.0
			player.x = p.x; player.z = p.y
			player.y = col.floor_y(p.x, p.y, 2.0)
			player.vx = 0; player.vy = 0; player.vz = 0; player.ground = true
			on_ferry = false
			ferry.aboard = false
			ferry.synth.active = false
			hud.show_toast(st.name)
			return
		hud.show_toast("Walk to the side by the jetty to go ashore")
		return
	if ferry_local.y > 8.4:
		ferry.helm = true
		chase = false
		drive_look = 0.0
		hud.show_toast("You have the helm. W/S engine, A/D rudder, F to hand back to the autopilot")
		return
	hud.show_toast("Wait until we dock. The helm is up front: walk to the bow and press F")

func _ride_ferry(dt: float) -> void:
	# the ferry turns under you
	var dy := wrapf(ferry.yaw - _ferry_yaw, -PI, PI)
	_ferry_yaw = ferry.yaw
	player.yaw += dy
	if ferry.helm:
		var eye := ferry.global_transform * Vector3(0, 7.0, 5.0)
		cam.global_position = eye
		cam.global_basis = ferry.global_basis * Basis.from_euler(Vector3(player.pitch, PI + drive_look, 0), EULER_ORDER_YXZ)
		player.x = eye.x; player.z = eye.z
		return
	if ferry_seat>=0:
		var seat := ferry.global_transform * Vector3(clampf(ferry_local.x,-2.5,2.5),Boat.DECK_H,-9.0-ferry_seat*1.8)
		player.x=seat.x
		player.y=seat.y
		player.z=seat.z
		cam.global_position=seat+Vector3.UP*1.2
		cam.rotation=Vector3(player.pitch,player.yaw,0)
		return
	var f := Input.get_axis("back", "forward")
	var s := Input.get_axis("left", "right")
	var sp := 2.6 if Input.is_action_pressed("run") else 1.4
	var wdir := Vector3(-sin(player.yaw) * f + cos(player.yaw) * s, 0, -cos(player.yaw) * f - sin(player.yaw) * s)
	if wdir.length() > 1: wdir = wdir.normalized()
	var ld := ferry.global_basis.inverse() * wdir
	var n := ferry_local + Vector2(ld.x, ld.z) * sp * dt
	if ferry.deck_ok(n.x, ferry_local.y): ferry_local.x = n.x
	if ferry.deck_ok(ferry_local.x, n.y): ferry_local.y = n.y
	var wp := ferry.global_transform * Vector3(ferry_local.x, Boat.DECK_H, ferry_local.y)
	player.x = wp.x; player.z = wp.z; player.y = wp.y
	cam.global_position = wp + Vector3(0, Player.EYE, 0)
	cam.rotation = Vector3(player.pitch, player.yaw, 0)
	player.fov = player.base_fov

func _ferry_hint() -> String:
	if fishing.holding and fishing.busy(): return fishing.hint()
	if ferry_seat>=0: return "F: stand up"
	if not ferry.helm and _near_ferry_bench()>=0: return "F: sit on the bench"
	if ferry.helm: return "At the helm of M/S Tärnan: W/S engine, A/D rudder, mouse to look. F hands back to the autopilot."
	if ferry.at_stop >= 0: return "%s. F at the jetty side goes ashore. Departs in %d s." % [arch.stops[ferry.at_stop].name, int(ferry.dwell)]
	var nxt := ""
	for k in ferry.route.size():
		var st: int = ferry.route[(ferry.ri + k) % ferry.route.size()].stop
		if st >= 0: nxt = arch.stops[st].name; break
	return "Aboard M/S Tärnan, %d kn%s. Walk about the deck (WASD); at the bow, F takes the helm." % [roundi(ferry.knots()), (", next stop " + nxt) if nxt != "" else ""]
