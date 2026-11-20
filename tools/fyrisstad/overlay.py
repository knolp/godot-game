"""Overlay the plan's geometry on the game's world map (the map is drawn from the built world:
terrain, the lake and river, roads from the road mask, buildings from the town's footprints).
Writes a side-by-side and an overlay, and measures the match."""
import json, sys, glob, os
import numpy as np
from PIL import Image, ImageDraw

D = "./"
U = os.path.expanduser("~/.local/share/godot/app_userdata/Midtown on Foot/")
mp = sorted(glob.glob(U + "worldmap_*.png"), key=os.path.getmtime)[-1]
G = json.load(open("../../data/fyrisstad.json"))
X0, X1, Z0, Z1 = G["bounds"]
K = 4.0                      # map metres per pixel
WX0, WZ0 = -3440.0, -2740.0
im = Image.open(mp).convert("RGB")
crop = im.crop((int((X0 - WX0) / K), int((Z0 - WZ0) / K), int((X1 - WX0) / K), int((Z1 - WZ0) / K)))
S = 3                         # upscale for drawing
crop = crop.resize((crop.width * S, crop.height * S), Image.NEAREST)
px = lambda x, z: ((x - X0) / K * S, (z - Z0) / K * S)

ov = crop.copy()
d = ImageDraw.Draw(ov)
for r in G["roads"]:
    pts = [px(x, z) for x, z in r["p"]]
    d.line(pts, fill=(255, 255, 255), width=1)
for b in G["buildings"]:
    pts = [px(x, z) for x, z in b["p"]]
    d.polygon(pts, outline=(255, 0, 255))
rv = [px(x, z) for x, z in G["river"]]
d.line(rv, fill=(0, 255, 255), width=1)
lk = G["lake"]
import math
lake = []
for i in range(200):
    a = 2 * math.pi * i / 200
    wob = 1 + lk["k3"] * math.sin(3 * a + lk["p3"]) + lk["k5"] * math.sin(5 * a + lk["p5"])
    lake.append(px(lk["c"][0] + math.cos(a) * lk["rx"] * wob, lk["c"][1] + math.sin(a) * lk["rz"] * wob))
d.polygon(lake, outline=(0, 255, 255))
ov.save(D + "overlay.png")

# match score: plan footprint pixels that the game map shows as building, and vice versa
arr = np.asarray(Image.open(mp).convert("RGB").crop((int((X0 - WX0) / K), int((Z0 - WZ0) / K), int((X1 - WX0) / K), int((Z1 - WZ0) / K)))).astype(int)
era = ["4a2a1c", "6e3322", "8e3f26", "ad4c2a", "c45f30", "d9803a", "d8a640", "e9d27a", "86b0a0", "5b82b0", "7b6fb8", "e88a68", "b45f9a"]
cols = np.array([[int(c[i:i + 2], 16) for i in (0, 2, 4)] for c in era])
h, w = arr.shape[:2]
game_b = np.zeros((h, w), bool)
for c in cols:
    game_b |= (np.abs(arr - c).sum(axis=2) < 40)
plan_b = Image.new("L", (w, h), 0)
pd = ImageDraw.Draw(plan_b)
for b in G["buildings"]:
    pd.polygon([((x - X0) / K, (z - Z0) / K) for x, z in b["p"]], fill=255)
plan_b = np.asarray(plan_b) > 0
inter = (plan_b & game_b).sum()
print("map", os.path.basename(mp))
print("plan building pixels %d, game %d, both %d -> recall %.1f%%, precision %.1f%%" % (plan_b.sum(), game_b.sum(), inter, 100 * inter / max(1, plan_b.sum()), 100 * inter / max(1, game_b.sum())))
side = Image.new("RGB", (crop.width * 2 + 10, crop.height), "white")
pl = Image.open(D + "planskiss_v2.png").convert("RGB")
side.paste(ov, (0, 0))
side.save(D + "overlay_full.png")

# per building: does the game map show a building pixel inside (or within 1 px of) its footprint?
hsv = np.asarray(Image.open(mp).convert("RGB").crop((int((X0 - WX0) / K), int((Z0 - WZ0) / K), int((X1 - WX0) / K), int((Z1 - WZ0) / K))).convert("HSV")).astype(int)
gb2 = np.zeros((h, w), bool)
for c in cols:
    ch = np.asarray(Image.new("RGB", (1, 1), tuple(int(v) for v in c)).convert("HSV")).astype(int)[0, 0]
    dh = np.minimum(np.abs(hsv[:, :, 0] - ch[0]), 256 - np.abs(hsv[:, :, 0] - ch[0]))
    gb2 |= (dh < 10) & (np.abs(hsv[:, :, 1] - ch[1]) < 45)
found = 0
miss = []
for b in G["buildings"]:
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).polygon([((x - X0) / K, (z - Z0) / K) for x, z in b["p"]], fill=255, outline=255)
    mm = np.asarray(m) > 0
    if (gb2 & mm).any(): found += 1
    else: miss.append((b["k"], [round(v) for v in np.mean(b["p"], axis=0)]))
print("buildings shown where the plan has them: %d / %d" % (found, len(G["buildings"])))
print("missing:", miss[:20])
# roads: plan centre-line samples that fall on a road-grey or building pixel of the game map
road_ok = 0; road_n = 0
grey = (np.abs(arr - np.array([0x4a, 0x4d, 0x52])).sum(axis=2) < 70) | (hsv[:, :, 1] < 40) & (hsv[:, :, 2] < 120)
for r in G["roads"]:
    for x, z in r["p"][::3]:
        i, j = int((x - X0) / K), int((z - Z0) / K)
        if 0 <= i < w and 0 <= j < h:
            road_n += 1
            if grey[max(0, j - 1):j + 2, max(0, i - 1):i + 2].any(): road_ok += 1
print("road centre-line points on a game road: %.1f%% of %d" % (100 * road_ok / max(1, road_n), road_n))
