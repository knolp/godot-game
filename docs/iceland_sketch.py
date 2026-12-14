"""A planning sketch for Iceland, NW of Norway and Jylland, the existing world faded in."""
import math, random, os
from PIL import Image, ImageDraw, ImageFilter, ImageFont
K = 6.0
CX0, CZ0, CX1, CZ1 = -9900.0, -6000.0, -1500.0, 1400.0
W, H = int((CX1 - CX0) / K), int((CZ1 - CZ0) / K)
def P(x, z): return ((x - CX0) / K, (z - CZ0) / K)
# Iceland in the game: lon -24.6..-13.4 -> x -9300..-4300, lat 66.6..63.3 -> z -5450..-2250
LON0, LON1, X0, X1 = -24.6, -13.4, -9300.0, -4300.0
LAT0, LAT1, Z0, Z1 = 66.6, 63.3, -5450.0, -2250.0
def G(lon, lat): return (X0 + (lon - LON0) / (LON1 - LON0) * (X1 - X0), Z0 + (lat - LAT0) / (LAT1 - LAT0) * (Z1 - Z0))
def PG(lon, lat): return P(*G(lon, lat))
sea = (24, 52, 78)
img = Image.new('RGB', (W, H), sea)
# the existing world, faded
game = Image.open('/home/claude/godot-game/maps/worldmap_3401913b9cb3.mapcache').convert('RGB')
game = game.resize((int(game.width * 4 / K), int(game.height * 4 / K)), Image.LANCZOS)
fade = Image.new('RGB', game.size, sea)
game = Image.blend(game, fade, 0.45)
gx, gy = P(-7800, -2740)
img.paste(game, (int(gx), int(gy)))
d = ImageDraw.Draw(img)

def fractal(pts, seed=1, depth=4, rough=0.18):
    r = random.Random(seed); out = []
    def sub(a, b, dp):
        if dp == 0: return [a]
        L = math.dist(a, b); nx, nz = -(b[1] - a[1]) / max(L, 1e-6), (b[0] - a[0]) / max(L, 1e-6)
        off = r.uniform(-1, 1) * L * rough
        mid = ((a[0] + b[0]) / 2 + nx * off, (a[1] + b[1]) / 2 + nz * off)
        return sub(a, mid, dp - 1) + sub(mid, b, dp - 1)
    for i in range(len(pts)): out += sub(pts[i], pts[(i + 1) % len(pts)], depth)
    return out

coast = [(-22.7, 63.8), (-22.65, 64.0), (-22.0, 64.05), (-21.95, 64.15), (-22.1, 64.3), (-21.8, 64.45), (-22.0, 64.6), (-23.0, 64.75),
         (-24.05, 64.85), (-23.6, 64.95), (-22.8, 65.05), (-22.1, 65.25), (-22.4, 65.45), (-24.5, 65.5), (-24.1, 65.8), (-23.5, 65.95),
         (-23.1, 66.07), (-22.9, 66.3), (-22.4, 66.45), (-21.9, 66.2), (-21.5, 66.0), (-21.2, 65.75), (-20.9, 65.6), (-20.6, 65.75),
         (-20.3, 66.1), (-19.9, 65.95), (-19.6, 65.75), (-19.3, 66.05), (-18.9, 66.15), (-18.6, 66.0), (-18.1, 65.68), (-17.9, 66.0),
         (-17.4, 66.05), (-17.1, 66.2), (-16.4, 66.55), (-15.6, 66.45), (-14.55, 66.38), (-15.0, 66.1), (-14.8, 65.75), (-14.4, 65.6),
         (-13.6, 65.45), (-14.0, 65.26), (-13.55, 65.1), (-13.7, 64.85), (-14.3, 64.65), (-15.0, 64.35), (-15.2, 64.25), (-15.9, 64.1),
         (-16.2, 64.03), (-17.0, 63.85), (-17.7, 63.72), (-18.4, 63.55), (-19.0, 63.4), (-19.4, 63.48), (-20.2, 63.55), (-20.9, 63.8),
         (-21.4, 63.84), (-22.0, 63.83), (-22.4, 63.84)]
