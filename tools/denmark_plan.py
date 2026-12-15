"""Denmark's plan, drawn once here and baked into data/denmark.json by denmark_gen.py:

  - the roads: the E20 over the Öresund bridge, across Sjælland, over the Great Belt (Sprogø) and
    the Little Belt to Esbjerg; the E45 up Jylland to Skagen and south to the border; the E47 over
    Farø to Falster and Lolland; the west coast road behind the dunes; Fyn, Langeland, Møn, Stevns,
    Bornholm; cycle paths through the fields. Bridge decks are pinned to heights here.
  - Copenhagen: its streets (Strøget, the boulevards, the bridges over the harbour), its blocks cut
    from the land between them and lined with five- and six-storey facades, Nyhavn's gabled houses,
    the squares, parks and courtyards, the quays along every canal, the boat routes.
  - the towns: a little grid of streets round a square with the church, rows of townhouses.
  - the country: villages, farms, churches, windmills, wind turbines (some out at sea),
    lighthouses, bunkers in the west coast dunes, summer houses, harbours, the landmarks.

Needs numpy, shapely and scikit-image. Nothing here is random at run time: a fixed seed.
Coordinates are the game's (x east, z south), metres.
"""
import math
import random

import numpy as np
from shapely.geometry import LineString, MultiPolygon, Point, Polygon, box
from shapely.geometry.polygon import orient
from shapely.ops import unary_union
from skimage import measure

# name, x, z, radius, region, style
TOWNS = [
    ('København', -2330, 2600, 380, 'Sjælland', 'capital'),
    ('Odense', -4800, 3030, 160, 'Fyn', 'city'),
    ('Aarhus', -5620, 2200, 170, 'Jylland', 'city'),
    ('Aalborg', -6010, 1360, 140, 'Jylland', 'city'),
    ('Esbjerg', -6960, 3700, 140, 'Jylland', 'city'),
    ('Ribe', -6750, 4300, 80, 'Jylland', 'ribe'),
    ('Roskilde', -3000, 2385, 100, 'Sjælland', 'town'),
    ('Helsingør', -2275, 1810, 95, 'Sjælland', 'town'),
    ('Skagen', -5650, 480, 100, 'Jylland', 'skagen'),
    ('Rønne', 540, 4300, 85, 'Bornholm', 'bornholm'),
    ('Nyborg', -4390, 2975, 65, 'Fyn', 'town'),
    ('Korsør', -3735, 2985, 65, 'Sjælland', 'town'),
    ('Middelfart', -5200, 2960, 60, 'Fyn', 'town'),
    ('Fredericia', -5610, 2820, 75, 'Jylland', 'town'),
    ('Vejle', -5900, 2630, 75, 'Jylland', 'town'),
    ('Kolding', -6045, 3335, 85, 'Jylland', 'town'),
    ('Køge', -2470, 3050, 75, 'Sjælland', 'town'),
    ('Nykøbing F', -2760, 4000, 70, 'Falster', 'town'),
    ('Svendborg', -4640, 3440, 70, 'Fyn', 'harbour'),
    ('Ærøskøbing', -4790, 3820, 45, 'Ærø', 'aero'),
    ('Frederikshavn', -5700, 840, 75, 'Jylland', 'town'),
    ('Gilleleje', -2580, 1745, 50, 'Sjælland', 'harbour'),
    ('Stege', -2330, 3730, 45, 'Møn', 'village'),
    ('Rødby', -3300, 4370, 50, 'Lolland', 'village'),
    ('Viborg', -6300, 1950, 80, 'Jylland', 'town'),
    ('Silkeborg', -6050, 2360, 75, 'Jylland', 'town'),
    ('Ringkøbing', -6830, 3020, 55, 'Jylland', 'village'),
    ('Hvide Sande', -7070, 3080, 40, 'Jylland', 'harbour'),
    ('Gudhjem', 1060, 4110, 40, 'Bornholm', 'bornholm'),
    ('Svaneke', 1170, 4320, 40, 'Bornholm', 'bornholm'),
    ('Løkken', -6640, 960, 45, 'Jylland', 'village'),
    ('Billund', -6300, 3060, 45, 'Jylland', 'village'),
]

CPH_Y = 1.7
CB = (-2720.0, 2260.0, -1860.0, 2980.0)

# ------------------------------------------------------------------ palettes (hex)
CPH_WALLS = [0xe0b060, 0xd8a050, 0xc8642e, 0xe8d8b8, 0xf0ece4, 0xb84a3a, 0x9ab0b8, 0xd8c090, 0xb87858,
             0x8a5040, 0xe8c8a0, 0xf2e2a0, 0xd0d4cc, 0xa86848, 0xe6cfa0]
NYHAVN_WALLS = [0xf2c230, 0xd8502a, 0x2a6aa0, 0xe89a30, 0xb83a30, 0xf0e8d8, 0x6aa0b8, 0xe0c870, 0x8ab070, 0xe8a0a0]
TOWN_WALLS = [0xe8c860, 0xf2f0e8, 0xd8a040, 0xb04030, 0xe8b0a0, 0x9aaab8, 0xa8c0a0, 0xf0e0b0, 0xc87850]
SKAGEN_WALLS = [0xf0c43c, 0xf0c43c, 0xeab830, 0xf2f0e8]
BORNHOLM_WALLS = [0xe8c860, 0xd84a3a, 0xf2f0e8, 0x7aa0c0, 0xe8a060, 0xa8c890]
RIBE_WALLS = [0xf2f0e8, 0xe8d8a0, 0xf0e0c0, 0xe8c0a0]
VILLA_WALLS = [0xd8c078, 0xc87a50, 0xf2f0e8, 0xe8c860, 0xa85a40, 0xd0c8b8]
ROOF_TILE = 0xa84a30
ROOF_DARK = 0x5a3a30
ROOF_SLATE = 0x4a4e52
ROOF_COPPER = 0x5f9a84
ROOF_THATCH = 0x8a7a58

# flags on a building
F_SHOP = 1        # shops along the ground floor
F_GABLE = 2       # gable end to the street (Nyhavn, the old towns)
F_TIMBER = 4      # half-timbered
F_FLAT = 8        # flat roof (modern)
F_WHITE_EDGE = 16  # white-edged roof (Skagen)
F_MANSARD = 32    # a steep mansard roof (Copenhagen)
F_CORNER = 64     # a corner turret / spire on top


class Plan:
    def __init__(self, X0, Z0, CS, h, kind, sdf, land, region):
        self.X0, self.Z0, self.CS = X0, Z0, CS
        self.h, self.kind, self.sdf, self.land, self.region = h, kind, sdf, land, region
        self.H, self.W = h.shape
        self.r = random.Random(2024)
        self.roads = []
        self.blds = []
        self.parks = []
        self.labels = []
        self.feats = []
        self.trees = []
        self.quays = []
        self.boats = []      # [kind, ping-pong?, [[x, z], ...]]
        self.walks = []      # extra walking routes: [[x, z], ...]
        self.reserved = []   # shapely geometries nothing generic may be built on
        self.road_geom = []  # buffered roads (shapely), for keeping buildings off them
        self.main_geom = []  # the main roads, with a wider berth (towns keep back from them)
        self.occupied = []   # (x, z, r) points taken by features

    # ---------------------------------------------------------- sampling
    def _f(self, arr, x, z):
        fx = (x - self.X0) / self.CS
        fz = (z - self.Z0) / self.CS
        if fx < 0 or fz < 0 or fx >= self.W - 1 or fz >= self.H - 1:
            return float(arr[min(max(int(fz), 0), self.H - 1), min(max(int(fx), 0), self.W - 1)])
        i, j = int(fx), int(fz)
        u, v = fx - i, fz - j
        a = arr[j, i] * (1 - u) + arr[j, i + 1] * u
        b = arr[j + 1, i] * (1 - u) + arr[j + 1, i + 1] * u
        return float(a * (1 - v) + b * v)

    def hgt(self, x, z): return self._f(self.h, x, z)
    def sd(self, x, z): return self._f(self.sdf, x, z)

    def kd(self, x, z):
        i = int(round((x - self.X0) / self.CS)); j = int(round((z - self.Z0) / self.CS))
        if i < 0 or j < 0 or i >= self.W or j >= self.H: return 0
        return int(self.kind[j, i])

    def reg(self, x, z):
        i = int(round((x - self.X0) / self.CS)); j = int(round((z - self.Z0) / self.CS))
        if i < 0 or j < 0 or i >= self.W or j >= self.H: return 0
        return int(self.region[j, i])

    def free(self, x, z, r):
        for (ox, oz, orr) in self.occupied:
            if (ox - x) ** 2 + (oz - z) ** 2 < (r + orr) ** 2: return False
        return True

    def take(self, x, z, r):
        self.occupied.append((x, z, r))

    def near_main(self, x, z, d):
        p = Point(x, z)
        return any(g.distance(p) < d for g in self.main_geom)

    def near_road(self, x, z, d):
        p = Point(x, z)
        for g in self.road_geom:
            if g.distance(p) < d: return True
        return False

    def flat(self, x, z, r, rise=1.5):
        hs = [self.hgt(x + r * math.cos(a), z + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 9)[:-1]] + [self.hgt(x, z)]
        return max(hs) - min(hs) < rise

    # ---------------------------------------------------------- output helpers
    def road(self, name, kind, w, pts, terminus=None):
        p = [[round(q[0], 1), round(q[1], 1), (None if len(q) < 3 or q[2] is None else round(q[2], 2))] for q in pts]
        self.roads.append({'n': name, 'k': kind, 'w': w, 'p': p})
        # (an end meant to stop where it does: a farm's yard, a beach, a viewpoint)
        if terminus: self.roads[-1]['terminus'] = terminus
        ls = LineString([(q[0], q[1]) for q in pts])
        self.road_geom.append(ls.buffer(w + 3.0))
        if kind == 'main': self.main_geom.append(ls.buffer(w + 8.0))

    def bld(self, k, c, u, L, D, floors, wall, roof, flags=0):
        self.blds.append([k, round(c[0], 2), round(c[1], 2), round(u[0], 4), round(u[1], 4), round(L, 2), round(D, 2), floors, wall, roof, flags])

    def feat(self, k, x, z, yaw=0.0, **extra):
        e = {'k': k, 'x': round(x, 1), 'z': round(z, 1), 'yaw': round(yaw, 3)}
        e.update(extra)
        self.feats.append(e)

    def park(self, k, name, poly):
        if poly.is_empty: return
        geoms = poly.geoms if isinstance(poly, MultiPolygon) else [poly]
        for g in geoms:
            if g.area < 30: continue
            g = g.simplify(0.8)
            self.parks.append([k, name, [[round(x, 1), round(z, 1)] for x, z in list(g.exterior.coords)[:-1]]])

    def label(self, name, x, z, r, area):
        self.labels.append([name, round(x, 1), round(z, 1), r, area])

    # ---------------------------------------------------------- facades along a block
    def facades(self, block, D, wrange, floors_fn, wall_fn, roof_fn, flags_fn, kind='block', min_edge=6.0):
        """Line every edge of a block polygon with buildings `D` deep (their fronts on the edge),
        `wrange` wide each. Corners: an edge starts D in from a convex corner (the previous edge's
        last building takes the corner). Returns the number of buildings."""
        n = 0
        geoms = block.geoms if isinstance(block, MultiPolygon) else [block]
        for g in geoms:
            if g.area < 60: continue
            g = orient(g.simplify(1.2), 1.0)
            pts = list(g.exterior.coords)[:-1]
            m = len(pts)
            if m < 3: continue
            # a block too thin for a courtyard: one building across it
            thick = 2 * g.area / max(g.length, 1)
            Dk = D if thick > D * 0.9 else max(6.0, thick * 1.2)
            for i in range(m):
                a = np.array(pts[i]); b = np.array(pts[(i + 1) % m])
                pa = np.array(pts[(i - 1) % m])
                L = float(np.linalg.norm(b - a))
                if L < min_edge: continue
                u = (b - a) / L
                nin = np.array([-u[1], u[0]])      # CCW: the inside is on the left
                # is the corner at a convex? then start D in
                du = a - pa
                cross = du[0] * u[1] - du[1] * u[0]
                s0 = Dk if cross > 0 else 0.0
                s1 = L
                usable = s1 - s0
                if usable < 5.0: continue
                widths = []
                rest = usable
                while rest > 0:
                    w = self.r.uniform(*wrange)
                    if rest - w < wrange[0]: w = rest
                    widths.append(w); rest -= w
                s = s0
                for w in widths:
                    s += w
                    # the building must lie inside the block (a street that bends away leaves a
                    # sliver): try it full depth, then shallower
                    for dd in (Dk, Dk * 0.7):
                        s_ = s - w
                        c = a + u * (s_ + w / 2) + nin * (dd / 2)
                        rect = Polygon([tuple(a + u * s_), tuple(a + u * (s_ + w)), tuple(a + u * (s_ + w) + nin * dd), tuple(a + u * s_ + nin * dd)])
                        if rect.intersection(g).area / max(rect.area, 1) < 0.9: continue
                        hsh = self.r.random()
                        self.bld(kind, c, u, w, dd, floors_fn(hsh), wall_fn(hsh), roof_fn(hsh), flags_fn(hsh))
                        n += 1
                        break
        return n

    # ---------------------------------------------------------- land from the height field
    def land_geom(self, rect, level=-1.2):
        """Land polygons inside rect from the contour where the terrain crosses `level` (the quays'
        line in town: the terrain drops from street level to the harbour floor in one grid cell)."""
        x0, z0, x1, z1 = rect
        i0 = int((x0 - self.X0) / self.CS) - 1; i1 = int((x1 - self.X0) / self.CS) + 2
        j0 = int((z0 - self.Z0) / self.CS) - 1; j1 = int((z1 - self.Z0) / self.CS) + 2
        sub = np.full((j1 - j0 + 2, i1 - i0 + 2), -50.0)
        sub[1:-1, 1:-1] = self.h[j0:j1, i0:i1]
        polys = []
        for c in measure.find_contours(sub, level):
            pts = [(self.X0 + (i0 - 1 + q[1]) * self.CS, self.Z0 + (j0 - 1 + q[0]) * self.CS) for q in c]
            if len(pts) < 4: continue
            pg = Polygon(pts)
            if not pg.is_valid: pg = pg.buffer(0)
            if pg.area < 50: continue
            rp = pg.representative_point()
            polys.append((pg.area, pg, self.hgt(rp.x, rp.y) > level))
        polys.sort(key=lambda t: -t[0])
        geom = Polygon()
        for _, pg, is_land in polys:
            geom = geom.union(pg) if is_land else geom.difference(pg)
        return geom.intersection(box(x0, z0, x1, z1)), polys


