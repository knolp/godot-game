"""Paints the shop-sign atlas for scripts/signs.gd.

    python3 tools/signs/make_signs.py    (writes assets/signs/signs.png and data/signs.json)

Every sign is a 512 x 128 cell (4:1) in an 8 x 16 grid. All the names are made up (generic
trades and invented shop names, no real brands). Sets: midtown (English), sweden, norway,
finland (Finnish / Swedish pairs, as in Åbo), denmark, plus a few that read in any of them. Some signs are
'letters' only: the background is transparent, so they read as letters mounted on the wall.

Fonts: DejaVu (free licence), Liberation (OFL), Poppins and Lora (OFL), from the system.
"""
import json
import os
import random

from PIL import Image, ImageDraw, ImageFont

W, H = 512, 128
COLS, ROWS = 8, 18
SS = 2
HERE = os.path.dirname(__file__)
ROOT = os.path.join(HERE, "..", "..")

FONTS = {
    "sans": "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "cond": "/usr/share/fonts/truetype/dejavu/DejaVuSansCondensed-Bold.ttf",
    "serif": "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf",
    "pop": "/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf",
    "popm": "/usr/share/fonts/truetype/google-fonts/Poppins-Medium.ttf",
    "lora": "/usr/share/fonts/truetype/google-fonts/Lora-Variable.ttf",
    "lib": "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf",
}

SETS = {
    "midtown": ["DELI", "COFFEE", "PHARMACY", "PIZZA", "BOOKS", "DINER", "BAGELS", "LAUNDROMAT",
                "HARDWARE", "SUSHI", "BAR & GRILL", "WINES & SPIRITS", "BARBER", "BAKERY", "FLOWERS",
                "SHOES", "OPTICIAN", "JEWELRY", "NOODLE HOUSE", "TACOS", "BURGERS", "CAFE", "GROCERY",
                "THEATRE", "HOTEL", "BANK", "ELECTRONICS", "RECORDS", "TOYS", "GYM", "TAILOR",
                "DRY CLEANING", "NEWS", "STEAKHOUSE", "BISTRO", "TEA ROOM"],
    "sweden": ["Bageri Solros", "Konditori Kanel", "Kaffebaren", "Café Linnea", "Frisör Saxen",
               "Blomsterhandel", "Apotek Lärkan", "Optiker Klar", "Bokhandel", "Antikvariat",
               "Cykelverkstan", "Järnhandel", "Fiskaffär", "LIVS", "Pizzeria Napoli", "Sushi Hana",
               "Thai Kök", "Kebab & Grill", "Restaurang Sjöbris", "Tobak & Tidningar", "Second Hand",
               "Leksaker", "Skor & Väskor", "Guldsmed", "Urmakare", "Mäklarbyrå", "Tandläkare",
               "Gatukök", "Glassbaren", "Godisbutik", "Bistro Nord", "Vinbar", "Café Fika",
               "Kemtvätt", "Skomakare", "Bio Royal", "Hotell Stjärnan", "Vandrarhem", "Sport & Fritid",
               "Ostbutik", "Charkuteri", "Hantverk", "Inramning", "Foto"],
    "norway": ["Bakeri", "Kolonial", "Kafé", "Frisør", "Sportsbutikk", "Fiskeutstyr", "Bokhandel",
               "Apotek", "Gatekjøkken", "Kro & Pub", "Husflid", "Jernvare"],
    "finland": ["Kahvila | Kafé", "Apteekki | Apotek", "Leipomo | Bageri", "Kirjakauppa | Bokhandel",
                "Kukkakauppa | Blomsterhandel", "Ravintola | Restaurang", "Parturi | Frisör",
                "Lelukauppa | Leksaker", "Kenkäkauppa | Skoaffär", "Optikko | Optiker",
                "Kauppahalli | Saluhall", "Kello | Ur", "Grilli", "Pizzeria", "Sauna & Spa", "Kirpputori"],
    "denmark": ["Bageri", "Konditori", "Smørrebrød", "Kaffebar", "Café Havnen", "Frisør", "Apotek", "Boghandel",
                "Blomster", "Cykler", "Vinhandel", "Isbutik", "Pølsevogn", "Bodega", "Fiskehandler", "Brugsen",
                "Antikvariat", "Guldsmed", "Optiker", "Kiosk", "Ostebutik", "Slagter", "Legetøj", "Hotel Ankeret"],
}