pts = fractal([G(*c) for c in coast], 5, 3, 0.16)
land = Image.new('L', (W, H), 0)
ImageDraw.Draw(land).polygon([P(*p) for p in pts], fill=255)
for isl in [[(-20.35, 63.42), (-20.2, 63.42), (-20.25, 63.46)], [(-18.05, 66.53), (-17.95, 66.53), (-18.0, 66.57)]]:   # Heimaey, Grímsey
    ImageDraw.Draw(land).polygon([PG(*c) for c in isl], fill=255)
# base: highland desert, grey-brown gravel and lava
base = Image.new('RGB', (W, H), (122, 112, 100))
bd = ImageDraw.Draw(base)
r = random.Random(3)
for k in range(2600):
    x, y = r.uniform(0, W), r.uniform(0, H)
    c = r.choice([(118, 108, 96), (130, 120, 104), (96, 92, 88), (140, 126, 106)])
    bd.ellipse((x - 5, y - 3, x + 5, y + 3), fill=c)
def blob(lon, lat, rx, ry, col, n=40, seed=0, jag=0.18):
    rr = random.Random(seed)
    ring = [(lon + math.cos(t) * rx * (1 + rr.uniform(-jag, jag)), lat + math.sin(t) * ry * (1 + rr.uniform(-jag, jag))) for t in [2 * math.pi * i / n for i in range(n)]]
    bd.polygon([PG(*q) for q in ring], fill=col)
# green: the coastal lowlands and valleys (hay meadows, farms, horses)
green = (104, 150, 72)
for lon, lat, rx, ry in [(-20.6, 63.92, 1.0, 0.2), (-21.6, 64.55, 0.45, 0.18), (-19.4, 65.6, 0.35, 0.22), (-18.1, 65.55, 0.25, 0.25),
                         (-14.6, 65.2, 0.4, 0.2), (-22.5, 65.1, 0.5, 0.08), (-17.2, 65.95, 0.4, 0.12), (-20.8, 65.4, 0.3, 0.12),
                         (-15.3, 64.3, 0.3, 0.06), (-23.2, 64.9, 0.6, 0.06), (-21.5, 64.1, 0.3, 0.1)]:
    blob(lon, lat, rx, ry, green, seed=int(lon * 10))
# moss on lava: Reykjanes, Eldhraun, round Mývatn
for lon, lat, rx, ry in [(-22.1, 63.92, 0.5, 0.09), (-18.2, 63.75, 0.4, 0.08), (-16.8, 65.55, 0.3, 0.12), (-21.0, 64.0, 0.2, 0.05)]:
    blob(lon, lat, rx, ry, (118, 140, 84), seed=int(lat * 100))
# black sand plains on the south coast
for lon, lat, rx, ry in [(-17.3, 63.9, 0.55, 0.08), (-18.75, 63.48, 0.35, 0.05), (-16.0, 64.06, 0.35, 0.04)]:
    blob(lon, lat, rx, ry, (52, 50, 52), seed=int(lon * 7))
# Landmannalaugar's coloured rhyolite
blob(-19.05, 63.98, 0.15, 0.05, (196, 140, 90), seed=9)
# the ice caps
ice = (236, 240, 246)
for lon, lat, rx, ry in [(-16.8, 64.42, 0.95, 0.24), (-20.1, 64.65, 0.33, 0.12), (-18.8, 64.8, 0.24, 0.1), (-19.1, 63.66, 0.25, 0.08),
                         (-19.62, 63.63, 0.1, 0.035), (-23.78, 64.8, 0.07, 0.03), (-22.25, 66.15, 0.2, 0.06), (-18.6, 65.15, 0.12, 0.05)]:
    blob(lon, lat, rx, ry, ice, seed=int(rx * 100), jag=0.12)
# a few lakes
for lon, lat, rx, ry in [(-21.12, 64.18, 0.12, 0.06), (-16.98, 65.6, 0.07, 0.04), (-16.22, 64.06, 0.07, 0.02), (-14.65, 65.15, 0.05, 0.12)]:
    blob(lon, lat, rx, ry, (60, 110, 150), seed=int(lat * 33), jag=0.1)
