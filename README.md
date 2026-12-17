# Midtown on Foot (Godot 4)

A Godot 4.3+ port of the browser game: the procedurally generated Midtown street grid, cars with a
fully working interior, and a wintry Finnish countryside to the north with a helicopter to fly. The biomes, skills, line swinging, NPCs, loop,
interiors, subway and other vehicles from the web version are left out.

## Downloads

Every push to `main` builds the game for Windows, Linux and the web (GitHub Actions,
`.github/workflows/build.yml`). Open the **Actions** tab, pick the latest **Build** run and
download a zip under **Artifacts**:

- `midtown-on-foot-windows`: unzip and run `MidtownOnFoot.exe`
- `midtown-on-foot-linux`: unzip, `chmod +x MidtownOnFoot.x86_64` and run it
- `midtown-on-foot-web`: serve the folder (`python3 -m http.server`) and open it in a browser
  (the web build uses the Compatibility renderer)

Artifacts are kept for 90 days. For a permanent download, tag a version
(`git tag v0.1 && git push --tags`): the same three zips are attached to a GitHub Release.

## Run it

Open `project.godot` in Godot 4.3 or newer (standard build, GDScript) and press F5.
The city is generated at startup from a fixed seed, so it is the same every run.

## Controls

| Key | Action |
| --- | --- |
| W A S D / arrows | Walk, or drive |
| Mouse | Look (click to capture, Esc to release) |
| Shift | Run |
| Space | Jump, or handbrake in a car |
| F | Get in or out of the nearest car (or out of anything, anywhere: see below) |
| V | Chase or cockpit camera; on foot, third person (you can see yourself; mouse wheel for nearer/further) |
| Q (on foot) | Web-swing: hold to swing, let go to fly, Q again in the air for the next line |
| Right mouse / Ctrl | Zoom |
| T (or the button) | Dusk → Night → Day |
| Tab | World map |
| Esc | Pause menu (map, settings, controls, quit) |
| I | Backpack (drag things onto the action bar) |
| 1 … 9, 0 | The action bar: take out / put away what's on that slot (by default rod, rifle, rangefinder, wind meter, receiver, semi-auto, pistol, bat, hockey stick, crowbar) |
| E (or F) at a door | Go in (and out again) |
| E in freefall | Wingsuit: spread its wings (E again folds them) |
| C | Crouch |
| F (on foot) | Use what's in front of you: the shop counter, the noticeboard, a carcass, a hunting tower's ladder, the cabin's sign or bed, a transmitter |

### In the car

You sit in a modelled cabin (V switches to the outside chase view). Look at any control and the
hint names it: **left-click** presses it, or turns a knob up; **right-click** turns it down.
Parked cars start with the engine off, in P, with the parking brake on.

| Key | Control |
| --- | --- |
| W / S | Accelerator / brake pedal |
| A / D | Steer |
| S + I | Start the engine (I alone: accessory power on/off; I while running: engine off) |
| E / Q | Gear selector toward D / toward P (P R N D; leaving P needs the brake) |
| P | Parking brake |
| Space | Handbrake (hold) |
| Z / C | Left / right blinker (cancels itself after the turn) |
| H | Hazard lights |
| L | Headlight switch: off, parking lights, headlights |
| K | High beam |
| X / hold J | Wipers: off, intermittent, low, high / washer |
| B (hold) | Horn |
| R, 1–6, [ ] | Radio power, presets, volume |
| N | Seatbelt (it chimes if you drive off without it) |
| O | Driver's window |
| M | Dome light |

Clickable only: door locks, window switches for all four windows and the window lock, climate
(temperature and fan knobs, A/C, recirculation, rear defroster, AUTO, seat heaters), seek and tune,
steering-wheel audio buttons, trip computer pages (right-click resets the trip), glovebox, sun
visors and the door handle (gets you out).

The cluster has a rev counter and speedometer, fuel and engine-temperature gauges, telltales
(blinkers, low and high beam, parking brake, seatbelt, engine, battery, low fuel, locks), the
gear in use (D1–D5) and a trip computer. The rear-view mirror shows a live view behind the car (Settings → Live rear-view mirror turns
it into plain dull glass, which saves a whole second render of the world every frame).
Headlights light the road, and brake, reverse and blinker lamps work outside. The engine, horn,
blinker relay, chimes, wind, fan and six radio stations are all synthesised in code.

## Up north: Pohjola

Drive or walk north up 7th Ave and straight out of the city. Road 51 runs through snowy spruce and birch
forest to:

- **Huoltoasema**, the gas station: stop at a pump, switch the engine off, press **G** to fill up.
- **Kuusijärvi**, the village: wooden houses in falu red and ochre, the white church, Kyläkauppa
  (the village shop), street lamps that light up at night.
- **Kuusijärvi lake**, frozen: a ploughed ice road, an ice-fishing hut, a lakeside sauna with a
  jetty and a swimming hole. The lake road ramps down onto the ice; it is slippery (snow is too,
  less so).
- **Kuusijärvi airfield**: runway 09/27 with edge lights, taxiway, apron, hangar, control tower,
  windsock, a helipad with the helicopter on it, and a marked spot waiting for a Cessna
  (`NorthLand.cessna_spot`).

### Helicopter

Walk up to it and press **F**. Chase view by default, **V** for the cockpit (pilot in the right
seat). In the cockpit, look at any switch or lever and click it.

**Hovering:** the collective is a lever, not a throttle. It stays where you leave it, and about
50% balances the weight. Above that you keep climbing, below it you keep sinking, so tap Space or
Shift briefly and watch the climb rate on the HUD (or the VSI) rather than holding a key. Tilting
the cyclic spends lift on moving, so you need a bit more collective when flying forward. **H**
turns on height hold, which does that trimming for you.

**Start-up by the book:** BATT on, FUEL valve open, rotor brake released (red overhead handle),
throttle at IDLE (twist grip on the collective), press START. N1 winds up and the engine lights
off; twist the throttle to FLY and wait for 100% rotor. Or press **I** to have it all done for you
(I again shuts down).

| Key | Control |
| --- | --- |
| I | Quick start / shut down |
| Space / Shift | Collective up / down (it stays where you leave it; hover is about 50%) |
| H | Height hold: when you let go of Space/Shift the collective trims itself to stop any climb or sink |
| W / S | Cyclic forward / back |
| A / D | Cyclic left / right (banking turns the nose at speed) |
| Q / E | Pedals: yaw left / right |
| L | Landing light |
| M | Cabin light |
| F | Get out (once landed) |

The panel has airspeed, an attitude indicator, a two-needle altimeter (feet), a dual N1/rotor
tachometer, a heading indicator with a turning compass card, a vertical speed indicator, torque,
turbine outlet temperature, fuel, a clock and an annunciator panel (low fuel, engine out, rotor
rpm, generator, fuel valve, rotor brake, start). The pedestal holds the COM radio and transponder
and the switch panel (battery, generator, avionics, fuel valve, nav lights, strobe, beacon, pitot
heat, guarded start button). Nav lights, strobe, beacon and the landing light work outside.

You can land anywhere, roofs included. Hit a building and the rotor strikes; land in the sea and
it is towed back to the airfield.

### Cessna 172

On its marked spot at the airfield, next to the hangar. Walk up and press **F**; **V** for the
cockpit (pilot in the left seat). Every switch, knob and lever in the cockpit can be clicked.

**Hovering:** the collective is a lever, not a throttle. It stays where you leave it, and about
50% balances the weight. Above that you keep climbing, below it you keep sinking, so tap Space or
Shift briefly and watch the climb rate on the HUD (or the VSI) rather than holding a key. Tilting
the cyclic spends lift on moving, so you need a bit more collective when flying forward. **H**
turns on height hold, which does that trimming for you.

**Start-up by the book:** MASTER on, fuel selector BOTH, mixture RICH (red knob in), throttle
cracked, magneto key to START (it springs back to BOTH when the engine catches). Or press **I**.

**Flying:** release the parking brake (P), full throttle, keep straight with the rudder, rotate
at about 55 kt, climb at 70–75 kt. One notch of flaps (]) helps the take-off. For landing:
throttle back, flaps 20–30, about 65 kt on approach, flare and touch down gently. Too hard, too
banked or nose first is a crash, and it is towed back to its spot. Pull the nose too high and it
stalls: the horn sounds, the nose drops and a wing may go.

| Key | Control |
| --- | --- |
| I | Quick start / shut down |
| Space / Shift | Throttle up / down |
| W / S | Pitch down / up (yoke) |
| A / D | Roll (yoke) |
| Q / E | Rudder, and nose-wheel steering on the ground |
| B | Brakes (hold) |
| P | Parking brake |
| ] / [ | Flaps down / up (0, 10, 20, 30°) |
| , / . | Trim nose down / nose up |
| L | Landing light |
| F | Get out (stopped) |

The panel has the six-pack (airspeed in knots, attitude, altimeter, turn coordinator with slip
ball, heading, vertical speed), tachometer, both fuel tanks, oil temperature and pressure,
suction, ammeter, clock, Hobbs meter, radio stack and flap indicator. Below it: master and
avionics switches, the magneto key, light switches, carb heat, throttle and mixture, and the
parking brake; the trim wheel and fuel selector sit between the seats. Magneto drop, carb heat
and running a tank dry all do what they should.

### Småland Airport and the 747

East of Fyrisstad, between lake Möckeln and the coast, **Småland Airport**: runway 09/27, 1.3 km
long (short for a jumbo, but this is a small country), with threshold markings, a touchdown zone,
PAPI lights and edge lights, a parallel taxiway, the apron, a glass terminal with a jet bridge, a
control tower, Smålandsflyg's hangar and the car park. Flygplatsvägen leads in off the E4. Fast
travel: "Småland Airport: the 747".

On the stand: **SE-LNA "Linnéa"**, a Boeing 747-like jumbo (four engines, the hump, swept wings).
Up the airstairs (F) to the flight deck (V switches the view):

- **The flight deck**: primary flight displays (attitude, speed, altitude, heading, vertical
  speed, the autopilot's modes), navigation displays, the engine display in the middle (four N1
  and EGT dials, flaps, gear, spoilers, fuel), the gear lever, the autobrake knob; the **mode
  control panel** along the glareshield with its windows and knobs for speed, heading, vertical
  speed and altitude and its mode buttons (A/T ARM, SPD, HDG SEL, HDG HOLD, V/S, ALT HOLD, A/P CMD,
  STAB, A/P DISC); the **overhead panel** (battery, generators, four engine start switches, fuel
  pumps, hydraulics, packs, anti-ice, IRS, every light, the cabin signs, the APU); the **pedestal**
  with four thrust levers, the reversers, the speedbrake and flap levers, four fuel control
  switches, the parking brake and the radios. Everything can be clicked (left and right click).
- **Starting**: I does it all. By hand: BATTERY on, APU on then START, then each engine's START
  switch and its FUEL CONTROL to RUN.
- **Flying**: Space/Shift thrust, W/S pitch, A/D roll, Q/E rudder (and A/D steer the nose wheel
  while slow), ] and [ flaps (0-1-5-10-20-25-30), G gear, B brakes, P parking brake, R reversers,
  K spoilers/speedbrake, O autobrake. Take off with flaps 10 or 20, rotate at 140 kt.
- **The stabiliser** (STAB, Y, on by default): the controls are fly-by-wire. The stick asks for a
  pitch and a roll rate; let go and it levels off, holds the altitude you were at and rolls the
  wings level. To climb or descend, keep the stick back or forward, or set an altitude on the
  autopilot. On final (gear down, flaps 25 or 30, below 1000 ft) it holds your descent instead, so
  it doesn't float: you flare by pulling back. With STAB off (direct) it only trims itself for
  level flight, and you fly it.
- **The autopilot**: set a heading and let it be. Z engages it (in the air); it turns to the
  selected heading at up to 25° of bank, climbs or descends at the selected vertical speed to the
  selected altitude and holds it. T is the autothrottle, which holds the selected speed. H takes
  the heading you're on, J the altitude you're at; -/= turn the heading bug (Shift for 10°),
  PgUp/PgDn the altitude by 1000 ft, Home/End the speed. Touch the stick and it lets go.
- **Landing**: flaps 30, gear down, spoilers armed (K), autobrake 3 or MAX (O), about 145 kt down
  a 3° slope; R for the reversers once down. Too hard, banked or gear up is a crash (Linnéa is
  towed back to her stand).

It flies right round the planet like the others: Australia is about eight minutes of cruise away, and
its airstrips (Alice Springs, Yulara, Sydney, Perth, Darwin) are long enough to land on.

**Airport traffic** (airport_traffic.gd): two more jumbos, Smålandsflyg's SE-LNB and one of Nordlys,
work the airport on a loop of about twelve minutes, half a loop apart. In from the east down a 3°
glide path with the landing lights on, a flare, touchdown on 27, roll-out, turn off and taxi to the
second stand on the apron; parked with the beacon off for a while; pushed back, taxi out along the
parallel taxiway, line up on 27, take off west and climb away. Their paths are checked never to
cross on the ground (`--airtest`). They're scenery: they don't hit you, so don't park on the runway.

**On the airways** (airliners.gd): nine more 747s in made-up liveries (Kookaburra, Southern Cross,
Coral Sea, Nordlys, Outback Freight and Smålandsflyg) cruise at 10-11 km between Småland and Sydney
(over Torres Strait), Perth (round North West Cape) and Darwin, across the outback from Sydney past
Alice to Perth, up the east coast from Cairns to Melbourne, and one right round the world high over
the home map. They leave contrails up high, come down low over the cities at the ends of their
routes, and bank into their turns. From the ground, a jet beyond the camera's far plane but above
your horizon is drawn nearer and smaller by the same factor along the same line of sight, so it
looks exactly as big as it should: a white speck drawing its contrail across the sky. You can fly
alongside them in Linnéa.

## East: the archipelago (skärgården)

Summer islands from the East River out to the open sea, big and built-up near the city and
smaller and wilder further out:

- **Stadsholmen**: the old town across Strömbron. Narrow stucco houses in orange, ochre and
  red, Stortorget, the palace, Storkyrkan's copper spire, and the speedboat jetty (BÅTPLATS).
- **Lustgården**, over Lustbron: park island with the Gröna Ängen funfair (Ferris wheel and
  drop tower), a museum, villas and old oaks.
- **Granö** has a path from the ferry through the pines to the swimming jetty on its
  western shore. **Tallholmen** has a picnic clearing and a woodland trail.
- **Ytterholm**: fishing village with stone quays, a pilot tower, Värdshuset inn and Båtmacken,
  the fuel dock.
- **Rödholmen**: falu-red cabins with white corners (röda hus med vita knutar), flagpoles,
  private jetties with rowboats, boathouses and a sauna.
- **Rönnvik** is the last ferry stop. Walk south from the north landing past the bell
  tower to the guest harbour. Press **F** by the green market stall to trade or at
  the noticeboard to check jobs. If arriving by speedboat, use the open east side
  of the guest pier. The small craft passing through the sounds are scenery.
- **Björksund**, **Långskär**, **Ängsö**, **Lindholmen** and **Kummelö** have summer
  houses with private docks. Look for their names on the map.
- Gardens round the houses: white picket fences or gärdsgårdar (slanted pole fences), mown
  lawns, lilacs, apple trees, flower beds, garden tables, woodpiles, washing lines and the odd dass.
- Spruce, pine, birch and juniper woods with blueberry and heather, wild flowers in the meadows,
  granite boulders on land and in the shallows, and reeds along sheltered shores.
- **Fyrskär** lighthouse far out (it flashes at night), forest islands, cabin islets, bare
  skerries and sea marks.

The archipelago is built one island per node (`Archipelago.chunks`), so it can be streamed later.

### Speedboat

Moored at BÅTPLATS on Stadsholmen's south shore. **F** to board, **I** starts the outboard.
**W/S** throttle (it stays where you leave it; keep pulling back for astern), **A/D** steer,
**B** horn, **L** nav lights, **V** helm or chase view, **G** refuels at Båtmacken. She gets up
on the plane at speed and bounces over the swell. **F** steps ashore when you are next to land
or a jetty. The helm has clickable gauges, key, switches, horn, wheel and throttle.

### Ferry M/S Tärnan

A slow 34 m archipelago ferry on a timetable: Stadsholmen, Lustgården, Granö, Ytterholm,
Rödholmen, Rönnvik and back, 25 s at each jetty. The sign on each jetty shows how long until the next
call. Walk up to the gangway and press **F** to board, walk around the deck, and press **F** at
the jetty side to go ashore. At the bow, **F** takes the helm (**W/S** engine, **A/D** rudder);
**F** again hands back to the autopilot, which picks the route up again. The route is worked
out when the world is built: A* over a grid of navigable water, then straightened, so it
stays in deep water if you move islands around.

## West: Norway

There is no water between the city and the mainland any more: Road 51 leaves the north end of
7th Ave into Finland (the snow is thawing right by the city), and the E16 leaves the west end of
W 45th St into Norway, which climbs from green fjord country in the south to the Sámi tundra in the north, where the E8 runs
on into Finland.

- **Vestdalen**: low farmland by the city, then the E16 up a green valley past red farms with barns, hay meadows behind
  skigard fences, sheep and wrapped bales, to **Fjordbu** at the head of Sørfjorden. The village
  has white and red houses (some with turf roofs), a white church, boathouses, a quay and
  **Fjordbu Bensin**, where you can refuel the car (G).
- **Sørfjorden**: steep walls straight into the water, a side fjord, and waterfalls: the three
  **Systrene** side by side and **Brudesløret** opposite. Fjordvegen runs along the shore to the
  tarred **Urnes stavkyrkje** with dragon heads on its gables.
- **Trollvegen**: up a side valley, then four hairpins up the headwall to **Utsikten**, a steel
  viewing platform over the bends. Over **Fjellet**, the bare plateau with snow patches, a lake,
  cairns and **Fjellstua**, then a long descent to Nordfjorden.
- **The north**: sharper peaks straight out of the sea. **Reinvik** has red rorbuer on stilts
  over the water, drying racks with stockfish, fishing boats at the quay and white houses up the
  slope.
- **Sápmi**: north of Nordfjorden the summer ends. The E8 crosses the snowy vidda (orange-tipped
  snow poles, frozen lakes, dwarf birch) to the Finnish border, where it joins a new road to
  the main road north of Kuusijärvi. A track leads to **Sieiddevárri**, a Sámi camp with lavvus, a
  turf hut, a reindeer corral and herd, snowmobiles, a fire and the Sámi flag.

Roads have Norwegian paint (yellow centre dashes, white edges), guard rails wherever the
ground drops away, and no grade over 16% (cut and fill where the land is steeper). The haze
thins while you are in Norway, so you can see the mountains. The land is one heightfield on a
10 m grid, built in 500 m tiles that can be streamed later.

### Snowmobiles

Two of them: a blue one at the edge of the frozen Kuusijärvi lake in Finland, and a red one at
the Sámi camp. **F** to get on, **I** to start, **W** throttle, **S** brake (and slow reverse
when stopped), **A/D** steer, **L** headlight, **B** horn, **H** heated grips, **V** rider's view
or chase camera. Close to 100 km/h on snow and ice, and barely moves on bare ground. The rider's
view has the handlebars (they turn), thumb throttle, brake lever, switch blocks, kill switch,
key, speedometer, rev counter and a display with fuel and the air temperature.

## One mainland

Finland, Norway and southern Sweden are one continent now, with one natural coastline (bays,
headlands, a long fjord in the far north of Finland, the Kattegat bay north of Skåne, a sound on
the east coast) and the city in the middle of it. The land and its colours come from one shared
description (`scripts/world.gd`), so the regions meet without seams:

- **Biomes fade into each other** over a few hundred metres along ragged edges: Norway's
  mountains rise out of the lowland forest west of the city, the fells of the vidda roll on east
  across northern Finland, and Småland's forest opens into Skåne's fields.
- **Seasons stay put:** Finland and the vidda are winter, everything else is summer. Near the
  city Finland is thawing: patchy snow, green trees among the snowy ones.
- **Skåne's fields** are irregular, each its own crop (rapeseed, wheat, barley, beet, pasture,
  ploughed, hay), with hedgerows and oaks along their edges.
