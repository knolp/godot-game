"""Åbo (Turku) grown era by era on the east coast of the game's Finland.

The real Turku turned a quarter: the Aura flows from inland in the north-west to the archipelago in
the south-east (in Turku it flows to the south-west). So what lies east of the river in Turku lies
north of it here (the cathedral, Vartiovuori, Luostarinmäki), the west bank is the south bank (the
market square, the castle at the mouth), Ruissalo lies south of the harbour, Hirvensalo east of the
mouth. Coordinates are the game's: x east, z south.
"""
import math, sys
import numpy as np
from matplotlib.path import Path
from PIL import Image
sys.path.insert(0, ".")
import towngrow as T
from towngrow import v, L, unit, rot, rect, centroid, inside, wander, chaikin, resample, point_on, length

BOUNDS = (300.0, 1500.0, -1380.0, -430.0)
T.setup(BOUNDS, 1229)              # Koroinen, the bishop's seat, first mentioned
X0, X1, Z0, Z1 = BOUNDS
R = T.R

# ------------------------------------------------------------------ the land and the sea
# the sea from the game's own map (4 m cells), scaled to the plan's 2 m cells
sea4 = np.load("./turku_sea4.npy")
sea = np.asarray(Image.fromarray((sea4 * 255).astype(np.uint8)).resize((T.W, T.H), Image.BILINEAR)) > 127
T.mark_water(mask=sea)
# the islands: Ruissalo south of the harbour, Hirvensalo east of the mouth
def island(c, rx, rz, ang, seed, n=70):
    rr = np.random.RandomState(seed)
    ph = rr.rand(3) * 6.28
    out = []
    for a in np.linspace(0, 2 * math.pi, n, endpoint=False):
        w = 1 + 0.12 * math.sin(2 * a + ph[0]) + 0.07 * math.sin(3 * a + ph[1]) + 0.04 * math.sin(5 * a + ph[2])
        q = rot((math.cos(a) * rx * w, math.sin(a) * rz * w), ang)
        out.append((c[0] + q[0], c[1] + q[1]))
    return out
RUISSALO = island((1040, -640), 230, 62, math.radians(-38), 3)
HIRVENSALO = island((1250, -790), 150, 95, math.radians(-15), 7)
for isl in (RUISSALO, HIRVENSALO): T.unmark_water(isl)
# the Aura, from inland to its mouth
AURA = wander([(300, -1188), (380, -1152), (440, -1108), (500, -1072), (575, -1040), (650, -1004), (720, -962), (790, -922),
               (860, -884), (920, -852), (975, -826), (1030, -800)], 5.0, 11)
AURA_W = 20.0
T.mark_water(line=AURA, width=AURA_W)
# hills (for the sketch's shading and for the game to raise later)
HILLS = {"Unikankare": ((705, -1040), 55), "Vartiovuori": ((790, -1060), 50), "Luostarinmäki": ((868, -1012), 42),
         "Kakolanmäki": ((880, -760), 40), "Samppalinna": ((620, -930), 38)}

# the region's roads already there (north.gd): the lane east from Kuusijärvi ends at (235,-1000),
# the airfield road crosses the plan's north-west corner
AIRFIELD_RD = [(300, -1280), (430, -1330), (505, -1348)]
def river_side(p):
    """+1 north of the Aura, -1 south of it (by the nearest stretch)"""
    best, s = 1e9, 1
    for a, b in zip(AURA, AURA[1:]):
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        d = L(v(m, p))
        if d < best:
            best = d
            t = v(a, b)
            s = 1 if (t[0] * (p[1] - a[1]) - t[1] * (p[0] - a[0])) < 0 else -1
    return s

ev = T.ev; lab = T.lab
old = {}

