#!/usr/bin/env python3
"""Procedural pixel-art generator for Gambit Swarm (HD-2D pass). Code-authored, no external assets.

Writes:
  art/sprites/units/<id>.png    spritesheets, frame 32x32, rows: idle, move, attack (4 frames each)
  art/sprites/towers/<type>.png spritesheets, frame 40x56, rows: idle, attack (4 frames each)
  art/sprites/sprites.json      frame sizes / animation table read by the 3D view
  art/fx/*.png                  particle + decal textures (soft dot, spark, ring, smoke, range ring)
  art/ui/frame.png              9-slice pixel panel frame for the menu theme
Run:  python3 tools/art/gen_sprites.py   (deterministic; re-running gives identical files)
"""
import colorsys, json, math, os, random
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "art")
UW, UH = 32, 32
TW, TH = 40, 56
FR = 4


def hexc(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


def mul(c, f):
    return (max(0, min(255, int(c[0] * f))), max(0, min(255, int(c[1] * f))), max(0, min(255, int(c[2] * f))), c[3])


def hsv(h, s, v, a=255):
    r, g, b = colorsys.hsv_to_rgb(h % 1.0, s, v)
    return (int(r * 255), int(g * 255), int(b * 255), a)


# ------------------------------------------------------------------ post passes
def shade(img, hi=1.28, lo=0.68):
    """Pixel-art lighting: light from the upper-left. Highlight pixels whose upper/left neighbour is
    empty, darken pixels whose lower/right neighbour is empty (classic 1px bevel)."""
    w, h = img.size
    src = img.load()
    out = img.copy()
    o = out.load()
    for y in range(h):
        for x in range(w):
            c = src[x, y]
            if c[3] == 0 or c[3] == 254:  # 254 = emissive/no-shade marker
                continue
            up = src[x, y - 1][3] if y > 0 else 0
            lf = src[x - 1, y][3] if x > 0 else 0
            dn = src[x, y + 1][3] if y < h - 1 else 0
            rt = src[x + 1, y][3] if x < w - 1 else 0
            if up == 0 or lf == 0:
                o[x, y] = mul(c, hi)
            elif dn == 0 or rt == 0:
                o[x, y] = mul(c, lo)
    return out


def outline(img, col=(16, 14, 22, 255)):
    w, h = img.size
    src = img.load()
    out = img.copy()
    o = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] != 0:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] != 0:
                    o[x, y] = col
                    break
    return out


EMISSIVE = {}  # id(img) -> emission mask, collected by sheet()


def finalize(img):
    img = outline(shade(img))
    px = img.load()
    em = Image.new("RGBA", img.size, (0, 0, 0, 255))
    e = em.load()
    for y in range(img.size[1]):  # clear the emissive marker alpha, record it in the emission map
        for x in range(img.size[0]):
            if px[x, y][3] == 254:
                px[x, y] = px[x, y][:3] + (255,)
                e[x, y] = px[x, y][:3] + (255,)
    EMISSIVE[id(img)] = em
    return img


def glow(c):
    """Emissive pixel (not shaded). Alpha 254 is a marker removed in finalize()."""
    return c[:3] + (254,)


# ------------------------------------------------------------------ units (32x32, feet at y=29)
BIO = dict(b0=hexc("#2f6b34"), b1=hexc("#4f9a3f"), b2=hexc("#8fd14f"), p0=hexc("#5a2a78"), p1=hexc("#9b4fc9"), eye=hexc("#ffe14d"))
TEC = dict(m0=hexc("#3a444d"), m1=hexc("#6d7b86"), m2=hexc("#b5c3cc"), c=hexc("#3fe9ff"), c2=hexc("#a6f6ff"), d=hexc("#20262c"))


def legs(d, cx, y, n, spread, phase, col, length=3):
    for i in range(n):
        x = cx - spread + (2 * spread * i) // max(1, n - 1)
        off = int(round(math.sin(phase + i * math.pi) * 1.5))
        d.line([(x, y), (x + off, y + length)], fill=col)


