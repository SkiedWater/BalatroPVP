# Balatro-style PvP card art: game frames + 1x pixel icons (flat colour, bevel, slate outline).
import sys, json, math
from PIL import Image, ImageDraw

SRC = 'resources/textures/1x/'
OUT_DIR = sys.argv[1] if len(sys.argv) > 1 else 'out'
W, H = 71, 95
OUT = (79, 99, 103, 255)          # Balatro UI dark slate
def C(h, a=255): return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)
RED, RED_D = C('fe5f55'), C('d44d44')
BLUE, BLUE_D = C('009dff'), C('0077c2')
GOLD, GOLD_D = C('fdc14a'), C('d99a26')
GREEN, GREEN_D = C('4bc292'), C('35967a')
PURPLE, PURPLE_D = C('8867a5'), C('6a4b87')
GREY, GREY_D, GREY_L = C('b8c0cc'), C('8d97a5'), C('e4e8ee')
WHITE = C('ffffff')
BROWN, BROWN_D = C('b07a4f'), C('8a5a36')
CYAN, CYAN_D = C('8fe3ef'), C('5bb8cc')
ORANGE = C('fda200')
PINK = C('ff9aa8')
TAN, TAN_D = C('e8c48f'), C('c99c62')

def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + (c[3],)

def bevel_outline(L, bevel=True, outline=True):
    px = L.load()
    w, h = L.size
    solid = lambda x, y: 0 <= x < w and 0 <= y < h and px[x, y][3] > 0
    if bevel:
        src = L.copy().load()
        for y in range(h):
            for x in range(w):
                if src[x, y][3] == 0: continue
                if not (0 <= x + 1 < w and 0 <= y + 1 < h and src[x + 1, y + 1][3] > 0):
                    px[x, y] = shade(src[x, y], 0.78)
                elif not (0 <= x - 1 < w and 0 <= y - 1 < h and src[x - 1, y - 1][3] > 0):
                    px[x, y] = shade(src[x, y], 1.12)
    if outline:
        edge = [(x, y) for y in range(h) for x in range(w) if not solid(x, y) and
                any(solid(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
        for p in edge: px[p] = OUT
    return L

def part(fn, bevel=True, outline=True):
    L = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    fn(ImageDraw.Draw(L))
    return bevel_outline(L, bevel, outline)

def stack(base, *parts):
    for p in parts: base.alpha_composite(p)
    return base

def heart(d, cx, cy, r, col):
    d.ellipse((cx - 2 * r, cy - r, cx, cy + r), fill=col)
    d.ellipse((cx, cy - r, cx + 2 * r, cy + r), fill=col)
    d.polygon([(cx - 2 * r, cy + 1), (cx + 2 * r, cy + 1), (cx, cy + 2 * r + 2)], fill=col)

def coin(d, cx, cy, r=5):
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=GOLD)
    d.rectangle((cx - 1, cy - r + 3, cx, cy + r - 3), fill=GOLD_D)

# ---------------------------------------------------------------- frames
def joker_frame():
    j = Image.open(SRC + 'Jokers.png').convert('RGBA').crop((71 * 4, 95, 71 * 5, 190))
    ImageDraw.Draw(j).rectangle((3, 3, 67, 91), fill=WHITE)
    return j

def voucher_frame(ca, cb):
    v = Image.open(SRC + 'Vouchers.png').convert('RGBA').crop((0, 0, W, H))
    px = v.load()
    for y in range(29, 80):                       # wipe the icon box, keep the zig-zag split
        for x in range(W): px[x, y] = px[x, 27 + (y % 2)]
    A, B = (213, 82, 71), (173, 63, 53)
    for y in range(H):
        for x in range(W):
            c = px[x, y]
            if c[3] and c[:3] == A: px[x, y] = ca
            elif c[3] and c[:3] == B: px[x, y] = cb
    return v

FONT = {'T': ['####', '.##.', '.##.', '.##.', '.##.', '.##.'], 'H': ['##.#', '##.#', '####', '##.#', '##.#', '##.#'],
        'E': ['####', '##..', '###.', '##..', '##..', '####'], 'I': ['##', '##', '##', '##', '##', '##'], ' ': ['..', '..', '..', '..', '..', '..']}

def tarot_frame(name):
    t = Image.open(SRC + 'Tarots.png').convert('RGBA').crop((0, 0, W, H))
    d = ImageDraw.Draw(t)
    LT, MID, DK = C('ffe5b4'), C('dab772'), C('a58547')
    d.rectangle((10, 10, 60, 81), fill=MID)
    for x in range(10, 61, 4):                    # vanilla-like dotted rows on the art panel
        for y in range(13, 81, 4): d.point((x + (y // 4) % 2 * 2, y), fill=LT)
    d.rectangle((21, 5, 42, 8), fill=LT)
    d.rectangle((8, 81, 58, 90), fill=MID)
    d.rectangle((9, 82, 58, 90), fill=LT, outline=OUT)
    cols = sum(len(FONT[ch][0]) + 1 for ch in name) - 1
    x0 = 10 + (48 - cols) // 2
    for ch in name:
        for r, line in enumerate(FONT[ch]):
            for i, b in enumerate(line):
                if b == '#': d.point((x0 + i, 83 + r), fill=OUT)
        x0 += len(FONT[ch][0]) + 1
    return t

# ---------------------------------------------------------------- joker icons (cx ~35, cy ~47)
def static_hex():
    hexp = [(35, 22), (55, 34), (55, 60), (35, 72), (15, 60), (15, 34)]
    inner = [(35, 29), (49, 37), (49, 57), (35, 65), (21, 57), (21, 37)]
    return [part(lambda d: d.polygon(hexp, fill=PURPLE)),
            part(lambda d: d.polygon(inner, fill=PURPLE_D), bevel=False, outline=False),
            part(lambda d: d.polygon([(39, 30), (26, 50), (34, 50), (30, 64), (45, 43), (37, 43), (42, 30)], fill=GOLD)),
            part(lambda d: [d.point(p, fill=GOLD) for p in ((14, 26), (57, 27), (58, 66), (12, 67), (13, 70), (56, 69))], bevel=False, outline=False)]

def leaky_faucet():
    return [part(lambda d: (d.rectangle((14, 28, 44, 36), fill=GREY), d.rectangle((38, 30, 46, 46), fill=GREY))),
            part(lambda d: (d.rectangle((24, 20, 30, 28), fill=GREY_D), d.rectangle((19, 17, 35, 21), fill=RED))),
            part(lambda d: (d.ellipse((39, 51, 45, 58), fill=BLUE), d.polygon([(42, 48), (39, 54), (45, 54)], fill=BLUE))),
            part(lambda d: (d.ellipse((40, 63, 44, 68), fill=BLUE))),
            part(lambda d: coin(d, 28, 70, 6))]

def fog_lantern():
    def lamp(d):
        d.rectangle((24, 30, 46, 62), fill=GOLD)
    return [part(lambda d: (d.arc((28, 16, 42, 30), 180, 360, fill=GREY_D, width=2))),
            part(lambda d: (d.rectangle((22, 26, 48, 31), fill=BROWN), d.rectangle((22, 61, 48, 66), fill=BROWN))),
            part(lambda d: d.rectangle((25, 32, 45, 59), fill=C('fff2a8'))),
            part(lambda d: d.ellipse((31, 38, 39, 52), fill=ORANGE)),
            part(lambda d: (d.line((25, 32, 25, 59), fill=BROWN, width=2), d.line((44, 32, 44, 59), fill=BROWN, width=2)), bevel=False),
            part(lambda d: (d.ellipse((8, 62, 30, 74), fill=GREY_L), d.ellipse((22, 66, 46, 78), fill=GREY_L), d.ellipse((40, 61, 62, 73), fill=GREY_L)))]

def pickpocket():
    return [part(lambda d: (d.ellipse((14, 34, 56, 76), fill=TAN), d.polygon([(26, 26), (44, 26), (40, 36), (30, 36)], fill=TAN))),
            part(lambda d: d.rectangle((26, 34, 44, 37), fill=BROWN_D)),
            part(lambda d: (d.text((29, 50), '$', fill=GOLD_D)), bevel=False, outline=False),
            part(lambda d: (d.rectangle((16, 46, 54, 52), fill=C('3a3f4a')), d.rectangle((22, 47, 26, 50), fill=WHITE), d.rectangle((44, 47, 48, 50), fill=WHITE)), bevel=False),
            part(lambda d: coin(d, 52, 26, 5)), part(lambda d: coin(d, 18, 22, 4))]

def lockbox():
    return [part(lambda d: d.rectangle((13, 40, 57, 70), fill=BROWN)),
            part(lambda d: d.pieslice((13, 26, 57, 54), 180, 360, fill=BROWN)),
            part(lambda d: (d.rectangle((13, 39, 57, 43), fill=GOLD_D), d.rectangle((16, 26, 19, 70), fill=GOLD_D), d.rectangle((51, 26, 54, 70), fill=GOLD_D)), bevel=False),
            part(lambda d: d.arc((28, 38, 42, 52), 180, 360, fill=GREY_D, width=3)),
            part(lambda d: d.rectangle((26, 44, 44, 58), fill=GOLD)),
            part(lambda d: (d.ellipse((33, 48, 37, 52), fill=OUT), d.rectangle((34, 51, 36, 55), fill=OUT)), bevel=False, outline=False)]

def mirror_shard():
    return [part(lambda d: d.polygon([(36, 16), (56, 50), (40, 78), (16, 56), (24, 34)], fill=CYAN)),
            part(lambda d: d.polygon([(36, 16), (40, 78), (16, 56), (24, 34)], fill=CYAN_D), bevel=False, outline=False),
            part(lambda d: d.line((36, 16, 40, 78), fill=OUT), bevel=False, outline=False),
            part(lambda d: (d.line((45, 36, 50, 46), fill=WHITE, width=2), d.point((42, 30), fill=WHITE)), bevel=False, outline=False),
            part(lambda d: [d.point(p, fill=WHITE) for p in ((12, 24), (11, 25), (13, 25), (12, 26), (59, 70), (58, 71), (60, 71), (59, 72))], bevel=False)]

def second_wind():
    def gust(d, x0, x1, y, r, col):
        d.line((x0, y, x1, y), fill=col, width=3)
        d.arc((x1 - r, y - 2 * r + 1, x1 + r, y + 1), 270, 120, fill=col, width=3)
    return [part(lambda d: gust(d, 10, 40, 40, 6, BLUE)),
            part(lambda d: gust(d, 16, 48, 54, 7, CYAN_D)),
            part(lambda d: gust(d, 8, 30, 66, 5, BLUE)),
            part(lambda d: heart(d, 50, 24, 5, RED))]

def underdog():
    return [part(lambda d: d.ellipse((17, 26, 53, 66), fill=TAN)),
            part(lambda d: (d.ellipse((9, 26, 23, 54), fill=BROWN), d.ellipse((47, 26, 61, 54), fill=BROWN))),
            part(lambda d: d.ellipse((25, 48, 45, 66), fill=C('fff0d8'))),
            part(lambda d: (d.rectangle((26, 40, 29, 44), fill=OUT), d.rectangle((41, 40, 44, 44), fill=OUT), d.point((27, 41), fill=WHITE), d.point((42, 41), fill=WHITE)), bevel=False, outline=False),
            part(lambda d: d.ellipse((31, 50, 39, 56), fill=C('3a3f4a'))),
            part(lambda d: d.ellipse((32, 60, 38, 70), fill=PINK)),
            part(lambda d: (d.line((22, 34, 27, 36), fill=OUT), d.line((48, 34, 43, 36), fill=OUT)), bevel=False, outline=False)]

def last_stand():
    return [part(lambda d: d.polygon([(14, 22), (56, 22), (56, 48), (35, 76), (14, 48)], fill=GREY)),
            part(lambda d: d.polygon([(19, 27), (51, 27), (51, 47), (35, 69), (19, 47)], fill=BLUE_D), bevel=False),
            part(lambda d: heart(d, 35, 42, 7, RED))]

def gear(d, cx, cy, r, col):
    for a in range(0, 360, 45):
        x, y = cx + math.cos(math.radians(a)) * r, cy + math.sin(math.radians(a)) * r
        d.rectangle((x - 2, y - 2, x + 2, y + 2), fill=col)
    d.ellipse((cx - r + 1, cy - r + 1, cx + r - 1, cy + r - 1), fill=col)

def scrap_collector():
    return [part(lambda d: gear(d, 25, 58, 11, GREY)),
            part(lambda d: d.ellipse((21, 54, 29, 62), fill=WHITE)),
            part(lambda d: gear(d, 46, 40, 9, GOLD)),
            part(lambda d: d.ellipse((43, 37, 49, 43), fill=WHITE)),
            part(lambda d: d.regular_polygon((48, 64, 6), 6, fill=GREY_D)),
            part(lambda d: d.ellipse((46, 62, 50, 66), fill=WHITE))]

def photo_finish():
    def flag(d):
        for i in range(6):
            for j in range(4):
                d.rectangle((24 + i * 5, 20 + j * 5, 28 + i * 5, 24 + j * 5), fill=WHITE if (i + j) % 2 else C('3a3f4a'))
    return [part(lambda d: d.rectangle((21, 18, 23, 46), fill=BROWN)),
            part(flag, bevel=False),
            part(lambda d: d.rectangle((14, 48, 56, 74), fill=C('5a6470'))),
            part(lambda d: d.rectangle((20, 44, 30, 48), fill=C('5a6470'))),
            part(lambda d: d.ellipse((27, 51, 45, 69), fill=GREY_L)),
            part(lambda d: d.ellipse((31, 55, 41, 65), fill=BLUE_D)),
            part(lambda d: d.rectangle((47, 51, 52, 54), fill=RED))]

def early_bird():
    return [part(lambda d: d.ellipse((14, 30, 50, 66), fill=GOLD)),
            part(lambda d: d.ellipse((18, 46, 34, 58), fill=ORANGE)),
            part(lambda d: d.polygon([(48, 44), (60, 48), (48, 52)], fill=ORANGE)),
            part(lambda d: (d.rectangle((38, 40, 41, 43), fill=OUT), d.point((39, 41), fill=WHITE)), bevel=False, outline=False),
            part(lambda d: (d.line((26, 66, 26, 74), fill=ORANGE, width=2), d.line((36, 66, 36, 74), fill=ORANGE, width=2))),
            part(lambda d: d.polygon([(28, 31), (32, 22), (36, 31)], fill=RED))]

def pressure_cooker():
    return [part(lambda d: d.rectangle((14, 42, 56, 72), fill=GREY)),
            part(lambda d: d.rectangle((12, 36, 58, 43), fill=GREY_D)),
            part(lambda d: (d.rectangle((6, 46, 13, 50), fill=C('3a3f4a')), d.rectangle((57, 46, 64, 50), fill=C('3a3f4a')))),
            part(lambda d: d.ellipse((27, 50, 43, 66), fill=WHITE)),
            part(lambda d: (d.line((35, 58, 40, 53), fill=RED, width=2)), bevel=False, outline=False),
            part(lambda d: d.rectangle((31, 30, 39, 36), fill=RED)),
            part(lambda d: (d.ellipse((22, 14, 34, 24), fill=GREY_L), d.ellipse((34, 10, 48, 22), fill=GREY_L), d.ellipse((30, 20, 42, 28), fill=GREY_L)))]

def spyglass():
    return [part(lambda d: d.polygon([(12, 64), (20, 72), (40, 52), (32, 44)], fill=BROWN)),
            part(lambda d: d.polygon([(30, 46), (40, 56), (56, 40), (46, 30)], fill=GOLD)),
            part(lambda d: d.polygon([(44, 28), (58, 42), (62, 38), (48, 24)], fill=GOLD_D)),
            part(lambda d: (d.line((33, 49, 43, 39), fill=GOLD_D, width=1)), bevel=False, outline=False),
            part(lambda d: [d.point(p, fill=GOLD) for p in ((14, 22), (13, 23), (15, 23), (14, 24), (22, 30))], bevel=False)]

def tell():
    return [part(lambda d: d.ellipse((10, 32, 60, 62), fill=WHITE)),
            part(lambda d: d.ellipse((24, 34, 46, 60), fill=BLUE)),
            part(lambda d: d.ellipse((30, 40, 40, 54), fill=C('3a3f4a'))),
            part(lambda d: d.rectangle((31, 41, 33, 43), fill=WHITE), bevel=False, outline=False),
            part(lambda d: (d.ellipse((50, 66, 58, 76), fill=CYAN), d.polygon([(54, 60), (50, 70), (58, 70)], fill=CYAN))),
            part(lambda d: (d.line((14, 26, 22, 30), fill=OUT, width=2), d.line((56, 26, 48, 30), fill=OUT, width=2)), bevel=False, outline=False)]

def trophy_case():
    return [part(lambda d: (d.arc((10, 28, 28, 48), 90, 270, fill=GOLD_D, width=3), d.arc((42, 28, 60, 48), 270, 90, fill=GOLD_D, width=3))),
            part(lambda d: d.pieslice((17, 10, 53, 58), 0, 180, fill=GOLD)),
            part(lambda d: d.rectangle((17, 24, 53, 34), fill=GOLD)),
            part(lambda d: d.rectangle((31, 58, 39, 66), fill=GOLD_D)),
            part(lambda d: d.rectangle((22, 66, 48, 74), fill=BROWN)),
            part(lambda d: heart(d, 35, 36, 4, RED))]

JOKERS = ['static_hex', 'leaky_faucet', 'fog_lantern', 'pickpocket', 'lockbox', 'mirror_shard', 'second_wind', 'underdog',
          'last_stand', 'scrap_collector', 'photo_finish', 'early_bird', 'pressure_cooker', 'spyglass', 'tell', 'trophy_case']

# ---------------------------------------------------------------- vouchers & tarot
def voucher_icon(parts, ca, cb):
    v = voucher_frame(ca, cb)
    return stack(v, *parts)

def v_spare_heart():
    return voucher_icon([part(lambda d: heart(d, 35, 46, 8, C('ffd0d6'))),
                         part(lambda d: (d.rectangle((33, 44, 37, 60), fill=RED), d.rectangle((27, 50, 43, 54), fill=RED)), bevel=False)],
                        C('e46482'), C('b84866'))

def v_home_turf():
    return voucher_icon([part(lambda d: d.rectangle((22, 50, 48, 72), fill=C('f6e7c8'))),
                         part(lambda d: d.polygon([(17, 51), (35, 34), (53, 51)], fill=RED)),
                         part(lambda d: d.rectangle((31, 60, 39, 72), fill=BROWN)),
                         part(lambda d: d.rectangle((41, 55, 45, 59), fill=CYAN), bevel=False)],
                        C('5bbd8b'), C('3f9670'))

def v_soul_scout():
    return voucher_icon([part(lambda d: (d.ellipse((24, 44, 46, 68), fill=C('cdeaff')), d.polygon([(26, 52), (35, 30), (44, 52)], fill=C('cdeaff')))),
                         part(lambda d: d.ellipse((30, 52, 40, 64), fill=BLUE)),
                         part(lambda d: d.rectangle((33, 56, 36, 59), fill=WHITE), bevel=False, outline=False),
                         part(lambda d: [d.point(p, fill=WHITE) for p in ((18, 36), (52, 40), (20, 66), (50, 70), (17, 37), (19, 37), (18, 35), (18, 38))], bevel=False, outline=False)],
                        C('5b7fd6'), C('4462b4'))

def tarot_tithe():
    t = tarot_frame('THE TITHE')
    LT, MID, DK = C('ffe5b4'), C('dab772'), C('a58547')
    def sun(d):
        for a in range(200, 341, 20):
            x, y = 35 + math.cos(math.radians(a)) * 30, 46 + math.sin(math.radians(a)) * 30
            d.line((35, 46, x, y), fill=LT, width=3)
    def plate(d): d.ellipse((14, 56, 56, 72), fill=LT)
    def coins(d):
        for i, (x, y) in enumerate(((26, 58), (35, 58), (44, 58), (30, 54), (40, 54), (35, 50))):
            d.ellipse((x - 5, y - 3, x + 5, y + 3), fill=MID)
    def hrt(d):
        heart(d, 35, 26, 6, DK)
    def crack(d):
        d.line((35, 22, 32, 28), fill=LT, width=1); d.line((32, 28, 37, 32), fill=LT); d.line((37, 32, 35, 38), fill=LT)
    return stack(t, part(sun, bevel=False, outline=False), part(plate), part(coins), part(hrt), part(crack, bevel=False, outline=False))

def build():
    import os
    os.makedirs(OUT_DIR + '/1x', exist_ok=True); os.makedirs(OUT_DIR + '/2x', exist_ok=True)
    sheet = Image.new('RGBA', (W * 8, H * 2), (0, 0, 0, 0))
    for i, k in enumerate(JOKERS):
        card = stack(joker_frame(), *globals()[k]())
        sheet.paste(card, ((i % 8) * W, (i // 8) * H))
    vs = Image.new('RGBA', (W * 3, H), (0, 0, 0, 0))
    for i, f in enumerate((v_spare_heart, v_home_turf, v_soul_scout)): vs.paste(f(), (i * W, 0))
    ts = tarot_tithe()
    for name, im in (('pvp_jokers', sheet), ('pvp_vouchers', vs), ('pvp_tarots', ts)):
        im.save(f'{OUT_DIR}/1x/{name}.png')
        im.resize((im.width * 2, im.height * 2), Image.NEAREST).save(f'{OUT_DIR}/2x/{name}.png')
    prev = Image.new('RGBA', (W * 8, H * 3), (60, 70, 80, 255))
    prev.alpha_composite(sheet); prev.alpha_composite(vs, (0, H * 2)); prev.alpha_composite(ts, (W * 3, H * 2))
    prev.resize((prev.width * 2, prev.height * 2), Image.NEAREST).save(OUT_DIR + '/preview.png')

build()