# ====================================================================== the country's roads
def country_roads(P, sweden_end_y):
    """The main roads. y given = pinned deck/approach heights (bridges); None = on the ground."""
    R = P.road
    # Öresundsbron: from the end of Väg 9 in Skåne over the Sound (two pylons), down onto
    # Peberholm, a low bridge to Amager and into Copenhagen along Amagerbrogade.
    R('Øresundsbron', 'main', 3.8, [(-1370, 2630, sweden_end_y), (-1380, 2634, 9.7), (-1390, 2637, 10.9), (-1400, 2639, 11.7), (-1410, 2640, 12.3),
                                    (-1420, 2640, 12.6), (-1430, 2640, 12.9), (-1440, 2640, 13.3), (-1450, 2640, 13.8), (-1462, 2640, 14.0),
                                    (-1480, 2640, 14.1), (-1510, 2641, 14.2), (-1540, 2642, 14.4), (-1585, 2644, 15.0), (-1630, 2645, 14.4),
                                    (-1700, 2646, 8.8), (-1760, 2646, 4.2), (-1800, 2646, 4.2), (-1840, 2649, 4.4), (-1885, 2656, 3.2),
                                    (-1912, 2665, CPH_Y)])
    # E20 west from Copenhagen: Sjælland, the Great Belt (East Bridge to Sprogø, West Bridge to Fyn),
    # Fyn past Odense, the Little Belt, Jylland to Esbjerg
    R('E20', 'main', 3.8, [(-2722, 2690, CPH_Y), (-2800, 2715, None), (-2950, 2770, None), (-3200, 2830, None), (-3450, 2875, None),
                           (-3620, 2905, None), (-3700, 2920, None), (-3740, 2926, 3.2), (-3790, 2928, 6.6), (-3850, 2928, 10.9),
                           (-3900, 2926, 13.0), (-3950, 2924, 12.2), (-4000, 2921, 9.3), (-4045, 2918, 6.2), (-4080, 2916, 5.3),
                           (-4118, 2915, 5.0), (-4200, 2918, 5.0), (-4290, 2923, 5.0), (-4330, 2928, None), (-4420, 2930, None),
                           (-4600, 2920, None), (-4800, 2905, None), (-5000, 2905, None), (-5120, 2903, None),
                           (-5175, 2901, 4.0), (-5275, 2900, 10.6), (-5400, 2900, 10.6), (-5525, 2900, 10.6), (-5610, 2900, 4.4),
                           (-5660, 2910, None), (-5740, 2990, None), (-5860, 3200, None), (-5930, 3330, None), (-6000, 3440, None),
                           (-6200, 3500, None), (-6500, 3570, None), (-6800, 3640, None), (-6920, 3690, None)])
    # E45 north from the E20 at Fredericia's junction: Vejle Fjord bridge, Aarhus, Aalborg (over the
    # Limfjord), Frederikshavn, Skagen
    R('E45', 'main', 3.6, [(-5660, 2910, None), (-5720, 2800, None), (-5790, 2700, None), (-5815, 2620, None), (-5815, 2530, None),
                           (-5800, 2420, None), (-5770, 2300, None), (-5740, 2200, None), (-5800, 2020, None), (-5900, 1820, None),
                           (-5970, 1620, None), (-5975, 1440, None), (-5955, 1330, None), (-5950, 1250, None), (-5930, 1150, None),
                           (-5850, 1030, None), (-5760, 920, None), (-5710, 820, None), (-5690, 700, None), (-5665, 560, None)])
    # E45 south from the E20 by Kolding to the border (Germany: later)
    R('E45 Syd', 'main', 3.6, [(-5930, 3330, None), (-5890, 3600, None), (-5860, 4000, None), (-5830, 4500, None), (-5810, 5000, None),
                               (-5800, 5600, None), (-5800, 6100, None), (-5800, 6280, None)])
    # E47 south from the E20: Køge, over Farø to Falster, Nykøbing, Guldborgsund, Lolland to Rødbyhavn
    R('E47', 'main', 3.6, [(-2950, 2770, None), (-2780, 2860, None), (-2620, 2990, None), (-2600, 3150, None), (-2630, 3320, None),
                           (-2650, 3420, None), (-2660, 3470, 4.0), (-2672, 3540, 9.5), (-2688, 3640, 12.6), (-2700, 3730, 7.0),
                           (-2706, 3790, None), (-2740, 3900, None), (-2800, 4060, None), (-2880, 4130, None), (-2960, 4160, None),
                           (-3100, 4250, None), (-3300, 4330, None), (-3305, 4415, None)])
    # Strandvejen: from Østerbro up the coast to Helsingør, on to Gilleleje
    R('Strandvejen', 'main', 3.2, [(-2380, 2300, CPH_Y), (-2380, 2262, CPH_Y), (-2300, 2180, None), (-2250, 2050, None), (-2240, 1930, None), (-2265, 1860, None),
                                   (-2300, 1790, None), (-2400, 1760, None), (-2520, 1760, None), (-2580, 1770, None)])
    # Roskildevej and on to Holbæk's fjord
    R('Roskildevej', 'main', 3.2, [(-2722, 2580, CPH_Y), (-2820, 2520, None), (-2920, 2440, None), (-2976, 2422, None)])
    # Stevns: Køge to Højerup on the cliff; Møn: Kalvehave bridge, Stege, Møns Klint
    R('Stevnsvej', 'main', 3.0, [(-2620, 2990, None), (-2570, 3012, None), (-2520, 3110, None), (-2400, 3200, None), (-2320, 3245, None)])
    R('Mønvej', 'main', 3.0, [(-2630, 3320, None), (-2560, 3420, None), (-2470, 3500, None), (-2460, 3560, 4.0), (-2455, 3620, 7.5),
                              (-2445, 3690, 4.0), (-2420, 3720, None), (-2330, 3760, None), (-2200, 3770, None), (-2080, 3770, None)])
    # Fyn: Odense south to Svendborg, over to Tåsinge and Langeland
    R('Rute 9', 'main', 3.2, [(-4800, 2905, None), (-4790, 3000, None), (-4740, 3200, None), (-4680, 3350, None), (-4640, 3470, None),
                              (-4600, 3520, None), (-4575, 3560, 6.0), (-4555, 3600, None), (-4500, 3630, None), (-4460, 3630, 5.0),
                              (-4350, 3640, 9.0), (-4240, 3650, 5.0), (-4190, 3660, None), (-4150, 3750, None), (-4130, 3900, None),
                              (-4120, 4030, None)])
    # (round the north shore of Egeskov's lake, a lane down to the castle bridge; on to the E20)
    R('Egeskovvej', 'main', 3.0, [(-4740, 3200, None), (-4900, 3232, None), (-5050, 3236, None), (-5150, 3190, None), (-5200, 2960, None),
                                  (-5200, 2900, None)])
    R('Egeskov Allé', 'road', 2.6, [(-4880, 3234, None), (-4883, 3268, None), (-4898, 3295, None), (-4934, 3300, None)], terminus='end')
    # Jylland: the west coast road behind the dunes (over the Limfjord at Oddesund), on to Skagen
    R('Rute 11', 'main', 3.2, [(-6920, 3690, None), (-6880, 3400, None), (-6860, 3100, None), (-6840, 2900, None), (-6810, 2600, None),
                               (-6780, 2200, None), (-6760, 1900, None), (-6700, 1600, None), (-6660, 1400, None), (-6650, 1320, 4.0),
                               (-6645, 1270, 6.5), (-6640, 1220, 4.0), (-6620, 1150, None), (-6600, 1050, None), (-6640, 960, None),
                               (-6560, 880, None), (-6350, 820, None), (-6100, 780, None), (-5900, 700, None), (-5760, 560, None),
                               (-5665, 560, None)])
    R('Rute 15', 'main', 3.0, [(-5740, 2200, None), (-5900, 2290, None), (-6050, 2380, None), (-6300, 2500, None), (-6550, 2700, None),
                               (-6750, 2950, None), (-6840, 2990, None)])
    R('Viborgvej', 'main', 3.0, [(-5880, 1900, None), (-6100, 1930, None), (-6300, 1960, None), (-6550, 1930, None), (-6760, 1900, None)])
    R('Billundvej', 'main', 3.0, [(-5930, 3330, None), (-6100, 3200, None), (-6250, 3090, None), (-6300, 3060, None)])
    # Ribe and Rømø: across the marsh, the causeway, Lakolk beach
    R('Ribevej', 'main', 3.0, [(-5860, 4000, None), (-6200, 4150, None), (-6500, 4250, None), (-6750, 4300, None), (-6950, 4520, None),
                               (-7100, 4680, None), (-7150, 4710, 3.0), (-7260, 4725, 3.0), (-7320, 4730, None)])
    R('Hvide Sande', 'main', 3.0, [(-6840, 2990, None), (-6900, 3060, None), (-7010, 3080, None), (-7060, 3092, 4.4), (-7080, 3100, 5.5),
                                   (-7100, 3108, 4.4), (-7120, 3115, None), (-7125, 3300, None), (-7110, 3500, None)])
    # Bornholm: round the island
    R('Bornholm Ring', 'main', 3.0, [(540, 4300, None), (560, 4150, None), (640, 4040, None), (800, 4020, None), (960, 4070, None),
                                     (1060, 4110, None), (1150, 4220, None), (1170, 4320, None), (1110, 4500, None), (950, 4640, None),
                                     (750, 4620, None), (600, 4480, None), (540, 4300, None)])
    R('Østerlarsvej', 'main', 2.8, [(560, 4300, None), (720, 4260, None), (880, 4220, None), (1060, 4120, None)])
    # (the main roads that run out to somewhere and stop: the Rødby ferry, Stevns Klint, Møns Klint,
    # Langeland's tip, the LEGO house, Lakolk beach on Rømø, the end of the Holmsland spit)
    for r in P.roads:
        if r['n'] in ('E47', 'Stevnsvej', 'Mønvej', 'Rute 9', 'Billundvej', 'Ribevej', 'Hvide Sande'):
            r['terminus'] = 'end'
    # cycle paths through the wheat, past the mills and churches
    R('Cykelsti Roskilde', 'cycle', 1.4, [(-2722, 2620, CPH_Y), (-2800, 2610, None), (-2880, 2560, None), (-2940, 2470, None), (-2985, 2430, None)])
    # (south out of Odense, straight over Egeskovvej, east of the castle's grounds and its churches)
    R('Cykelsti Fyn', 'cycle', 1.4, [(-4790, 3150, None), (-4800, 3200, None), (-4805, 3260, None), (-4815, 3330, None), (-4800, 3395, None),
                                     (-4740, 3420, None), (-4660, 3440, None)])
    R('Cykelsti Grenen', 'cycle', 1.4, [(-5640, 470, None), (-5600, 400, None), (-5560, 330, None), (-5525, 280, None)])
    R('Cykelsti Klinten', 'cycle', 1.4, [(-2330, 3740, None), (-2250, 3800, None), (-2150, 3790, None), (-2060, 3780, None)])