img = Image.composite(base, img, land)
edge = land.filter(ImageFilter.FIND_EDGES).point(lambda v: 255 if v > 40 else 0)
img.paste((20, 22, 26), mask=edge)
d = ImageDraw.Draw(img)
try:
    F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 13)
    FB = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 15)
    FT = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 26)
except Exception:
    F = FB = FT = ImageFont.load_default()
# the Ring Road and the F-roads across the highlands
ring = [(-21.9, 64.13), (-21.2, 63.98), (-20.4, 63.95), (-19.9, 63.6), (-19.0, 63.43), (-18.0, 63.7), (-17.0, 63.95), (-16.2, 64.05),
        (-15.2, 64.27), (-14.4, 64.68), (-14.5, 65.1), (-14.4, 65.27), (-15.2, 65.45), (-16.5, 65.62), (-17.4, 65.68), (-18.1, 65.68),
        (-19.0, 65.55), (-20.0, 65.55), (-20.9, 65.35), (-21.7, 64.8), (-21.8, 64.5), (-21.9, 64.13)]
d.line([PG(*q) for q in ring], fill=(240, 236, 220), width=3, joint='curve')
for road in [[(-20.2, 64.3), (-19.7, 64.75), (-19.3, 65.3), (-19.4, 65.5)], [(-19.4, 64.2), (-18.4, 64.75), (-17.9, 65.3), (-17.6, 65.6)]]:
    pp = [PG(*q) for q in road]
    for i in range(len(pp) - 1):
        a, b = pp[i], pp[i + 1]
        n = int(math.dist(a, b) / 6)
        for k in range(0, n, 2):
            d.line([(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n), (a[0] + (b[0] - a[0]) * (k + 1) / n, a[1] + (b[1] - a[1]) * (k + 1) / n)], fill=(230, 160, 60), width=2)
# the Norröna's crossing: Hirtshals (Jylland's north tip) to Seyðisfjörður
fer = [P(-5700, 420), P(-5200, -800), P(-4500, -2300), PG(-13.9, 65.26)]
for i in range(len(fer) - 1):
    a, b = fer[i], fer[i + 1]; n = int(math.dist(a, b) / 8)
    for k in range(0, n, 2):
        d.line([(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n), (a[0] + (b[0] - a[0]) * (k + 1) / n, a[1] + (b[1] - a[1]) * (k + 1) / n)], fill=(255, 220, 80), width=2)
d.text((fer[1][0] + 8, fer[1][1]), 'Norröna ferry\nHirtshals - Seyðisfjörður', font=F, fill=(255, 226, 120))
def dot(lon, lat, name, col=(255, 255, 255), big=False, dx=6, dy=-8):
    x, y = PG(lon, lat)
    rr = 5 if big else 3
    d.ellipse((x - rr, y - rr, x + rr, y + rr), fill=col, outline=(20, 20, 20))
    d.text((x + dx, y + dy), name, font=FB if big else F, fill=col, stroke_width=2, stroke_fill=(15, 18, 24))
towns = [(-21.9, 64.14, 'Reykjavík', True, 8, -10), (-22.6, 63.98, 'Keflavík airport', False, -112, -6), (-18.1, 65.68, 'Akureyri', True, -40, 8),
         (-23.12, 66.07, 'Ísafjörður', False, 6, -8), (-17.35, 66.05, 'Húsavík', False, 6, -8), (-15.2, 64.25, 'Höfn', False, -30, 2), (-19.0, 63.42, 'Vík', False, 6, 2),
         (-14.0, 65.26, 'Seyðisfjörður', False, 6, -8), (-18.9, 66.15, 'Siglufjörður', False, -40, -20), (-22.73, 65.07, 'Stykkishólmur', False, 6, -8),
         (-14.28, 64.66, 'Djúpivogur', False, 6, -4), (-22.43, 63.84, 'Grindavík', False, -78, -4), (-20.27, 63.44, 'Heimaey', False, -58, 2)]