# ---- 1150: Koroinen, a trading place at the bend
ERA = 1150
ev(ERA, "Koroinen", "En handelsplats på udden där Aura gör en krök. Gårdar längs\nåsarna, vägar mot Tavastland i väster och längs kusten.")
FORD_S, FORD_N = (705.0, -952.0), (690.0, -985.0)
old["häme"] = T.add_road(wander([(302, -1000), (400, -1004), (500, -1012), (590, -996), (650, -975), FORD_S], 5, 21), 4.0, "old", ERA)
old["kust"] = T.add_road(wander([FORD_S, (712, -900), (720, -830), (700, -760), (660, -660), (620, -560), (590, -470), (576, -432)], 6, 22), 4.0, "old", ERA)
old["norr"] = T.add_road(wander([FORD_N, (668, -1060), (640, -1140), (612, -1230), (600, -1300), (595, -1378)], 6, 23), 4.0, "old", ERA)
old["öster"] = T.add_road(wander([FORD_N, (760, -985), (840, -970), (930, -985), (1020, -1020), (1100, -1060), (1170, -1100)], 6, 24), 4.0, "old", ERA)
old["slott"] = T.add_road(wander([FORD_S, (780, -910), (860, -860), (920, -820)], 3, 25), 4.0, "old", ERA)
T.add_road([FORD_S, FORD_N], 4.0, "ford", ERA, demolish=False)
KOROINEN = (468.0, -1132.0)
T.big((452, -1150), 0.6, 14, 7, ERA, "church")
for c in [(500, -1170), (420, -1120), (560, -1095), (610, -1000), (650, -945), (740, -1010), (560, -1150)]:
    T.farm(c, ERA)
lab(KOROINEN, "Koroinen", ERA)

# ---- 1300: the cathedral on Unikankare, the castle at the mouth
ERA = 1300
ev(ERA, "Domkyrkan och slottet", "Biskopen flyttar till kullen Unikankare; domkyrkan byggs där och\nkaupunki växer kring torget nedanför. Vid åmynningen byggs\nslottet till skydd för hamnen.")
CDX, CDZ = 705.0, -1040.0
ang_c = math.radians(-60)       # the nave runs east-west in Turku: here a quarter turned
u = (math.cos(ang_c), math.sin(ang_c))
T.demolish_in([(CDX - 70, CDZ - 70), (CDX + 70, CDZ - 70), (CDX + 70, CDZ + 70), (CDX - 70, CDZ + 70)], ERA)
T.add_bld(rect((CDX, CDZ), u, 78, 22), ERA, "cathedral", force=True)
T.add_bld(rect((CDX + u[0] * 4, CDZ + u[1] * 4), (-u[1], u[0]), 40, 14), ERA, "cathedral", force=True)
T.add_bld(rect((CDX - u[0] * 46, CDZ - u[1] * 46), u, 15, 15), ERA, "cathedral", force=True)   # the west tower
lab((CDX + 30, CDZ - 55), "Tuomiokirkko", ERA, "landmark")
CASTLE = (955.0, -790.0)
ang_k = math.radians(30)
T.demolish_in(rect(CASTLE, (math.cos(ang_k), math.sin(ang_k)), 90, 50), ERA)
T.add_bld(rect(CASTLE, (math.cos(ang_k), math.sin(ang_k)), 62, 22), ERA, "castle", force=True)
T.add_bld(rect((CASTLE[0] - 30, CASTLE[1] - 10), (math.cos(ang_k), math.sin(ang_k)), 18, 30), ERA, "castle", force=True)
lab((CASTLE[0] + 10, CASTLE[1] + 40), "Turun linna", ERA, "landmark")
for r in T.roads:
    if r["kind"] == "ford": r["kind"] = "bridge"; r["w"] = 7.0
TORG = [(660, -1006), (705, -1002), (712, -982), (668, -990)]
T.reserve(TORG, "square", ERA, "Vanha Suurtori")
near_core = ((690.0, -1000.0), 210.0)
for nm in ("norr", "öster"):
    T.frontage(old[nm], ERA, "wood", w=(6, 9), d=(8, 12), gap=(0.5, 2.5), prob=0.9, near=near_core)
T.frontage(old["häme"], ERA, "wood", w=(6, 9), d=(8, 11), gap=(1, 3), prob=0.8, near=(FORD_S, 160))
lanes = T.sprout([old["norr"], old["öster"]], 14, ERA, near=(FORD_N, 190), maxlen=110, turn=0.16,
                 bkind="wood", w=(6, 9), d=(7, 10), gap=(1, 3), prob=0.85)
T.sprout(lanes, 6, ERA, near=(FORD_N, 200), maxlen=70, turn=0.18, bkind="wood", w=(6, 9), d=(7, 10), gap=(1, 3), prob=0.8)
lab((690, -1000), "Suurtori", ERA, gone=1828)