- West of the city, between Norway and Småland, is **Dalsland**: low forest country.

## Villages, planned

Villages are laid out the way real ones grow, not scattered: houses stand on even plots along
the streets, all set back the same distance and square to the road, with the front door, gate and
garden facing the street. Each plot gets a fenced garden that reaches the street, a mailbox by the
gate, a shed in the back corner, a gravel drive (often with the family car on it) and now and
then a flag. Street lamps line the village streets and a blue name sign stands where the main
road enters. **Ekeby** has Kyrkvägen and Skolgatan off the E4 with the church on the corner;
**Österby** has terraced houses shoulder to shoulder along Storgatan and Österlenvägen;
**Fjordbu**'s houses climb the slope along the E16 on stone plinths.

The ground under roads, streets and the railway is now cut wide enough that the coarse terrain
grid can't poke through the asphalt, and every box and roof has an underside, so canopies, decks
and eaves no longer vanish when you look up at them.

## Landmarks and landscape

Purple on the map, each with a name board and a fast-travel entry:

- **Ale stenar**: a ship setting of 59 standing stones on the cliff top east of Österby.
- **Brandtornet**: a fire lookout tower with stairs inside, on a forest hill above Stora Le.
- **Kopparbergs gruva**: an abandoned copper mine in Dalsland: a terraced open pit with a fence
  round it, the red headframe with its winding wheel, mine houses and an ore cart.
- **Ljungbymasten**: a 220 m red-and-white TV mast in Småland on guy wires, its red lights
  blinking up its length.
- **Hjortsberga borg**: a castle ruin on a Småland hill west of Fyrisstad: broken curtain walls, corner towers
  (one still standing tall), the keep's stump and fallen blocks.
- **Jiekŋahotellet**: an ice hotel of vaulted halls by the frozen Áhkkájávri on the vidda, with
  ice sculptures out front; it glows blue at night.
- **Northern lights** over the north at night.
- New landscape: **Stora Le** and **Lelången**, two long Dalsland forest lakes west of the city,
  and **Lagaåsen**, an esker (a long, winding gravel ridge left by the ice) through Småland's
  forest above Bolmen.

## Vind RS hypercar

An orange mid-engined hypercar of my own design, parked on 7th Ave near where you start (it's on
the map). About 340 km/h flat out, more than twice the sedans' pull, more grip; F to get in like
any car. Inside: two carbon bucket seats with orange four-point harnesses, carbon and black
alcantara everywhere, a digital display on the dash (big speed, gear, rev bar), a flat-bottomed
wheel with shift lights that go green–yellow–red and flash blue at the limiter, paddles, a carbon
tunnel with toggle switches and the start button under a red flip cover, orange mood lighting
and a glass roof. You sit lower than in the sedans.

## VX-1 VTOL jet

A single-seat VTOL fighter of my own design, on the VTOL pad at Kuusijärvi airfield, east of the
helicopter.

| Key | VX-1 |
| --- | --- |
| I | Engine start / stop (it takes a few seconds to spool up) |
| N | Nozzle: down for hover, aft for wingborne flight (it swings over in about 6 s) |
| Hover | Space/Shift climb and sink (let go and it holds its height, gently near the ground) · W/S/A/D ask for a ground speed and it tilts to get it · Q/E turn |
| Flight | W/S pitch · A/D roll · Q/E rudder · Space/Shift throttle (full throttle lights the afterburner: 2.5× the thrust, supersonic, about 1,500 km/h) |
| G / B / L | Gear (not on the ground) / wheel brakes / lights |
| V | Cockpit (with a head-up display) or chase view |

Everything you fly by is in the cockpit, nothing is drawn over the view: the head-up display on
the combiner glass, and on the instrument panel the airspeed and altimeter dials either side of a
multi-function display — an attitude indicator (artificial horizon with pitch ladder and bank
scale) and altitude above sea level, height above the ground (red when low), climb rate with a
bar, speed, heading and mode. (Likewise the cars, boats, snowmobile and aircraft show their speed
and height only on their own instruments; the status line keeps just the place and heading.)

In wingborne flight it flies where it points: turn by rolling (A/D) and pulling (S); the nose
comes round with the bank and the flight path follows it, so no more skidding or flying backwards.
Fly off the edge of the map and it turns you back.

To take off: I, wait for the spool, hold Space to about 50 m, N, a little forward stick while it
speeds up, then fly. To land: slow down, N (it brakes to a hover by itself), G for the gear,
then Shift to sink onto the ground.

## Hrafnsnes and the XF-41 Nightjar

A small American research airfield on a bare headland about 750 m east of Húsavík, on Iceland's
north coast: **Hrafnsnes Experimental Flight Station** (hrafnsnes.gd), runway middle at
(-4850, -4780), 19 m up. It's on the map. Inside, a prototype stealth fighter, the **XF-41
Nightjar** (xf41.gd), stands in the big hangar with its doors half open.

- **The station:** one lit runway (02/20, 600 m), a parallel taxiway, an apron, the prototype's
  hangar and two maintenance hangars, the tower, the comms hut and its mast, the radar dome, fuel
  tanks, the ground crew's vehicles, a fence with a guarded gate, and an access road out to the
  coast road. The Stars and Stripes and Iceland's flag fly at the tower.
- **Inside the hangar:** the project's emblem across the back wall, work stands, tool carts, a
  spare engine and the break room in the corner (coffee, a couch, the notice board). Somebody's
  bicycle is somewhere it shouldn't be.
- **Four papers to read (F):** the notice board, a test card on a tool cart, the tower's log and a
  printout on the comms hut. Together they tell what happened on test flight 7. It ties in with the
  ravens and the brass ring in the red logbooks.
- **The place was surveyed** (`--hrsurvey` prints the candidates): the flattest dry strip along
  the north coast clear of towns, roads, rivers and lakes, near the sea and a road. The ground is
  graded flat under the runway, taxiway, apron and buildings and eased back into the land round
  them; the access road is graded too.

**The XF-41** is modelled in Blender (tools/models/xf41/xf41.py): a long chined nose, a blended
body, swept wings, twin canted fins, caret intakes, flat nozzles and an amber bubble canopy that
hinges up at the back. The tailplanes, flaperons, rudders, gear, bay doors and canopy all move.
Matte graphite with low-visibility markings, nav lights, strobes, a landing light, glowing nozzles
and afterburner flames.

- **Flying it:** easy and fast. It's off the ground in about 160 m and rolls at about 160°/s. Dry
  thrust alone takes it past the speed of sound (supercruise); the afterburner takes it to about
  Mach 1.6.
- **ASSIST** (on by default, J or the switch): let go of the stick and it levels the wings and
  holds your height. It also won't let the nose hang up at low speed, and it eases a hard landing.
  The undercarriage takes a firm arrival.
- **The training kit**, all make-believe:
  - a cannon firing tracers (hold R with cannon selected; 480 rounds)
  - eight rockets (K, or select with X and fire with R) that home on the target you designate with T
  - ten **holographic targets** hanging over the bay; shoot them for points and they come back
  - the **Raven Run**: a timed course of gates out over the nearest towns and home (RUN on the
    mission display)

  Stop by the hangar to be rearmed and refuelled.
- **Keys:** I powers up and starts. Space/Shift throttle (full = afterburner), W/S pitch, A/D roll,
  Q/E rudder and nosewheel, B brakes, G gear, L lights, O canopy, U the outside camera's angle
  (chase, close, low, wingman), Y acknowledges a warning, V the cockpit, F out (in the air: the
  ejection seat).

**The cockpit** (xf41_cockpit.gd) wraps round you: three facets with the displays in them, a low
glareshield with a cyan-lit lip and the HUD on its combiner. The side consoles hold the throttle
on the left and the side-stick on the right.

- **The displays:** a panoramic display with flight, navigation (moving map with waypoints),
  weapons and MTAC pages; a systems display (engines, fuel, gear, canopy, radio); a mission display (score,
  designated target, a plan of the range, the Raven Run); a standby attitude; the HUD (pitch
  ladder, flight path marker, speed, height, heading, ammunition, a box on the designated target).
- Click **MTAC** below the centre display or press **M** for silent, captioned check-ins from
  the Hrafnsnes commander. Use the same button or key to return to the previous page.
- **All five are drawn into one 1024×640 viewport.** It's only updated while you're in the seat
  with the power on, 15 times a second. Power-up runs a start-up: each display wakes in turn
  with the maker's splash and a self-test.
- **Every control works:** PWR, ENG, ASSIST, EXT LT, LDG LT, INT LT (dims the cyan glow and the
  little flood), INST (display brightness), the canopy lever and the throttle on the left; CH
  (radio station), WPT (waypoint), CAM (outside camera), HUD (brightness), NIGHT and RADIO on the
  right; FLT/NAV/WPN/MTAC, ZM-/ZM+ and WPT under the panoramic display; DAY/NT and RADIO under the
  systems display; TGT, WPN, RUN and RST under the mission display; the master caution and
  warning lamps (click to acknowledge) and the gear lever. Mouse clicks are reserved for cockpit
  controls. The side-stick follows W/S and A/D.

**The budget:** the exterior is about 4,200 triangles near, plus moving parts; past 320 m it's one
simplified mesh of about 1,550. The cockpit is one merged mesh with a few hundred small controls,
and the station is three merged meshes (the build, its unshaded lights, its glass). The lights
are emissive, not lamps: there are only the hangar's ceiling panels, the cockpit's small flood and
the landing light. There's one display viewport. The cockpit's detail is hidden from outside.

Test flags: `--xf41` (get in), `--xf41 --fly` (in the air near the base), `--xf41 --power`
(powered up in the hangar), `--xf41apron` (out on the apron, for pictures), `--xf41test` (take
off, climb, top speed, roll rate, the assist, the gun and a rocket at a target; printed),
`--hrsurvey`.

## The craft at Area FemtioEtt

Somewhere in the fells of the far north, as far from any road as the land allows and on no map,
is **Area FemtioEtt**: a fenced compound on a levelled patch of fell with warning signs in Swedish
and Finnish (FÖRBJUDET OMRÅDE · KIELLETTY ALUE), a locked gate and guard hut, a radar dome on a
lattice tower, two dishes, a mast with a red light, floodlights, a barracks, and a half-buried
concrete arch hangar marked 51, its doors open. Inside, on a striped containment pad among crates
and a scaffold, sits a flying saucer: a liquid-metal hull that shifts through oil-slick colours,
a glowing dome and a rim of turning lights. It isn't on the minimap either; you have to find it.

