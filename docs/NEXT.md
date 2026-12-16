# Next up (notes from 14 Dec 2026)

In this order:

## 1. Implement Iceland, from the sketch — DONE 15 Dec 2026

Built (see README, "Iceland"). Left over for a later pass: Seljalandsfoss and Skógafoss are
weak (the old sea cliff and the river profile don't line up yet; no walking behind the fall);
the Blue Lagoon isn't swimmable yet; Keflavík has no airport (Reykjanes is too narrow at this
scale: the airstrip is at Hella); the rivers are carved wide so the 10 m grid can draw them.

The original notes:

- The sketch: docs/iceland_sketch.png (made by docs/iceland_sketch.py). About 5 x 3.2 km, NW of
  Norway and Skagen (x -9300..-4300, z -5450..-2250); the world and the planet's flat disc grow to
  fit (D0 about 9.6 km). Made offline like Denmark: tools/iceland_gen.py + iceland_plan.py,
  IcelandLand extends NorwayLand (its fjord code), map cache regenerated.
- Ground: green coastal lowland (hay meadows, farms, horses, sheep), moss on lava (Reykjanes,
  Eldhraun), highland desert (gravel, lava, cairns), black sand on the south coast, the ice caps
  (Vatnajökull, Langjökull, Hofsjökull, Mýrdalsjökull), fjords in the Westfjords and East Fjords.
  Nearly treeless: it should be the cheapest region to draw.
- Places: Reykjavík (Hallgrímskirkja, Harpa, corrugated-iron houses, the harbour, the Sun
  Voyager), Keflavík airport, Akureyri, Ísafjörður, Siglufjörður, Húsavík, Seyðisfjörður, Höfn,
  Vík, Djúpivogur, Grindavík, Heimaey, Grímsey.
- Sights: Geysir and Strokkur (erupting every few minutes), Gullfoss, Þingvellir rift, Blue
  Lagoon (swimmable), Fagradalsfjall erupting (lava glow at night), Hekla, Seljalandsfoss (walk
  behind it), Skógafoss, Reynisfjara basalt, Jökulsárlón with icebergs drifting out to Diamond
  Beach, Kirkjufell, Hvítserkur, Dettifoss, Goðafoss, Mývatn steam vents and mud pots,
  Landmannalaugar, Látrabjarg puffins, Glaumbær turf farm, the DC-3 wreck, Hveragerði
  greenhouses, the power plant's steam pipes, northern lights at night.
- Roads: Route 1 (the Ring Road) round the island, single-lane bridges; F-roads over the highlands
  (Kjölur, Sprengisandur) with river fords.
- Open decisions: the size (as sketched, or smaller so the map grows less); does Fagradalsfjall
  erupt all the time or only some days.
- Use our own models (Iceland is the first region built from them): assets/models/iceland/, made
  in Blender by tools/models/iceland/iceland.py and iceland2.py (`pip install bpy`), loaded with
  ModelLib.asset() and ModelLib.asset_mat(); `--assetview` lines them all up. 28 so far: horses x3,
  sheep x2, puffin, humpback, mossy/bare lava boulders, basalt columns, geyser rim, icebergs,
  cairn, stockfish rack, turf houses, corrugated-iron houses x4, Hallgrímskirkja, Sun Voyager,
  fishing boat x2, DC-3 wreck, lupines. Weak spots for another pass: lupines, Hallgrímskirkja's
  front windows, the DC-3 (too clean), the horses. Turn off auto LODs in each .glb.import.

## 2. Iceland's vehicles — DONE 15 Dec 2026

Built (see README, "Iceland's vehicles"). Left over: no flyable Icelandic jet. Hella's strip is
520 m, so a real Keflavík with a 2 km runway on Reykjanes would have to come first, then a 757 for
the jumbo's flight model. The airliner on the airways stands in until then. The Norröna berths at
Seyðisfjörður's fjord mouth, not up the fjord: the fjord would need carving through the town's
terrain. The sheep round-up is the only job with the horses so far.

The original list:

- Super Jeep (38" tyres, snorkel) for the F-roads and river fords (deep water stalls a normal car).
- Icelandic horse, rideable, with the tölt gait; sheep round-ups.
- Fishing boat (the trilla model) from the villages; whale-watching boat out of Húsavík (with
  the humpback).
- Norröna: the big ferry Hirtshals/Skagen to Seyðisfjörður.
- Amphibious boat at Jökulsárlón, the coast guard helicopter, a snowmobile on Vatnajökull (the
  existing one recoloured), Reykjavík's yellow bus, an Icelandair jet at Keflavík.

### 2b. Interiors — DONE 16 Dec 2026

The trilla and the whale boat were rebuilt in Blender (tools/models/iceland/trilla.py) with a
deck, bulwarks and a hollow wheelhouse with its furniture and the deck clutter. The wheelhouse's
instruments are in trilla_cockpit.gd: wheel, gauges, compass, throttle, plotter, sounder, VHF,
rudder indicator and lights. The Super Jeep and Strætó got their own cabins (cab_kits.gd) instead
of the sedan's. So step 3's Blender work for the fishing boat is done. The deck is laid out as
step 3 needs it: tubs to port, the hauler's place to starboard just aft of the wheelhouse, the net
bin and roller at the stern. The VHF has channels but no traffic yet; that comes with step 3.

### Hrafnsnes and the XF-41 Nightjar — DONE 16 Dec 2026

A US experimental flight station on the north coast east of Húsavík (hrafnsnes.gd) with a
prototype stealth fighter (xf41.gd, xf41_cockpit.gd, the model in tools/models/xf41/xf41.py), a
holographic target range and the Raven Run. See the README. Left for later: no taxi
lights/signs; the hangar's doors don't open further; the targets don't move about; the
Raven Run's best time isn't saved between sessions; the XF-41 could later be a place you
walk round (step 3). Noticed: the amphibious boat now bumps a wall 5 m out in --istest; this
came with the field-stops commit (a617498), not with Hrafnsnes.

## 3. Moving around on other vehicles

Generalise the ferry's walk-on-deck (main.gd: on_ferry, ferry_local, deck_ok) into one system:
- You move in the vehicle's own frame; it carries you as it moves, turns, rolls and pitches.
- Each vehicle declares where you can walk (deck outline, floors, steps), what blocks you (walls,
  rails, mast, winch) and its stations.
- F at the helm seat sits you down and locks you there with the controls; F again stands you up
  on board. Nobody at the helm: throttle and rudder stay as left, it keeps going (circles if the
  wheel is over, runs aground, carries on without you if you jump off).
- The fishing boat first: hold a key at the winch to haul the nets (the boat slows and leans,
  the catch fills the crates, sell it in the village; ties into the existing fishing); throw a
  line to moor; shoot nets over the stern; VHF radio, a plotter with depth soundings.
- Blender makes the deck, cabin, wheelhouse interior and the clutter (ropes, nets, buoys, crates,
  oilskins); Godot the clickable controls (CockpitKit), the winch, the walk outlines.
- Then: the Norröna's decks on the crossing to Iceland, the train's coaches while it runs, the
  747's cabin.

## Parked

- Space: gravity and air that fade with height for everything that flies, a real Moon about
  300 km out at a sixth of a g (Månbas Ett reused, the old space.gd teleport retired), then an
  orbit display, EVA, more small worlds. Open: how far out, and does the Moon orbit. (A reminder
  is set for Mon 21 Dec.)
- Replace Denmark's old box-built black farm bales with the Blender bale model.