for lon, lat, nm, big, dx, dy in towns: dot(lon, lat, nm, (255, 255, 255), big, dx, dy)
sights = [(-20.3, 64.31, 'Geysir · Strokkur', -10, 6), (-20.12, 64.33, 'Gullfoss', 6, -14), (-21.12, 64.26, 'Þingvellir rift', -50, -20),
          (-22.45, 63.88, 'Blue Lagoon', -92, -12), (-22.25, 63.9, 'Fagradalsfjall eruption', -40, 24), (-19.67, 63.98, 'Hekla', 6, -6),
          (-19.99, 63.62, 'Seljalandsfoss · Skógafoss', -150, 6), (-19.05, 63.40, 'Reynisfjara', -30, 10), (-16.18, 64.05, 'Jökulsárlón · Diamond Beach', 6, 2),
          (-16.9, 64.0, 'Skaftafell', -40, 6), (-23.31, 64.94, 'Kirkjufell', -30, 6), (-20.63, 65.6, 'Hvítserkur', 6, -8), (-16.39, 65.81, 'Dettifoss', 6, -8),
          (-17.55, 65.69, 'Goðafoss', 6, -14), (-16.95, 65.62, 'Mývatn · Hverir', 6, 2), (-19.05, 63.98, 'Landmannalaugar', -30, -20),
          (-24.53, 65.5, 'Látrabjarg puffins', 6, 2), (-19.37, 65.45, 'Glaumbær turf farm', 6, 2), (-16.8, 65.05, 'Askja', 6, -6),
          (-14.95, 64.25, 'Vestrahorn', 6, 2), (-18.1, 66.55, 'Grímsey · Arctic Circle', 6, -8), (-19.37, 63.46, 'DC-3 wreck', -74, 2),
          (-21.15, 64.02, 'Hveragerði greenhouses', -40, 12)]
for lon, lat, nm, dx, dy in sights: dot(lon, lat, nm, (255, 196, 90), False, dx, dy)
for lon, lat, nm in [(-16.8, 64.42, 'VATNAJÖKULL'), (-20.1, 64.66, 'Langjökull'), (-18.8, 64.82, 'Hofsjökull'), (-19.1, 63.68, 'Mýrdalsjökull · Katla'),
                     (-18.4, 64.95, 'HIGHLANDS: gravel, lava, moss'), (-23.6, 65.75, 'WESTFJORDS'), (-14.2, 65.0, 'EAST FJORDS'), (-22.3, 64.05, 'Reykjanes lava')]:
    x, y = PG(lon, lat)
    d.text((x - len(nm) * 3.6, y - 7), nm, font=F, fill=(60, 70, 90) if nm.isupper() or 'jökull' in nm else (240, 240, 230), stroke_width=1, stroke_fill=(230, 232, 236) if 'jökull' in nm or nm == 'VATNAJÖKULL' else (40, 40, 40))
for x, z, nm in [(-4300, -1200, 'Norge'), (-6300, 1700, 'Jylland'), (-5600, 350, 'Skagen')]:
    d.text(P(x, z), nm, font=FB, fill=(220, 225, 230), stroke_width=2, stroke_fill=(15, 18, 24))
d.text((14, 12), 'ÍSLAND - a sketch', font=FT, fill=(255, 255, 255), stroke_width=2, stroke_fill=(10, 12, 16))
d.text((14, 46), 'about 5 x 3.2 km, NW of Norway and Jylland; the existing world faded, bottom right', font=F, fill=(220, 225, 230))
lx, ly = 14, H - 150
for col, nm in [((104, 150, 72), 'green lowland: hay meadows, farms, horses, sheep'), ((118, 140, 84), 'moss on lava'), ((122, 112, 100), 'highland desert: gravel, lava, cairns'),
                ((52, 50, 52), 'black sand'), ((236, 240, 246), 'ice caps'), ((240, 236, 220), 'Route 1, the Ring Road'), ((230, 160, 60), 'F-roads (Kjölur, Sprengisandur): jeeps, river fords'), ((255, 196, 90), 'sights')]:
    d.rectangle((lx, ly, lx + 14, ly + 12), fill=col, outline=(20, 20, 20))
    d.text((lx + 20, ly - 2), nm, font=F, fill=(230, 232, 236))
    ly += 17
img.save('/home/claude/work/is/iceland_sketch.png')
print(img.size)