| Key | Alien craft |
| --- | --- |
| I | Wake it / let it sleep (it won't sleep in the air) |
| W/S · A/D · Q/E | Forward/back · turn · slide sideways (inertial dampers: it stops dead when you let go) |
| Space/Shift | Rise / sink (it keeps a cushion over the ground and the sea) |
| G | Settle onto the ground / rise again |
| X | Warp (in the air only): about 420 m/s, and your sight tunnels |
| L | The beam underneath |
| V | Inside or chase view |

Inside it is nothing like a cockpit: a lumpy egg of pearly, breathing flesh with glowing veins,
ribs and a soap-film membrane over a wide window. You sit in a cupped hand. Four orbs float on
tendrils that sway up from the floor (teal power, amber settle, violet warp, white beam — click
them, or use the keys); a crystal hangs ahead with three rings that tilt with the craft, and two
rows of alien numerals give the height and speed (a legend on the left wall teaches you to read
them, if you care to). An eye on a stalk follows where you look, and a heart throbs behind you,
faster as you go. It hums like a theremin.

**Abductions.** Out in the countryside live animals now graze and wander: flocks of sheep on
Gotland, black-and-white cows on the Skåne farmland, reindeer on the Lapland fells. Bring the
saucer in low (under about 60 m) and they scatter from under it; turn on the beam (L) and any caught
in its light float up, turning slowly, into the hold. Let go of the beam and they drift back down
and run. The hold takes eight: eight pods along the right wall of the chamber glow pink as they
fill. A round pool in the floor in front of the seat shows the ground straight below the hull, with the
beam's circle drawn on it, so you can find them from inside. Fly home to Area FemtioEtt and settle (G) on the pad, and they're taken away; your tally is
in the backpack. Taken animals turn up back in their herd a while later. In warp the whole view swims, splits into colours and
streaks out from the middle. Buildings don't stop it so much as get shrugged off: its field pushes
it back.

## Skåneringen and the rally car

Out on the flat farmland of eastern Skåne, down a gravel road (Ringvägen) east off the E4, is
**Skåneringen**, a motor racing circuit: a 1.9 km lap of dark asphalt with red-and-white kerbs on
the corners, gravel traps on their outsides, tyre walls and armco all round, marshal posts with
flags. Along the main straight are the pit lane behind its wall, ten garages in team colours under
the control tower, the paddock behind, a grandstand opposite with blue and yellow seats and a
timing pylon, and a start-light gantry over the grid that runs a start every half minute. An arched
bridge spans the back straight. In the infield is a rallycross loop of loose gravel with a jump.

In the paddock, by its team's service tent, waits the **Ulv R4** rally car: an original compact
three-door in white with a blue skirt and a yellow stripe, number 7, arch flares over white gravel
wheels, a bonnet pod of four spot lamps, a roof scoop, a tall wing and red mud flaps. Its tyres grip
loose ground far better than street cars', though it still slides, and on gravel it hangs its tail
out under power. Space is the hydraulic handbrake: hold it to throw the car round a hairpin.
Inside: a roll cage, deep blue buckets and harnesses, bare painted metal, a suede wheel with a
yellow top marker, a slim display with speed, gear, an rpm bar, shift lights and the lap timer, a
tall gear lever that kicks with every upshift, the handbrake lever that yanks back when you pull
it, a switch panel, the co-driver's tripmaster and pace notes, and a fire extinguisher.

Any car times its laps: cross the line to start the clock, and each lap after shows its time and
your best.

## Out in the air: parachutes, the ejection seat, and crashes

**F leaves your seat.** In flight, out of the helicopter, the Cessna, Linnéa, the
VX-1, the Area FemtioEtt craft or the rocket, and you've a parachute on (skydiver.gd); so you do if
you walk off something high. Out of the rocket up in space, the escape capsule brings you home and
drops you 2.6 km over Midtown. On a bus, train or boat you stand up aboard. Jumping off a moving snowmobile
can send you tumbling. The craft at Area FemtioEtt comes down far faster now with Shift: the higher
you are the faster it sinks (from 8 km to the ground in about 20 s), easing off near the ground.

- **Freefall**: belly to earth at about 190 km/h, the wind roaring and the speed streaking past.
  W dives head-down (up to 290 km/h), S arches back and slows you, A/D turn, the mouse looks round,
  V is the view from your helmet. A big altimeter counts down; the audible altimeter beeps from 1000 m,
  faster from 600, frantically from 300 ("PULL!"). Still in freefall at 230 m and going fast, the
  AAD fires your reserve for you.
- **Space pulls**: the pilot chute, the canopy snivelling open, and the opening shock.
- **Under the canopy** (a nine-cell ram-air wing): A/D are the toggles (hold one for a diving
  spiral), W the front risers (faster, steeper), S the brakes. The canopy's airspeed lags behind
  the brakes, so pulling them from full speed just above the ground is the flare: it turns your
  speed into lift and you stand it up. Land fast and you roll; land at freefall speed and you'll
  want to pull earlier next time. Water's a splashdown. The canopy stays where it fell for a while.
- **The VX-1's ejection seat**: F in the air. The canopy glass blows off and tumbles away, the seat's
  rocket fires you up out of the jet with a smoke trail, the seat falls away after a second, and
  below 1500 m the chute opens by itself. The jet, flamed out, goes on without you.
- **Out of a moving car**: F at speed and you jump; a tumble down the road, and the car rolls on
  without you until it stops.
- **Kaboom** (kaboom.gd): an aircraft into the ground (or anything) fast enough, or one left to
  come down on its own after you jumped, explodes: a flash, a fireball boiling up into black smoke,
  a shock ring across the ground, burning debris thrown out trailing smoke, the wreck burning on
  under a smoke column and a scorched patch left behind. The boom reaches you at the speed of sound
  and shakes the camera if you're close. Flying it in yourself, the camera stands off and circles
  the wreck for a few seconds before it's towed back. Gentle crashes are still just towed back.

## Norway's frame rate

Norway's forested hillsides were the slowest place in the game to draw: mostly the sun's shadows
(the trees' shadow stand-ins went into every shadow cascade in 250 m chunks), and very dense woods.
The stand-ins now come in 80 m cells (each cascade draws only what it covers), the forest is about
a third thinner, and while you're in Norway the shadows reach a little less far, in two cascades,
on a smaller, more cheaply filtered shadow map, and the two costliest full-screen effects there
(ambient occlusion: the mountains are too far off for it to show; and the glow: Norway has few
lights) are switched off while you're in it. All told, the frame time there is about half what it
was, in testing on a software renderer. It was never the vertices (Norway draws about 0.5 M
triangles in view, Midtown nearly 2 M); it's the pixels: shadows, full-screen effects and layers of
see-through foliage cards. If it's still slow, Settings → Render scale is the biggest single help.
`--perfab` times the frame here with each kind of thing hidden in turn.

## The wingsuit

**E in freefall** spreads the wingsuit's wings (between your arms and body, and between your legs),
and you fly instead of falling (skydiver.gd). It glides about 2.6 to 1 at 160 km/h, sinking around
60 km/h. W pitches down for speed (230 km/h and more), S pitches up and trades the speed for height,
a swoop; hold S too long and it stalls and you drop. A/D bank and turn. Near the ground or a
mountainside a PROXIMITY readout counts down the gap; under 500 m it tells you to pull. E folds the
wings back into freefall, Space pulls straight from flight. Jump out of anything high up (F in
flight), or walk off a Norwegian mountain, and press E.

## Two more guns

Jakt & Fiske in Ekeby now sells (with the hunting licence) a **semi-automatic .308 rifle** with a
red-dot sight and a 20-round magazine (key 6, 14 900 kr), and a **9 mm pistol** with 17 rounds
(key 7, 8 900 kr), each with a box of rounds. Right mouse puts the sights up: you look through the
red dot's two rings (1.6×) or along the pistol's three-dot sights (1.25×). Left mouse fires one shot
per click, as fast as you can click, with a muzzle flash; R reloads. Their bullets are flown for real
like the hunting rifle's (gear.gd, ballistics.gd), the pistol's fat, slow 9 mm losing its speed far
faster. `--gearwing [shots] [wing]` fires both and flies the wingsuit.

## The backpack and the action bar

**I** opens the backpack (inventory_ui.gd): everything you carry, one icon to a slot in a 9 × 4
grid, with its count, the way a block game does it. The icons are 16 × 16 pixel art painted in code
(item_icons.gd). Drag things about to arrange them; point at one to read about it; right-click
something you can hold to hold it or put it away. Under the grid is the **action bar**, keys 1 to
9 and 0: drag anything you can hold onto a slot (dropping it on one that's taken swaps them), drag
it back into the grid or right-click it to take it off. Something new you can hold goes on the bar
by itself the first time you get it. In the game the bar shows along the bottom of the screen for a
few seconds when you change what's in your hand, then fades away. The second tab, **Loggbok**, has
your wallet, skills, trophies, catch and radio log. (With the hunting rifle out, 0 still zeroes the
turrets.) `--invtest` fills the backpack and shows it.

## Things lying about

Here and there something hovers a hand's breadth off the floor, turning slowly in a soft glowing
ring, the old Vice City way (pickups.gd): walk into it and it's yours, with a chime. A **baseball
bat** in The Ninth Circle, an **ice hockey stick** in the Åbo flat, a **crowbar** outside
Svartholet, a box of 9 mm under the bed in the Midtown attic flat, .308 rounds in the Fyrisstad
villa, and in the middle of the cave's circle, in a red glow, **the Demon Heart** (see below). They come back
a few minutes after you take them (a weapon you already have is left where it is). **8** takes out
what you have to swing; left mouse swings it: it thuds off walls and will put down a hare.

## Surfaces

The city shader draws more surfaces now (City.finish): Midtown's pavements are concrete flags
with joints, cracks and old chewing gum; floors have boards, bathrooms and kitchens tiles, the bar
and the flats brick and plaster, doors, counters, furniture and the sauna wood grain, and the cave
and the rocks round its mouth are real-looking rock. It's all worked out in the shader from where
the pixel is (a few sums, no extra textures to load), so it costs next to nothing.

## Looks

Settings → **Look** picks the camera's finish (shaders/post.gdshader): **Classic** (as it was),
**Film** (a filmic curve, teal shadows and warm highlights, a little lens fringing toward the
corners, moving grain, a deeper vignette), **Ink** (edges inked in, colours flattened a little,
on textured paper: an illustrated look that makes the blockiness a style), **Nordic** (muted,
cool, the blacks lifted into grey-blue: the light of a Scandinavian crime drama) and **Painted**
(a Kuwahara filter that turns flat faces into brushwork; costs a little more). `--looks` takes the
same three views in each.

## Messages

The yellow pop-up messages are off by default now; Settings → "Show info messages" brings them
back. The small line at the bottom still says what the keys do where you are.

## The Demon Heart

In the middle of the pentagram in Svartholet, in a red glow, lies the Demon Heart (demon.gd). Take it
and hold it (it goes on your action bar): it beats in your hand. Left mouse and it takes you, for
a minute: horns, eyes like coals, black claws, your skin gone dark red, the screen's edges bleeding
red, and wings. **Space** beats the wings and throws you up off the ground; hold it and you keep
climbing. Let go and you glide, sinking slowly, flying wherever you look: **W** for speed, look
down to dive (it picks up a lot of speed), look up to trade the speed for height, **A/D** to slide.
Fly into the ground to land. **Left mouse** rakes with the claws (anything in front of you, out to
2.6 m). The camera stands back so you can see the wings. When the minute's up the wings wither: if
you're still high up, you fall (you've a parachute), and the Heart needs a minute to beat itself
back to life before it'll take you again. `--demontest [shots]` flies it down 8th Avenue.

## Going inside

**E (or F) at a door opens it and you go in** (interiors.gd). Some of Midtown's doors between the
shopfronts now open, onto two walk-up flats (a living room with its bookcase, telly and sofa, a
kitchen, a bedroom, a bathroom; a note on the fridge) and, behind the red doors with BAR in neon over
them, The Ninth Circle, a dive bar: a long bar and its stools, backlit bottles, booths, a pool table
under its lamp, a jukebox, a chalkboard, the radio on and a bartender who won't run you a tab.
In Fyrisstad some houses and blocks of flats open onto a Swedish villa (a kakelugn tiled stove,
rag rugs, a Dala horse on the sill, kanelbullar by the Moccamaster, the stairs up gated off) or a
flat; in Åbo every flat that opens has **its own sauna**: F at the stove throws water on the stones,
löyly, in a cloud of steam. Read things with F (notes, the chalkboard).

Nothing loads or unloads when you go in or come out, so it's instant both ways. The rooms are built
once at start, high over the map and out of sight; while you're inside, the camera draws only the
room you're in (cheap), and the collision answers from that room alone. The world outside carries on.
`--roomtest [kinds] [shots]` goes through every kind of door.

### Svartholet

On a hillside above the road northwest of Midtown, on the way into Norway, there's the mouth of an
old mine in a pile of rock: a timber frame, a rusted gate hanging open, an INGEN ADGANG sign, and a
red star painted on the rock. Inside, your head torch comes on. Past the old pit props the tunnel
winds on into the mountain, past red marks on the walls, bones, and a note from someone who turned
back. At the end is a round chamber: a pentagram glowing red in the floor ringed by thirteen black
candles, an altar with a goat's skull, a chalice and a knife, an inverted cross, and robed figures
standing round the circle. They don't move while you're looking at them. The ledger on the altar can
be read. It's the start of something.

## Third person and web-swinging

**V on foot** stands the camera back over your shoulder and you can see yourself (avatar.gd): a
figure in a hoodie, jeans and white trainers who walks, runs (arms pumping, knees up), crouches,
jumps, swims and hangs off a web line, all animated from how you're moving. The camera pulls in
in front of walls; the mouse wheel sets how far back it sits. Taking out the rifle, the rod or the
receiver, or zooming, puts you back behind your own eyes.

**Q on foot: web-swinging** (web.gd), in the spirit of the old PS2 Spider-Man. Hold Q and a line
shoots up and ahead to the highest building face it can reach (ahead, or up to the side walls of
the street); out in the open it hooks the sky, as it always did in those games. You swing on it as
a pendulum, reeled in to at most 30 m: W pumps the swing, A/D steer. Let go at the bottom of the arc
and you're flung on (Space lets go with a jump), Q again in the air for the next line. Chain them
and you're doing 150 km/h between the towers; walls bounce you off, roofs and streets catch you, no
falling damage for a web-slinger. The camera goes to third person while you swing.

`--webtest [shots]` swings down 9th Avenue and lands; `--alientest` holds Shift in the craft at
8 km, bails out of it, and goes over the side of a moving speedboat.

## Traffic on the Nordic roads

The roads out of town (Pohjola and Åbo, Norway, Småland and Skåne, Fyrisstad's streets) have traffic
now (nordic_traffic.gd): estates with roof rails, hatchbacks, SUVs, vans with a firm's stripe, the
odd camper, timber lorries with their logs, red regional buses. They keep right, follow the road's
rises and falls, hold their distance from the car ahead, and have their lights on in broad daylight
(as the law says up here). Stand (or park) in their lane and they stop for you. At the end of a road
they turn onto one that meets it there (or go round the turning head of a cul-de-sac); at a crossing
or junction the car nearest it goes and the others wait short of it, so no two drive through each
other. Turns are eased, so a car sweeps round a corner instead of snapping to its new heading. Only
the cars near you are posed each frame. `--nordictest N` checks their height against the ground and
takes a look at one; `--traffictest X Z [STEPS] --shot /tmp/x.png` runs the traffic round x z (1200
steps of 1/30 s unless told) and reports how often two cars' bodies overlapped, how many turned onto
another road, and the longest anyone waited at a junction.

`--skytest` jumps from 1500 m hands off (the AAD has to save it), bails out of the Cessna (which
crashes), ejects from the VX-1 (which crashes) and jumps out of a car at 90 km/h. `--skyshots A|B|C`
takes pictures of a jump, an ejection and an explosion.

## Backpack and fishing

**I** (on foot) opens the backpack: your wallet, your hunting and angling levels, what you carry
(with Hold / Put away and the number key for the rod, rifle, rangefinder and wind meter), your
trophies and the game you've taken, your catch by species with the heaviest of each, and how many
specimens you've delivered to Area FemtioEtt.
It's saved between sessions.

There's a **fishing rod** left on a fish crate on the pier at **Österby harbour** in Skåne (fast
travel to Österby hamn): press F to pick it up. **1** takes it out or puts it away. Aim at water
and click to cast; the float flies out on its line and lands. Watch it: a few nibbles twitch it
(strike then and the fish is spooked), then it's pulled under: click to strike. Hooked, hold the
left button to reel in. The rod bends and the line goes red as the tension builds, and when the
fish runs you have to ease off or the line snaps; too much slack for too long and it shakes the
hook. Landed, it's held up for you to look at and goes in the backpack.

What bites depends on the water: herring, perch, pike, cod, sea trout and flounder round the
Baltic coasts and the archipelago; cod, saithe, mackerel, haddock and the odd salmon in the fjords;
perch, roach, pike, zander, bream and eels in the southern lakes; Arctic char, whitefish, perch and
grayling through a hole in the ice on the frozen lakes up north; perch, roach and eels in Midtown's
harbour, along with boots and bicycles. Somewhere there's a giant pike.

## A life in the country: hunting, angling and the cabin by Åsnen

You start with a letter: great-aunt Signe has left you **11 000 kr** and a note telling you to go
and see Ture at **Jakt & Fiske** in Ekeby (Småland; fast travel to Ekeby), and to buy the little
red **cabin by Åsnen** if you ever can. It costs 60 000 kr. Everything you do out there earns
toward it, and the backpack (**I**) shows your wallet, your two skills and everything you've taken.

### Jakt & Fiske and the noticeboard

Walk up to the counter inside the shop and press **F**. **Köp** sells the *jaktkort* (hunting
licence, 350 kr), the 6.5×55 rifle (6 500 kr, licence first; it comes with a box of 20), more
cartridges (450 kr for 20), a laser rangefinder (2 400 kr), a pocket wind meter (700 kr) and a rod
(600 kr). **Sälj** buys your catch by the kilo (pike, zander, salmon and char fetch the most),
your game meat (venison 140 kr/kg, hare 60, boar 55, moose 45) and whatever you've hauled off the
bottom (an old silver coin is worth a lot). **Anslagstavla**, the noticeboard by the door (or F at
it), has three jobs pinned up at a time: a farmer whose oats the boar are wrecking, a chef who
wants five perch for Friday, the hunting team short of a moose, a bet that you can't ring the
500 m plate, pictures from the Moon, a fast lap of Skåneringen, sheep for Area FemtioEtt… Jobs
pay the moment they're done, wherever you are, and a new one goes up in its place.

### The rifle and real ballistics

The rifle is a bolt-action 6.5×55 Swedish with a 3–12× scope: a **mil reticle in the first focal
plane** (the hash marks stay true mils at every power) and 0.1 mil turret clicks, zeroed at
100 m. **2** takes it out. **Right mouse** shoulders it and looks through the scope (**wheel**:
power), **left** fires, **Shift** holds your breath (the reticle steadies for a few seconds,
then you have to breathe), **C** crouches (steadier still, and quieter). **↑ ↓** dial elevation,
**← →** windage, **0** back to zero, **R** reloads (five in the magazine; the bolt takes a moment
between shots).

Every bullet is flown, not ray-cast: a G1 drag model (BC 0.47, 790 m/s at the muzzle, air density
falling with height), gravity, and the wind at the point it's passing through, stepped every half
millisecond. It takes time to get there and the sound of the hit comes back later still. So at
any distance past about 200 m you need to know the range, and past 100 m in any breeze you need
to know the wind:

| Range | Drop | Dial | Drift, 5 m/s full crosswind | Time of flight | Energy |
| --- | --- | --- | --- | --- | --- |
| 100 m | 0 | 0 | 0.02 m (0.2 mil) | 0.13 s | 2 440 J |
| 200 m | 0.14 m | 0.7 mil | 0.10 m (0.5 mil) | 0.27 s | 2 090 J |
| 300 m | 0.49 m | 1.6 mil | 0.23 m (0.8 mil) | 0.43 s | 1 790 J |
| 400 m | 1.09 m | 2.7 mil | 0.43 m (1.1 mil) | 0.59 s | 1 520 J |
| 500 m | 1.99 m | 4.0 mil | 0.70 m (1.4 mil) | 0.77 s | 1 290 J |
| 600 m | 3.23 m | 5.4 mil | 1.04 m (1.7 mil) | 0.97 s | 1 100 J |

The **rangefinder** (**3**: right mouse to look, left to range) gives the distance and the angle;
the **wind meter** (**4**) gives the wind's speed and direction and how much of it is blowing
across your line. Wind wanders slowly and gusts, and it's calmer in the woods than out on the
open fields.

**Skjutbanan**, the range behind the shop, is the place to learn it: a covered firing line with a
bench and a wind flag, white steel plates at 100, 200, 300, 400 and 500 m that ring and swing when
you hit them (the toast tells you how far off the middle you were and the time of flight), and a
life-size moose silhouette at 150 m with its heart and lungs marked.

### Game

There are moose in the Småland forests and up north, roe deer along the field edges in Småland
and Skåne, wild boar in the woods and hares out in the open: about a hundred animals, grazing,
wandering and bedding down. They **hear** you (running carries 140 m, walking 50, creeping
crouched 18, an engine 300), **see** you if you move in the open (a moose's eyes are poor, its
ears and nose are not), and **smell** you from up to 160 m if the wind's carrying your scent to
them. A shot spooks everything within half a kilometre.

Where you hit matters. Head and neck drop an animal where it stands; heart and lungs and it runs
a few dozen metres and falls; anywhere else and it's wounded, runs, leaves a blood trail you can
follow and lies up somewhere further on (a second hit finishes it). Walk up to what you've shot
and press **F** to field-dress it: meat by the kilo into the backpack, and from a moose bull, a roe
buck or a boar with tusks, a **trophy** scored by its points or its tusks.

**Jakttorn**: wooden hunting towers stand at the edges of the woods in Småland and Skåne,
each looking out over a field. F at the foot of the ladder climbs up; four metres above the grass
your scent mostly goes over the animals' heads and they won't make you out unless they're close.
F at the top climbs down.

### Skills

Hunting and angling each go from level 1 to 10 on experience (shots taken cleanly, longer shots,
plates rung, fish landed, bigger fish). Each hunting level holds your breath 0.4 s longer, steadies
the sway by 5 % and gets 3 % more meat off a carcass; each angling level brings bites 5 % sooner,
eases the line's tension by 3 % and tilts the odds toward bigger fish.

### Stugan vid Åsnen

On the north shore of Åsnen, in the forest south-west of Ekeby, a red board cabin with white
corners, a black tin roof and a porch, and a stone path down the slope to its own jetty with a
rowing boat (the fishing's good off the end). There's a for-sale sign by the path: F to buy it
when you have 60 000 kr. Inside: a wood stove with a glow in it, a table, a rag rug, a gun cabinet,
a bed with a quilt (F to sleep till morning; it saves) and **the trophy wall**, which fills itself:
the best moose antlers and roe antlers on shields, the boar's head with its tusks, your heaviest
fish, and on the shelf whatever you've done that deserves remembering: a rock from the Moon, the
Skåneringen lap cup, the 500 m plate, a blurry photograph of a flying saucer.

## Rävjakt: the signal

Thirty seconds into the game a letter comes from **Masten radioklubb** (SK7XM), who meet at the foot
of Ljungbymasten, the TV mast in Småland: they've been hearing something on 403.500 MHz they can't
pin down, and they've left you a receiver. **5** takes it out.

It's real radio direction finding. **Right mouse** raises the aerial in front of you; turn slowly
and listen: the tone is loudest, and the S-meter's needle highest, when the aerial points down the
path the signal is arriving by. **Left mouse** takes a bearing, a line on your map and minimap from
where you're standing. Take another from somewhere else and the lines cross at the transmitter.
**← →** change channel, **↑ ↓** (or the wheel) the attenuator: close to a transmitter the signal
swamps the receiver from every direction, the meter pins and the tone saturates, until you knock
it down 20 or 30 dB. **X** clears your bearings. The compass tape along the top shows your
heading and the bearings you've already taken. When you're standing on the thing, F.

The physics (radio_prop.gd) is a link budget per path, in dBm:

- **Free space**: 20·log10(4πd/λ), with the distance scaled ×12 because the map is a miniature of
  Scandinavia.
- **Diffraction** over the real terrain between you: the worst obstruction is treated as a knife
  edge, its Fresnel parameter v = h·√(2(d1+d2)/(λ·d1·d2)), the loss from the ITU's formula. So a
  ridge between you costs much more on 70 cm than on 2 m, and almost nothing on 80 m.
- **Forest** soaks up VHF and UHF where the path runs through the canopy; Midtown's walls take a
  bite each.
- **Reflections**: the receiver keeps sweeping outward from you for faces that can reflect (steep
  slopes, cliffs, Midtown's towers) and every one the transmitter can light becomes a second path,
  arriving from the face's direction. Behind a mountain, or down among tall buildings, the loudest
  bearing may point at a rock face. Take bearings from high, open ground.
- **80 m** (3.5 MHz): the receiver switches to its ferrite loop, a cardioid with a broad peak and a
  sharp null behind. The ground wave dies away over land within a couple of kilometres; at night
  the ionosphere bounces the signal back down from the sky, so you hear it everywhere, fading in
  and out, from a direction that wanders round the true one.
- **Aerials**: a three-element Yagi on 2 m and 70 cm (about 75° wide, 15 dB down at the back), the
  loop on 80 m, a narrow helix on 13 cm.

What you'll hunt:

| Channel | What | |
| --- | --- | --- |
| 144.500 MHz | Three practice foxes, MOE, MOI and MOS, in the woods round the mast | each keys its name in Morse for twenty seconds of every minute, as real rävjakt is run |
| 403.500 MHz | The warbler, in the radiosonde band | a data burst every four seconds |
| 3.585 MHz | Five-figure groups on the 80-metre band | a music-box tune, then numbers as pips |
| 432.100 MHz | Something that only transmits when a certain lighthouse is lit | |
| 2287.500 MHz | The old Apollo band | |

Each find opens the next channel, comes with a letter or a logbook page, and pays the club's
finder's fee. The backpack's **Radio log** keeps track of where you've got to and what to look for
next. The practice foxes stay out at the mast afterwards, for practice.

## Kiruna rymdbas and Nordstjärnan

Out on the north-western fells, after Esrange (the real range east of Kiruna), is **Kiruna
rymdbas**: a raised concrete launch pad with its flame trench and yellow-and-black edges, a 34 m
lattice service tower with three swing arms and a red-and-white crown, lightning masts and
floodlights, the tall white assembly hall, the blockhouse with its slit windows, a row of radomes,
two tracking dishes, the fuel farm and the Swedish flag. On the pad stands **Nordstjärnan**, a
single-stage rocket that takes off and lands upright: 24 m of white with black bands, a dark nose,
four fins and four landing legs.

| Key | Nordstjärnan |
| --- | --- |
| I | Light / stop the engine (opening the throttle lights it too) |
| Space / Shift | Throttle up / down (it stays where you leave it); X full, Z cut |
| J | Flight assist on/off (on: it goes where it points) |
| W/S · A/D · Q/E | Pitch · yaw · roll (a stability system holds it steady when you let go) |
| G | Landing legs (out to land) |
| V | Cabin or chase view |

Inside you face the nose through a big round window (on the pad, straight up at the sky). The
panel has a display of height, climb, speed, throttle and gravity, a navball, and a screen from
a camera under the engine looking straight down past the legs, to land by. Put it down under 6 m/s, near upright,
legs out, or it's a write-off and a new one stands on the pad.

## The planet

The world is a planet, about 395 km round, and you can fly all the way round it with no break.
The whole map lies in a flat circle on top; from its edge the ocean curves away with a 60 km
radius, round and under to the far side. Fly out past the coast and keep going: the map sinks
behind you and the horizon bends; climb in the rocket or the alien craft and it becomes a blue
ball with a thin glowing rim of air, the map a patch of land on it. The sun is fixed to the
planet, so flying round the world takes you through dusk into night, or out of it (when it's night
at home, the far side is in daylight).

Out at sea the minimap becomes a radar with home and the islands on it (those beyond its 30 km
reach sit on its rim, pointing the way, with how far), and the map (Tab) shows the whole planet
as a disc round home. The signs show the island you're at, or the open ocean and how far from
home you are. Fast travel brings you straight home.

**The islands**:

- **Vrakskär**, 14 km out to the north-east: granite humps, a beacon, and the M/S Aldebaran broken
  on the rocks.
- **Vulkanön**, 35 km out to the north-west: half a kilometre of smoking cone, lava in the crater
  and down one flank, jungle at its foot, black sand.
- **Palmön**, 58 km out to the south-east, right under home's midday sun: white sand, turquoise
  shallows, palms, a beach bar, a hammock, a jetty.
- **Antipoden**, on the exact opposite side of the world: an ice sheet with icebergs, and a
  research station nobody answers at.
- **Australia**, 120 km out past Palmön: a whole continent (below).

Land on them (the alien craft is easiest: G to settle), get out and walk about.

The rocket and the alien craft are the ways up: the alien craft's warp goes faster the higher
it is (up to seven times as fast), the rocket tops out at 2.5 km/s. The rocket now has a **flight
assist** (on by default, J toggles it): while the engine burns, sideways drift is bled away so it
goes where it points; off, it's pure Newton. Opening the throttle (Space or X) lights the
rocket's engine and the VX-1's, too.

How it works (planet.gd): the map is never touched. Past the map's edge everything is simulated
and drawn in a flat frame (the "chart") tangent to the planet under you, with the sea at the usual
height and "up" straight up, so every vehicle's flight model runs exactly as at home; every 100 m
the chart moves on to where you are, carrying you, your vehicle, the map (as one rigid piece),
the islands and the sun with it, so coordinates near the camera stay small and nothing jitters
however far round the world you go. The ocean is a fine disc of rings round the camera whose
vertices the shader lays onto the true curved surface (ocean.gdshader). While you're away the map's
own systems (traffic, people, trains, animals, grass) sleep.

## Australia

Out past Palmön, its north coast facing home across the tropics, lies a continent: Australia, more
or less. Heights are real, distances are squeezed (a degree is 1.2 km, so Perth to Sydney is about
50 km), and it's thinly settled, as the real one is away from the coasts.

- **The Red Centre**: red sand and spinifex, flat to the horizon. **Uluru** stands straight out of
  it, sheer-walled and streaked where the rain runs down; **Kata Tjuta**'s domes huddle to the
  west; **Yulara** resort and its airstrip to the north.
- **Alice Springs** among the long ridges of the **MacDonnell Ranges**: Todd Mall's low buildings
  with verandas, the dry sand bed of the Todd River lined with ghost gums, Anzac Hill, the old
  Telegraph Station up the river, the Ghan in at its station, an airstrip south of town.
- **Sydney** on its harbour: towers, Sydney Tower, the **Harbour Bridge** (a steel arch, granite
  pylons, the deck hung from it), the **Opera House**'s white shells on the point, the Royal
  Botanic Garden, Hyde Park, the Cricket Ground, **Bondi Beach**, Taronga Zoo, and suburbs of red
  roofs spreading inland to the Blue Mountains.
- **Perth** between the Swan River and the sea (Kings Park, the Bell Tower, Elizabeth Quay, the
  stadium, Cottesloe Beach); **Darwin** (Parliament House, Mindil Beach and its market, Stokes
  Hill Wharf) and **Cairns** (the Esplanade Lagoon, the marina) in the tropics, their houses up on
  stilts under iron roofs and palms; **Coober Pedy** among its mullock heaps;
  roadhouses at **Katherine**, **Tennant Creek**, **Erldunda** and **Port Augusta** (fuel, a road
  train parked out the back, a windmill).
- **Kati Thanda–Lake Eyre**'s white salt, the **Simpson Desert**'s red dunes, the **Flinders
  Ranges**, the **Kimberley** plateau, the **Great Dividing Range** down the green east coast,
  **Tasmania**, and the **Great Barrier Reef**'s turquoise shallows offshore.
- The **Stuart**, **Bruce**, **Hume**, **Eyre**, **Barkly** and **Lasseter** highways join it up.
  **Road trains** (a prime mover and three trailers) run them, keeping left, and **kangaroos**
  graze in mobs and bound off when you come close.

Get there by air (the VX-1 does it in four minutes, the alien craft's warp faster), or by fast
travel: the pause menu has Alice Springs, Uluru and Sydney, and puts the alien craft down beside
you so you can get about once you're there. **Fast travel in a car and the car comes too**: any
of them, the sedans, a taxi, the Vind or the Ulv R4 rally car. Out there the ground decides the
grip: asphalt on the highways and airstrips, loose red dirt (where the rally car's tyres come
into their own), soft sand on the Simpson's dunes and the beaches, the salt pan's crust, grass
in the green east. You can drive to the water's edge, not into it. Fast travel home in it and
it comes back with you; get out and leave it, and it waits where you parked it. The signs give the town or region and the state;
near the continent the radar shows the nearest towns; the planet map draws its coast.

**Sights**, the iconic landscapes, named on the signs and marked on the radar as you come near:

- **The Twelve Apostles** off new limestone cliffs on the Victorian coast (eight still stand, as
  in life), London Arch, and a clifftop lookout.
- **The Three Sisters** on the Blue Mountains' escarpment, with Echo Point's lookout across the
  Jamison Valley. The escarpment itself: a plateau broken off in a long sandstone cliff.
- **Wilpena Pound** in the Flinders Ranges: a ring of jagged peaks round a raised, sunken floor.
- **Kings Canyon**: a red sandstone plateau cut by a sheer gorge, the Garden of Eden's pool in it.
- **The Bungle Bungles** (Purnululu): a crowd of beehive domes banded orange and grey-black.
- **Mitchell Falls** in the Kimberley: the creek stepping down four red terraces into pools.
- **Kakadu**: Yellow Water Billabong, lilies and paperbarks, crocodiles on the banks.
- **Karlu Karlu** (the Devils Marbles) beside the Stuart Highway: round granite boulders, some
  balanced on others.
- **K'gari** (Fraser Island), the sand island, reached across a sandbar at its south tip: 75 Mile
  Beach to drive, the wreck of the SS Maheno, Lake McKenzie's blue water on white sand, dingoes.
- **The Whitsundays**: green island hills, **Whitehaven Beach**'s white silica sand and the
  swirls of Hill Inlet.
- **Kangaroo Island** with the **Remarkable Rocks**, orange with lichen, on its southern cliffs.
- **Wineglass Bay** curving into Tasmania's east coast under the pink granite **Hazards** of the
  Freycinet Peninsula; the **Bay of Fires**' orange-lichen boulders up the coast.
- **Ball's Pyramid**, a 550 m spike of rock out in the Tasman, east of Sydney.
- **The Daintree**, rainforest dense right down to the sea north of Cairns; **Kati Thanda–Lake
  Eyre** is pink now, as its salt-loving algae make it; Shark Bay's white **Shell Beach**.

**Wildlife**: mobs of kangaroos, flocks of **emus** that sprint off when you come near, wild
**camels** in the desert and a **camel train** plodding up and down **Cable Beach** at Broome,
**crocodiles** on the banks of the billabong and the Top End's rivers (they slide away if you get
close), **dingoes** on K'gari, **dolphins** circling and leaping in Shark Bay, **humpback whales**
off Sydney, the Gold Coast and in Hervey Bay that breach every so often, and **koalas** up in the
gums on the hills behind the east coast.

**Life and a bit of character**:

- **On the roads**: cars, utes with roo bars, 4WDs towing caravans and campervans on the
  highways, keeping left; cars, taxis and buses going round the cities' streets.
- **On the water**: Sydney's green-and-gold ferries up and down the harbour and sailing boats
  tacking about; a ferry across the Swan in Perth; the reef cat out of Cairns to the reef and back;
  fishing boats off Darwin; yachts among the Whitsundays; surfers paddling out and riding in at
  Bondi and the Gold Coast.
- **At sea, round the planet** (shipping.gd): container ships, tankers and a bulk carrier on the
  trading routes between the home waters and Darwin, Sydney (through Torres Strait and down
  inside the Reef) and Perth (round North West Cape), coastal shipping round Australia, a cruise
  ship touring the islands, trawlers and yachts nearer the coasts. You'll see them on the horizon
  from the map, and pass them flying out.
- **The bush** (continent.gd): ghost gums where it's wet, and river red gums lining the dry creek
  beds that snake across the desert; mulga in groves across the arid middle; desert oaks round
  the Red Centre; fat boabs in the Kimberley; pandanus palms up north. Close in: spinifex
  hummocks in the red sand, silvery saltbush in the south and right across the treeless Nullarbor,
  tall golden tussock grass and termite mounds (some the thin north-south slabs of the magnetic
  ones) in the tropical savanna, ferns under the wet forests. Further out the ground is freckled
  with scrub by its shader, so even where the plants themselves have faded out it doesn't look
  bare.
- **In the sky**: galahs wheeling over the towns, wedge-tailed eagles soaring over the outback,
  the Royal Flying Doctor between Alice Springs and Barkly Downs Station, a scenic flight
  circling Uluru, a seaplane over the Whitsundays.
- **By the road**: yellow diamonds for kangaroos, emus, cattle, wombats and camels; road-train
  and fatigue warnings ("SURVIVE THE DRIVE"); "NO FUEL FOR 400 km (well, 4)"; green signs with
  the distances to the next towns; "WELCOME TO..." at each town. And Australia's Big Things: the
  **Big Banana** at Coffs Harbour, the **Big Prawn** at Ballina, the **Big Merino** at Goulburn.
- **Barkly Downs Station**: a cattle station out on the Barkly Tableland, its homestead, sheds,
  yards, windmill and tank, red-dirt airstrip and its cattle.

**The cities sprawl**: each grows a grid of streets out from its middle (every fourth an arterial
with a centre line) until it meets the water or its ragged edge, with houses along the streets
(red tile and iron roofs, brick and weatherboard, a pool or a gum tree out the back), towers in
the middle, parks, and its landmarks, named on the signs as you pass. There are streets to drive
round in all of them, and the buildings are solid: cars, you and aircraft all bump into them.

**A road train to drive**: a red prime mover with a roo bar and twin stacks, and three trailers
that follow it round the corners, 53 m of it. One waits on the Stuart Highway just south of Alice
Springs (fast travel to Alice Springs puts you beside it), another north of Port Augusta. It's
slow to get going, tops out near 105 km/h and wants room to turn; the camera sits well back.

How it works (continent.gd, aus_cities.gd): the land is cut into 2 km chunks, each built on a worker thread at
three levels of detail (250, 62.5 and 20 m between points) as you come near, with skirts to hide
the seams; every point is laid onto the planet's true curved surface, so the continent bends away
over the horizon. Trees and scrub are scattered per chunk, by kind, in tiles that are culled by
distance on their own (trees in 1 km tiles, the low plants in 500 m ones, each kind at its own
range, all scaled by the view-distance setting); the freckles in the ground are a shader on the
vertex colour (its alpha says how scrubby), so they cost nothing per plant. Against the old bare
desert it's about 20% more triangles and no more draw calls. Height, colour and names come from the same functions (the coast is a signed distance
from an outline polygon, with noise, harbours cut in, and towns and airstrips levelled), which the
ground under your feet also uses.

The highways are a smooth curve through their towns (a spline through the old waypoints, sampled
every 25 m and kept off the beaches) with long straights and gentle bends, graded like real roads:
their height is the land along them averaged out over a few hundred metres, kept within 28 m of it
and smoothed again, so they take the country in long easy grades (10% at the very steepest) and cut
through the dunes instead of riding over each one. The ground is levelled across the road's bed
and eases out into cuttings and embankments either side, so the road and the land under it are
the same surface and nothing pokes through. Where a highway crosses the Great Dividing Range,
the MacDonnells or the Flinders, the range dips into a pass. Roadhouses stand off to the side of
their junctions, and no house, shed, mullock heap or resort building is built on a highway.
`--roadstats` prints each highway's steepest grade, deepest cutting and highest bank, and where.

The Moon and the old space globe are parked for now (moon_land.gd and space.gd are still in the
tree); the rävjakt story stops at Fyrskär until the Moon comes back.

## The railway

**Midtown Central** stands just outside the city's west edge (walk across the paved forecourt
from the promenade, or fast travel to it). An SJ-style train waits at the platform: an orange
Rc locomotive, two InterCity coaches and a driving trailer, so you can drive it from either end.

- **North** to **Kuusijärvi** in Finland, through the thaw and into the snow.
- **South**, the points at **Vestdal** junction send you either west up Vestdalen beside the
  E16 to **Fjordbu** in Norway, or across the E16 and south through Småland and Skåne to
  **Österby** on the south coast. The line crosses the E16, Riksväg 23 and Väg 9 on level
  crossings with flashing lamps and barriers that come down as the train approaches.
- Overhead wires and masts the whole way, buffer stops at the ends, platforms with canopies,
  benches and a station house at each station.

### Caravan holidays in Denmark

Look for **Caravan** on the map near Kongens Nytorv in Copenhagen or in Ribe.
Both start attached to cars. Use **V** for the wider towing view. The angle readout
helps when reversing. Pull forward to straighten the trailer if the bend gets too tight.

- Park with space beside the door. Walk up to it, press **F** to open and **F** to step inside.
- Walk around with WASD. Face the galley to toggle the reading light, the table to sit,
  or the bed to sleep until morning. Use **F** for each action and to stand up.
- Face the door and press **F** to step out. The door closes when you take the wheel.
- Stand beside the coupling and press **F** to unhitch. Reverse a car or Super Jeep
  straight up to the coupling, get out and press **F** beside it to hook up again.
  Unhitch before using fast travel with the car.

**Strandcamp** is southwest of Løkken in northern Jutland, off Markvej 3.
Look for the green map marker and the wooden sign. Pull into either row of
marker posts, leave space beside your door and unhitch. Press **F** beside the
stone fire ring to light or extinguish it, or beside a folding chair to sit down.
Press **F** again to stand.

### Walking aboard

On the Reykjavík bus and the SJ and DSB trains, press **F** beside a door while stopped.
Walk in when it opens or press **F** again. Use WASD and the mouse to move around.
Look towards a seat and press **F** to sit. Press **F** again to stand in the aisle.
To leave, face a side door while stopped, open it and walk out or press **F** again.

- **Bus** — Use the front or middle doors on the kerb side. Take the driver's seat at the
  front. Stop before standing up. The parking brake engages when you leave the seat.
- **Train** — Set the power, press **F** to stand up and walk towards the end of the car.
  Face the gangway and press **F** to change cars. The lever stays where you left it.
  You are still responsible for stopping at stations. **Space** applies the emergency
  brake even from a passenger seat. Return to the driving cab to resume control.
- **Boats** — Press **F** to board the speedboat, trilla or whale boat. Look forward in
  the speedboat or walk into the wheelhouse on the larger boats. Press **F** to steer,
  then **F** again to release the helm. Let the boat coast, equip the rod from the
  backpack (**I**) and click to cast over the side. Face out at the rail beside a jetty
  and press **F** to step ashore. On M/S Tärnan, press **F** at an aft bench to ride seated.

| Key | Train |
| --- | --- |
| F | Open a door, board, sit, stand, cross a gangway or step onto the platform |
| I | Raise the pantograph; the main breaker closes once it is on the wire |
| W / S | Move the power–brake lever up / down (it stays where you leave it) |
| Space | Emergency brake (W when stopped releases it) |
| J | Set the points at Vestdal: Skåne or Norway (not while the train stands on them) |
| R | Change ends (when stopped) |
| L / B | Lights / horn |
| V | Cab or chase view |

The cab desk has a speedometer, a screen with the points setting, the next station and the
distance to it, lamps for the pantograph, breaker and points, and clickable buttons for all of it.
Top speed is 160 km/h; it takes a while to stop, so start braking well before the platform.

## South: Småland, Skåne and Gotland

The E4 leaves the south end of 7th Ave straight into Småland.

- **Småland**: rolling country south of the city, then deep mixed forest with lakes (Åsnen,
  Bolmen, Möckeln, Rusken). **Ekeby** has red cottages with gardens, a white church, the
  *Lanthandel* shop, **Glasbruket** (a glassworks with a glowing furnace), and a fuel station
  (G refuels). Cottages by the lakes have jetties and rowboats; there are stone walls round old
  pastures and moose warning signs on the E4.
- **Skåne**: flat farmland in a patchwork of yellow rapeseed, wheat, barley and ploughed
  fields, willow rows along the roads, white half-timbered farms with thatched roofs
  (skånelängor), windmills, a row of wind turbines with red lights at night, a red-brick castle,
  and **Österby** on the south coast with half-timbered houses, a stepped-gable church, a
  harbour and beach huts on the sand. Väg 9 runs west to **Västerhamn**, where the Öresund
  bridge leaves for Denmark.
- **Gotland**, out to the south-east (by boat or plane): **Visby** on its west cliff inside the
  ring wall, with the cathedral and its black towers and a church ruin; sheep behind stone
  walls, wooden windmills, juniper heath, a grass airstrip (the Cessna can land there) and
  limestone sea stacks (raukar) round **Fårö**.

## Denmark

Across the Öresund from Skåne (Väg 9 runs onto the bridge at Västerhamn), the whole of Denmark
in miniature, about as big again as everything that was there before:

- **Öresundsbron**: a cable-stayed bridge on two tall pylons, harp cables fanned down to the deck,
  down onto Peberholm and a low bridge to Amager, straight into Copenhagen.
- **København**: the old town's crooked streets and the boulevards, five- and six-storey blocks
  round green courtyards (mansard roofs with dormers, chimneys, the odd copper corner spire),
  shops along the ground floors with Danish signs, slab pavements and cycle tracks, lamps hung on
  wires over the middle of the street. **Nyhavn**: narrow gabled houses in every colour along
  both quays, old wooden sailing ships moored between them, café tables in the sun. Strøget,
  Kongens Nytorv, Rådhuspladsen with the City Hall's tower, **Tivoli** (the gate, the pagoda,
  the old wooden roller coaster, a carousel and the star flyer turning, lights strung over the
  paths), **Christiansborg** on its island with Børsen's dragon-tail spire, the Marble Church's
  copper dome, **Amalienborg** with its guards, the Round Tower, Rosenborg in the King's Garden,
  **Kastellet**'s star-shaped moat, the Lakes, Christianshavn's canal and **Vor Frelsers Kirke**'s
  gold spiral stair, the **Opera** with its great flat roof, **CopenHill** (a power plant with a
  ski slope on its roof and steam rings from its chimney), the Silo at Nordhavn, the harbour bath
  at Islands Brygge, Amager Strand, Trekroner fort and the Middelgrunden turbines out at sea.
  Granite quays line every canal. It's busy: people on every pavement, bikes everywhere, traffic,
  canal tour boats and the yellow harbour bus going up and down.
- **Sjælland**: Roskilde (the cathedral's twin spires, Viking ships moored at the museum),
  Helsingør and **Kronborg** on its point, Køge, Korsør, Stevns Klint with Højerup's church on the
  cliff edge, the north coast's summer houses, beech woods and lakes.
- **Storebæltsbroen**: a suspension bridge over the Great Belt to Sprogø (and its lighthouse), a
  low bridge on to Fyn. **Fyn**: Odense (the cathedral, H.C. Andersen's yellow house), Nyborg,
  Middelfart, **Egeskov** standing in its lake, Svendborg and the bridges on to Tåsinge and
  Langeland, and the **South Funen islands** with Ærøskøbing, red boathouses and boats among the
  holms. **Lillebæltsbroen**: the old steel truss bridge over to Jylland.
- **Jylland**: Aarhus, Aalborg (over the Limfjord), Vejle, Kolding, Esbjerg and **Ribe**,
  Silkeborg's lakes, the heath and the pine plantations, wind turbines in rows; the **west
  coast**'s long beaches and dunes with WWII bunkers half in the sand, summer houses tucked in
  behind, lighthouses (Rubjerg Knude on its sand cliff), Ringkøbing Fjord behind its barrier and
  Hvide Sande; the Horns Rev turbines out at sea; **Skagen**'s yellow houses with white-edged red
  roofs, the Grey Lighthouse, the church tower half buried in sand, Råbjerg Mile and **Grenen**,
  where the two seas meet; **Rømø** over its causeway; Klodshuset, a house of stacked toy bricks,
  in Billund; the E45 south to the border (Germany: later).
- **Lolland-Falster** over the Farø bridges (Rødby, where the Fehmarn link will go), **Møn** with
  Stege and the white chalk of **Møns Klint**, and **Bornholm** far out east: Rønne, Gudhjem,
  Svaneke, Hammershus' ruin on the cliffs and the round church at Østerlars.
- Everywhere: a patchwork of wheat, barley, rapeseed, grass and beet in fields of their own
  shapes and directions, hedgerows, white village churches with stepped gables, four-winged
  farms (half-timbered, thatched or tiled) and modern ones with steel barns and silos, windmills,
  dolmens, a Dannebrog on every flagpole, poppies and cornflowers along the verges, cows on the
  pastures and sheep on the islands, white centre lines on the roads, bathing jetties and
  lifeguard towers on the beaches, and ferries: Svendborg to Ærø, Esbjerg to Fanø, and the big
  one out to Bornholm. Fast travel has the main places.

It's made offline: `python3 tools/denmark_gen.py` (with tools/denmark_plan.py; needs numpy,
scipy, scikit-image and shapely) draws the coasts, fjords, hills, dunes and cliffs, the fields
and woods, then plans the roads, bridges, Copenhagen's streets and blocks, the towns, villages,
farms and landmarks, and writes data/denmark.bin, data/denmark_plan.bin and data/denmark.json.
In the game denmark.gd lays it out with Norway's terrain and road code, dk_build.gd puts up the
buildings (their windows are a painted facade texture, so a block of flats is a few quads),
landmarks, bridges and quays, dk_life.gd runs the boats. The world (and the planet's flat
circle) grew to fit it. `--dkviews DIR names [frames]` takes the pictures.

### Getting about in Denmark

- **Bikes**: city bikes (step-through frame, wicker basket, bell) stand in racks round
  Copenhagen: Rådhuspladsen, Kongens Nytorv, Nyhavn, Vesterbrogade, Tivoli, Christianshavn,
  Islands Brygge, Amager Strand, outside København H. F to get on. W pedals (you see yourself on
  it, legs going round with the cranks), Shift stands you up on the pedals for more, S brakes (and
  walks it backwards when stopped), A/D steer, B rings the bell, L the lamp. About 20 km/h
  sitting, 30 standing, more downhill and less uphill; it leans into the corners and takes a kerb.
  V for the view from the saddle.
- **Box mopeds** (knallert): Puch Maxi-style, at farm gates all over the country and outside
  Nyborg station, most with a red post box on the rack. I kicks the two-stroke into life; 45 km/h
  flat out, quick off the mark, no reverse.
- **The IC3**: DSB's red-and-white InterCity train with its black rubber nose, three cars, waits
  in **København H** by Tivoli. The line runs west to Roskilde (in a cutting under the town),
  Korsør, over the Great Belt on its own viaduct beside the bridges, Nyborg, Odense, over the
  Little Belt, Fredericia and north to **Aarhus H**: 4 km, seven stations, level crossings with
  barriers on the country roads. It drives like the Swedish train (I starts the engines, W/S the
  power-brake lever, Space the emergency brake, R changes ends) and the cab's screen shows the next
  station. The line is planned with the rest of Denmark in tools/denmark_plan.py (it keeps north of
  the E20 the whole way, so never has to cross it) and runs as a third line in railway.gd.

Test flags: `--biketest`, `--mopedtest` (ride the nearest one hard and report: `--here` puts it
where `--at` puts you), `--bike`/`--moped` (just get on), `--dktraintest` (drive the IC3 to
Aarhus, stopping at every station), `--dktrain` (get in it).

## Iceland

Far out in the north-west, across open sea from Norway and Skagen: Iceland, about 5 × 3.2 km, the
first region built mostly from our own Blender models. There's no road to it: fly (the Gripen,
the Cessna, the helicopter, the VTOL) or use fast travel in the pause menu (Reykjavík, Þingvellir,
Geysir, Gullfoss, Fagradalsfjall, Vík, Akureyri, Húsavík, Ísafjörður).

- **The land**: the green lowlands with hay fields and farms along the coast; moss-grown lava on
  Reykjanes, at Eldhraun and round Mývatn; the brown highland desert; black sand along the south
  coast; the ice caps (Vatnajökull with its tongues down to Jökulsárlón, Langjökull, Hofsjökull,
  Mýrdalsjökull, Snæfellsjökull and the rest); flat-topped mountains standing up out of the
  Westfjords and the East Fjords; Hekla, Herðubreið, Kirkjufell, Vestrahorn's spikes, Askja's
  caldera, the Þingvellir rift. Heimaey and Grímsey offshore.
- **Rivers**: Hvítá, Þjórsá, Jökulsá á Fjöllum, Skjálfandafljót and others run from the highlands to
  the sea, with Gullfoss, Dettifoss, Goðafoss, Seljalandsfoss and Skógafoss on them (spray at the
  foot). The Ring Road crosses on one-lane bridges; the F-roads go straight through (fords).
- **Roads**: Route 1 round the island, the Golden Circle, Reykjanesbraut, the Snæfellsnes and
  Westfjords roads, the side roads to the fjord villages, and the F-roads over the highlands
  (Kjölur, Sprengisandur, F208 to Landmannalaugar, F88 to Askja) with cairns and orange huts.
- **Reykjavík**: the old town of corrugated-iron houses in four colour schemes, concrete blocks
  further out, Laugavegur's shops, Hallgrímskirkja on its hill, Harpa on the harbour (its glass
  cells light up in colours at night), the Sun Voyager, Perlan on its water tanks, Tjörnin.
