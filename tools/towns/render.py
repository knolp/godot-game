"""Draws growth.json: one map per era (timeline), a big final plan coloured by build era, a GIF."""
import json, math, sys, os
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Rectangle
from matplotlib.collections import PolyCollection, LineCollection
from matplotlib import font_manager
from PIL import Image

D = "./"
for f in font_manager.findSystemFonts():
    if "Inter" in f: font_manager.fontManager.addfont(f)
plt.rcParams["font.family"] = "Inter"
SRC = next((a for a in sys.argv[1:] if a.endswith(".json")), D + "growth.json")
TAG = "" if SRC.endswith("growth.json") else "_" + os.path.basename(SRC)[:-5]
G = json.load(open(SRC))
WINTER = G.get("winter", False)
X0, X1, Z0, Z1 = G["bounds"]
ERAS = G["eras"]
# land cover: farmland as a patchwork of fields, forest floor elsewhere
FM = np.array(G["farm"], bool)
hh, ww = FM.shape
cover = np.zeros((hh, ww, 3))
tones = [np.array(c) / 255 for c in ((222, 216, 160), (205, 211, 140), (232, 222, 172), (196, 204, 128), (214, 200, 150))]
if WINTER: tones = [np.array(c) / 255 for c in ((236, 240, 244), (226, 232, 238), (242, 244, 246), (220, 228, 234), (232, 236, 240))]
for j in range(hh):
    for i in range(ww):
        x, z = X0 + (i + 0.5) * 8, Z0 + (j + 0.5) * 8
        if FM[j, i]:
            k = hash((int((x + z * 0.35 + 3000) // 70), int((z - x * 0.25 + 3000) // 55))) % len(tones)
            cover[j, i] = tones[k]
        else:
            cover[j, i] = (0.47, 0.6, 0.38) if not WINTER else (0.78, 0.82, 0.84)
bg = cover
TREES = G["trees"]

ERA_COL = {1000: "#4a2a1c", 1270: "#6e3322", 1550: "#8e3f26", 1643: "#ad4c2a", 1702: "#c45f30", 1866: "#d9803a",
           1900: "#d8a640", 1930: "#e9d27a", 1950: "#86b0a0", 1965: "#5b82b0", 1975: "#7b6fb8", 1985: "#e88a68", 2010: "#b45f9a"}
SEQ = ["#4a2a1c", "#6e3322", "#8e3f26", "#ad4c2a", "#c45f30", "#d9803a", "#d8a640", "#e9d27a", "#86b0a0", "#5b82b0", "#7b6fb8", "#e88a68", "#b45f9a"]
if not SRC.endswith("growth.json"):
    ERA_COL = {e: SEQ[min(len(SEQ) - 1, round(k * (len(SEQ) - 1) / max(1, len(ERAS) - 1)))] for k, e in enumerate(ERAS)}
def era_col(e):
    ks = [k for k in ERA_COL if k <= e]
    return ERA_COL[max(ks)]
SPECIAL = {"academy": "#e8e0c8", "observatory": "#f0ece0", "terminal": "#5a7ea8", "cathedral": "#7a1410", "castle": "#d98c86", "church": "#7a1410", "station": "#2c5aa0", "centrum": "#33476b", "school": "#d9a520"}
ROAD = {"ring": ("#ffffff", "#6b6b6b"), "motorway": ("#e8a33a", "#8a5a14"), "main": ("#f6cf72", "#8a6a24"), "ring": ("#ffffff", "#6b6b6b"), "street": ("#ffffff", "#7c7c7c"),
        "lane": ("#fbf6ea", "#9a8d74"), "old": ("#e9dcc0", "#8f7a56"), "bridge": ("#d8d8d8", "#555"), "ford": ("#cdbb92", "#8f7a56"),
        "path": (None, "#c2462e"), "rail": ("#222", "#222")}

def alive(o, t): return o["era"] <= t and (o["gone"] is None or o["gone"] > t)

def draw(ax, t, final=False, color_by_era=True, show_labels=True, lab_size=1.0):
    ax.set_xlim(X0, X1); ax.set_ylim(Z1, Z0); ax.set_aspect("equal"); ax.axis("off")
    ax.imshow(bg, extent=(X0, X1, Z1, Z0), zorder=0, interpolation="bilinear")
    # trees: forest trees until something is built where they stand; garden trees with their house
    vis = []
    for tr in TREES:
        if len(tr) != 6:
            if tr[2] is not None and tr[2] <= t: continue
        else:
            if tr[4] > t or (tr[5] is not None and tr[5] <= t): continue
        vis.append(tr)
    if vis:
        a = np.array([[q[0], q[1], q[3]] for q in vis])
        sz = (a[:, 2] * 2 * SC) ** 2 * 1.15
        ax.scatter(a[:, 0] + 0.8, a[:, 1] + 0.8, s=sz, c="#2c4a26", alpha=0.55, linewidths=0, zorder=7.5)
        ax.scatter(a[:, 0], a[:, 1], s=sz, c="#4d7d3c" if not WINTER else "#2f4f3a", linewidths=0, zorder=7.6)
        ax.scatter(a[:, 0] - a[:, 2] * 0.25, a[:, 1] - a[:, 2] * 0.25, s=sz * 0.35, c="#79a85a" if not WINTER else "#eef3f5", linewidths=0, zorder=7.7)
    # water
    if "water4" in G:
        wm = np.array([[c == "1" for c in row] for row in G["water4"]])
        rgba = np.zeros(wm.shape + (4,)); rgba[wm] = (0.27, 0.5, 0.68, 1.0)
        ax.imshow(rgba, extent=(X0, X1, Z1, Z0), zorder=3, interpolation="bilinear")
    for poly in [G[k] for k in ("lake", "asnen") if k in G]:
        ax.add_patch(Polygon(poly, fc="#6fa3c8", ec="#3d77a0", lw=0.9, zorder=3))
    rv = np.array(G["river"])
    ax.plot(rv[:, 0], rv[:, 1], color="#3d77a0", lw=G["river_w"] * 0.62 * SC + 1.4, zorder=3.2, solid_capstyle="round")
    ax.plot(rv[:, 0], rv[:, 1], color="#6fa3c8", lw=G["river_w"] * 0.62 * SC, zorder=3.3, solid_capstyle="round")
    if "esker" in G:
        es = np.array(G["esker"])
        ax.plot(es[:, 0], es[:, 1], color="#5f7f3f", lw=14 * SC, alpha=0.35, zorder=1.5, solid_capstyle="round")
    for nm, (c, r) in G.get("hills", {}).items():
        for k in range(4):
            ax.add_patch(plt.Circle(c, r * (1 - k * 0.22), fc="none", ec="#8a8070", lw=0.6, alpha=0.5, zorder=1.6))
    # parks, forest, squares
    for p in G["parks"]:
        if p["era"] > t: continue
        fc = {"forest": "#4f8a4a", "oakforest": "#4f8a4a", "park": "#9bcf80" if not WINTER else "#dfe8e4", "garden": "#9bcf80", "square": "#efe2c0", "beach": "#f3e3a9"}[p["kind"]]
        al = {"forest": 0.0, "oakforest": 0.0, "square": 1.0, "beach": 1.0}.get(p["kind"], 0.8)
        ax.add_patch(Polygon(p["pts"], fc=fc, ec="none", alpha=al, zorder=2 if p["kind"] in ("forest", "park", "garden") else 4.2))
    # roads (casing under fill)
    rs = [r for r in G["roads"] if alive(r, t)]
    for r in sorted(rs, key=lambda r: r["w"]):
        p = np.array(r["pts"])
        fc, ec = ROAD[r["kind"]]
        lw = max(0.6, r["w"] * 0.62 * SC)
        if r["kind"] == "rail":
            ax.plot(p[:, 0], p[:, 1], color="#222", lw=3.2 * SC / 0.62 * 0.62, zorder=6.5)
            ax.plot(p[:, 0], p[:, 1], color="#fff", lw=1.2 * SC, zorder=6.6, ls=(0, (3, 3)))
            continue
        if r["kind"] == "path":
            ax.plot(p[:, 0], p[:, 1], color=ec, lw=1.0, zorder=6, ls=(0, (2, 1.5)))
            continue
        z = 5.6 if r["kind"] in ("motorway", "main") else 5.0
        ax.plot(p[:, 0], p[:, 1], color=ec, lw=lw + 1.1, zorder=z, solid_capstyle="round")
        ax.plot(p[:, 0], p[:, 1], color=fc, lw=lw, zorder=z + 0.1, solid_capstyle="round")
    if t >= 1985:
        for j in G.get("jetties", []):
            ax.plot([j[0][0], j[1][0]], [j[0][1], j[1][1]], color="#7a5a3a", lw=1.2, zorder=4)
    # buildings
    polys, cols, eds = [], [], []
    for b in G["buildings"]:
        if not alive(b, t): continue
        polys.append(b["pts"])
        if b["kind"] in SPECIAL: c = SPECIAL[b["kind"]]
        elif color_by_era: c = era_col(b["era"])
        else: c = "#c25a3c"
        if not final and b["era"] == t: eds.append("#111")
        else: eds.append("#3a2a20")
        cols.append(c)
    pc = PolyCollection(polys, facecolors=cols, edgecolors=eds, linewidths=0.35, zorder=8)
    ax.add_collection(pc)
    # this era's new buildings get a soft glow on the timeline
    if not final:
        new = [b["pts"] for b in G["buildings"] if b["era"] == t]
        if new: ax.add_collection(PolyCollection(new, facecolors="none", edgecolors="#ffe14d", linewidths=1.8 * SC, zorder=7.9, alpha=0.9))
    if show_labels:
        for l in G["labels"]:
            if l["era"] > t or (l.get("gone") is not None and l["gone"] <= t): continue
            lm = l["kind"] == "landmark"
            ax.text(l["p"][0], l["p"][1], l["text"], fontsize=(8.5 if lm else 9.5) * lab_size, ha="center", va="center",
                    color="#3a1a10" if lm else "#222", fontweight="bold", zorder=20,
                    bbox=dict(boxstyle="round,pad=0.2", fc="white", ec="none", alpha=0.75))

def timeline():
    global SC
    SC = 0.42
    paths = []
    for t in ERAS:
        fig = plt.figure(figsize=(7.2, 7.6), dpi=110)
        ax = fig.add_axes([0, 0, 1, 0.9])
        draw(ax, t, lab_size=0.8)
        title, text = G["events"][str(t)]
        fig.text(0.03, 0.965, f"{t}", fontsize=22, fontweight="bold", color=era_col(t), va="center")
        fig.text(0.2, 0.968, title, fontsize=15, fontweight="bold", color="#222", va="center")
        fig.text(0.2, 0.925, text.replace("\n", " "), fontsize=7.6, color="#444", va="center", wrap=True)
        p = D + f"era{TAG}_{t}.png"
        fig.savefig(p, facecolor="#fbfaf6"); plt.close(fig)
        paths.append(p)
    ims = [Image.open(p).convert("RGB") for p in paths]
    w, h = ims[0].size
    cols = 4; rows = math.ceil(len(ims) / cols)
    sheet = Image.new("RGB", (cols * w, rows * h), (251, 250, 246))
    for k, im in enumerate(ims): sheet.paste(im, ((k % cols) * w, (k // cols) * h))
    sheet = sheet.resize((sheet.width * 2 // 3, sheet.height * 2 // 3), Image.LANCZOS)
    sheet.save(D + f"tidslinje{TAG}.png")
    ims[0].save(D + f"tillvaxt{TAG}.gif", save_all=True, append_images=ims[1:] + [ims[-1]] * 2, duration=1600, loop=0)

def final():
    global SC
    SC = 0.78
    fig = plt.figure(figsize=(17, 13.4), dpi=130)
    ax = fig.add_axes([0.005, 0.01, 0.715, 0.98])
    draw(ax, ERAS[-1], final=True)
    ax.annotate("", xy=(215, 1190), xytext=(215, 1245), arrowprops=dict(arrowstyle="-|>", lw=2, color="#222"), zorder=30)
    ax.text(215, 1175, "N", fontsize=13, fontweight="bold", ha="center", zorder=30)
    ax.add_patch(Rectangle((40, 2215), 100, 8, fc="#222", zorder=30)); ax.add_patch(Rectangle((140, 2215), 100, 8, fc="white", ec="#222", zorder=30))
    for x, s in ((40, "0"), (140, "100"), (240, "200 m")): ax.text(x, 2238, s, fontsize=8, ha="center", zorder=30)
    p = fig.add_axes([0.73, 0.01, 0.26, 0.98]); p.axis("off"); p.set_xlim(0, 1); p.set_ylim(1, 0)
    p.text(0, 0.03, G.get("title", "FYRISSTAD"), fontsize=26, fontweight="bold", color="#7a1f1b", va="top")
    p.text(0, 0.075, G.get("subtitle", "Planskiss v2 · vuxen fram över tusen år"), fontsize=11, color="#555", va="top")
    p.text(0, 0.1, "Varje hus är färgat efter när det byggdes.", fontsize=10, color="#555", va="top")
    y = 0.14
    for t in ERAS:
        title, text = G["events"][str(t)]
        p.add_patch(Rectangle((0, y), 0.06, 0.016, fc=era_col(t), ec="#3a2a20", lw=0.5, transform=p.transData))
        p.text(0.085, y - 0.002, f"{t}  {title}", fontsize=10.5, fontweight="bold", va="top")
        p.text(0.085, y + 0.019, text, fontsize=7.7, color="#444", va="top", linespacing=1.3)
        y += 0.031 + 0.0128 * (text.count("\n") + 1)
    fig.savefig(D + f"planskiss{TAG or "_v2"}.png", facecolor="#fbfaf6"); plt.close(fig)

SC = 0.5
if "final" in sys.argv or len(sys.argv) == 1: final()
if "timeline" in sys.argv or len(sys.argv) == 1: timeline()
print("ok")