# ====================================================================== Copenhagen
def copenhagen(P):
    lg, contours = P.land_geom(CB)
    # the quays: every water's edge in the city (the contour), simplified
    for area, pg, is_land in contours:
        for ring in [pg.exterior] + list(pg.interiors):
            ls = LineString(ring.coords).simplify(0.7)
            cl = ls.intersection(box(CB[0] + 2, CB[1] + 2, CB[2] - 2, CB[3] - 2))
            parts = cl.geoms if hasattr(cl, 'geoms') else [cl]
            for part in parts:
                if part.length > 12:
                    P.quays.append([[round(x, 1), round(z, 1)] for x, z in part.coords])
    S = []   # streets: (name, kind, hw, [(x, z)])

    def st(name, kind, hw, pts):
        S.append((name, kind, hw, pts))
    # --- west of the Lakes (Vesterbro, Frederiksberg, Nørrebro): a plain grid
    for x, nm in [(-2700, 'Falkoner Allé'), (-2620, 'Godthåbsvej'), (-2540, 'Åboulevard')]:
        # (they stop at the last cross streets either side of the railway into København H)
        st(nm, 'street', 4.0 if x == -2540 else 3.4, [(x, 2300), (x, 2580)])
        st(nm + ' Syd', 'street', 3.2, [(x, 2690), (x, 2950)])
    for z, nm in [(2300, 'Jagtvej'), (2380, 'Østerbrogade'), (2480, 'Nørrebrogade'), (2580, 'Gammel Kongevej'), (2690, 'Vesterbrogade'),
                  (2780, 'Istedgade'), (2870, 'Enghavevej'), (2950, 'Sydhavnsgade')]:
        # (east to H.C. Andersens Boulevard, or to Vesterfælledvej; west to Falkoner Allé, or on out of
        # town as Roskildevej and the E20)
        x1 = -2505 if z == 2870 else -2420
        x0 = -2722 if z in (2580, 2690) else -2700
        st(nm, 'street', 4.0 if z in (2380, 2480, 2580, 2690) else 3.2, [(x0, z), (x1, z)])
    st('Vesterfælledvej', 'street', 3.2, [(-2505, 2690), (-2505, 2950)])
    st('Søpromenaden Vest', 'walk', 1.8, [(-2502, 2395), (-2502, 2668)])
    st('Halmtorvet', 'street', 3.0, [(-2462, 2780), (-2462, 2950)])
    st('Søpromenaden Øst', 'walk', 1.8, [(-2440, 2395), (-2440, 2668)])
    # --- the boulevard ring round the old town
    st('H.C. Andersens Boulevard', 'street', 5.0, [(-2420, 2300), (-2420, 2950)])
    # --- Østerbro and Nordhavn
    for x, nm in [(-2360, 'Dag Hammarskjölds Allé'), (-2300, 'Store Kongensgade')]:
        st(nm, 'street', 3.4, [(x, 2300), (x, 2470)])
    st('Strandboulevarden', 'street', 3.6, [(-2420, 2300), (-2290, 2300), (-2200, 2302), (-2140, 2310), (-2060, 2330)])
    st('Nordhavnsvej', 'street', 3.0, [(-2140, 2310), (-2120, 2350), (-2108, 2362)])
    st('Esplanaden', 'street', 3.6, [(-2262, 2470), (-2165, 2465)])
    # --- Frederiksstaden
    st('Amaliegade', 'street', 3.2, [(-2228, 2465), (-2228, 2536)])
    st('Toldbodgade', 'street', 3.2, [(-2172, 2465), (-2172, 2536)])
    st('Nyhavn Nord', 'walk', 3.0, [(-2262, 2540), (-2168, 2540)])
    st('Nyhavn Syd', 'walk', 3.0, [(-2262, 2580), (-2168, 2580)])
    # --- the old town (Indre By): a crooked grid, Strøget across it
    rr = random.Random(7)
    xs = [-2420, -2378, -2338, -2300, -2262]
    zs = [2470, 2522, 2562, 2598]
    jit = {}
    for i, x in enumerate(xs):
        for j, z in enumerate(zs):
            edge = i in (0, len(xs) - 1) or j == 0
            jit[(i, j)] = (x + (0 if edge else rr.uniform(-7, 7)), z + (0 if edge else rr.uniform(-6, 6)))
    names_ns = ['', 'Nørregade', 'Købmagergade', 'Pilestræde', 'Bredgade']
    for i in range(1, len(xs)):
        # (Nørregade starts below Kongens Have; Bredgade below Frederiks Kirke)
        j0 = 1 if i in (1, len(xs) - 1) else 0
        st(names_ns[i], 'street', 2.8, [jit[(i, j)] for j in range(j0, len(zs))])
    names_ew = ['Gothersgade', 'Kronprinsensgade', 'Vimmelskaftet', 'Højbro']
    for j in range(len(zs)):
        st(names_ew[j], 'street', 2.8 if j else 3.4, [jit[(i, j)] for i in range(len(xs))])
    st('Strøget', 'walk', 3.4, [(-2380, 2648), (-2370, 2622), (-2360, 2598), (-2338, 2585), (-2310, 2577), (-2282, 2567)])
    # Slotsholmen: round the palace
    st('Knippelsbrogade', 'street', 3.2, [(-2420, 2690), (-2340, 2690), (-2300, 2700), (-2262, 2700), (-2200, 2700), (-2160, 2700), (-2112, 2700),
                                         (-2052, 2700), (-2030, 2700), (-1990, 2700), (-1950, 2682), (-1912, 2665)])
    # between Nyhavn and Slotsholmen, down to the harbour
    st('Holmens Kanal', 'street', 3.2, [(-2262, 2598), (-2262, 2700)])
    st('Havnegade', 'street', 3.0, [(-2168, 2588), (-2168, 2688)])
    st('Niels Juels Gade', 'street', 2.8, [(-2262, 2625), (-2168, 2625)])
    st('Kalvebod Brygge', 'street', 3.4, [(-2168, 2695), (-2170, 2900)])
    for z, nm in [(2735, 'Vester Farimagsgade'), (2830, 'Ingerslevsgade'), (2900, 'Sydhavn')]:
        st(nm, 'street', 3.2, [(-2420, z), (-2170, z)])
    st('Langebro', 'street', 4.0, [(-2420, 2780), (-2170, 2780), (-2112, 2780), (-2090, 2780), (-1912, 2780)])
    for x, nm in [(-2350, 'Bernstorffsgade'), (-2280, 'Stormgade'), (-2215, 'Tietgensgade')]:
        st(nm, 'street', 2.8, [(x, 2690 if x < -2330 else 2700), (x, 2900)])
    # --- Christianshavn, Holmen, Amager
    st('Strandgade', 'street', 2.8, [(-2100, 2590), (-2100, 2780)])
    st('Overgaden neden Vandet', 'walk', 2.2, [(-2058, 2592), (-2058, 2738)])
    st('Overgaden oven Vandet', 'walk', 2.2, [(-2022, 2592), (-2022, 2738)])
    st('Prinsessegade', 'street', 3.0, [(-1990, 2585), (-1990, 2955)])
    st('Refshalevej', 'street', 3.0, [(-2058, 2585), (-1960, 2585), (-1940, 2585)])
    st('Holmen', 'street', 3.0, [(-2058, 2490), (-2058, 2585)])
    st('Inderhavnsbroen', 'cycle', 2.2, [(-2168, 2586), (-2112, 2586), (-2100, 2588)])
    for x, nm in [(-1940, 'Amager Strandvej')]:
        st(nm, 'street', 3.2, [(x, 2585), (x, 2955)])
    for z, nm in [(2720, 'Holmbladsgade'), (2840, 'Englandsvej'), (2900, 'Ørestads Boulevard'), (2955, 'Øresundsvej')]:
        st(nm, 'street', 3.2, [(-2100, z), (-1940, z)])
    st('Islands Brygge', 'street', 3.0, [(-2100, 2780), (-2100, 2955)])
    st('Amager Strandpark', 'walk', 2.0, [(-1915, 2600), (-1915, 2950)])
    # the streets into the road network
    # (the streets that end at the harbour, or at the naval yard's gate, turn round there)
    TERM = {'Strandboulevarden': 'end', 'Nordhavnsvej': 'end', 'Holmen': 'start', 'Amaliegade': 'end', 'Toldbodgade': 'end'}
    for name, kind, hw, pts in S:
        P.road(name, kind, hw, [(p[0], p[1], CPH_Y) for p in pts], terminus=TERM.get(name))
    cph_streets = [r for r in P.roads if r['n'] in {s[0] for s in S}]
    street_buf = unary_union([LineString([(q[0], q[1]) for q in s[3]]).buffer(s[2] + (4.6 if s[1] == 'street' else 2.5), cap_style=2) for s in S])

    # --- the places that are not blocks
    def poly(*pts): return Polygon(pts)
    special = {
        'Rådhuspladsen': ('square', box(-2414, 2646, -2372, 2688)),
        'Rådhuset': ('site', box(-2414, 2694, -2364, 2732)),
        'Tivoli': ('park', box(-2500, 2700, -2427, 2800)),
        'Kongens Have': ('park', box(-2414, 2476, -2348, 2516)),
        'Kongens Nytorv': ('square', box(-2306, 2538, -2268, 2584)),
        'Amalienborg Slotsplads': ('square', Point(-2200, 2500).buffer(34, 8)),
        'Frederiks Kirke': ('site', Point(-2262, 2500).buffer(17, 8)),
        'Christiansborg': ('site', box(-2346, 2614, -2274, 2676)),
        'Kastellet': ('park', Point(-2225, 2385).buffer(82, 10)),
        'Operaen': ('site', box(-2108, 2478, -2062, 2530)),
        'CopenHill': ('site', box(-2010, 2490, -1920, 2560)),
        'Siloen': ('site', box(-2090, 2340, -2060, 2372)),
        'Vor Frelsers Kirke': ('site', Point(-2004, 2728).buffer(14, 8)),
        'Rundetårn': ('site', Point(-2318, 2543).buffer(9, 8)),
        'Ørstedsparken': ('park', box(-2452, 2390, -2426, 2688)),
        'Søerne Vest': ('park', box(-2510, 2390, -2488, 2670)),
        'Amager Strand': ('beach', box(-1930, 2595, -1870, 2958)),
        'Nyhavn': ('quay', box(-2262, 2533, -2150, 2587)),
        'Ørestad': ('modern', box(-2085, 2846, -1946, 2950)),
        'Nordhavn': ('modern', box(-2150, 2290, -2040, 2395)),
        'Islands Brygge Park': ('park', box(-2106, 2796, -2072, 2950)),
        'Kalvebod Bølge': ('square', box(-2164, 2700, -2160, 2890)),
    }
    for nm, (k, g) in special.items():
        P.reserved.append(g)
        if k in ('square', 'park', 'beach'):
            P.park(k, nm, g.intersection(lg))
    # --- the blocks: the land between the streets, back from the quays
    quay_keep = lg.buffer(-6.0)
    res = unary_union([g for nm, (k, g) in special.items() if k not in ('modern',)])
    blocks = quay_keep.difference(street_buf).difference(res).intersection(box(*CB))
    # districts: how tall, which colours, shops or not
    def district(x, z):
        if (x, z) and box(-2150, 2290, -2040, 2395).contains(Point(x, z)): return 'nordhavn'
        if box(-2085, 2846, -1946, 2950).contains(Point(x, z)): return 'orestad'
        if x > -2112 and z < 2590: return 'holmen'
        if x > -2112 and x < -2000 and z < 2750: return 'christianshavn'
        if x > -2112: return 'amager'
        if x < -2500: return 'outer'
        if z < 2460: return 'osterbro'
        if x > -2310 and z < 2540: return 'frederiksstaden'
        if z > 2690: return 'kalvebod'
        return 'indreby'
    SPEC = {   # floors (lo, hi), depth, widths, walls, roofs, flags
        'outer': ((5, 6), 12.0, (11, 18), CPH_WALLS, [ROOF_TILE, ROOF_SLATE, ROOF_DARK], F_MANSARD),
        'osterbro': ((5, 6), 12.0, (12, 18), CPH_WALLS, [ROOF_TILE, ROOF_SLATE], F_MANSARD),
        'frederiksstaden': ((4, 5), 12.0, (14, 22), [0xe8d8b8, 0xf0ece4, 0xd8c090, 0xe6cfa0, 0xb84a3a], [ROOF_SLATE, ROOF_TILE, ROOF_COPPER], 0),
        'indreby': ((4, 5), 9.0, (6, 11), CPH_WALLS, [ROOF_TILE, ROOF_TILE, ROOF_SLATE, ROOF_DARK], F_SHOP),
        'kalvebod': ((5, 7), 13.0, (14, 24), CPH_WALLS + [0xd0d4cc, 0xb8bcc0], [ROOF_SLATE, ROOF_TILE], F_MANSARD),
        'christianshavn': ((3, 4), 10.0, (8, 13), NYHAVN_WALLS + CPH_WALLS, [ROOF_TILE, ROOF_TILE, ROOF_DARK], 0),
        'holmen': ((2, 3), 12.0, (16, 30), [0xe8c860, 0xd8a040, 0xf0e0b0, 0xb04030], [ROOF_TILE, ROOF_SLATE], 0),
        'amager': ((5, 6), 12.0, (12, 20), CPH_WALLS, [ROOF_TILE, ROOF_SLATE], 0),
        'orestad': ((7, 11), 16.0, (18, 32), [0xb8bcc0, 0xa8acb0, 0xd8d6d0, 0x8a6a52], [0x7a7e82], F_FLAT),
        'nordhavn': ((6, 8), 15.0, (18, 28), [0xb8b4aa, 0xd0c8b4, 0x9a6a52, 0xc8c0a8], [0x7a7e82], F_FLAT),
    }
    geoms = blocks.geoms if isinstance(blocks, MultiPolygon) else [blocks]
    nb = 0
    for g in geoms:
        if g.area < 80: continue
        c = g.representative_point()
        dname = district(c.x, c.y)
        fl, D, wr, walls, roofs, flg = SPEC[dname]
        kind = 'modern' if dname in ('orestad', 'nordhavn') else ('naval' if dname == 'holmen' else 'block')
        shop_rows = dname in ('indreby', 'kalvebod', 'outer', 'osterbro', 'amager')
        made = P.facades(g, D, wr,
                        lambda hs, fl=fl: fl[0] + int(hs * 97) % (fl[1] - fl[0] + 1),
                        lambda hs, walls=walls: walls[int(hs * 1013) % len(walls)],
                        lambda hs, roofs=roofs: roofs[int(hs * 389) % len(roofs)],
                        lambda hs, flg=flg, shop_rows=shop_rows: flg | (F_SHOP if shop_rows and int(hs * 71) % 3 != 0 else 0) | (F_CORNER if int(hs * 977) % 23 == 0 and flg & F_MANSARD else 0),
                        kind)
        nb += made
        if made < 2 and 120 < g.area < 1200 and kind == 'block' and g.area / max(g.minimum_rotated_rectangle.area, 1) > 0.88:
            # a small, nearly square block: one building filling it
            mr = g.minimum_rotated_rectangle.buffer(-1.0, join_style=2)
            cs = list(mr.exterior.coords)[:4]
            e0 = np.array(cs[1]) - np.array(cs[0]); e1 = np.array(cs[2]) - np.array(cs[1])
            L0, L1 = np.linalg.norm(e0), np.linalg.norm(e1)
            u = e0 / L0 if L0 >= L1 else e1 / L1
            cc = mr.centroid
            hs = P.r.random()
            P.bld(kind, (cc.x, cc.y), (float(u[0]), float(u[1])), max(L0, L1) - 1.0, min(L0, L1) - 1.0, fl[0] + int(hs * 97) % (fl[1] - fl[0] + 1),
                  walls[int(hs * 1013) % len(walls)], roofs[int(hs * 389) % len(roofs)], flg)
            nb += 1
            continue
        court = g.buffer(-D - 1.0)
        if not court.is_empty and court.area > 120:
            P.park('court', '', court)
            cc = court.representative_point()
            for k in range(1 + int(court.area / 600)):
                q = cc if k == 0 else Point(cc.x + P.r.uniform(-12, 12), cc.y + P.r.uniform(-12, 12))
                if court.contains(q): P.trees.append([round(q.x, 1), round(q.y, 1), round(P.r.uniform(0.8, 1.2), 2), 'oak' if k % 3 else 'birch'])
    # Nyhavn: narrow gabled houses in every colour along both quays
    for zf, out in [(2536.0, 1), (2584.0, -1)]:
        x = -2256.0
        while x < -2160:
            w = P.r.uniform(6.5, 10.0)
            if x + w > -2156: break
            c = (x + w / 2, zf - out * 5.0)
            P.bld('nyhavn', c, (-1.0, 0.0) if out > 0 else (1.0, 0.0), w - 0.15, 10.0, P.r.choice([3, 4, 4, 5]), P.r.choice(NYHAVN_WALLS), P.r.choice([ROOF_TILE, ROOF_TILE, ROOF_DARK]),
                  F_GABLE | (F_SHOP if out > 0 else 0))
            x += w
    # the old ships in Nyhavn, the boats in the harbour
    for k in range(7):
        P.feat('ship', -2245 + k * 13.5, 2560 + (-4.5 if k % 2 else 4.5), 0.0 if k % 2 else math.pi, size=P.r.uniform(14, 22))
    P.boats.append(['canal', True, [[-2250, 2560], [-2156, 2560], [-2136, 2600], [-2136, 2700], [-2132, 2745], [-2080, 2752], [-2042, 2745], [-2040, 2650], [-2040, 2595]]])
    P.boats.append(['harbourbus', True, [[-2126, 2430], [-2136, 2500], [-2136, 2620], [-2140, 2760], [-2136, 2900], [-2150, 2960]]])
    P.boats.append(['canal', True, [[-2136, 2930], [-2140, 2800], [-2132, 2700], [-2136, 2560], [-2130, 2470], [-2090, 2440]]])
    P.boats.append(['sail', False, [[-2000, 2420], [-1800, 2380], [-1720, 2250], [-1900, 2200], [-2060, 2300]]])
    P.boats.append(['sail', False, [[-1830, 2700], [-1760, 2860], [-1840, 3000], [-1950, 3030], [-1870, 2850]]])
    # walks: along the quays and the lakes, Amager Strand, through the parks
    P.walks.append([[-2096, 2790], [-2096, 2950]])
    P.walks.append([[-1905, 2610], [-1898, 2780], [-1902, 2945]])
    P.walks.append([[-1890, 2620], [-1884, 2800], [-1890, 2940]])
    for nm in ('Kongens Have', 'Ørstedsparken', 'Søerne Vest'):
        g = special[nm][1]
        b = g.bounds
        P.walks.append([[b[0] + 4, b[1] + 4], [(b[0] + b[2]) / 2 + 3, (b[1] + b[3]) / 2], [b[2] - 4, b[3] - 4]])
    # trees: along the boulevard and the lakes, in the parks, on Kastellet's ramparts
    for z in range(2290, 2950, 12):
        for x in (-2427.5, -2412.5):
            if not any(g.contains(Point(x, z)) for g in (special['Rådhuspladsen'][1],)):
                P.trees.append([x, z, 0.95, 'oak'])
    for z in range(2396, 2668, 11):
        for x in (-2508.0, -2496.0, -2446.0, -2434.0):
            P.trees.append([x, z, 1.0, 'willow' if (z // 11) % 4 == 0 else 'oak'])
    for nm in ('Kongens Have', 'Tivoli', 'Islands Brygge Park'):
        g = special[nm][1]
        b = g.bounds
        for k in range(int(g.area / 260)):
            q = Point(P.r.uniform(b[0] + 3, b[2] - 3), P.r.uniform(b[1] + 3, b[3] - 3))
            if g.contains(q) and lg.contains(q): P.trees.append([round(q.x, 1), round(q.y, 1), round(P.r.uniform(0.8, 1.25), 2), P.r.choice(['oak', 'oak', 'birch', 'lilac'])])
    for k in range(70):
        a = k / 70 * 2 * math.pi
        r = 46 + 12 * math.cos(5 * a) - 6
        P.trees.append([round(-2225 + r * math.cos(a), 1), round(2385 + r * math.sin(a), 1), 1.0, 'oak'])
    # landmarks (built in the game from these)
    for k, x, z, yaw in [('cityhall', -2389, 2713, 0.0), ('tivoli', -2463, 2750, 0.0), ('christiansborg', -2310, 2645, 0.0),
                         ('borsen', -2290, 2700, 0.0), ('marmorkirken', -2262, 2500, 0.0), ('amalienborg', -2200, 2500, 0.0),
                         ('rundetaarn', -2318, 2543, 0.0), ('vorfrelser', -2004, 2728, 0.0), ('kastellet', -2225, 2385, 0.0),
                         ('opera', -2085, 2504, 0.0), ('copenhill', -1965, 2525, 0.0), ('silo', -2075, 2356, 0.0),
                         ('rosenborg', -2378, 2496, 0.0), ('harbourbath', -2118, 2830, 0.0)]:
        P.feat(k, x, z, yaw)
    # offshore: Middelgrunden's turbines in a bow, Trekroner fort
    for k in range(6):
        t = k / 5
        P.feat('turbine', -1800 + 30 * math.sin(t * math.pi), 2170 + t * 400, 0.0, sea=True)
    P.feat('trekroner', -2010, 2400, 0.0)
    # names
    for nm, x, z, r in [('Nyhavn', -2210, 2560, 50), ('Strøget', -2345, 2592, 35), ('Kongens Nytorv', -2287, 2561, 28),
                        ('Rådhuspladsen', -2393, 2667, 30), ('Tivoli', -2463, 2750, 50), ('Christiansborg', -2310, 2645, 45),
                        ('Amalienborg', -2200, 2500, 40), ('Frederiks Kirke', -2262, 2500, 25), ('Kastellet', -2225, 2385, 80),
                        ('Operaen', -2085, 2504, 35), ('CopenHill', -1965, 2525, 55), ('Christianshavn', -2050, 2670, 80),
                        ('Søerne', -2470, 2530, 90), ('Indre By', -2340, 2560, 110), ('Vesterbro', -2600, 2760, 140),
                        ('Nørrebro', -2600, 2470, 120), ('Frederiksberg', -2640, 2610, 110), ('Østerbro', -2360, 2350, 110),
                        ('Nordhavn', -2095, 2350, 70), ('Amager', -1990, 2800, 120), ('Ørestad', -2010, 2900, 70),
                        ('Islands Brygge', -2090, 2860, 60), ('Amager Strand', -1900, 2780, 50), ('Holmen', -2060, 2530, 60),
                        ('Vor Frelsers Kirke', -2004, 2728, 22), ('Rundetårn', -2318, 2543, 15), ('Rosenborg', -2378, 2496, 25),
                        ('Kalvebod Brygge', -2200, 2800, 70), ('Sydhavnen', -2200, 2920, 60)]:
        P.label(nm, x, z, r, 'København')
    P.label('Peberholm', -1745, 2642, 70, 'Øresund')
    P.label('Øresundsbron', -1560, 2636, 120, 'Øresund')
    print('  copenhagen: %d streets, %d buildings so far, %d quays' % (len(S), len(P.blds), len(P.quays)))
    return lg


# ====================================================================== towns and villages
def town(P, name, cx, cz, r, region, style):
    rr = random.Random(hash(name) & 0xffff)
    big = style == 'city'
    n = 4 if big else (3 if style in ('town', 'harbour', 'skagen', 'ribe', 'bornholm') else 2)
    cell = 62.0 if big else (52.0 if n == 3 else 46.0)
    ang = rr.uniform(-0.5, 0.5)
    u = np.array([math.cos(ang), math.sin(ang)]); v = np.array([-u[1], u[0]])
    c = np.array([cx, cz])
    half = n * cell / 2
    disc = Point(cx, cz).buffer(max(r, half * 1.15), 16)
    # dry land well back from the water
    ok = lambda x, z: P.sd(x, z) > 9.0 and P.hgt(x, z) > 0.6
    lines = []
    for k in range(n + 1):
        t = -half + k * cell
        for d0, d1 in [(u, v), (v, u)]:
            a = c + d0 * t - d1 * (half + 10); b = c + d0 * t + d1 * (half + 10)
            seg = [a + (b - a) * s for s in np.linspace(0, 1, 9)]
            run = []
            for q in seg:
                if ok(q[0], q[1]) and disc.contains(Point(q[0], q[1])):
                    run.append((float(q[0]), float(q[1])))
                else:
                    if len(run) > 1: lines.append(run)
                    run = []
            if len(run) > 1: lines.append(run)
    streets = []
    for k, ln in enumerate(lines):
        if LineString(ln).length < 30: continue
        streets.append(ln)
        P.road('%s %d' % (name, k), 'street', 3.0 if big else 2.7, ln)
    if not streets: return
    # the square: the middle cell, the church on its north side
    sq = Polygon([tuple(c - u * cell * 0.5 - v * cell * 0.5), tuple(c + u * cell * 0.5 - v * cell * 0.5),
                  tuple(c + u * cell * 0.5 + v * cell * 0.5), tuple(c - u * cell * 0.5 + v * cell * 0.5)]).buffer(-5.0, join_style=2)
    if n % 2 == 1:
        P.park('square', '%s Torv' % name, sq)
    # connect the town to the nearest main road
    best = None
    for rd in P.roads:
        if rd['k'] != 'main': continue
        for q in rd['p']:
            d = math.hypot(q[0] - cx, q[1] - cz)
            if best is None or d < best[0]: best = (d, q)
    if best and best[0] > half * 0.7:
        # from the nearest end of a town street to the road
        ends = [s[0] for s in streets] + [s[-1] for s in streets]
        e = min(ends, key=lambda q: math.hypot(q[0] - best[1][0], q[1] - best[1][1]))
        if math.hypot(e[0] - best[1][0], e[1] - best[1][1]) > 15:
            P.road('%s vej' % name, 'street', 2.8, [e, (best[1][0], best[1][1])])
    street_buf = unary_union([LineString(s).buffer((3.0 if big else 2.7) + 3.2, cap_style=2) for s in streets] + [g for g in P.road_geom if g.intersects(disc)] + [g for g in P.main_geom if g.intersects(disc)])
    land = Point(cx, cz).buffer(r * 1.1, 16)
    blocks = land.difference(street_buf)
    # keep off the water and off the square
    blocks = blocks.difference(sq.buffer(1.0)) if n % 2 == 1 else blocks
    wet = []
    for k in range(48):
        a = k / 48 * 2 * math.pi
        for d in np.linspace(0, r * 1.1, 10):
            x, z = cx + d * math.cos(a), cz + d * math.sin(a)
            if not ok(x, z): wet.append(Point(x, z).buffer(10.0))
    if wet: blocks = blocks.difference(unary_union(wet))
    # only blocks touching the streets
    walls = {'city': TOWN_WALLS + CPH_WALLS, 'town': TOWN_WALLS, 'harbour': TOWN_WALLS + NYHAVN_WALLS, 'skagen': SKAGEN_WALLS,
             'ribe': RIBE_WALLS, 'bornholm': BORNHOLM_WALLS, 'aero': NYHAVN_WALLS + TOWN_WALLS, 'village': TOWN_WALLS}[style]
    fl = (3, 4) if big else ((1, 2) if style in ('village', 'skagen', 'bornholm', 'aero') else (2, 3))
    D = 11.0 if big else 9.0
    wr = (10, 18) if big else (7, 12)
    roofs = [ROOF_TILE, ROOF_TILE, ROOF_DARK] + ([ROOF_SLATE] if big else [ROOF_THATCH] if style in ('village', 'ribe') else [])
    flags = (F_WHITE_EDGE if style == 'skagen' else 0)
    geoms = blocks.geoms if isinstance(blocks, MultiPolygon) else [blocks]
    for g in geoms:
        if g.area < 150 or g.distance(street_buf) > 2.0: continue
        cc = g.representative_point()
        central = math.hypot(cc.x - cx, cc.y - cz) < half * 0.7
        P.facades(g, D, wr,
                  lambda hs: fl[0] + int(hs * 97) % (fl[1] - fl[0] + 1) + (1 if big and central else 0),
                  lambda hs: walls[int(hs * 1013) % len(walls)],
                  lambda hs: roofs[int(hs * 389) % len(roofs)],
                  lambda hs, central=central: flags | (F_SHOP if central and int(hs * 71) % 2 == 0 else 0)
                  | (F_TIMBER if (style in ('ribe', 'aero') and int(hs * 33) % 3 != 0) or (int(hs * 33) % 7 == 0 and not big) else 0)
                  | (F_GABLE if style in ('ribe', 'aero', 'harbour') and int(hs * 17) % 3 == 0 else 0),
                  'town')
        court = g.buffer(-D - 1.5)
        if not court.is_empty and court.area > 100:
            P.park('court', '', court)
            q = court.representative_point()
            P.trees.append([round(q.x, 1), round(q.y, 1), round(rr.uniform(0.75, 1.1), 2), rr.choice(['apple', 'oak', 'birch', 'lilac'])])
    # the church on the square's north edge (a cathedral in the cities)
    cp = c - v * (cell * 0.5 - 2.0) if n % 2 == 1 else c + u * cell * 0.5
    # (never on a road that runs through the town: try the square's other sides, then its middle)
    cp = None
    for alt in [c - v * (cell * 0.5 - 2.0), c + v * (cell * 0.5 - 2.0), c - u * (cell * 0.5 - 2.0), c + u * (cell * 0.5 - 2.0), c]:
        if not P.near_main(float(alt[0]), float(alt[1]), 6.0):
            cp = alt
            break
    if cp is None:
        print('  (no room for the church in %s)' % name)
        P.take(cx, cz, r)
        P.label(name, cx, cz, r * 1.3, region)
        return
    P.feat('domkirke' if big or name in ('Roskilde', 'Ribe') else 'church', float(cp[0]), float(cp[1]), float(ang), town=name)
    P.take(float(cp[0]), float(cp[1]), 30)
    P.take(cx, cz, r)
    P.label(name, cx, cz, r * 1.3, region)


def villages(P):
    """Little villages off the main roads: a lane in from the road, houses either side, the white
    church at the end, a pond on the green."""
    made = 0
    rr = random.Random(99)
    for rd in list(P.roads):
        if rd['k'] != 'main' or rd['n'].startswith('Øresund'): continue
        pts = rd['p']
        acc = 0.0
        nxt = 500.0
        for k in range(1, len(pts) - 1):
            a, b = np.array(pts[k - 1][:2]), np.array(pts[k][:2])
            seg = np.linalg.norm(b - a)
            for s in np.arange(0, seg, 25.0):
                acc += 25.0
                if acc < nxt: continue
                q = a + (b - a) * (s / seg)
                d = (b - a) / seg
                nrm = np.array([-d[1], d[0]]) * (1 if rr.random() < 0.5 else -1)
                start = q + nrm * 8.0
                end = q + nrm * 150.0
                mid = (start + end) / 2
                if not all(P.sd(*p) > 30 and P.kd(*p) in (1, 2, 3, 4) for p in (start + nrm * 6, mid, end)): continue
                if not all(P.free(*p, 60) for p in (mid, end)): continue
                if not P.flat(mid[0], mid[1], 50, 6.0): continue
                name = 'Landsby %d' % made
                # (a lane to the church at its end: a cul-de-sac with a turning head)
                P.road(name, 'street', 2.6, [tuple(start - nrm * 6.0), tuple(mid), tuple(end)], terminus='end')
                ln = LineString([tuple(start), tuple(end)])
                buf = ln.buffer(2.6 + 2.5, cap_style=2)
                for side in (-1, 1):
                    for t in np.arange(25, 125, rr.uniform(16, 22)):
                        if rr.random() < 0.25: continue
                        cc = start + d * 0 + nrm * t + np.array([-nrm[1], nrm[0]]) * side * (2.6 + 3.0 + 4.5)
                        uu = nrm * side
                        P.bld('house', cc, uu, rr.uniform(9, 14), 8.0, 1, rr.choice(VILLA_WALLS + TOWN_WALLS),
                              rr.choice([ROOF_TILE, ROOF_TILE, ROOF_THATCH, ROOF_DARK]), F_TIMBER if rr.random() < 0.3 else 0)
                ce = end + nrm * 14.0
                P.feat('church', float(ce[0]), float(ce[1]), float(math.atan2(nrm[1], nrm[0])))
                P.take(float(mid[0]), float(mid[1]), 90)
                made += 1
                nxt = acc + rr.uniform(700, 1300)
    print('  villages:', made)


def countryside(P):
    rr = random.Random(5)
    # farms on the fields, away from the roads and the towns
    nf = 0
    for j in range(0, P.H, 14):
        for i in range(0, P.W, 14):
            x = P.X0 + i * P.CS + rr.uniform(-40, 40); z = P.Z0 + j * P.CS + rr.uniform(-40, 40)
            if P.kd(x, z) not in (1, 2) or P.sd(x, z) < 60 or rr.random() < 0.25: continue
            if not P.free(x, z, 85) or P.near_road(x, z, 28) or not P.flat(x, z, 20, 2.6): continue
            yaw = rr.choice([0.0, math.pi / 2]) + rr.uniform(-0.3, 0.3)
            style = 'firlaenget' if rr.random() < 0.6 else 'modern'
            P.feat('farm', x, z, yaw, style=style, thatch=rr.random() < 0.35, wall=rr.choice([0xf2f0e8, 0xe8c860, 0xf0e0b0, 0xf2f0e8, 0xb04030]))
            P.take(x, z, 40)
            nf += 1
    # churches on their own hills, windmills, dolmens
    for x, z in [(-4950, 3330), (-4700, 3150), (-3400, 2600), (-3600, 3200), (-2900, 3300), (-6200, 2800), (-6400, 4500), (-5300, 1700),
                 (-6300, 1200), (-3200, 4200), (-5200, 3300), (-6500, 3300), (-3300, 3300), (-2700, 2200), (-6100, 5300), (-6600, 5700)]:
        for t in range(30):
            q = (x + rr.uniform(-120, 120), z + rr.uniform(-120, 120))
            if P.sd(*q) > 40 and P.free(*q, 40) and not P.near_road(*q, 15) and P.flat(q[0], q[1], 16, 1.5):
                P.feat('church', q[0], q[1], rr.uniform(0, 6.28)); P.take(q[0], q[1], 30); break
    for x, z, black in [(-4880, 3250, False), (-4720, 3430, False), (-5600, 620, True), (-3500, 4250, False), (-2250, 3700, False),
                        (750, 4400, True), (-6700, 4250, False), (-2900, 2500, False), (-5900, 2100, True), (-3150, 3050, False)]:
        for t in range(40):
            q = (x + rr.uniform(-80, 80), z + rr.uniform(-80, 80))
            if P.sd(*q) > 25 and P.free(*q, 14) and not P.near_road(*q, 10) and P.flat(q[0], q[1], 6, 1.0):
                P.feat('windmill', q[0], q[1], rr.uniform(0, 6.28), black=black); P.take(q[0], q[1], 12); break
    for x, z in [(-3500, 2700), (-6200, 1700), (-4500, 3100), (-3000, 4200), (900, 4450)]:
        for t in range(40):
            q = (x + rr.uniform(-150, 150), z + rr.uniform(-150, 150))
            if P.kd(*q) in (1, 2) and P.free(*q, 8) and not P.near_road(*q, 10):
                P.feat('dolmen', q[0], q[1], rr.uniform(0, 6.28)); P.take(q[0], q[1], 8); break
    # wind turbines: rows on the open land of west Jylland and Lolland, and out at sea
    nt = 0
    for x0, z0, dx, dz, n in [(-6600, 2300, 0, 170, 5), (-6450, 2500, 160, 60, 4), (-6550, 3300, 0, 160, 5), (-6400, 1700, 170, 0, 4),
                              (-3700, 4150, 165, 0, 6), (-3450, 4280, 165, 20, 4), (-6200, 4800, 0, 170, 5), (-4950, 3500, 160, 40, 3),
                              (-3000, 3050, 0, 170, 3), (-6700, 5400, 170, 0, 4)]:
        for k in range(n):
            q = (x0 + dx * k + rr.uniform(-10, 10), z0 + dz * k + rr.uniform(-10, 10))
            if P.sd(*q) > 30 and P.free(*q, 25) and not P.near_road(*q, 25):
                P.feat('turbine', q[0], q[1], 0.0); P.take(q[0], q[1], 20); nt += 1
    for x0, z0, dx, dz, nx, nz in [(-7640, 3520, 110, 110, 3, 4), (-3700, 4560, 140, 0, 5, 1), (-3700, 4680, 140, 0, 5, 1), (-3980, 1020, 120, 0, 4, 1)]:
        for a in range(nx):
            for b in range(nz):
                q = (x0 + dx * a, z0 + dz * b)
                if P.sd(*q) < -40:
                    P.feat('turbine', q[0], q[1], 0.0, sea=True); nt += 1
    # lighthouses
    for nm, x, z, style in [('Grå Fyr', -5545, 330, 'skagen'), ('Rubjerg Knude Fyr', -6720, 860, 'rubjerg'), ('Hammeren Fyr', 760, 3995, 'white'),
                            ('Sprogø Fyr', -4085, 2895, 'white'), ('Møns Fyr', -2030, 3845, 'white'), ('Bovbjerg Fyr', -7120, 2250, 'red'),
                            ('Blåvandshuk Fyr', -7200, 3560, 'square'), ('Hirtshals Fyr', -6420, 780, 'white'), ('Strib Fyr', -5250, 2840, 'small'),
                            ('Dueodde Fyr', 880, 4720, 'white')]:
        best = None
        for t in range(200):
            q = (x + rr.uniform(-1, 1) * t, z + rr.uniform(-1, 1) * t)
            if P.sd(*q) > 6 and P.free(*q, 8):
                best = q; break
        if best:
            P.feat('lighthouse', best[0], best[1], 0.0, style=style, name=nm); P.take(best[0], best[1], 10)
            P.label(nm, best[0], best[1], 40, 'Danmark')
    # the west coast: bunkers half in the sand, summer houses behind the dunes
    nb = ns = 0
    for z in np.arange(700, 5000, 140):
        for t in range(30):
            x = -7400 + t * 15
            if P.reg(x, z) == 1 and 8 < P.sd(x, z) < 40 and P.kd(x, z) in (5, 6):
                if P.free(x, z, 30) and rr.random() < 0.7:
                    P.feat('bunker', x + rr.uniform(-5, 5), z + rr.uniform(-10, 10), rr.uniform(-0.6, 0.6) + math.pi / 2, tilt=rr.uniform(-0.25, 0.25))
                    P.take(x, z, 20); nb += 1
                break
    for cx, cz, n in [(-6950, 1300, 10), (-6900, 2000, 12), (-6950, 3350, 14), (-7000, 4000, 10), (-6780, 1000, 12), (-5800, 620, 10),
                      (-2700, 1760, 12), (-2900, 1760, 10), (800, 4680, 10), (-7310, 4800, 10), (-7310, 3950, 8), (-4150, 3950, 6),
                      (-3900, 1170, 6), (-6100, 800, 10)]:
        placed = 0
        for t in range(n * 25):
            q = (cx + rr.uniform(-150, 150), cz + rr.uniform(-150, 150))
            if P.sd(*q) < 30 or P.sd(*q) > 320 or not P.free(*q, 14) or P.near_road(*q, 8): continue
            if P.kd(*q) in (0, 7, 13) or not P.flat(q[0], q[1], 7, 2.2): continue
            P.feat('summerhouse', q[0], q[1], rr.uniform(0, 6.28), wall=rr.choice([0x2a2a28, 0x3a2e26, 0x2a2a28, 0x8b2a1f, 0xe8c860]))
            P.take(q[0], q[1], 12); placed += 1; ns += 1
            if placed >= n: break
    # harbours with boats, red boathouses round the South Funen islands, bathing jetties
    for nm, x, z in [('Skagen Havn', -5600, 470), ('Svendborg Havn', -4620, 3480), ('Ærøskøbing Havn', -4780, 3800),
                     ('Gudhjem Havn', 1075, 4100), ('Gilleleje Havn', -2580, 1720), ('Hvide Sande Havn', -7070, 3100),
                     ('Esbjerg Havn', -7010, 3720), ('Aarhus Havn', -5540, 2220), ('Rønne Havn', 470, 4300), ('Helsingør Havn', -2240, 1780)]:
        # find the shore nearest the given point and point the pier out to sea
        best = None
        for t in range(400):
            a = t * 0.39; d = 5 + t * 0.6
            q = (x + d * math.cos(a), z + d * math.sin(a))
            if -2 < P.sd(*q) < 2:
                best = q; break
        if not best: continue
        gx = P.sd(best[0] + 3, best[1]) - P.sd(best[0] - 3, best[1])
        gz = P.sd(best[0], best[1] + 3) - P.sd(best[0], best[1] - 3)
        yaw = math.atan2(-gz, -gx)
        P.feat('harbour', best[0], best[1], yaw, name=nm)
        P.label(nm, best[0], best[1], 50, 'Danmark')
    nbh = 0
    for t in range(4000):
        x = rr.uniform(-5100, -4100); z = rr.uniform(3450, 4100)
        if -1 < P.sd(x, z) < 3 and P.reg(x, z) in (2, 8) and P.free(x, z, 25):
            gx = P.sd(x + 3, z) - P.sd(x - 3, z); gz = P.sd(x, z + 3) - P.sd(x, z - 3)
            P.feat('boathouse', x, z, math.atan2(-gz, -gx)); P.take(x, z, 20); nbh += 1
            if nbh > 22: break
    for x, z in [(-2185, 2100), (-2215, 1950), (-1880, 2700), (-2500, 3080), (-4330, 2990), (-5540, 2260), (550, 4520), (-2700, 1725)]:
        best = None
        for t in range(300):
            a = t * 0.41; d = 3 + t * 0.5
            q = (x + d * math.cos(a), z + d * math.sin(a))
            if -1 < P.sd(*q) < 1.5:
                best = q; break
        if best:
            gx = P.sd(best[0] + 3, best[1]) - P.sd(best[0] - 3, best[1]); gz = P.sd(best[0], best[1] + 3) - P.sd(best[0], best[1] - 3)
            P.feat('badebro', best[0], best[1], math.atan2(-gz, -gx))
    # lifeguard towers and beach life on the best beaches
    for x, z in [(-5590, 360), (-6640, 930), (-7300, 4700), (-7250, 3900), (900, 4700), (-2600, 1700), (-7130, 2700)]:
        for t in range(200):
            q = (x + rr.uniform(-1, 1) * t, z + rr.uniform(-1, 1) * t)
            if 4 < P.sd(*q) < 16 and P.kd(*q) == 6:
                P.feat('lifeguard', q[0], q[1], 0.0)
                gx = P.sd(q[0] + 3, q[1]) - P.sd(q[0] - 3, q[1]); gz = P.sd(q[0], q[1] + 3) - P.sd(q[0], q[1] - 3)
                g = np.array([gx, gz]); g = g / (np.linalg.norm(g) + 1e-6)
                along = np.array([-g[1], g[0]])
                P.walks.append([[round(q[0] + along[0] * s - g[0] * 2, 1), round(q[1] + along[1] * s - g[1] * 2, 1)] for s in (-120, -60, 0, 60, 120)])
                break
    print('  countryside: %d farms, %d turbines, %d bunkers, %d summer houses, %d boathouses' % (nf, nt, nb, ns, nbh))


def landmarks(P):
    for k, nm, x, z, r in [('kronborg', 'Kronborg', -2215, 1745, 60), ('egeskov', 'Egeskov', -4990, 3300, 50),
                           ('hammershus', 'Hammershus', 575, 4045, 50), ('roundchurch', 'Østerlars Kirke', 885, 4250, 30),
                           ('buriedchurch', 'Den Tilsandede Kirke', -5730, 600, 40), ('klodshuset', 'Klodshuset', -6330, 3090, 50),
                           ('grenen', 'Grenen', -5505, 262, 60), ('hojerup', 'Højerup Gamle Kirke', -2310, 3262, 30),
                           ('vikingships', 'Vikingeskibene', -2975, 2345, 40), ('monsklint', 'Møns Klint', -2010, 3740, 80),
                           ('raabjerg', 'Råbjerg Mile', -5850, 640, 140), ('hcandersen', 'H.C. Andersens Hus', -4770, 3010, 20),
                           ('stevnsklint', 'Stevns Klint', -2300, 3220, 90)]:
        best = None
        for t in range(300):
            q = (x + math.cos(t * 0.7) * t * 0.6, z + math.sin(t * 0.7) * t * 0.6)
            if k in ('grenen', 'raabjerg', 'monsklint', 'stevnsklint') or (P.sd(*q) > 8 and P.free(*q, r * 0.4)):
                best = q; break
        if not best: continue
        if k not in ('raabjerg', 'monsklint', 'stevnsklint'):
            P.feat(k, best[0], best[1], 0.0)
            P.take(best[0], best[1], r * 0.6)
        P.label(nm, best[0], best[1], r, 'Danmark')


def hedgerows(P, edge_fn):
    """Rows of trees along some field edges (læhegn): lines of points every 6 m."""
    rr = random.Random(31)
    out = []
    for t in range(2600):
        x = rr.uniform(P.X0 + 50, P.X0 + (P.W - 5) * P.CS); z = rr.uniform(P.Z0 + 50, P.Z0 + (P.H - 5) * P.CS)
        if P.kd(x, z) != 1 or P.sd(x, z) < 50: continue
        d = edge_fn(x, z)
        if d is None: continue
        L = rr.uniform(60, 200)
        ok = True
        pts = []
        for s in np.arange(0, L, 6.0):
            q = (x + d[0] * s, z + d[1] * s)
            if P.kd(*q) not in (1, 2) or P.near_road(q[0], q[1], 5) or not P.free(q[0], q[1], 4):
                break
            pts.append(q)
        if len(pts) < 6: continue
        kind = rr.choice(['oak', 'oak', 'willow', 'birch', 'shrub'])
        for q in pts:
            out.append([round(q[0] + rr.uniform(-0.8, 0.8), 1), round(q[1] + rr.uniform(-0.8, 0.8), 1), round(rr.uniform(0.7, 1.1), 2), kind if rr.random() < 0.8 else 'shrub'])
    return out


# ====================================================================== the railway
RAIL_CPH_Z = 2640.0
# the IC line: København H (by Tivoli, between Vesterbrogade and Gammel Kongevej) - Roskilde -
# Korsør - over the Great Belt beside the E20 - Nyborg - Odense - over the Little Belt - Fredericia
# - Aarhus H. It stays north of the E20 the whole way, so it never has to cross it. Control points,
# from the buffer stop in København H.
RAIL_CTRL = [
    (-2516, RAIL_CPH_Z), (-2580, RAIL_CPH_Z), (-2650, RAIL_CPH_Z), (-2722, RAIL_CPH_Z), (-2800, 2638), (-2865, 2612),
    (-2915, 2575), (-2950, 2546), (-2992, 2532), (-3040, 2528), (-3090, 2524),
    (-3150, 2534), (-3240, 2582), (-3360, 2670), (-3480, 2765), (-3570, 2845), (-3640, 2880), (-3720, 2897),
    (-3790, 2903), (-3870, 2904), (-3950, 2900), (-4045, 2894), (-4118, 2891), (-4200, 2894), (-4290, 2899),
    (-4370, 2905), (-4450, 2907), (-4530, 2902), (-4620, 2893), (-4720, 2881), (-4800, 2880), (-4880, 2880),
    (-5000, 2879), (-5120, 2877), (-5200, 2876), (-5300, 2876), (-5400, 2876), (-5500, 2876), (-5590, 2874),
    (-5636, 2855), (-5655, 2800), (-5662, 2730), (-5668, 2660), (-5686, 2580), (-5694, 2500), (-5688, 2420),
    (-5670, 2350), (-5648, 2290), (-5634, 2230), (-5626, 2170), (-5622, 2128),
]
# name, a point near one end of the platform, the other end, a point on the platform side
RAIL_STATIONS = [
    ('København H', (-2530, RAIL_CPH_Z), (-2645, RAIL_CPH_Z), (-2590, 2670)),
    ('Roskilde', (-2994, 2532), (-3088, 2524), (-3040, 2490)),
    ('Korsør', (-3655, 2884), (-3740, 2898), (-3700, 2860)),
    ('Nyborg', (-4345, 2903), (-4450, 2907), (-4400, 2880)),
    ('Odense', (-4730, 2881), (-4840, 2880), (-4790, 2850)),
    ('Fredericia', (-5654, 2806), (-5664, 2700), (-5630, 2750)),
    ('Aarhus H', (-5630, 2235), (-5624, 2140), (-5600, 2190)),
]
RAIL_STEP = 3.0
RAIL_GRADE = 0.032
DECK_Y = 7.6            # over the sea
FLYOVER = 7.0           # over a main road


def _catmull(ctrl, step):
    fine = []
    for k in range(len(ctrl) - 1):
        p0 = np.array(ctrl[max(k - 1, 0)], float); p1 = np.array(ctrl[k], float)
        p2 = np.array(ctrl[k + 1], float); p3 = np.array(ctrl[min(k + 2, len(ctrl) - 1)], float)
        n = max(1, int(math.ceil(np.linalg.norm(p2 - p1) / 0.5)))
        for i in range(n):
            t = i / n
            fine.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    fine.append(np.array(ctrl[-1], float))
    pts = [fine[0]]
    acc = 0.0
    k = 1
    prev = fine[0]
    while k < len(fine):
        seg = np.linalg.norm(fine[k] - prev)
        if acc + seg >= step:
            q = prev + (fine[k] - prev) * ((step - acc) / seg)
            pts.append(q)
            prev = q
            acc = 0.0
        else:
            acc += seg
            prev = fine[k]
            k += 1
    return np.array(pts)


def railway(P):
    """The line's points every 3 m with heights (on the land, up on viaducts over the water and
    over the main roads, level through the stations) and the stations along it. Clears the
    corridor of buildings, trees and features afterwards (see clear_railway)."""
    pts = _catmull(RAIL_CTRL, RAIL_STEP)
    n = len(pts)
    ls = LineString([tuple(q) for q in pts])
    ground = np.array([CPH_Y if (CB[0] <= q[0] <= CB[2] and CB[1] <= q[1] <= CB[3]) else max(P.hgt(q[0], q[1]), 1.6) for q in pts])
    sd = np.array([P.sd(q[0], q[1]) for q in pts])
    need = np.full(n, -1e9)
    water = sd < 3.0
    # over the water: low off the shore, rising to the deck height further out
    need = np.where(water, np.minimum(DECK_Y, 2.8 + np.clip(-sd, 0, 200) * 0.03), need)
    # over the main roads it crosses (it's laid out not to, but in case)
    crossings = []
    for rd in P.roads:
        if rd['k'] != 'main' or len(rd['p']) < 2: continue
        rl = LineString([(q[0], q[1]) for q in rd['p']])
        x = ls.intersection(rl)
        if x.is_empty: continue
        for g in (x.geoms if hasattr(x, 'geoms') else [x]):
            sc = ls.project(g)
            ki = int(sc / RAIL_STEP)
            ry = max(P.hgt(g.x, g.y), 1.6)
            for k in range(max(0, ki - 8), min(n, ki + 9)):
                need[k] = max(need[k], ry + FLYOVER)
            crossings.append((rd['n'], round(g.x), round(g.y)))
    g = RAIL_GRADE * RAIL_STEP
    def grade(h, pin):
        for _ in range(8):
            for a in range(1, n):
                if pin[a]: continue
                h[a] = min(max(h[a], h[a - 1] - g, need[a]), max(h[a - 1] + g, need[a]))
            for a in range(n - 2, -1, -1):
                if pin[a]: continue
                h[a] = min(max(h[a], h[a + 1] - g, need[a]), max(h[a + 1] + g, need[a]))
        return h
    h = ground.copy()
    # smooth the land's profile first
    for _ in range(4):
        hs = h.copy()
        for a in range(n):
            lo, hi = max(0, a - 14), min(n, a + 15)
            h[a] = hs[lo:hi].mean()
    pin = np.zeros(n, bool)
    pin[0] = True
    h[0] = CPH_Y
    h = np.maximum(h, need)
    h = grade(h, pin)
    # the stations level, at the height the graded line has through them (cutting into a hill
    # where it must), then grade again round them
    stations = []
    for name, a, b, side in RAIL_STATIONS:
        s0 = ls.project(Point(a)); s1 = ls.project(Point(b))
        if s0 > s1: s0, s1 = s1, s0
        k0 = max(0, int((s0 - 15) / RAIL_STEP)); k1 = min(n - 1, int((s1 + 15) / RAIL_STEP) + 1)
        y = CPH_Y if name == 'København H' else float(max(h[k0:k1 + 1].mean(), 1.8))
        if stations:
            # no steeper from the last station than the line can climb
            reach = (s0 - 15 - stations[-1][2] - 15) * RAIL_GRADE * 0.92
            y = min(max(y, stations[-1][4] - reach), stations[-1][4] + reach)
        h[k0:k1 + 1] = y
        pin[k0:k1 + 1] = True
        stations.append([name, round(s0, 1), round(s1, 1), [side[0], side[1]], round(y, 2)])
    h = grade(h, pin)
    bad = [k for k in range(1, n) if abs(h[k] - h[k - 1]) > g + 0.02]
    if bad: print('  railway: grade broken at', [(round(pts[k][0]), round(pts[k][1])) for k in bad[:6]])
    br = ((h - ground) > 2.4) | water
    # a viaduct's ends: a few more points so the deck doesn't stop in mid-air
    brd = br.copy()
    for k in range(n):
        if br[k]: brd[max(0, k - 2):min(n, k + 3)] = True
    P.rail = {'step': RAIL_STEP, 'pts': [[round(float(q[0]), 2), round(float(q[1]), 2), round(float(y), 2), int(b)] for q, y, b in zip(pts, h, brd)],
              'stations': stations}
    P.rail_line = ls
    cut = (ground - h).max()
    print('  railway: %.1f km, %d stations, flyovers over %s, %.0f m on viaducts, deepest cutting %.1f m, stations at %s' % (ls.length / 1000, len(stations), crossings, brd.sum() * RAIL_STEP, cut, [(st[0], st[4]) for st in stations]))


def clear_railway(P):
    """Nothing stands on the line: buildings, features and trees in its corridor go."""
    ls = P.rail_line
    wide = unary_union([ls.interpolate(st[1]).buffer(1) if False else LineString([ls.interpolate(st[1]).coords[0], ls.interpolate(st[2]).coords[0]]).buffer(26) for st in P.rail['stations']])
    corridor = ls.buffer(9.0).union(wide)
    nb = len(P.blds)
    keep = []
    for b in P.blds:
        k, cx, cz, ux, uz, L, D = b[:7]
        nx, nz = -uz, ux
        poly = Polygon([(cx + ux * L / 2 * sa + nx * D / 2 * sb, cz + uz * L / 2 * sa + nz * D / 2 * sb) for sa, sb in [(-1, -1), (1, -1), (1, 1), (-1, 1)]])
        if not poly.intersects(corridor): keep.append(b)
    P.blds = keep
    nf = len(P.feats)
    P.feats = [f for f in P.feats if ls.distance(Point(f['x'], f['z'])) > 22.0]
    nt = len(P.trees)
    P.trees = [t for t in P.trees if ls.distance(Point(t[0], t[1])) > 9.0]
    print('  railway corridor: %d buildings, %d features, %d trees cleared' % (nb - len(P.blds), nf - len(P.feats), nt - len(P.trees)))


def build(P, sweden_end_y, edge_fn):
    country_roads(P, sweden_end_y)
    railway(P)
    copenhagen(P)
    for t in TOWNS[1:]:
        town(P, *t)
    landmarks(P)
    villages(P)
    countryside(P)
    hedges = hedgerows(P, edge_fn)
    P.trees.extend(hedges)
    # farm tracks to the nearest road, if one is near
    nfa = 0
    for f in P.feats:
        if f['k'] != 'farm': continue
        best = None
        fp = Point(f['x'], f['z'])
        for rd in P.roads:
            if rd['k'] not in ('main', 'street') or len(rd['p']) < 2: continue
            ls = LineString([(q[0], q[1]) for q in rd['p']])
            d = ls.distance(fp)
            if best is None or d < best[0]: best = (d, ls.interpolate(ls.project(fp)))
        if best and 30 < best[0] < 260:
            e = np.array([best[1].x, best[1].y]); fq = np.array([f['x'], f['z']])
            dd = (e - fq) / np.linalg.norm(e - fq)
            st = fq + dd * 28.0       # (from the edge of the farmyard, clear of the house and the barn)
            P.road('Markvej %d' % nfa, 'track', 1.8, [(float(st[0]), float(st[1])), (float(e[0]), float(e[1]))], terminus='start')
            nfa += 1
    clear_railway(P)
    # the roads signed off as a network (tools/road_net.py: no stubs, no dangling ends, no street
    # on top of another or into the water), then nothing left standing on a carriageway.
    # Copenhagen's streets, laid out by hand at the city's level, are left as they are.
    import road_net
    LAKES = [(-6160, 2512, 95, 45), (-2520, 1900, 80, 55), (-2780, 1960, 120, 70), (-2640, 2170, 85, 50), (-4990, 3300, 40, 32)]
    # (the stations' platforms and buildings: a street goes round them, not through)
    from shapely.prepared import prep
    rl = P.rail_line
    stations = prep(unary_union([LineString([rl.interpolate(st[1]).coords[0], rl.interpolate(st[2]).coords[0]]).buffer(30)
                                 for st in P.rail['stations'] if st[0] != 'København H']))
    def bad(x, z, r):
        if P.sd(x, z) < 6.0: return True
        if stations.contains(Point(x, z)): return True
        # (no street or track straight up a valley side: Kolding's and Vejle's fjord slopes)
        gx = P.hgt(x + 6.0, z) - P.hgt(x - 6.0, z)
        gz = P.hgt(x, z + 6.0) - P.hgt(x, z - 6.0)
        if math.hypot(gx, gz) / 12.0 > 0.2: return True
        for lx, lz, rx, rz in LAKES:
            if ((x - lx) / (rx * 1.15 + 6.0)) ** 2 + ((z - lz) / (rz * 1.15 + 6.0)) ** 2 < 1.0: return True
        return False
    road_net.clean(P, bad=bad, frozen=lambda r: all(q[2] is not None for q in r['p']))
    road_net.join_paths(P)
    road_net.clear_buildings(P, {'church': 13.0, 'domkirke': 24.0, 'farm': 14.0, 'summerhouse': 4.0, 'windmill': 4.0, 'turbine': 3.0,
                                 'boathouse': 3.0, 'bunker': 3.0, 'dolmen': 2.0, 'silo': 4.0})
    print('  plan: %d roads, %d buildings, %d features, %d trees, %d parks' % (len(P.roads), len(P.blds), len(P.feats), len(P.trees), len(P.parks)))