- **Towns and villages**: 26 of them, from Akureyri and Ísafjörður to Vík and Seyðisfjörður, each
  with its streets of iron houses, a white church with a red roof, a concrete pier with fishing
  boats and fish racks on the slope. Farms with their barns, white-wrapped bales, horses in a
  paddock and sheep on the hill.
- **Sights**: Geysir's field with Strokkur going off every 20 seconds or so; the Blue Lagoon's
  milky water; Fagradalsfjall **erupting all the time** (a lava fountain, lava running off through
  the new black field, a plume, an orange glow at night); the DC-3 wreck on Sólheimasandur;
  Reynisfjara's basalt columns and sea stacks; icebergs in Jökulsárlón and on the black beach;
  Hverir's steaming vents; Hveragerði's greenhouses glowing orange after dark; the geothermal power
  plant's pipes and plumes; Glaumbær's turf houses; Hvítserkur; puffins on Látrabjarg, Heimaey and
  Dyrhólaey; humpbacks surfacing in Skjálfandi off Húsavík; Helluflugvöllur, an airstrip in the
  south lowland.
- **Northern lights**: three curtains of aurora hang over the island at night, green at the foot
  and violet above, rays drifting along them (shaders/aurora.gdshader).

### A summer tour of Iceland

Look for amber pins on the pause map and the little orange-roofed **PÓSTKORT** racks beside
the gravel drives. Walk up and press **F** to read a postcard from a travelling band. Each
pin turns green as you go. The eight cards can be collected in any order and are saved
separately from the red logbooks.