# background, text, border (None for none)
PALETTES = [
    ((22, 42, 70), (238, 230, 205), (200, 170, 90)),
    ((18, 18, 20), (240, 236, 226), None),
    ((120, 30, 30), (245, 238, 220), None),
    ((236, 230, 214), (30, 40, 50), (30, 40, 50)),
    ((40, 70, 52), (240, 230, 200), (210, 190, 120)),
    ((246, 246, 244), (180, 30, 40), None),
    ((60, 60, 64), (250, 210, 80), None),
    ((198, 160, 70), (30, 26, 22), None),
    ((90, 40, 70), (240, 230, 240), None),
    ((30, 90, 140), (255, 255, 255), None),
    ((220, 90, 40), (255, 250, 240), None),
    ((130, 160, 150), (20, 30, 30), None),
]


def fit_font(path, text, maxw, maxh):
    size = maxh
    while size > 8:
        f = ImageFont.truetype(path, size)
        box = f.getbbox(text)
        if box[2] - box[0] <= maxw and box[3] - box[1] <= maxh:
            return f
        size -= 2
    return ImageFont.truetype(path, 8)


def paint(text, rnd):
    w, h = W * SS, H * SS
    letters = rnd.random() < 0.22
    bg, fg, border = rnd.choice(PALETTES)
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0) if letters else bg + (255,))
    d = ImageDraw.Draw(im)
    if not letters:
        if border:
            d.rectangle([10, 10, w - 11, h - 11], outline=border + (255,), width=6)
        # a little weathering: a darker band at the bottom edge, faint streaks
        for k in range(30):
            x = rnd.uniform(0, w)
            d.line([(x, rnd.uniform(0, h * 0.4)), (x + rnd.uniform(-6, 6), h)], fill=tuple(max(0, c - 14) for c in bg) + (255,), width=2)
    else:
        fg = rnd.choice([(240, 236, 226), (30, 30, 32), (200, 170, 90), (180, 40, 40), (250, 250, 250)])
    font_key = rnd.choice(["sans", "cond", "serif", "pop", "popm", "lora", "lib"])
    if "|" in text:
        # Finnish above, Swedish below, as on bilingual signs in Åbo
        a, b = [t.strip() for t in text.split("|")]
        f1 = fit_font(FONTS[font_key], a, w * 0.86, h * 0.42)
        f2 = fit_font(FONTS[font_key], b, w * 0.8, h * 0.3)
        for t, f, yc in [(a, f1, h * 0.34), (b, f2, h * 0.74)]:
            bb = f.getbbox(t)
            d.text(((w - (bb[2] - bb[0])) / 2 - bb[0], yc - (bb[3] + bb[1]) / 2), t, font=f, fill=fg + (255,))
    else:
        f = fit_font(FONTS[font_key], text, w * 0.86, h * 0.62)
        bb = f.getbbox(text)
        x = (w - (bb[2] - bb[0])) / 2 - bb[0]
        y = (h - (bb[3] - bb[1])) / 2 - bb[1]
        if letters:
            # mounted letters cast a slight shadow on the wall
            d.text((x + 4, y + 5), text, font=f, fill=(0, 0, 0, 110))
        d.text((x, y), text, font=f, fill=fg + (255,))
    return im.resize((W, H), Image.LANCZOS)