# ---- 1500: a Hansa town; Aninkainen across the river
ERA = 1500
ev(ERA, "Hansastaden", "Tyska köpmän, stenhus vid torget. Staden växer över ån:\nAninkainen på södra stranden, hantverkare längs vägarna.")
T.frontage(old["häme"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(1, 4), prob=0.85, s0=0, s1=520)
T.frontage(old["kust"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 5), prob=0.75, s0=0, s1=160)
T.frontage(old["slott"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(2, 5), prob=0.75, s0=0, s1=200)
T.frontage(old["öster"], ERA, "wood", w=(7, 10), d=(7, 10), gap=(1, 4), prob=0.8, s0=0, s1=330)
T.sprout([old["häme"], old["kust"], old["slott"]], 10, ERA, near=(FORD_S, 240), maxlen=90, turn=0.15,
         bkind="wood", w=(6, 9), d=(7, 9), gap=(1, 3), prob=0.85)
lab((640, -950), "Aninkainen", ERA)

# ---- 1640: the Academy
ERA = 1640
ev(ERA, "Akademien", "Kungliga Akademien i Åbo grundas bredvid domkyrkan.\nStaden når ut längs vägarna, Luostarinmäki byggs på backen öster om kyrkan.")
T.big((CDX - 40, CDZ + 35), ang_c, 44, 14, ERA, "academy", pad=0.5, force=True)
LUOSTARI = [(830, -1050), (900, -1050), (912, -995), (880, -965), (830, -975)]
T.demolish_in(LUOSTARI, ERA)
lu_rd = T.add_road(wander([(828, -1012), (870, -1022), (910, -1010)], 2, 31), 4.0, "lane", ERA, demolish=True)
lu_rd2 = T.add_road(wander([(850, -1048), (858, -1012), (865, -975)], 2, 32), 4.0, "lane", ERA, demolish=True)
for r_ in (lu_rd, lu_rd2):
    T.frontage(r_, ERA, "wood_old", w=(7, 10), d=(6, 8), gap=(0.3, 1.5), setback=(0.5, 1.0), prob=0.95, region=LUOSTARI, pad=0.0)
# the craftsmen's yards: little houses round small courtyards, packed on the slope
for gx in range(838, 905, 13):
    for gz in range(-1046, -970, 12):
        c = (gx + R.uniform(-2, 2), gz + R.uniform(-2, 2))
        if inside(LUOSTARI, c) and R.random() < 0.7:
            T.add_bld(rect(c, rot((1, 0), R.gauss(0.2, 0.08)), R.uniform(6, 9), R.uniform(5, 7)), ERA, "wood_old", pad=0.0)
lab((868, -1062), "Luostarinmäki", ERA)

# ---- 1827: the Great Fire, Engel's grid
ERA = 1828
ev(ERA, "Turun palo", "Den stora branden 1827 förstör nästan hela staden. Engel ritar\nen ny: breda gator i rutnät på båda stränderna, esplanader som\nbrandgator, ett nytt torg söder om ån. Luostarinmäki klarar sig.")
BURN = [(560, -1110), (760, -1110), (830, -1060), (830, -960), (900, -880), (900, -820), (700, -820), (560, -940)]
for k, b in enumerate(T.blds):
    if b["gone"] is None and b["kind"] in ("wood", "farm") and inside(BURN, centroid(b["pts"])) and not inside(LUOSTARI, centroid(b["pts"])):
        T.remove_bld(k, ERA)
T.res_m[T.cells(TORG)] = False
T.parks[:] = [p for p in T.parks if p["name"] != "Vanha Suurtori"]
GANG = math.radians(30)          # Engel's streets run with the river
def band(x0, x1, d0, d1, side):
    """the land between d0 and d1 metres from the Aura's centre, on one side (+1 north), x0..x1"""
    pts = [q for q in resample(AURA, 6.0) if x0 <= q[0] <= x1]
    def off(k, d):
        a = pts[max(k - 1, 0)]; b = pts[min(k + 1, len(pts) - 1)]
        t = unit(v(a, b)); n = (t[1], -t[0])          # points north (-z) for a river flowing east-south-east
        return (pts[k][0] + n[0] * d * side, pts[k][1] + n[1] * d * side)
    return [off(k, d0) for k in range(len(pts))] + [off(k, d1) for k in reversed(range(len(pts)))]
# south bank: the new centre with Kauppatori
S_REG = band(560, 905, 16, 200, -1)
s_blocks = T.grid((700.0, -930.0), GANG, 62, 50, S_REG, ERA, street_w=11.0)
uG = (math.cos(GANG), math.sin(GANG))
KTORI = None
for b in s_blocks:
    if KTORI is None or L(v(b["c"], (735, -900))) < L(v(KTORI["c"], (735, -900))): KTORI = b
T.reserve(rect(KTORI["c"], uG, KTORI["w"], KTORI["h"]), "square", ERA, "Kauppatori")
lab(KTORI["c"], "Kauppatori", ERA)
# the esplanade: a block row kept as a tree-lined firebreak
ESPL = [b for b in s_blocks if b is not KTORI and abs((b["c"][0] - 700) * -uG[1] + (b["c"][1] + 930) * uG[0] - 50 * 1.5) < 20]
ESPL = sorted(ESPL, key=lambda b: L(v(b["c"], KTORI["c"])))[:2]
for b in ESPL: T.reserve(rect(b["c"], uG, b["w"], b["h"]), "park", ERA, "Esplanadi")
for b in s_blocks:
    if b is KTORI or b in ESPL: continue
    T.block_houses(b, ERA, "wood", depth=(9, 12), style="wood")
# north bank, round the cathedral hill
N_REG = band(560, 812, 16, 175, 1)
CATH_ZONE = [(CDX - 75, CDZ - 60), (CDX + 60, CDZ - 75), (CDX + 75, CDZ + 50), (CDX - 70, CDZ + 70)]
n_blocks = T.grid((700.0, -930.0), GANG, 62, 50, N_REG, ERA, street_w=11.0, cut=True,
                  skip=lambda i, j: False)
VARTIO = [(755, -1100), (825, -1090), (832, -1035), (790, -1015), (752, -1040)]
for b in n_blocks:
    if inside(CATH_ZONE, b["c"]) or inside(VARTIO, b["c"]) or inside(LUOSTARI, b["c"]): continue
    T.block_houses(b, ERA, "wood", depth=(9, 12), style="wood")
T.reserve(VARTIO, "park", ERA, "Vartiovuori")
# the grid stops at the cathedral hill and Vartiovuori: they keep their old paths and green slopes
T.cut_roads_in(CATH_ZONE, ERA, kinds=("street",))
T.cut_roads_in(VARTIO, ERA, kinds=("street",))
T.reserve(CATH_ZONE, "park", ERA, "Tuomiokirkkotori")
cp = T.add_road(wander([T.nearest_on(AURA, (CDX - 5, CDZ + 70))[0], (CDX + 10, CDZ + 40), (CDX + 40, CDZ + 10), (CDX + 70, CDZ - 30), (790, -1040)], 2, 33), 4.0, "lane", ERA, demolish=False)
T.big((792, -1060), ang_c, 22, 14, ERA, "observatory", pad=0.5)
lab((792, -1085), "Vartiovuori", ERA, "landmark")
T.reconnect(ERA, S_REG, 50)
T.reconnect(ERA, N_REG, 50)
lab((735, -870), "Keskusta", ERA)

# ---- 1876: the railway, the harbour, the shipyard
ERA = 1876
ev(ERA, "Järnvägen och hamnen", "Banan från Kuusijärvi når Åbo: stationen väster om centrum.\nHamnen växer vid slottet, varvet längs stranden i söder.")
RAIL = wander([(300, -942), (360, -948), (420, -955), (470, -960), (520, -962)], 1, 41)
T.add_road(RAIL, 9.0, "rail", ERA)
T.big((470, -978), math.radians(2), 46, 13, ERA, "station", force=True)
lab((470, -1000), "Turku C", ERA, "landmark")
# harbour quays and warehouses between the castle and the coast
HARB = [(900, -770), (960, -760), (985, -740), (950, -700), (880, -700), (860, -735)]
quay = T.add_road(wander([(905, -820), (915, -770), (900, -720), (870, -705)], 2, 42), 9.0, "street", ERA)
T.frontage(quay, ERA, "industry", w=(28, 44), d=(16, 22), gap=(6, 12), setback=(6, 9), prob=0.95, jitter=0.02, sides=(1,))
for c, w, d, a in [((825, -712), 60, 22, -0.1), ((770, -705), 46, 20, -0.25)]:
    T.big(c, a, w, d, ERA, "industry", pad=1.0)
lab((800, -735), "Varvet", ERA)
T.frontage(old["häme"], ERA, "wood", w=(8, 11), d=(7, 9), gap=(3, 7), prob=0.6, s0=0, s1=280)

# ---- 1900: the stone city; Port Arthur and Martti; Ruissalo's villas
ERA = 1900
ev(ERA, "Stenstaden", "Jugend- och stenhus ersätter trähusen i centrum. Arbetarstadsdelarna\nPort Arthur och Martti byggs i trä söder om centrum, och sommarvillor\nväxer upp bland ekarna på Ruissalo.")
for b in s_blocks + n_blocks:
    if b is KTORI or b in ESPL or inside(CATH_ZONE, b["c"]) or inside(VARTIO, b["c"]) or inside(LUOSTARI, b["c"]): continue
    if L(v(b["c"], (735, -930))) < 230 and R.random() < 0.85:
        T.demolish_in(rect(b["c"], b["u"], b["w"] + 2, b["h"] + 2), ERA)
        T.block_houses(b, ERA, "stone", depth=(11, 14), style="stone")
# blocks of Engel's grid still empty after the fire get wooden town houses now
for b in s_blocks + n_blocks:
    if b is KTORI or b in ESPL or inside(CATH_ZONE, b["c"]) or inside(VARTIO, b["c"]) or inside(LUOSTARI, b["c"]): continue
    j_, i_ = T.cells(rect(b["c"], b["u"], b["w"], b["h"]))
    if not (T.bld_m[j_, i_] >= 0).any():
        T.block_houses(b, ERA, "wood_old", depth=(9, 11), style="wood")
PORTA = [(830, -808), (900, -812), (905, -790), (880, -745), (845, -740), (815, -770)]
pa_rd = T.add_road(wander([(820, -800), (850, -775), (880, -760)], 2, 51), 5.0, "street", ERA, demolish=True)
T.suburb(PORTA, ERA, "wood_old", [(pa_rd["pts"][0], math.radians(70))], spacing=40, turn=0.05, cw=5.0, sw=4.5,
         lot=dict(w=(9, 12), d=(8, 10), gap=(2, 4), setback=(2, 3), prob=0.95, jitter=0.05), max_streets=10)
lab((865, -790), "Port Arthur", ERA)
MARTTI = [(640, -850), (720, -830), (790, -800), (770, -740), (700, -720), (650, -760)]
p_, _ = T.nearest_on(old["kust"]["pts"], (710, -800))
T.suburb(MARTTI, ERA, "wood_old", [(p_, math.radians(20)), (p_, math.radians(200))], spacing=46, turn=0.05,
         lot=dict(w=(9, 12), d=(8, 10), gap=(2, 5), setback=(3, 4), prob=0.95, jitter=0.06), max_streets=16)
lab((710, -770), "Martti", ERA)
# Ruissalo: a bridge from the shipyard shore, a road along the island, villas in the oaks
RU_BR = wander([(770, -690), (800, -668)], 0, 52)
T.add_road(RU_BR, 6.0, "bridge", ERA, demolish=False)
ru_rd = T.add_road(wander([(800, -668), (870, -640), (960, -615), (1050, -632), (1140, -680), (1210, -735)], 5, 53), 5.0, "street", ERA, demolish=True)
T.frontage(ru_rd, ERA, "villa_old", w=(11, 14), d=(10, 13), gap=(22, 40), setback=(10, 16), prob=0.8, region=RUISSALO, jitter=0.2)
T.reserve([q for q in RUISSALO], "oakforest", ERA, "Ruissalo")
lab((1040, -600), "Ruissalo", ERA)

# ---- 1950: frontline veterans' houses (rintamamiestalot)
ERA = 1950
ev(ERA, "Rintamamiestalot", "Efter kriget får veteraner och evakuerade egna tomter: små\nhalvtvåvånings trähus i rader på Nummi och vid Hämeentie.")
NUMMI = [(840, -1150), (980, -1150), (1100, -1120), (1120, -1060), (1000, -1030), (900, -1040), (845, -1080)]
p_, _ = T.nearest_on(old["öster"]["pts"], (960, -1000))
T.suburb(NUMMI, ERA, "rintama", [(p_, -math.pi / 2 - 0.2)], spacing=56, turn=0.04,
         lot=dict(w=(8, 10), d=(8, 10), gap=(6, 10), setback=(5, 7), prob=0.95, jitter=0.03))
lab((980, -1100), "Nummi", ERA)
HAME_W = [(305, -985), (470, -985), (520, -930), (500, -860), (380, -860), (305, -900)]
p_, _ = T.nearest_on(old["häme"]["pts"], (380, -1004))
T.suburb(HAME_W, ERA, "rintama", [(p_, math.pi / 2)], spacing=56, turn=0.04,
         lot=dict(w=(8, 10), d=(8, 10), gap=(6, 10), setback=(5, 7), prob=0.95, jitter=0.03))
lab((420, -900), "Pahaniemi", ERA)

# ---- 1972: the concrete suburbs Varissuo and Runosmäki
ERA = 1972
ev(ERA, "Lähiöt", "Betongförorterna: Varissuo i norr runt sitt centrum med\npunkthus och lamellhus i skogen, Runosmäki i sydväst.\nEn ringled samlar trafiken.")
def lahio(cen, rx, rz, ang, era, name):
    ring = []
    for a in np.linspace(0, 2 * math.pi, 80, endpoint=False):
        rr = 1 + 0.08 * math.sin(2 * a + 0.6) + 0.05 * math.sin(3 * a + 1.9)
        q = rot((math.cos(a) * rx * rr, math.sin(a) * rz * rr), ang)
        ring.append((cen[0] + q[0], cen[1] + q[1]))
    T.demolish_in(ring, era)
    T.cut_roads_in(ring, era, kinds=("lane",))
    T.add_road(ring + [ring[0]], 9.0, "ring", era)
    T.big(cen, ang, 50, 30, era, "centrum", pad=0.5, force=True)
    for k in range(6):
        a = k / 6 * 2 * math.pi + 0.3
        q = rot((math.cos(a) * rx * 0.42, math.sin(a) * rz * 0.42), ang)
        T.big((cen[0] + q[0], cen[1] + q[1]), ang + a, 14, 14, era, "punkthus", pad=2.0)
    for rk, rad in enumerate((0.62, 0.82)):
        nk = (12, 16)[rk]
        for k in range(nk):
            a = k / nk * 2 * math.pi + rk * 0.2
            q = rot((math.cos(a) * rx * rad, math.sin(a) * rz * rad), ang)
            T.big((cen[0] + q[0], cen[1] + q[1]), ang + a + math.pi / 2 + (0 if (k + rk) % 3 else math.pi / 2), R.uniform(28, 40), 11, era, "lamell", pad=2.5)
    for a in (0.0, 1.57, 3.14, 4.71):
        p0 = rot((math.cos(a) * 30, math.sin(a) * 20), ang); p1 = rot((math.cos(a) * rx * 1.1, math.sin(a) * rz * 1.1), ang)
        T.roads.append(dict(pts=[(cen[0] + p0[0], cen[1] + p0[1]), (cen[0] + p1[0], cen[1] + p1[1])], w=3.0, kind="path", era=era, gone=None))
    lab((cen[0], cen[1] - rz - 18), name, era)
    return ring
var_ring = lahio((760, -1265), 120, 82, math.radians(-8), ERA, "Varissuo")
T.add_road(wander([T.nearest_on(var_ring, (640, -1200))[0], T.nearest_on(old["norr"]["pts"], (625, -1200))[0]], 2, 61), 7.0, "street", ERA)
run_ring = lahio((440, -770), 105, 75, math.radians(25), ERA, "Runosmäki")
T.add_road(wander([T.nearest_on(run_ring, (530, -760))[0], T.nearest_on(old["kust"]["pts"], (640, -680))[0]], 3, 62), 7.0, "street", ERA)
T.add_road(wander([T.nearest_on(run_ring, (450, -850))[0], T.nearest_on(old["häme"]["pts"], (450, -1006))[0]], 3, 63), 7.0, "street", ERA)

# ---- 1990: Hirvensalo's villas
ERA = 1990
ev(ERA, "Hirvensalo", "En bro över sundet öster om åmynningen; villorna sprider sig\növer ön Hirvensalo längs slingrande gator.")
HB = wander([(1135, -925), (1180, -870)], 0, 71)
T.add_road(HB, 7.0, "bridge", ERA, demolish=False)
hv_rd = T.add_road(wander([(1180, -870), (1220, -830), (1280, -800), (1340, -770), (1370, -730)], 4, 72), 6.0, "street", ERA, demolish=True)
T.suburb(HIRVENSALO, ERA, "villa", [(hv_rd["pts"][len(hv_rd["pts"]) // 2], math.radians(110)), (hv_rd["pts"][len(hv_rd["pts"]) // 3], math.radians(-80))],
         spacing=56, turn=0.06, lot=dict(w=(10, 13), d=(9, 11), gap=(5, 9), setback=(5, 7), prob=0.95, jitter=0.12), max_streets=18)
T.frontage(hv_rd, ERA, "villa", w=(10, 13), d=(9, 11), gap=(5, 9), setback=(5, 7), prob=0.9, region=HIRVENSALO, jitter=0.12)
lab((1260, -740), "Hirvensalo", ERA)

# ---- 2010: the ferry harbour, Linnanniemi, Kupittaa
ERA = 2010
ev(ERA, "Färjehamnen", "Färjorna till Stockholm lägger till vid den nya terminalen vid slottet.\nLinnanniemi får nya bostadskvarter, Kupittaa ett teknikcentrum,\noch Föri, den lilla färjan, går fortfarande över ån.")
T.big((960, -718), math.radians(30), 54, 20, ERA, "terminal", pad=0.5)
lab((985, -700), "Färjeterminal", ERA, "landmark")
LINN = [(905, -850), (960, -840), (990, -812), (985, -790), (930, -815)]
for k, (c, a) in enumerate([((935, -838), 30), ((962, -828), 30)]):
    T.big(c, math.radians(a), 26, 12, ERA, "flats", pad=0.5)
KUP = (700, -1160)
for k in range(4):
    T.big((KUP[0] + (k % 2) * 46, KUP[1] - (k // 2) * 34), math.radians(-8), 38, 18, ERA, "modern", pad=1.0)
lab((720, -1195), "Kupittaa", ERA)
T.frontage(old["norr"], ERA, "flats", w=(22, 30), d=(11, 13), gap=(6, 12), prob=0.5, s0=120, s1=300)
lab((905, -868), "Föri", ERA, "landmark")

# ------------------------------------------------------------------ trees, land cover, export
TR = np.random.RandomState(5)
def farmland(p):
    d = v((650, -1010), p); a = math.atan2(d[1], d[0])
    edge = 330 + 70 * math.sin(3 * a + 0.4) + 40 * math.sin(5 * a + 1.7)
    return L(d) < edge
trees = []
for k in range(26000):
    p = (TR.uniform(X0, X1), TR.uniform(Z0, Z1))
    c = T.at(p)
    if c is None or T.water[c]: continue
    oak = inside(RUISSALO, p)
    forest_res = any(pk["kind"] in ("oakforest",) and inside(pk["pts"], p) for pk in T.parks) if T.res_m[c] else False
    if T.res_m[c] and not forest_res: continue
    if not oak and farmland(p) and TR.rand() < 0.95: continue
    trees.append([round(p[0], 1), round(p[1], 1), int(T.touched[c]) if T.touched[c] < 9999 else None, round(TR.uniform(2.6, 4.2), 1)] + ([1] if oak else []))
for b in T.blds:
    if b["kind"] not in ("villa", "villa_old", "wood_old", "rintama", "lamell", "punkthus"): continue
    c = centroid(b["pts"])
    for _ in range(2):
        a = TR.uniform(0, 2 * math.pi); d = TR.uniform(9, 15)
        p = (c[0] + math.cos(a) * d, c[1] + math.sin(a) * d)
        cc = T.at(p)
        if cc is None or T.water[cc] or T.road_m[cc] or T.bld_m[cc] >= 0: continue
        trees.append([round(p[0], 1), round(p[1], 1), None, round(TR.uniform(2.2, 3.2), 1), b["era"], b["gone"]])
FM = [[1 if farmland((X0 + (i + 0.5) * 8, Z0 + (j + 0.5) * 8)) else 0 for i in range(int((X1 - X0) / 8))] for j in range(int((Z1 - Z0) / 8))]
WM = ["".join("1" if T.water[j, i] else "0" for i in range(0, T.W, 2)) for j in range(0, T.H, 2)]
T.export("./turku.json",
         dict(trees=trees, farm=FM, water4=WM, river=AURA, river_w=AURA_W, islands=[RUISSALO, HIRVENSALO], winter=True,
              hills={k: [list(c), r] for k, (c, r) in HILLS.items()}, title="ÅBO", subtitle="Planskiss · Finlands östkust, vid Auras mynning"))
alive = [b for b in T.blds if b["gone"] is None]
print("roads", len([r for r in T.roads if r["gone"] is None]), "buildings", len(alive))
for e in sorted(T.events):
    print(e, sum(1 for b in T.blds if T.alive(b, e)))