- In the south, stop for waffles at **Kaffi Hella**, find the tents and washing line at
  **Mosatjald** and look for the striped mast at **Jökulbjörg** rescue station.
- In the east, look for the white dome and tripods at **Stjörnusel**, then follow the road
  west to the spinning wind cups at **Vindás**.
- In the north, visit **Ísbúðin** for the dairy terrace and **Ullarmarkaður** for the wool
  stalls. Finish in the west at **Sjóminjar**, among the old boats and lifebuoys.

The stops are outdoor scenes. At dusk the strings of bulbs, village windows and pier lights
come on. Watch the fishing boats offshore and listen for gulls near the quays during the day.
The fishing boats on circuits are scenery. The moored playable boats work as before.

How it's made: like Denmark, offline. `python3 tools/iceland_gen.py` (with tools/iceland_plan.py)
writes data/iceland.bin (heights, ground colours, kinds of ground, regions, distance to the sea, on
a 10 m grid) and data/iceland.json (roads, rivers with their water levels, towns, buildings,
features, labels); `PREVIEW=1` also draws /tmp/is_preview.png and a relief. In the game
scripts/iceland.gd (IcelandLand, extends DenmarkLand) lays out the land and roads with Norway's
code, and scripts/is_build.gd (IsBuild) puts up what stands on it: the Blender models as
MultiMeshes per area (houses drawn as plain boxes beyond 400 m), the rest as simple shapes. The
world's bounds grew to fit (City.WORLD_X0 -9000, WORLD_Z0 -5250), and so did the planet's flat disc
(Planet.D0 9.6 km); the world map texture is now 2960 × 2912.

## JAS 39 Gripen

A Saab JAS 39 Gripen E of F 17 stands in its arched shelter at the west end of Småland Airport's
apron, nose to the taxiway: a long slim body with the intakes either side under the one-piece
gold-tinted canopy, all-moving canards that tilt with the stick, the delta wing with its
elevons, one fin with the wing number, IRIS-T on the wingtips, Meteors under the wings and a drop
tank, Swedish roundels (three gold crowns on blue) on the wings and intakes.

It's a conventional fighter, not a hover jet. I (or Space) starts the engine. Taxi out with Q/E on
the nosewheel and B for the brakes, line up on 09, full throttle lights the afterburner; past
about 200 km/h hold S to lift the nose and it's off in a few hundred metres. In the air it flies
like the VX-1 wingborne (W/S pitch, A/D roll, Q/E rudder, Space/Shift throttle, G gear), with
Mach 1 at full burner, and F fires the ejection seat.

The cockpit (V) is after the real one, with no round dials at all:

- the **Wide Area Display**, one panoramic screen across the panel in three parts: a heading-up
  moving map of the world (the real map, turning under range rings, with everything else that's
  flying on it; the knob on the left console sets the range), the primary flight display
  (attitude, speed and altitude tapes in km/h and metres, heading, G and Mach) and the tactical
  page (a radar sector sweeping 40 km ahead with its contacts and their heights, the stores on a
  planform, engine N2, EGT and fuel); soft keys along the top, a status line along the bottom;
- the wide-angle **HUD**, collimated: its pitch ladder sits on the real horizon, the flight path
  marker shows where you're actually going, with the heading tape, speed and altitude boxes,
  radar altitude near the ground, G, angle of attack, throttle and AB, and a diamond with the range
  on anything the radar holds that's in view;