def traffic(kind):
    """Road signs, drawn in the left half of a cell (the sign quad uses a square sub-rect)."""
    w, h = W * SS, H * SS
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    S = h          # a square of side h at the left
    cx, cy = S / 2, S / 2
    if kind.startswith("warn"):
        # yellow triangle, red rim, black figure (Swedish warning signs are yellow)
        pts = [(cx, 10), (S - 10, S - 14), (10, S - 14)]
        d.polygon(pts, fill=(200, 30, 30, 255))
        inner = [(cx, 40), (S - 38, S - 30), (38, S - 30)]
        d.polygon(inner, fill=(248, 200, 30, 255))
        if kind == "warn_moose":
            # a moose: body, legs, neck, head with a muzzle and antlers
            b = (cx - 46, cy + 12, cx + 30, cy + 46)
            d.ellipse(b, fill=(10, 10, 10, 255))
            for lx in (cx - 38, cx - 26, cx + 14, cx + 24):
                d.rectangle([lx, cy + 36, lx + 6, cy + 74], fill=(10, 10, 10, 255))
            d.polygon([(cx + 20, cy + 18), (cx + 34, cy - 8), (cx + 44, cy - 4), (cx + 34, cy + 26)], fill=(10, 10, 10, 255))
            d.polygon([(cx + 34, cy - 10), (cx + 62, cy + 2), (cx + 60, cy + 12), (cx + 36, cy + 6)], fill=(10, 10, 10, 255))
            d.line([(cx + 34, cy - 10), (cx + 26, cy - 26), (cx + 18, cy - 30)], fill=(10, 10, 10, 255), width=5)
            d.line([(cx + 26, cy - 26), (cx + 34, cy - 34)], fill=(10, 10, 10, 255), width=5)
        elif kind == "warn_kids":
            for k, x0 in enumerate((cx - 30, cx + 6)):
                hh = 0 if k == 0 else 12
                d.ellipse([x0, cy - 16 + hh, x0 + 18, cy + 2 + hh], fill=(10, 10, 10, 255))
                d.rectangle([x0 + 3, cy + 4 + hh, x0 + 15, cy + 40], fill=(10, 10, 10, 255))
                d.line([(x0 + 5, cy + 38), (x0 - 2, cy + 62)], fill=(10, 10, 10, 255), width=6)
                d.line([(x0 + 13, cy + 38), (x0 + 20, cy + 62)], fill=(10, 10, 10, 255), width=6)
    elif kind.startswith("speed"):
        n = kind.split("_")[1]
        d.ellipse([8, 8, S - 8, S - 8], fill=(200, 30, 30, 255))
        d.ellipse([30, 30, S - 30, S - 30], fill=(248, 200, 30, 255))
        f = fit_font(FONTS["sans"], n, S * 0.5, S * 0.4)
        bb = f.getbbox(n)
        d.text((cx - (bb[2] + bb[0]) / 2, cy - (bb[3] + bb[1]) / 2), n, font=f, fill=(10, 10, 10, 255))
    elif kind == "bus":
        d.rectangle([8, 8, S - 8, S - 8], fill=(40, 120, 70, 255))
        d.rectangle([22, 22, S - 22, S - 22], fill=(248, 200, 30, 255))
        f = fit_font(FONTS["sans"], "H", S * 0.6, S * 0.6)
        bb = f.getbbox("H")
        d.text((cx - (bb[2] + bb[0]) / 2, cy - (bb[3] + bb[1]) / 2), "H", font=f, fill=(40, 120, 70, 255))
    elif kind == "parking":
        d.rectangle([8, 8, S - 8, S - 8], fill=(30, 80, 160, 255))
        f = fit_font(FONTS["sans"], "P", S * 0.7, S * 0.7)
        bb = f.getbbox("P")
        d.text((cx - (bb[2] + bb[0]) / 2, cy - (bb[3] + bb[1]) / 2), "P", font=f, fill=(255, 255, 255, 255))
    return im.resize((W, H), Image.LANCZOS)


TRAFFIC = ["warn_moose", "warn_kids", "speed_30", "speed_50", "speed_70", "speed_90", "bus", "parking"]


def main():
    rnd = random.Random(11)
    atlas = Image.new("RGBA", (W * COLS, H * ROWS), (0, 0, 0, 0))
    index = {}
    i = 0
    for name, words in SETS.items():
        index[name] = []
        for t in words:
            if i >= COLS * ROWS:
                break
            atlas.paste(paint(t, rnd), ((i % COLS) * W, (i // COLS) * H))
            index[name].append(i)
            i += 1
    index["traffic"] = []
    for t in TRAFFIC:
        atlas.paste(traffic(t), ((i % COLS) * W, (i // COLS) * H))
        index["traffic"].append(i)
        index[t] = [i]
        i += 1
    os.makedirs(os.path.join(ROOT, "assets", "signs"), exist_ok=True)
    atlas.save(os.path.join(ROOT, "assets", "signs", "signs.png"), optimize=True)
    with open(os.path.join(ROOT, "data", "signs.json"), "w") as f:
        json.dump({"cols": COLS, "rows": ROWS, "sets": index}, f)
    print(i, "signs")


if __name__ == "__main__":
    main()