def u_swarmling(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    ph = f * math.pi / 2
    bob = (f % 2) if anim == "move" else (1 if anim == "idle" and f in (1, 2) else 0)
    lunge = [0, 2, 4, 1][f] if anim == "attack" else 0
    cx, by = 15 + lunge, 24 - bob
    legs(d, cx, by + 1, 4, 5, ph if anim == "move" else 0, BIO["b0"], 4 - (0 if anim != "idle" else 0))
    d.ellipse([cx - 7, by - 6, cx + 4, by + 2], fill=BIO["b1"])           # abdomen
    d.ellipse([cx - 5, by - 5, cx - 1, by - 2], fill=BIO["p1"])           # purple spot
    d.ellipse([cx + 2, by - 7, cx + 9, by - 1], fill=BIO["b2"])           # head
    d.point([(cx + 7, by - 5)], fill=glow(BIO["eye"]))
    jaw = 2 if anim == "attack" and f in (1, 2) else 0
    d.line([(cx + 9, by - 4), (cx + 11, by - 5 - jaw)], fill=BIO["p0"])
    d.line([(cx + 9, by - 2), (cx + 11, by - 1 + jaw)], fill=BIO["p0"])
    return finalize(im)


def u_brute(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    bob = [0, 1, 0, 1][f] if anim == "move" else ([0, 0, 1, 1][f] if anim == "idle" else 0)
    cx, by = 15, 29
    step = [0, 2, 0, -2][f] if anim == "move" else 0
    d.rectangle([cx - 6 + step, by - 6, cx - 3 + step, by], fill=BIO["b0"])  # legs
    d.rectangle([cx + 2 - step, by - 6, cx + 5 - step, by], fill=BIO["b0"])
    top = by - 22 + bob
    d.ellipse([cx - 10, top + 2, cx + 9, by - 4 + bob], fill=BIO["b1"])     # torso
    d.ellipse([cx - 6, top + 8, cx + 5, by - 7 + bob], fill=BIO["b2"])      # belly
    for i in range(3):                                                       # purple back spikes
        x = cx - 8 + i * 4
        d.polygon([(x, top + 4), (x + 2, top - 1 - (i % 2)), (x + 3, top + 4)], fill=BIO["p1"])
    d.ellipse([cx + 3, top + 2, cx + 10, top + 8], fill=BIO["b1"])          # head
    d.point([(cx + 8, top + 4)], fill=glow(BIO["eye"]))
    raise_ = [0, -6, -8, 2][f] if anim == "attack" else 0
    ax = cx + 9 + (3 if anim == "attack" and f == 3 else 0)
    d.line([(cx + 6, top + 9), (ax, top + 12 + raise_)], fill=BIO["b0"], width=3)  # arm
    d.ellipse([ax - 2, top + 11 + raise_, ax + 3, top + 16 + raise_], fill=BIO["p0"])  # fist
    return finalize(im)


def u_broodmother(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    pulse = [0, 1, 2, 1][f] if anim == "attack" else [0, 0, 1, 1][f]
    cx, by = 15, 27
    legs(d, cx, by - 1, 6, 9, f * math.pi / 2 if anim == "move" else 0, BIO["b0"], 3)
    d.ellipse([cx - 11 - pulse, by - 18 - pulse, cx + 8 + pulse, by + 1], fill=BIO["p0"])   # egg sac
    d.ellipse([cx - 8, by - 15, cx + 4, by - 4], fill=BIO["p1"])
    rnd = random.Random(7)
    for i in range(5):
        ex, ey = cx - 8 + rnd.randint(0, 11), by - 14 + rnd.randint(0, 9)
        d.point([(ex, ey)], fill=glow(hexc("#e9a6ff")))
    d.ellipse([cx + 5, by - 10, cx + 13, by - 2], fill=BIO["b1"])            # head
    d.point([(cx + 11, by - 7)], fill=glow(BIO["eye"])); d.point([(cx + 9, by - 8)], fill=glow(BIO["eye"]))
    if anim == "attack" and f in (1, 2):                                     # healing spores
        for k in range(3):
            d.point([(cx - 4 + k * 4, by - 21 - f - k)], fill=glow(hexc("#69f0ae")))
    return finalize(im)


def irid(f, k=0.0):
    base = 0.78 + 0.09 * f + k
    return hsv(base, 0.55, 0.85), hsv(base + 0.12, 0.6, 0.95), hsv(base - 0.1, 0.65, 0.55)


def u_morph(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    c1, c2, c0 = irid(f)
    cx, by = 15, 29
    sq = [0, 2, 0, -2][f] if anim != "attack" else [0, 3, -3, 0][f]
    hop = [0, 2, 4, 2][f] if anim == "move" else 0
    d.ellipse([cx - 9 - sq // 2, by - 15 + sq - hop, cx + 9 + sq // 2, by - hop], fill=c0)
    d.ellipse([cx - 7, by - 14 + sq - hop, cx + 6, by - 4 - hop], fill=c1)
    d.ellipse([cx - 4, by - 13 + sq - hop, cx + 1, by - 9 + sq - hop], fill=c2)
    d.point([(cx + 3, by - 9 - hop), (cx + 6, by - 9 - hop)], fill=glow(hexc("#ffffff")))
    if anim == "attack" and f in (1, 2):
        d.line([(cx + 8, by - 8), (cx + 14, by - 10 - f)], fill=c1, width=2)
    return finalize(im)


def u_splitter(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    c1, c2, c0 = irid(f, 0.05)
    cx, by = 15, 28
    gap = [0, 1, 2, 1][f] if anim != "attack" else [1, 3, 5, 2][f]
    hop = [0, 1, 2, 1][f] if anim == "move" else 0
    for side in (-1, 1):
        x = cx + side * (5 + gap // 2)
        d.ellipse([x - 7, by - 15 - hop, x + 7, by - 1 - hop], fill=c0)
        d.ellipse([x - 5, by - 13 - hop, x + 4, by - 4 - hop], fill=c1)
        d.ellipse([x - 2, by - 10 - hop, x + 1, by - 7 - hop], fill=glow(c2))  # nucleus
    d.line([(cx - 2, by - 8 - hop), (cx + 2, by - 8 - hop)], fill=c1)
    return finalize(im)


def u_chimera(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    c1, c2, c0 = irid(f, -0.08)
    cx, by = 14, 29
    flap = [0, -3, -5, -2][f]
    step = [0, 2, 0, -2][f] if anim == "move" else 0
    d.polygon([(cx - 2, by - 16), (cx - 13, by - 22 + flap), (cx - 10, by - 12)], fill=c2)  # wing
    d.rectangle([cx - 6 + step, by - 5, cx - 4 + step, by], fill=c0)
    d.rectangle([cx + 3 - step, by - 5, cx + 5 - step, by], fill=c0)
    d.ellipse([cx - 9, by - 17, cx + 9, by - 3], fill=c0)
    d.ellipse([cx - 6, by - 15, cx + 6, by - 6], fill=c1)
    lunge = [0, 2, 3, 0][f] if anim == "attack" else 0
    d.ellipse([cx + 6 + lunge, by - 21, cx + 13 + lunge, by - 14], fill=c1)       # head 1
    d.ellipse([cx + 4, by - 13, cx + 11, by - 7], fill=c2)                       # head 2
    d.point([(cx + 11 + lunge, by - 18), (cx + 9, by - 10)], fill=glow(hexc("#fff59d")))
    d.polygon([(cx - 2, by - 15), (cx + 9, by - 25 + flap), (cx + 4, by - 12)], fill=c2)   # front wing
    return finalize(im)


def u_drone(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    hov = [0, 1, 2, 1][f]
    cx, cy = 15, 17 + hov
    tilt = 2 if anim == "move" else 0
    d.line([(cx - 9, cy - 6 - (f % 2)), (cx + 9, cy - 6 + (f % 2))], fill=TEC["m1"])    # rotor blur
    d.line([(cx, cy - 6), (cx, cy - 3)], fill=TEC["m0"])
    d.ellipse([cx - 8, cy - 4 + tilt // 2, cx + 8, cy + 4], fill=TEC["m1"])
    d.ellipse([cx - 5, cy - 3, cx + 5, cy + 2], fill=TEC["m2"])
    eye = TEC["c2"] if anim == "attack" and f in (1, 2) else TEC["c"]
    d.ellipse([cx + 2, cy - 2, cx + 5, cy + 1], fill=glow(eye))
    d.point([(cx - 8, cy + 3), (cx + 8, cy + 3)], fill=glow(TEC["c"]))
    if anim == "attack" and f == 2:
        d.line([(cx + 6, cy), (cx + 13, cy)], fill=glow(TEC["c2"]))
    return finalize(im)


def u_aegis(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    cx, by = 14, 29
    step = [0, 2, 0, -2][f] if anim == "move" else 0
    bob = [0, 0, 1, 1][f] if anim == "idle" else (f % 2 if anim == "move" else 0)
    d.rectangle([cx - 5 + step, by - 8, cx - 2 + step, by], fill=TEC["m0"])
    d.rectangle([cx + 2 - step, by - 8, cx + 5 - step, by], fill=TEC["m0"])
    d.rectangle([cx - 7, by - 21 + bob, cx + 7, by - 8 + bob], fill=TEC["m1"])
    d.rectangle([cx - 5, by - 19 + bob, cx + 5, by - 11 + bob], fill=TEC["m2"])
    d.rectangle([cx - 3, by - 26 + bob, cx + 3, by - 21 + bob], fill=TEC["m1"])
    d.line([(cx - 1, by - 24 + bob), (cx + 3, by - 24 + bob)], fill=glow(TEC["c"]))
    d.ellipse([cx - 2, by - 17 + bob, cx + 2, by - 13 + bob], fill=glow(TEC["c"]))  # core
    sh = [0, 1, 2, 1][f] if anim == "attack" else 0
    d.rectangle([cx + 8, by - 22 + bob - sh, cx + 11, by - 7 + bob + sh], fill=glow(mul(TEC["c"], 0.8)))  # shield panel
    d.line([(cx + 7, by - 15 + bob), (cx + 8, by - 15 + bob)], fill=TEC["m0"])
    return finalize(im)


def u_disruptor(anim, f):
    im = Image.new("RGBA", (UW, UH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    cx, by = 15, 29
    step = [0, 2, 0, -2][f] if anim == "move" else 0
    for k, x in enumerate((cx - 7, cx, cx + 7)):
        s = step if k % 2 == 0 else -step
        d.line([(cx, by - 12), (x + s, by)], fill=TEC["m0"], width=2)
    d.ellipse([cx - 7, by - 18, cx + 7, by - 9], fill=TEC["m1"])
    d.ellipse([cx - 4, by - 17, cx + 4, by - 12], fill=TEC["m2"])
    d.line([(cx, by - 18), (cx, by - 27)], fill=TEC["m0"], width=1)
    pulse = [0, 1, 2, 1][f]
    col = hexc("#b388ff") if anim != "attack" else TEC["c2"]
    for i in range(3):
        y = by - 26 + i * 3
        d.line([(cx - 2 - (pulse if i == 1 else 0), y), (cx + 2 + (pulse if i == 1 else 0), y)], fill=glow(col))
    d.point([(cx, by - 29)], fill=glow(TEC["c2"]))
    if anim == "attack" and f in (1, 2):
        d.arc([cx - 10 - f * 2, by - 34 - f * 2, cx + 10 + f * 2, by - 18 + f * 2], 200, 340, fill=glow(hexc("#b388ff")))
    return finalize(im)


UNITS = dict(swarmling=u_swarmling, brute=u_brute, broodmother=u_broodmother, morph=u_morph, splitter=u_splitter,
             chimera=u_chimera, drone=u_drone, aegis=u_aegis, disruptor=u_disruptor)
UNIT_ANIMS = ["idle", "move", "attack"]

# ------------------------------------------------------------------ towers (40x56, base at y=55)
STONE = dict(s0=hexc("#3b3a44"), s1=hexc("#5f5d6b"), s2=hexc("#8c8a99"))


def base_plinth(d, col_accent):
    cx = 20
    d.rectangle([cx - 13, 47, cx + 13, 55], fill=STONE["s0"])
    d.rectangle([cx - 12, 44, cx + 12, 50], fill=STONE["s1"])
    d.rectangle([cx - 10, 43, cx + 10, 45], fill=STONE["s2"])
    d.line([(cx - 9, 48), (cx + 9, 48)], fill=glow(col_accent))


def t_gun(anim, f):
    im = Image.new("RGBA", (TW, TH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    acc = hexc("#cfd8dc"); base_plinth(d, hexc("#ffd54f"))
    rec = [0, -2, -1, 0][f] if anim == "attack" else 0
    d.rectangle([14, 30, 26, 43], fill=hexc("#546e7a"))
    d.rectangle([12, 24, 27, 33], fill=hexc("#78909c"))
    d.rectangle([16, 26, 22, 29], fill=acc)
    d.rectangle([27 + rec, 26, 37 + rec, 27], fill=hexc("#37474f"))
    d.rectangle([27 + rec, 30, 37 + rec, 31], fill=hexc("#37474f"))
    d.point([(14, 31)], fill=glow(hexc("#ffd54f") if f % 2 == 0 else hexc("#ff8f00")))
    if anim == "attack" and f in (1, 2):
        d.polygon([(38, 24), (40, 28), (38, 33), (36, 28)], fill=glow(hexc("#fff59d")))
    return finalize(im)


def t_flame(anim, f):
    im = Image.new("RGBA", (TW, TH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    base_plinth(d, hexc("#ff7043"))
    d.ellipse([9, 22, 23, 43], fill=hexc("#bf360c"))           # fuel tank
    d.ellipse([12, 25, 19, 34], fill=hexc("#ff7043"))
    d.rectangle([20, 30, 34, 35], fill=hexc("#5d4037"))       # nozzle
    d.rectangle([33, 29, 36, 36], fill=hexc("#3e2723"))
    pilot = glow(hexc("#ffab40") if f % 2 == 0 else hexc("#ffd180"))
    d.point([(37, 31 + (f % 2))], fill=pilot)
    if anim == "attack":
        L = [3, 6, 4, 2][f]
        for i in range(L):
            d.ellipse([36 + i, 30 - i // 2, 38 + i, 34 + i // 2], fill=glow(hexc("#ff6d00") if i % 2 else hexc("#ffd180")))
    return finalize(im)


def t_tesla(anim, f):
    im = Image.new("RGBA", (TW, TH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    base_plinth(d, hexc("#ffee58"))
    for i in range(5):
        y = 42 - i * 4
        d.rectangle([15 + i // 2, y - 2, 25 - i // 2, y], fill=hexc("#8d6e63") if i % 2 else hexc("#ffb300"))
    d.rectangle([19, 18, 21, 24], fill=hexc("#6d4c41"))
    on = anim == "attack" and f in (1, 2)
    d.ellipse([13, 6, 27, 20], fill=glow(hexc("#fff9c4") if on else hexc("#ffee58")))
    d.ellipse([16, 9, 22, 14], fill=glow(hexc("#ffffff")))
    if anim == "attack" or f == 2:
        rnd = random.Random(f * 13 + (1 if anim == "attack" else 0))
        x, y = 20, 13
        for _ in range(4 if anim == "attack" else 2):
            nx, ny = x + rnd.randint(-6, 6), y + rnd.randint(-6, 2)
            d.line([(x, y), (nx, ny)], fill=glow(hexc("#e1f5fe")))
            x, y = nx, ny
    return finalize(im)


def t_frost(anim, f):
    im = Image.new("RGBA", (TW, TH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    base_plinth(d, hexc("#80deea"))
    d.polygon([(13, 43), (27, 43), (24, 36), (16, 36)], fill=STONE["s1"])
    fl = [0, -1, -2, -1][f]
    top = 14 + fl
    d.polygon([(20, top), (27, top + 10), (20, top + 20), (13, top + 10)], fill=glow(hexc("#4dd0e1")))
    d.polygon([(20, top + 2), (24, top + 10), (20, top + 12)], fill=glow(hexc("#e0f7fa")))
    if anim == "attack":
        r = [3, 7, 11, 14][f]
        d.arc([20 - r, top + 10 - r, 20 + r, top + 10 + r], 0, 360, fill=glow(hexc("#b2ebf2")))
    for k in range(3):
        a = f * 0.8 + k * 2.1
        d.point([(int(20 + math.cos(a) * 10), int(top + 10 + math.sin(a) * 4))], fill=glow(hexc("#e0f7fa")))
    return finalize(im)


def t_pulse(anim, f):
    im = Image.new("RGBA", (TW, TH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    base_plinth(d, hexc("#ea80fc"))
    d.rectangle([17, 30, 23, 43], fill=hexc("#4a148c"))
    d.ellipse([8, 18, 32, 34], fill=hexc("#7b1fa2"))
    d.ellipse([12, 21, 28, 31], fill=hexc("#ba68c8"))
    d.ellipse([17, 23, 23, 29], fill=glow(hexc("#f8bbff")))
    if anim == "attack":
        r = [2, 6, 10, 14][f]
        d.ellipse([20 - r * 1.4, 26 - r * 0.6, 20 + r * 1.4, 26 + r * 0.6], outline=glow(hexc("#ea80fc")))
    else:
        d.point([(20, 16 - f % 2)], fill=glow(hexc("#ea80fc")))
    return finalize(im)


def t_mortar(anim, f):
    im = Image.new("RGBA", (TW, TH), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    base_plinth(d, hexc("#ffab91"))
    d.ellipse([9, 30, 31, 46], fill=hexc("#4e342e"))
    d.ellipse([12, 32, 28, 42], fill=hexc("#6d4c41"))
    rec = [0, 2, 1, 0][f] if anim == "attack" else 0
    d.polygon([(16, 36 + rec), (24, 36 + rec), (30, 18 + rec), (24, 16 + rec)], fill=hexc("#455a64"))
    d.polygon([(23, 15 + rec), (31, 17 + rec), (30, 20 + rec), (22, 18 + rec)], fill=hexc("#263238"))
    if anim == "attack" and f in (1, 2, 3):
        r = f * 2
        d.ellipse([26 - r, 10 - r * 2, 32 + r, 15 - r], fill=hexc("#9e9e9e", 255))
        if f == 1:
            d.ellipse([25, 12, 31, 17], fill=glow(hexc("#ffcc80")))
    d.point([(14, 40)], fill=glow(hexc("#ff8a65") if f % 2 == 0 else hexc("#bf360c")))
    return finalize(im)


TOWERS = dict(gun=t_gun, flame=t_flame, tesla=t_tesla, frost=t_frost, pulse=t_pulse, mortar=t_mortar)
TOWER_ANIMS = ["idle", "attack"]


def sheet(fn, anims, w, h):
    """Returns (albedo sheet, emission sheet)."""
    s = Image.new("RGBA", (w * FR, h * len(anims)), (0, 0, 0, 0))
    em = Image.new("RGBA", s.size, (0, 0, 0, 255))
    for r, a in enumerate(anims):
        for c in range(FR):
            fr = fn(a, c)
            s.paste(fr, (c * w, r * h))
            em.paste(EMISSIVE.pop(id(fr)), (c * w, r * h))
    return s, em


# ------------------------------------------------------------------ fx + ui textures
def fx_textures():
    os.makedirs(os.path.join(OUT, "fx"), exist_ok=True)
    def radial(name, n, fn):
        im = Image.new("RGBA", (n, n)); p = im.load()
        for y in range(n):
            for x in range(n):
                dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
                p[x, y] = fn(math.hypot(dx, dy), dx, dy)
        im.save(os.path.join(OUT, "fx", name))
    radial("soft_dot.png", 32, lambda r, dx, dy: (255, 255, 255, int(255 * max(0.0, 1 - r) ** 2)))
    radial("pixel_dot.png", 8, lambda r, dx, dy: (255, 255, 255, 255 if r < 0.8 else 0))
    radial("spark.png", 16, lambda r, dx, dy: (255, 255, 255, int(255 * max(0.0, 1 - min(abs(dx), abs(dy)) * 6) * max(0.0, 1 - r))))
    radial("ring.png", 64, lambda r, dx, dy: (255, 255, 255, int(255 * max(0.0, 1 - abs(r - 0.85) * 12))))
    radial("range_ring.png", 128, lambda r, dx, dy: (255, 255, 255, (230 if 0.94 < r < 0.99 else (28 if r < 0.94 else 0))))
    rnd = random.Random(3)
    blobs = [(rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), rnd.uniform(0.3, 0.55)) for _ in range(6)]
    radial("smoke.png", 32, lambda r, dx, dy: (255, 255, 255, int(200 * min(1.0, sum(max(0.0, 1 - math.hypot(dx - bx, dy - by) / br) for bx, by, br in blobs)))))


def ui_frame():
    """24x24 9-slice frame: dark fill, double pixel border, gold corner studs (HD-2D menu look)."""
    os.makedirs(os.path.join(OUT, "ui"), exist_ok=True)
    n = 24
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rectangle([0, 0, n - 1, n - 1], fill=hexc("#0b0f16", 240))
    d.rectangle([1, 1, n - 2, n - 2], outline=hexc("#6b5a3a"))
    d.rectangle([3, 3, n - 4, n - 4], outline=hexc("#2e3646"))
    d.rectangle([4, 4, n - 5, n - 5], fill=hexc("#141b26", 236))
    for x, y in ((1, 1), (n - 3, 1), (1, n - 3), (n - 3, n - 3)):
        d.rectangle([x, y, x + 1, y + 1], fill=hexc("#e0b85c"))
    im.save(os.path.join(OUT, "ui", "frame.png"))
    im2 = Image.new("RGBA", (n, n), (0, 0, 0, 0)); d2 = ImageDraw.Draw(im2)  # button frame
    d2.rectangle([0, 0, n - 1, n - 1], fill=hexc("#1d2633"))
    d2.rectangle([0, 0, n - 1, n - 1], outline=hexc("#4a5568"))
    d2.line([(1, 1), (n - 2, 1)], fill=hexc("#6b7a90"))
    d2.line([(1, n - 2), (n - 2, n - 2)], fill=hexc("#0e131a"))
    im2.save(os.path.join(OUT, "ui", "button.png"))


def main():
    meta = {"units": {}, "towers": {}, "pixelSize": 0.05,
            "unitFrame": [UW, UH], "towerFrame": [TW, TH], "frames": FR,
            "unitAnims": {a: i for i, a in enumerate(UNIT_ANIMS)}, "towerAnims": {a: i for i, a in enumerate(TOWER_ANIMS)}}
    os.makedirs(os.path.join(OUT, "sprites", "units"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "sprites", "towers"), exist_ok=True)
    for k, fn in UNITS.items():
        a, e = sheet(fn, UNIT_ANIMS, UW, UH)
        a.save(os.path.join(OUT, "sprites", "units", k + ".png"))
        e.save(os.path.join(OUT, "sprites", "units", k + "_emit.png"))
        meta["units"][k] = "res://art/sprites/units/%s.png" % k
    for k, fn in TOWERS.items():
        a, e = sheet(fn, TOWER_ANIMS, TW, TH)
        a.save(os.path.join(OUT, "sprites", "towers", k + ".png"))
        e.save(os.path.join(OUT, "sprites", "towers", k + "_emit.png"))
        meta["towers"][k] = "res://art/sprites/towers/%s.png" % k
    with open(os.path.join(OUT, "sprites", "sprites.json"), "w") as fh:
        json.dump(meta, fh, indent=1)
    fx_textures()
    ui_frame()
    # contact sheet for review (not imported by the game)
    cs = Image.new("RGBA", (UW * FR * 3 + 20, (UH * 3 + 8) * 3), (24, 28, 36, 255))
    for i, k in enumerate(UNITS):
        s = Image.open(os.path.join(OUT, "sprites", "units", k + ".png"))
        cs.paste(s, ((i % 3) * (UW * FR + 10), (i // 3) * (UH * 3 + 8)), s)
    cs.resize((cs.width * 3, cs.height * 3), Image.NEAREST).save(os.path.join(ROOT, "screenshots", "hd2d_sprite_sheet_units.png"))
    ts = Image.new("RGBA", (TW * FR * 3 + 20, (TH * 2 + 8) * 2), (24, 28, 36, 255))
    for i, k in enumerate(TOWERS):
        s = Image.open(os.path.join(OUT, "sprites", "towers", k + ".png"))
        ts.paste(s, ((i % 3) * (TW * FR + 10), (i // 3) * (TH * 2 + 8)), s)
    ts.resize((ts.width * 3, ts.height * 3), Image.NEAREST).save(os.path.join(ROOT, "screenshots", "hd2d_sprite_sheet_towers.png"))
    print("sprites written to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