- the glareshield with MASTER CAUTION, WARN, FIRE and AB lights, the up-front panel with its lit
  read-out and keys, the small standby display, side consoles of backlit switches, knobs and
  lamps, the throttle and the centre stick moving with your hands, the gear handle with its three
  greens, the master arm under a red guard, the Martin-Baker seat with its yellow-and-black
  handle, the canopy bow with three mirrors. At night it all glows.

`--gripen` gets you in; `--gripentest` (or `--gripen --fly`) does a full-burner take-off from 09;
`--cabview --pitch -0.2` looks down at the panel.

## Models made in Blender

Some models are now made in Blender rather than built from boxes in code: modelled with real
curves, bevels and lumps, UV-mapped, textured (albedo and normal maps) and exported as glTF into
assets/models/, which Godot imports directly. Blender runs headless as a Python module
(`pip install bpy`), so the whole thing is a script that can be re-run and changed.

The first: **round bales** (tools/models/bale/), 1.2 m across with rounded shoulders, a slight
bulge and a flattened bottom where they've settled; loose hay with the baler's spiral on the ends
and orange twine round it, and the same mesh wrapped in white plastic film. About 1,800
triangles. `python3 tex.py` draws the textures, `python3 bale.py` builds and exports both,
`python3 render.py` makes the preview renders (render_field.png, render_close.png). In the game
(bales.gd) about 180 lie in the Danish fields round the farms: hay scattered where the baler
dropped them, wrapped ones in rows by the farmyards. (Godot's automatic LODs are turned off for
them in the .import files: on a mesh this small it collapsed them into diamonds.)

### Iceland's asset set

tools/models/iceland/iceland.py builds the models Iceland will need that boxes in code can't do
well, into assets/models/iceland/: Icelandic horses (chestnut, black, grey: stocky, with thick
manes and tails, made with Blender's skin modifier from a stick figure), sheep (white, black),
moss-covered lava boulders and a bare one, basalt column clusters, a geyser's sinter mound with
its funnel and orange runoff, icebergs with blue bands, a cairn, a stockfish drying rack hung with
cod, and a row of turf-house gables. Flat colours per part times a painted per-vertex shade, no
textures; ModelLib.asset() bakes one into a mesh for the vertex-colour material. render.py makes
the previews (preview*.png); `--assetview` lines them all up in a Danish field in the game.

Part two, tools/models/iceland/iceland2.py (render2.py for its previews): Reykjavík houses clad in
corrugated iron (four colourings: the ripples are real geometry), Hallgrímskirkja (the tower, its
stepped column shoulders, the nave and apse), the Sun Voyager on its granite circle, an inshore
fishing boat in two liveries, a puffin, a humpback whale, the DC-3 wreck from Sólheimasandur and
a clump of Nootka lupines. Iceland is to be the first region built from models of our own.

## Fyrisstad

A town in Småland modelled on Uppsala, between the railway and the E4. It was planned before it
was built, by simulating a thousand years of growth:

- **1000:** farms at a ford over Fyrisån.
- **1270:** Domkyrkan and the market.
- **1550:** the castle on the ridge.
- **1643:** a regular street grid over the east bank.
- **1702:** the great fire.
- **1866:** the railway.
- **1900:** the stone city, Luthagen, and the garden suburb Kåbo.
- **1950:** Norby and Eriksberg.
- **1965:** Gränby as an ABC town (work, housing and a centre together), Boländerna, the
  ring roads.
- **1975:** Sävja.
- **1985:** Sunnersta's villas on Ekoln.
- **2010:** Resecentrum.

The game builds the town as it stood in 2010, exactly from that plan (`data/fyrisstad.json`):

- **Streets and buildings:** 162 streets and 656 buildings of more than a dozen kinds: wooden
  houses, stone blocks, 1900s villas, terraced houses, slab blocks, tower blocks, Gränby centrum,
  schools, industry.
- **Landmarks:** Domkyrkan (brick, two green spires to 72 m) and the pink castle with its round
  tower.
- **Land and water:** Fyrisån with its bridges, the lake Ekoln (it replaces Rusken), the esker
  running up to the castle.
- **Places:** Stora torget, the botanical garden, Sunnersta's beach and jetties.
- **Trees and ground:** the plan's trees, fields and lawns.
- **Station:** Fyrisstad C on the main line.
- **Map:** every building is shown, coloured by the era it was built in, as in the plan.

How it fits into the world:

- **Region border:** Småland now owns the town's north-west corner, which used to be Dalsland.
  The levelled ground blends across the border.
- **Moved to make room:** the castle ruin Hjortsberga borg moved west of the town, the fire tower
  Brandtornet moved north, and the E4 fuel station moved into Skåne.
- **Fast travel:** Fyrisstad has fast-travel points for Domkyrkan, the station and the beach.

Where the plan let a street and a building share ground, the export settles it as a town would:

- 16 small houses standing in a street were left out;
- Gränby's footpaths go round the blocks;
- streets end at Resecentrum and Gränby centrum;
- the old west road goes round the castle.

The plan also drew Resecentrum at a mirrored angle, across the track, so it is turned parallel to
the railway.

The planning tools are in `tools/towns/`:

- `growth.py` runs the simulation;
- `render.py` draws the plan, the timeline and the animation;
- `export.py` writes the game data and checks it against the real road curves;
- `overlay.py` compares the game's world map with the plan;
- `clean_roads.py` tidies the grown street network the way city generators do after growth:
  stubs poking past a junction are trimmed back to it, ends that stop just short are extended to
  meet the street, streets lying on top of each other or crossing at a glancing angle give way to
  the better street (the shared stretch is cut out of the lesser one), loops are cut, scraps
  dropped and buildings standing on a street removed. Both towns' data has been through it.

`--ortho X Z SIZE` and `--nofog` give a straight-down orthographic view for laying the game over
the plan.

## Åbo

A Finnish coastal town modelled on Turku, at the Aura's mouth on the east coast of the Finland region,
planned the same way as Fyrisstad (`tools/towns/turku.py`, eleven eras):

- **1150:** Koroinen, a trading place at a bend in the river.
- **1300:** the cathedral (Tuomiokirkko) on its hill, Turku Castle (Turun linna) at the mouth.
- **1500–1640:** the Hansa town, Aninkainen across the river, the Academy, the old wooden quarter
  Luostarinmäki.
- **1828, the Great Fire:** Engel's wide street grid over both banks with Kauppatori and an
  esplanade. Luostarinmäki, the cathedral hill and Vartiovuori survive.
- **1876–1900:** the harbour and shipyard, stone blocks, the wooden districts Port Arthur and
  Martti, villas on Ruissalo.
- **1950–1972:** small post-war veterans' houses (Nummi, Pahaniemi), the concrete suburbs Varissuo and
  Runosmäki.
- **1990–2010:** Hirvensalo's villas, the ferry terminal, Kupittaa, the Föri ferry.

In the game (`scripts/abo.gd`, a subclass of the Fyrisstad builder):

- **Layout:** turned a quarter from the real Turku so the river meets the coast where the game
  has one: the cathedral is on the north bank, the market on the south bank.
- **Water and land:** the Aura with stone quays along both banks, three bridges over it, two
  islands raised out of the sea with bridges across the sound.
- **Winter:** snow on the roofs and the ground, the plan's trees as snowy spruce and bare birch.
  Ruissalo's oaks are in leaf where the coast thaws.
- **Railway:** the line ends at Kuusijärvi, and the only way on to Åbo runs through the village,
  so the town's station is a bus station.
- **Fast travel:** Kauppatori, and by the cathedral.

`export_turku.py` settles the plan's slips the way a town would:

- roads the history laid down twice are drawn once;
- the old ford is carried on to the north bank;
- street ends are pulled back from the water.

Finland's roads are now in the road test too.

## Look: trees, grass, ground, light

The landscape aims at a photo look rather than flat colour:

- **Trees** (`scripts/flora.gd`) are built from cards cut out of a painted foliage atlas, as
  game trees usually are. A spruce is a trunk, three crossed cards with a whole-spruce picture at
  its core and whorls of drooping branch cards round it; pines, birches, oaks, willows, apple
  trees, lilacs, junipers and bushes are a trunk and clusters of leaf cards in the shape of their
  crowns. Finland and the vidda get snow-laden spruces and bare birches. Each kind has three
  variants up close (within 170 m) and a few-card version out to 1.3 km; every tree switches on
  its own distance, in the shader, so there are no bare patches or popping chunks. Leaves sway in the wind
  and glow when the sun is behind them. The textures are painted by
  `tools/flora/make_textures.py` (`assets/flora/foliage.png`, `bark.png`).
- **The woods are denser:** the Norwegian and Småland forests squeeze in extra trees and
  undergrowth round each tree, and the forest islets of the archipelago are filled out to a
  closed canopy. These extra trees are placed from their own random numbers, so nothing else in
  the world moved.
- **Grass** (`scripts/grass.gd`) stands up out of the ground within about 60 m of the camera,
  built a few cells a frame as you move. It grows where the map shows meadow, lawn or moss and
  takes that colour, keeps off roads and buildings, and sinks into the ground at the edge of the
  patch.
- **Ground** (`shaders/terrain.gdshader`): dry and lush patches at several scales and tufts close
  up in the grass; on steep slopes banded rock with cracks, lichen, moss in the ledges, dark
  gullies and a bumpy surface; ripples and blue hollows in the snow.
- **Woods from afar:** the terrain knows how thick the forest is at each point (the vertex
  colour's alpha) and paints the canopy, crown by crown, where the trees are too far off to draw,
  and a shaded floor of moss and needles under them close by.
- **Water** (`shaders/water.gdshader`): small moving waves, the sky and sun reflected (strongest
  at a low angle), and the mountains and shores mirrored with screen-space reflections.
- **Light:** ACES tone mapping, light from the whole sky (shadows turn blue), softer shadows,
  haze that takes the sky's colour and warms toward the sun, a deeper blue sky with cirrus and
  cumulus, a golden-hour Dusk, and a light camera look (`shaders/post.gdshader`: vignette, a
  touch of sharpening).
- The far mountains use every second terrain point (20 m) instead of every fifth, so ridges
  stay rugged instead of faceted. Wood smoke rises from the sauna chimney at Kuusijärvi.
- **Settings → Effects** turns off the costly parts (ambient occlusion, bloom, reflections,
  grass, the camera look) for weaker graphics cards, and a shorter view distance also brings the
  detailed trees closer in. **Optimise for integrated graphics** does both.

### Iceland's vehicles

- **Super Jeeps** (superjeep.gd): two of them, one in Reykjavík and one at Hella, where the highland
  roads start. A boxy four-by-four lifted over 38-inch tyres, with wide flares, a snorkel up the
  pillar, a bull bar and winch, a roof rack with a light bar and jerrycans. Loose ground hardly
  bothers it. The F-roads' glacier-river fords run about 0.65 m deep at the wheels. Any car's
  engine drowns once the water's over its air intake (`Vehicle.wade`: an ordinary car 0.45 m, the
  jeep with its snorkel 1.25 m), and nothing drives on into water much deeper than that.
  Water depth comes from `City.water_surface()` / `City.water_depth()` (the sea, open lakes,
  Iceland's rivers).
  - **Its cabin** (cab_kits.gd, over the shared working controls): an upright windscreen between
    thick pillars, the big flat bonnet with its scoop and black arch flares ahead, the snorkel up
    the right-hand pillar, high-backed seats, grab handles, recovery boards and a cool box in the
    back. A GPS on the dash shows heading, height above the sea and speed; an inclinometer shows
    pitch and roll.
  - **The roof console:** the CB, the diff locks (F-LÁS, A-LÁS) and the tyre air (LOFT - lets them
    down to 6 psi in about 20 s, LOFT + pumps them back up with the engine running). Soft tyres grip
    loose ground and snow much better but hold you to 80 km/h.
  - **The transfer lever** by the gear selector: 4L (only when stopped) halves the top speed and
    gives you far more pull, for the steep tracks and the rivers.
- **Strætó** (city_bus.gd): Reykjavík's yellow 12 m city bus, drivable, route 14 to Hlemmur. It's
  in no hurry, with a low first gear for the hills. Iceland's traffic buses are yellow too, and its
  timber lorries are hired campervans (there are no forests to log).
  - **Its cabin** (cab_kits.gd): you sit up on the driver's platform behind a windscreen that
    reaches nearly to the road, with the mirrors out on their arms and a big wheel almost flat on
    its column. Behind you is the whole saloon: rows of seats, the yellow poles with their stop
    buttons, the wheelchair bay at the middle doors, the raised back over the engine, the ceiling
    lights, the fare box and the Klapp card reader.
  - **The bus's own switches** on the dash: DYR 1 and DYR 2 open and close the doors, inside and
    out on the bus. They won't open on the move, and the bus won't roll with one open. There are
    also KRJÚPA (kneel) and LJÓS (saloon lights). Passengers press for the next stop now and then:
    the STOPP lamp lights with a ding, and the next-stop sign moves on when you open up.
- **Landhelgisgæslan's helicopter**: the coast guard's, orange and white with its blue band
  (TF-LHG), on the hard standing by Reykjavík harbour. It's the helicopter you know, in its colours.
- **A snowmobile on Vatnajökull**: up on the ice cap, past its steep snout, where it's gentle
  enough to ride off. Snowmobiles count the ice caps as snow, and there's fuel where it was parked.
- **Trillas** (`Boat.setup_model`; tools/models/iceland/trilla.py): Sæbjörg GK at Grindavík,
  Bárður SH at Ólafsvík and Búlandstindur SU at Djúpivogur, moored alongside their piers. I starts
  the diesel, W/S set the throttle (it stays where you leave it), A/D the rudder, B the horn, G fuel
  at her own harbour, V the wheelhouse. The harbours are dredged to about 5 m along the piers so
  they float there.
  - **The boat** (Blender): a hull with bulwarks round a proper deck. The wheelhouse forward has
    open window frames, a console, the helm chair, the bench, an overhead console, oilskins and
    boots by the door, a radar, mast, liferaft and buoys on the roof. On the working deck aft are
    the fish tubs on ice, the net bin with its net and floats, the stern roller, the dan buoy and
    the ensign.
  - **The wheelhouse** (trilla_cockpit.gd, everything clickable): the glass, a spoked wheel, the
    engine gauges (revs, temperature, oil, fuel), the key, the horn, the light switches (NAV, DECK,
    BILGE) and the single throttle lever by your right hand. The compass card stays level and
    north.
  - **The electronics:** a chart plotter, north up and drawn from the real seabed in depth bands,
    with your track, depth, speed and course (+ and - change the range). Overhead are the echo
    sounder scrolling the bottom and the odd fish, the VHF on channel 16, and the rudder angle
    indicator. The screens go dark with the engine off.
  - **The lights:** side lights, masthead and stern light, the deck floodlight, and a lamp in the
    wheelhouse while you're in it.
- **Whale watching from Húsavík**: Skjálfandi, the old oak boat, 15 m, built at full size with
  the same wheelhouse, passenger benches down the deck, and a lookout's barrel up the mast.
  Out in the bay three humpbacks breathe at the surface, blowing every ten seconds. They arch over
  into the dive with the flukes lifting clear, stay down a minute or so, and come up somewhere
  else; now and then one breaches clean out of the water. Within 400 m you're told when you've
  seen one.
- **The amphibious boat at Jökulsárlón** (amphibian.gd): a yellow hull on four big wheels, the
  driver's cab in front, benches under a canopy frame. It drives down the beach on its wheels and
  straight into the lagoon, floats once the water lifts it, and a propeller takes it slowly
  among the icebergs. The bergs are solid (fewer of them now, so there's room). The lagoon is
  deep, as Iceland's deepest lake should be.
- **Riding horses** (horse.gd, tools/models/iceland/riding_horse.py): Glói, a chestnut by Hella,
  and Skjóni, a grey by the réttir in Skagafjörður. They're rigged in Blender and animated in
  their gaits: walk, trot, the tölt (four beats, the back dead level, the forelegs high), canter,
  and the flying pace. Each animation is one stride long, played at the rate the ground goes by.
  - **Controls:** tap W for more, S for less (walk, tölt, canter); T switches the middle gait
    between tölt and trot; P lets a fast horse go into the flying pace for as long as it has the
    breath (about 43 km/h). A/D are the reins, V switches views.
  - **The ride:** the camera rides on the saddle bone, so the trot bounces you and the tölt
    carries you level. The hooves beat each gait's rhythm. The rider (a lopapeysa, a black
    helmet) shows from outside.
  - **What it won't do:** it fords what a car can't but won't swim, won't climb what it can't,
    and slides along a fence or wall rather than stopping dead.
- **Göngur and réttir** (rettir.gd): in Skagafjörður, a round fold of stone and turf: the ring,
  the farms' pens round it, and two long wing walls funnelling to its gate. 18 sheep graze up on
  the heath above. Ride at them and they bunch and run from you; ride round behind them and you
  can drive them down. Once in the ring they stay. All of them in pays 8000 kr, and five minutes
  later they're back on the hill.
- **The Norröna** (norrona.gd): the big ferry between Skagen and Seyðisfjörður, on a timetable.
  - **In port:** two minutes alongside a concrete jetty, then she swings round and sails. At
    Seyðisfjörður she berths at the fjord's mouth, the inner fjord being too narrow and shoal.
  - **The crossing:** about 5 km of sea, about 11 minutes, on a course found at load time over
    the water, clear of the coasts.
  - **Aboard:** F at the jetty when she's in takes you aboard as a passenger; you ride on the top
    deck. T runs the crossing 16 times as fast, V shows the ship from outside, and F at the other
    end takes you ashore. The jetty tells you when she's next due.
- **An Icelandic airliner** on the airways (airliners.gd, the made-up "ÍSFLUG" in navy and gold):
  out from Småland Airport, down past Hella's airstrip and low over Reykjavík, round the
  Westfjords and home. Iceland has no runway long enough for a jet: Hella's is 520 m.
- The hull every boat is built from (`Boat.hull_mesh`) had its faces wound inside out, so from
  outside you saw the hull's lining instead of its paint (white on grey, easy to miss). Fixed for
  all of them.
- `--istest --shot /tmp/x.png` runs everything above headless and reports on it:
  - the jeep and an ordinary car through the same F-road ford;
  - the bus; each boat out of her harbour; the whales over ten minutes;
  - the amphibious boat into the lagoon;
  - each horse in each gait, then a scripted rider gathering the flock (all 18 in, in under five
    minutes);
  - a whole crossing of the Norröna; the airliner's round;
  - mounting, the saddle's eye height and getting down, through main's own F;
  - the snowmobile on the ice.
  
  `--horseshow` puts the riders up for screenshots.

## Denmark's and Iceland's road network

Both countries' roads are planned offline (tools/denmark_plan.py, tools/iceland_plan.py), signed off
as a network by tools/road_net.py, and given their heights in the game (denmark.gd's
`_carve_roads`, which Iceland shares).

- **The network** (road_net.py): streets and tracks are cut where they'd run into the sea, a lake, a
  river, a station's platforms, a landmark's ground or up ground steeper than 1 in 5; where a lesser
  road lies along another it gives way; stubs that stop just past their last junction are trimmed;
  an end that stops just short of a road is carried on to it (straight on only, never a dogleg), a
  main road that stops a few metres short of a town street's end runs on into it; a dangling end is
  cut back to its last junction, and a street with one way in and a street's worth of length is
  kept as a cul-de-sac (with a turning head); every piece must reach a main road, by the shortest
  link street if need be. Ends meant to stop (a farm's yard, a beach, a viewpoint, the Rødby ferry)
  are marked `terminus` and get a turning head instead. Then whatever stood on a carriageway goes:
  houses and trees are taken away, and a church or farm is moved back off the road (up to 12 m)
  rather than lost. Footpaths and cycle paths are cut back to the road they cross or carried
  straight on to the one they stop short of, and resampled evenly (a curve through very unevenly
  spaced points loops back on itself); they get a narrow bed of their own in the ground.
- **Towns**: each town stands on a level terrace at its own ground's height (a hill town on its
  hill, a harbour town by the water), eased into the country over a wide ring, so no street climbs
  out of a pit. Iceland's towns grow along their main road (a spine, side streets in whole blocks,
  back streets); Reykjavík has an old town grid, a newer district and Hringbraut round them.
- **Heights** (`_carve_roads`): every road's curve gets the land's height (or a bridge's), then the
  roads are laid in order of importance and length; where one meets a road already laid it takes
  that road's height, so every junction is level. Each profile is smoothed into vertical curves,
  held to its kind's grade both ways (main 7.5 %, road 8.5 %, street 9 %, track 13 %), and where
  two fixed heights are too far apart for that, an even ramp. A bridge deck runs evenly from bank
  top to bank top, never steeper than its road may climb from the high bank, never lower than the
  river needs anywhere under it (by a waterfall the water's level steps), and where it starts at a
  junction it rises from that junction's height. The ground then sits just under the asphalt across
  the road's width and eases out over 24 m; the railway's banks, farmyards and terraces carved
  later leave the road's ground alone.
- **The inspector**: `--roadcheck --shot /tmp/x.png` drives every road and path of both countries the
  way a car (or a bike) would and reports grade, bumps, sharp corners, ground over the road, steps where roads meet,
  roads on top of each other, dead ends that aren't meant, road in the water and anything solid
  standing on it, with a map (user://roadcheck_<region>.png) and a list of every finding
  (user://roadcheck_<region>.txt). `--roadprof NAME` prints one road's profile, `--roaddump X Z`
  every road point within 60 m of a spot. At the end of this pass: Denmark 482 dead ends → 0, 168
  roads blocked → 3, 70 buried → 0, 40 overlaps → 2; Iceland 330 grade findings → 2, 663 steps →
  0, 263 dead ends → 0.

## Details: houses, shops, gardens, roadsides

- **Surfaces** (`shaders/city.gdshader`): a building's walls and roofs stay plain boxes, and the
  shader draws the finish, picked by the vertex colour's alpha (`City.finish`): vertical board
  panelling, horizontal clapboard, roof tiles (red roofs) or standing-seam sheet metal, render,
  brick or rough stone, each with a little relief and weathering. Every gable roof in the game
  gets tiles or metal on its own.
- **Houses** (`Archipelago._cabin`, used by the islands, Norway and Småland): each house is its
  own from a hash of its spot: one or one-and-a-half storeys, the roof pitch, the trim and door
  colours, an entrance porch (farstukvist), a glazed veranda, gutters and downpipes, a lantern by
  the door, a roof ladder, a TV aerial or a satellite dish, a brick or white chimney. Norwegian
  houses get clapboard. Finnish village houses get a door with steps and a little roof, a kicksled,
  a snow shovel, logs under the eaves, a ploughed path, the flag and chimney smoke.
- **Gardens** (`scripts/props.gd`): a grill (kettle or gas, with the gas bottle) and a patio set
  under a parasol, trampolines, swings, sandpits, washing lines, bikes, wheelie bins, wheelbarrows,
  deck chairs, toys. In the island gardens, the Norwegian and Småland plots and round Fyrisstad's
  villas.
- **Shop signs** (`scripts/signs.gd`, atlas painted by `tools/signs/make_signs.py`): made-up shop
  names in English (Midtown), Swedish (Fyrisstad, Stadsholmen, Ekeby), Norwegian and
  Finnish/Swedish (Åbo), over shop windows, as blade signs and mounted letters, lit at night.
  Midtown gets awnings too; the village shops get bike racks, a pavement sign, flower tubs, a
  bench, the post box and an ice-cream flag. Market stalls fill the squares (orange on
  Kauppatori).
- **Streets and roads:** Midtown has hydrants, litter bins, newspaper boxes, bike racks, parking
  meters and post boxes along the kerbs, and card-tree street trees in their autumn colours. The
  country roads have edge posts, speed-limit and moose-warning signs, and a power line on wooden
  poles. Hayfields and the Skåne farmland have rows of wrapped silage bales.
- **Lived-in streets:** along the streets of Fyrisstad, Åbo and the villages: litter bins (the
  green park bin on a post, round street bins), benches, bike racks with bikes, grey electricity
  cabinets, bollards, the odd builder's skip with traffic cones; in Finland, ploughed snow heaps and
  snowmen. Street lamps every 30 m on the town streets, with pools of lamplight at night. Cars
  parked along the kerbs. Bus stops (shelter, bench, the green-and-yellow sign) at the village
  entrances and in Kuusijärvi; recycling stations by the village shops. Benches with bins along
  the island paths.
- **Parks and beaches:** Gränbyparken gets benches, bins, picnic tables and a playground (swings,
  slide, sandpit, a spring rocker); Sunnerstabadet gets beach umbrellas, towels, cool boxes and
  lifebuoys. Fallen mossy logs and old stumps lie in the Norwegian and Småland woods.
- **People** (`scripts/people.gd`, `shaders/people.gdshader`): pedestrians on the pavements of
  Midtown, Fyrisstad, Åbo and the villages, across the squares, parks and the beach and along the
  island paths, and cyclists on the town streets. Up to 240 near the camera, each in their own
  clothes (hats and gloves in Finland), walking at their own pace; the legs and arms swing in the
  shader. They are ghosts: no collision. One in twelve is out jogging, one in nine walks a dog on
  a lead (`shaders/dog.gdshader`: a trot and a wagging tail). Others sit on the benches, at the
  café and garden tables and picnic tables, or stand waiting at bus stops and behind the market
  stalls: every seat registers itself (`Props.SEATS`) and a share of those near the camera is
  taken, chosen by a hash of the seat, so the same people are there when you come back (far fewer
  in the Finnish cold). Skiers kick and glide round the ski track on Kuusijärvi's ice.
- **Cafés:** one in three small shops in the towns, and the awninged shops in Midtown, put little
  round tables and chairs out on the pavement.
- **Christmas in Åbo:** strings of coloured and warm-white lights over the market stalls and from
  lamp post to lamp post across Kauppatori, and a tall lit Christmas tree with a star in the
  middle. The bulbs glow their own colour (lit_window shader, vertex alpha 0.5).
- **Kuusijärvi ski track:** a latu round the frozen lake: two pairs of grooves and a skating lane.
- **Boats out on Fyrisån:** a few small boats go up and down the river in summer, keeping right.
- **Windows and balconies:** the town buildings of Fyrisstad and Åbo get sills and curtains, and in
  Åbo candle bridges glowing in the lit windows. Finnish village windows get candle bridges or a
  paper star and snow on the sills. Balconies on the blocks of flats have washing on a rack,
  flower boxes, a parasol, a satellite dish, a bike, or the Christmas star in Åbo.
- **Rivers:** rowing boats, little motorboats and cabin boats moored along Fyrisån and the Aura,
  and the big restaurant boats with their signs in Åbo.
- **Direction signs** near both ends of the country roads: the place at the other end and how far.
- **The Swedish summer landscape** (after the iconic pictures: lupins, red barns, midsummer):
  - **Wild flowers** (`scripts/meadow.gd`, `shaders/flowers.gdshader`): drifts of lupins along the
    road verges of Sweden and Norway and the island paths — purple, pink, now and then white, a
    patch keeping to a colour or two — with frothy cow parsley (hundkäx) and buttercups between.
    Each clump is two or three crossed alpha-cutout cards with a painted sprite
    (`assets/flora/flowers.png`, painted by `tools/flowers/make_flowers.py`), the blooms tinted
    per clump, swaying in the wind; drawn in 200 m cells out to ~240 m. Not in winter.
  - **Midsummer in Ekeby:** a midsommarstång wound with leaves and flowers, two wreaths on its
    crossbar and blue and yellow ribbons, on a flower meadow kept clear of trees; a ring of people
    walking round it hand in hand (`Props.RINGS`), and the long table laid with herring, new
    potatoes and strawberries with people sitting along both benches.
  - **Red barns** (lador) out in the fields of Småland and Skåne: Falu red boards, white corner
    and barge boards, the big braced double door; **hässjor** of hay drying in Småland meadows;
    and big glacial **flyttblock** with lichen and moss lying in the pastures.
- **Finnish Lapland** (after the iconic pictures: crown snow, glass igloos, huskies, reindeer):
  - **Tykky:** up on the hilltops and towards the fells most spruces are buried in crown snow —
    one continuous lumpy surface turned round a bending spine (three variants), fat low down,
    tapering to a hood bowed over to one side, the creases between the heaps shaded blue-grey.
  - **The camp on the far shore of Kuusijärvi:** a kota (a cone of split logs, smoke from the top),
    a laavu (an open lean-to) facing the lake with a log bench and a crackling fire in a ring of
    stones, firewood and a chopping block, and a reindeer pen with the herd in and around it.
  - **Glass igloos** (lasi-iglut) on a slope out of the village, two staggered rows facing
    downhill with a reception cabin: dark glass by day, glowing warm under the northern lights.
  - **Husky teams** run round a track out on the ice: six dogs in pairs on the gangline, the sled
    with its red bag, the musher on the runners.
- **Norway's postcards** (after the iconic pictures: Preikestolen, Trolltunga, turf roofs):
  - **Prekestolen:** a square-cut block of rock standing out from the wall of Aurlandsfjorden, a
    flat top with a crack across it and a sheer, ledged face straight down towards the water.
    You can walk out on it, and on Trollstunga: their tops are decks (`decks`, `deck_y`), so the
    player stands on the rock, not the slope under it (`--rocktest` walks both to the edge).
  - **Trollstunga:** a thin tongue of rock sticking out into the air high above Nordfjorden,
    with someone standing out at the tip and Reinvik's rorbuer far below.
  - People stand at the edges and one sits with his legs over the drop. A hiking trail leads up
    to each from the nearest road, picking the gentlest way: a worn earth path you can see and
    follow, cairns (varder) with the red T, and hikers on it (`Props.TRAILS`).
- **Rock:** a natural-rock finish in the city shader (`City.finish(c, "rock")`): triplanar noise
  from the three world planes weighted by the normal (no stretching on cliffs), warped strata,
  ridged cracks, lichen and moss on the faces that look up. The rock models (boulders) use the
  same idea in `shaders/rock.gdshader` instead of their flat pale grey; the glacial boulders are
  smooth-shaded (`GeoBuilder.smooth_tri`).
- **Held things stay in hands:** a dog walker's right hand holds still where the lead is tied,
  skiers' hands stay on the pole grips, and the musher stands on the runners with both hands on
  the handlebar (pose -6) — the poles, leads and handlebar are placed where the hands are.
- **River boats** are motor boats and little cabin cruisers with someone aboard (at the tiller,
  or standing at the wheel); bridges with less than 2.3 m headroom split Fyrisån into stretches
  and each boat keeps to one, so none sails through a bridge.
  - **Turf roofs** (torvtak): every green roof is grass now in the city shader — tufted, patchy,
    gone straw-coloured in places, with a few flowers — no tiles or seams.
  - **Stabbur:** the storehouse on stone-footed posts with its jutting upper floor and turf
    roof, beside the Vestdalen barns.
- Everything is placed from hashes of its own spot, never the regions' shared random streams, so
  none of it moved anything that was already in the world.

## Models (Quaternius, CC0)

Low-poly models by Quaternius (CC0; see `assets/CREDITS.md`) now stand in for the hand-built
shapes up close:

- **Rocks:** the boulders in the woods and on the shores. (The trees were Quaternius models too;
  they are now the card trees above. `Archipelago.FLORA_ON = false` brings the models back.)
- **Cars:** parked and traffic cars are sedans, SUVs, sports cars, the odd police car and the
  taxis. Each car keeps its own paint (the body takes the car's colour in a small shader). The
  head and tail lights glow at night. Cars are drawn in 200 m blocks: the model within 320 m,
  the old plain box beyond.
- **Farms:** silos, hen houses and wells in the Vestdalen and Skåne farmyards.

How it works:

- `scripts/model_lib.gd` bakes each model once. All of its parts are merged into one mesh, with
  the material colours as vertex colours, so a whole forest of one kind is a single MultiMesh
  and a single draw call.
- If `assets/quaternius/` is missing, the game falls back to its own shapes.
- Headless test runs get a stand-in cube, so the world is laid out exactly as in the game.
- Not used yet: the public transport, train, ship and town-building models. They are in
  `assets/quaternius/` for later.

## Performance

The world is big now, so the far away is cheaper than the near:

- **Video memory**: `--vram --shot /tmp/x.png` prints where it goes once the world is up
  (scripts/vram_report.gd): textures by owner, the render targets and shadow maps, mesh geometry by
  region, MultiMesh data. At 1600×900 it comes to about 850 MB: roughly 400 MB of mesh buffers (the
  whole world's geometry stays loaded), 140 MB of render targets and shadow maps, 100 MB of
  textures on materials. To keep it down, the road-sign atlas is BC7-compressed (9 MB, was 36),
  the world map sits on the GPU in 16-bit colour (17 MB, was 34), and the lamps' shadow atlas is
  2048² (8 MB, was 32).
- **Streaming geometry** (scripts/streamer.gd): the world is still built whole at load (collision,
  roads and plans live on the CPU), but every mesh further off than it's ever drawn (its
  visibility range, or the camera's far plane) gives its GPU buffers back. It's read back once and
  kept zstd-compressed in ordinary memory, then uploaded again as you come within ~200 m of its
  range, a few MB a frame, or all at once after a teleport. That's about 2600 meshes (330 MB);
  standing in Midtown, 1750 of them are out and video memory drops from about 850 MB to about
  710 MB. A shorter view distance (Settings) sends more away, and also halves the sun's shadow
  map. `--nostream` turns it off.
- **A loading screen** shows what's being built while the world goes up (about 20 s), with the
  3D view switched off behind it so none of that time is spent drawing.
- **Big meshes in tiles**: a few things are built as one huge merged mesh (Midtown's facades, all
  of Fyrisstad's houses, Småland, the roads, Australia's cities). Once the world's up they're cut
  into 200 m tiles, a few milliseconds a frame (mesh_tiler.gd), so what's behind you or past the
  sun's shadow range isn't drawn. In Ekeby that took the shadow pass from about 2 million
  triangles to 0.6 million.
- **Tree shadows**: the detailed trees near you cast no shadows themselves; the few-card versions
  cast them for them (a fifth of the triangles, Flora.shadow). The detailed trees come in 125 m
  tiles, so they drop out right where each tree switches to its distant version.
- Cockpit knobs, switches, needles and labels cast no shadows (hundreds of tiny draws, each repeated
  in every shadow cascade); the car's live mirror is redrawn every third frame; parked cars and
  Midtown's street furniture vanish where they'd be specks; car engine sounds that aren't playing
  don't compute silence.

- Land comes in 500 m tiles with a coarse version beyond about 950 m.
- Trees are the full card tree within 170 m and a few cards out to 1.3 km (cars: model within
  320 m, then a box); grass only within about 60 m; flowers, fruit and reeds
  vanish beyond 160 m, shrubs and boulders beyond 600 m.
- **Settings → View distance** pulls all of that in (and shortens the camera's far plane and the
  shadows). **Optimise for integrated graphics** sets view distance 60%, no MSAA, no ambient
  occlusion and bloom, and 85% render scale. On first launch with integrated graphics it starts
  that way.
- On integrated graphics the lighter renderers help a lot: run with
  `godot --path . --rendering-method mobile` or `--rendering-method gl_compatibility`.
- `--stats` (with `--shot`) prints triangles and draw calls for a view; `--tricount` lists where
  the triangles in the world are; `--perfmap` lists what this view draws and what casts shadows,
  by where it comes from; `--cpuprof` times main's frame by part and every other node's
  `_process`; `--loadshot FILE` takes a picture of the loading screen.
- **Settings → Show FPS counter** puts frames a second, the average frame time and the worst frame
  of the last half second under the minimap.

Denmark's share (measured on the software renderer): about 7 seconds of the loading, about
120 MB of video memory (a little over two million vertices: the buildings, the terrain, the
roads, the farms and the street furniture, plus the bigger map), and frames in Copenhagen's
streets cost about what Midtown's do.

## Pause menu and map

**Esc** pauses and opens the menu; **Tab** opens the map directly.

- **Map:** the whole world, hill-shaded, with shallow water round the coasts, the railway and its
  stations, the places, the train, the helicopter, the Cessna, the speedboat, the ferry, the gas
  station and the taxis. A matching pre-rendered world map ships in the repository; without it,
  redrawing can take over a minute. Mouse wheel zooms, drag pans, click sets a waypoint (shown on the minimap too),
  right-click clears it. On foot you can fast travel to any named place or to the waypoint.
  When changing world/road scripts, run `godot --headless --path . -- --bake-world-map` before
  packaging, commit the resulting `maps/worldmap_<key>.mapcache`, and verify a clean startup logs
  `world map cache hit: res://maps/...`. Do not ship the `.godot/` import cache or user data.
- **Settings** (saved automatically): mouse sensitivity, invert Y, field of view, render scale,
  shadows, effects (ambient occlusion, bloom, reflections, grass), live rear-view mirror, fog, snowfall, minimap, FPS counter, VSync, volume.
- **Controls:** every key for walking, the car, the helicopter, the Cessna and the boats.

## Layout

```
scenes/main.tscn        one Node3D; everything is built in code
scripts/main.gd         setup, input, camera, on-foot / driving loop, traffic signals
scripts/city.gd         grid constants and helpers (avenue/street positions, ground height)
scripts/city_builder.gd buildings, sidewalks, park, road paint, lamps, trees, signals, tunnels
scripts/geo_builder.gd  merges boxes and quads into single ArrayMeshes
scripts/textures.gd     procedural facade, shopfront and lamp-glow textures
scripts/collision.gd    grid-hashed boxes, circles and cars (curb-friendly, no physics bodies)
scripts/player.gd       walking, running, jumping
scripts/vehicle.gd      one car's state
scripts/abo.gd          Åbo: the Turku-like town on Finland's coast (extends the Fyrisstad builder; data/abo.json)
scripts/fyrisstad.gd    Fyrisstad: the town built from data/fyrisstad.json (ground, river, lake, streets, buildings, trees, map)
scripts/denmark.gd      Denmark: the land, roads and bridges from data/denmark.* (extends SouthLand)
scripts/dk_build.gd     Denmark's buildings, landmarks, farms, mills, turbines, lighthouses, bridges, quays, streets
scripts/dk_life.gd      Denmark's boats: canal tours, the harbour bus, sailing boats, ferries
scripts/model_lib.gd    bakes the Quaternius models (assets/quaternius) into single vertex-coloured meshes
scripts/car_fleet.gd    all cars as MultiMeshes, plus the driving model (pedals, gears, grip, slides)
scripts/car_interior.gd the cabin, its controls and gauges, and the car's systems
scripts/car_synth.gd    in-car sound: engine, horn, relays, chimes, radio stations
scripts/north.gd        the northern countryside: terrain, lake, roads, village, gas station, airfield, forest
scripts/south.gd        Småland, Skåne and Gotland (extends norway.gd)
scripts/world.gd        the shared mainland: coastline, biomes, height, winter and ground colour
scripts/map_art.gd      draws the paper map: region colours, hill shading, shallows, coast lines
scripts/railway.gd      the railway: track plan and profile, carving, track, wires, stations, crossings
scripts/train.gd        the train: locomotive, coaches, driving trailer, running on the track graph
scripts/train_cockpit.gd the driving cab
scripts/supercar.gd     the Vind RS model (lofted body, canopy, wing, wheels)
scripts/jet.gd          the VX-1 VTOL jet: model and hover/flight model
scripts/gripen.gd       the JAS 39 Gripen at Småland Airport: model, shelter, take-off rotation
scripts/gripen_cockpit.gd  the Gripen's cockpit: the wide area display, the HUD, the consoles
scripts/two_wheeler.gd  Denmark's city bikes and box mopeds, with you riding them
scripts/bales.gd        round bales (Blender-made, assets/models/) in the Danish fields
scripts/jet_cockpit.gd  the VX-1 cockpit and head-up display
scripts/area_femtioett.gd  Area FemtioEtt: the hidden base in the fells, and its levelled site
scripts/alien_craft.gd  the alien craft: model, flight and warp
scripts/racetrack.gd    Skåneringen: the circuit, its levelled site, pits, grandstand, rallycross loop
scripts/rallycar.gd     the Ulv R4 rally car's model
scripts/herds.gd        sheep, cows and reindeer that wander, flee and get beamed up
scripts/space.gd        (parked) the old globe-in-space and the Moon, for when the Moon comes back
scripts/moon_land.gd    (parked) the Moon's landing country and Månbas Ett
scripts/space_center.gd Kiruna rymdbas (after Esrange)
scripts/rocket.gd       Nordstjärnan: model and flight
scripts/rocket_cockpit.gd  its cabin: display, navball, down camera, the pointer to the Moon
scripts/inventory.gd    the backpack's contents, saved between sessions
scripts/inventory_ui.gd the backpack panel (I)
scripts/fishing.gd      the rod, casting, the float, bites, reeling, the fish
scripts/ballistics.gd   the bullet's flight: G1 drag, air density, wind, the zero, the drop table
scripts/wind.gd         the wind everywhere: slowly wandering, gusting, calmer in the woods
scripts/gear.gd         the rifle (scope, turrets, breath, recoil, bullets in flight), rangefinder, wind meter
scripts/scope_overlay.gd the scope's view: the mil reticle, turret readouts, the rangefinder's box
scripts/wildlife.gd     moose, roe deer, boar and hares: senses, flight, hit zones, blood trails, carcasses
scripts/jaktbod.gd      Jakt & Fiske in Ekeby and Skjutbanan, its rifle range
scripts/jakttorn.gd     the hunting towers at the woods' edges
scripts/stuga.gd        Stugan vid Åsnen: the cabin, its jetty, and the trophy wall
scripts/jobs.gd         the noticeboard's jobs
scripts/shop_ui.gd      the shop's counter: buy, sell, the noticeboard
scripts/radio_prop.gd   radio propagation: free space, knife-edge diffraction, forest, walls, reflections, 80 m ground and sky wave
scripts/receiver.gd     the rävjakt receiver: aerials, the measurement, the S-meter, bearings, the audio
scripts/receiver_overlay.gd the receiver's face: LCD, S-meter, compass tape
scripts/foxhunt.gd      the transmitters, their keying, where they are, and the story
scripts/note_ui.gd      letters and logbook pages, on paper
scripts/planet.gd       the planet: its shape, the moving chart, the ocean, the sky as you climb, the map out at sea
scripts/islands.gd      the islands round the world
scripts/continent.gd    Australia: streamed terrain, towns, highways, road trains, kangaroos
scripts/aus_cities.gd   Australia's cities grown out: streets, houses, parks, landmarks
scripts/aus_land.gd     Australia's landforms: islands, bays, the sights' shapes and colours
scripts/aus_sights.gd   Australia's sights (meshes, names) and its wildlife
scripts/aus_traffic.gd  Australia's traffic, boats, surfers, birds, planes, signs, Big Things
scripts/shipping.gd     ships on the planet's sea lanes
scripts/loading_screen.gd the loading screen
scripts/skydiver.gd     freefall, the parachute, the ejection seat, tumbling out of a car
scripts/kaboom.gd       explosions: fireball, smoke, debris, shock ring, the boom
scripts/mesh_tiler.gd   cuts the huge merged meshes into tiles, so less is drawn
scripts/airliners.gd    747s on the airways round the planet, and the jumbo model they share
scripts/airport_traffic.gd the jumbos landing at and taking off from Småland Airport
scripts/road_train.gd   the drivable road train's models (its trailers follow in car_fleet.gd)
scripts/airport.gd      Småland Airport: runway, taxiway, apron, terminal, tower, hangar
scripts/jumbo.gd        the 747: model, flight model, fly-by-wire, autopilot and autothrottle
scripts/jumbo_cockpit.gd the 747's flight deck: displays, mode control panel, overhead, pedestal
shaders/ocean.gdshader  the planet's ocean, laid onto the curved surface
scripts/alien_cockpit.gd  the alien craft's inside: flesh, orbs, crystal, glyphs, eye, heart
scripts/landmarks.gd    the landmarks, the northern lights
scripts/norway.gd       Norway: terrain, fjords, roads, villages, farms, waterfalls, Reinvik, Sápmi
scripts/archipelago.gd  the eastern islands: terrain, bridges, old town, funfair, village, red cabins, lighthouse, ferry route
scripts/boat.gd         speedboat and ferry: hulls, boat physics, autopilot and timetable
scripts/speedboat_cockpit.gd the speedboat helm
scripts/helicopter.gd   helicopter model, flight model, exterior lights
scripts/heli_cockpit.gd the helicopter cockpit: instruments, switches, controls and engine start
scripts/cessna.gd       Cessna 172 model and flight model (lift, drag, stall, ground roll)
scripts/cessna_cockpit.gd the Cessna cockpit, engine and fuel systems
scripts/pause_menu.gd   Esc menu: world map with fast travel, settings, controls
scripts/cockpit_kit.gd  shared pieces for clickable cockpits: switches, knobs, gauges, picking
scripts/time_of_day.gd  Dusk / Night / Day presets, eased between
scripts/hud.gd          street signs, heading, minimap, hint, intro card
scripts/rng.gd          Mulberry32, same generator as the web version
shaders/city.gdshader   vertex-coloured surfaces with world-space wear and wall grime
shaders/sky.gdshader    gradient sky, sun glow, stars, cirrus and cumulus
scripts/flora.gd        the card trees: trunks, branch and leaf cards, near and far versions
scripts/grass.gd        grass tufts round the camera, built cell by cell
shaders/terrain.gdshader the open ground: grass patches, rock, snow, detail fading with distance
shaders/foliage.gdshader leaf and needle cards (wind, light through the leaves)
shaders/bark.gdshader   trunks
shaders/grass.gdshader  grass tufts
shaders/water.gdshader  waves and reflections
shaders/post.gdshader   the camera look over the 3D view
tools/flora/make_textures.py paints assets/flora/foliage.png and bark.png
scripts/props.gd        garden and roadside props (grills, trampolines, bikes, bales...)
scripts/signs.gd        shop and road signs from one atlas
scripts/meadow.gd       wild flowers: lupins, cow parsley, buttercups on verges and meadows
scripts/people.gd       pedestrians and cyclists round the camera
shaders/people.gdshader their walk and their clothes
shaders/sign.gdshader   the signs (lit at night)
tools/signs/make_signs.py paints assets/signs/signs.png and data/signs.json
shaders/attitude.gdshader    the attitude indicator's moving horizon
shaders/lit_window.gdshader  village windows and lamps that glow at night
```

## Screenshot helper

`godot --path . -- --shot out.png [--time Day|Dusk|Night] [--at X Z YAW] [--drive] [--autodrive] [--chase] [--look PITCH YAW] [--selftest] [--heliat X Z Y YAW] [--heli] [--fly] [--cockpit] [--helitest] [--plane] [--planetest] [--menu map|settings|controls] [--boat] [--boattest] [--ferry] [--ferrytest] [--cam X Y Z YAW PITCH] [--cams FILE] [--roadpts]` (a `--cams` line can end with a time of day and a time in the airport traffic's loop, in seconds)
renders for a few seconds, saves a PNG and quits. `--selftest` presses every cabin control and runs
a start-up and drive-away, printing the result. `--norwaytest` checks every Norwegian road (grade, ground, obstacles) and `--norwaydrive`
lets a robot driver go from Midtown along the E16 and over Trollvegen into Finland.
`--jettest` flies the VX-1 by script (hover, transition, flight, back to hover); `--jet [--cabview]` puts you in it.
`--alien [--fly [--warp]] [--cockpit]` puts you in the alien craft (and flies it out of the hangar, into warp).
`--abducttest` beams up a flock on Gotland and delivers it; `--fishtest` catches a fish at sea, in a lake and through the ice.
`--rocket [--fly]` puts you in Nordstjärnan; `--rockettest` flies it from the pad to space, across to the Moon and lands it there; `--spacetest` takes the alien craft up, to the Moon, off it and home; `--space` / `--moon` put it there.
`--rangetest` shoots every plate on Skjutbanan with and without the dial; `--hunttest` stalks and shoots one of each species and field-dresses it; `--scopeshot`, `--rfshot`, `--cabinshot`, `--cabinout`, `--shopshot`, `--boardshot`, `--invshot`, `--zoo`, `--towershot N` and `--towerview N` set up pictures of the hunting life. `--radiotest` sweeps the aerial round every transmitter from rings of points out to 2.6 km and reports what's heard and how far the loudest bearing is from the truth (day and night); `--foxtest` walks the whole rävjakt story in order; `--radioshot`, `--radiomap` and `--foxshot ID` set up pictures.
`--ausshot LON LAT ALT YAW PITCH` puts a camera over Australia (by real longitude and latitude; yaw 0 looks north) and waits for the land to finish building; `--ausshots FILE` renders a list of them in one run (lines of `lon lat alt yaw pitch name`, or `ship K SIDE UP name`, `boat K SOUTH UP PITCH name`, `hwcar K SOUTH UP PITCH name` to find a ship, a harbour boat or a highway car, `liner K BACK SIDE UP name` beside an airliner, `auslook K SIDE name` from the ground looking up at one, `road RI S UP PITCH name` on highway RI, S metres along, looking down the road, `stats name` for the triangles, draw calls and frame time of the view before it); `--austruck` brings a road train to the camera; `--austravel NAME [--auswalk] [--ausprobe]` fast-travels there; `--ausrally [--keep]` takes the rally car there, drives it into the desert by script and brings it home (`--keep` stays for a picture); `--groundbench` times a ground lookup at home, at sea and on the continent.
`--jumbo [--fly] [--cockpit]` puts you in the 747 (in the air on autopilot with --fly); `--jumbotest` takes off from 09, flies the autopilot to a heading, a height and a speed, lets go with the stabiliser, flies an approach to 27 and lands. `--airtest` checks the airport traffic's loop and that its two jumbos never meet on the ground, and lists the airliners. `--sighttest` checks the islands rise from the sea, the bays are water and the sights stand where they should. `--austrucktest` drives the road train out of Alice Springs and round a corner, and checks the buildings are solid.
`--planettest` flies the alien craft all the way round the world and home; `--jetout` takes the VX-1 flat out across the map's edge; `--planetshot RHO_KM PHI ALT YAW PITCH` puts a camera anywhere on the planet; `--islandwalk NAME` lands on an island and walks; `--rocketkeys` checks the rocket lifts off from the real key presses.
`--rally` puts you in the Ulv R4; `--rallytest` checks the armco keeps clear of the track and laps Skåneringen by robot.
`--traintest` drives the train over every line (Kuusijärvi, Österby, through the points to Fjordbu); `--train [--cabview] [--fly]` puts you in it.
`--nomap` skips drawing the world map. `--bridgetest` walks every bridge and reports anywhere you'd be stopped. `--ferrytest` runs the timetable for 40 minutes
and reports every call and any time the hull touches land. `--cam` fixes the camera for aerial shots; `--cams FILE` renders a list of them in one run (lines of `name x y z yaw pitch [time]`, saved as `name.png` beside the `--shot` path). `--roadpts` prints every road's line, for placing cameras. Useful for checking changes without playing.

## Notes

- Collision is custom (axis-aligned boxes on a grid) rather than physics bodies, matching the web
  version and letting you step up curbs. Swap in `CharacterBody3D` + `StaticBody3D` if you want
  Godot physics later; `CityBuilder` already knows every box it adds.
- Fuel slowly runs down; refill at Huoltoasema north of the city or Fjordbu Bensin in Norway.
- Shop signs show a block pattern instead of lettered words (Godot's `Image` cannot draw text).

## Fjell E4 — electric car and offline navigation

A modern electric fastback is parked near central København (the position prints as
`Fjell E4 at ...` at startup). Use the usual brake + I to power up, then S + E
three times for D or once for R, then release S and press W to move in that gear.
The electronic parking brake releases automatically when accelerating from rest in D/R,
or can be toggled manually with P. It starts silently,
has regenerative lift-off/braking and a simplified battery state. Charging
stations and real vehicle-specific battery physics aren't implemented yet.

The digital driver instrument shows speed, gear, remaining charge and READY.
The in-dash screen has three pages: MAP, CAMERA and VEHICLE. Look at a screen
tab and click, as with the aircraft displays. The map follows the actual car
and highlights the graph's route; DEST buttons choose a mapped town, ROUTE
starts guidance (right-click cancels), right-click MAP changes scale. Selecting
reverse automatically opens the live rear camera; leaving reverse returns to
the map if the camera is still selected. Camera rendering is restricted to that
page while driving in cockpit view.

The device-neutral `scripts/navigation_service.gd` holds position, destination,
path, remaining distance and turn guidance; `navigation_map.gd` draws it with
an optional shared world texture. A future phone can instantiate the same
service and view without referencing CarInterior or the EV. Navigation uses
real road lengths and graph links, not direct lines between destinations. It
does not invent ferry routes, supports the currently mapped Danish and southern
Swedish roads, and reports missing coverage elsewhere. The car is deliberately
a test bed rather than a full EV simulator.

Run `godot --path . -- --ev` to enter the test car directly with a Skagen route.
For a screenshot: `godot --path . -- --shot /tmp/ev.png --ev` (add
`--ev-camera` or `--ev-info` to exercise the other pages).
Regression checks: `godot --headless --path . --script res://tools/check_ev_navigation.gd`
and `godot --headless --path . --script res://tools/check_scandinavian_roads.gd`.
