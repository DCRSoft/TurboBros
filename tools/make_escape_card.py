"""Tarjeta de la pista 29 (no viene en el arte): mapa del recorrido sobre un yermo al atardecer, dibujado a partir de los
datos de data/tracks/29_escape.tres.
    python tools/make_escape_card.py
"""
import math, os, random, re
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), '..')
W, H = 248, 312
S = 3   # supermuestreo


def track_points():
    t = open(os.path.join(ROOT, 'data', 'tracks', '29_escape.tres'), encoding='utf-8').read()
    nums = [float(v) for v in re.search(r'control_points = PackedVector3Array\(([^)]*)\)', t).group(1).split(',')]
    finish = float(re.search(r'finish_f = ([\d.]+)', t).group(1))
    pts = [(nums[i], nums[i + 2]) for i in range(0, len(nums), 3)]
    n = len(pts)
    dense = []
    for i in range(n):
        p0, p1, p2, p3 = (pts[(i + k - 1) % n] for k in range(4))
        for j in range(20):
            u = j / 20
            dense.append(tuple(0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * u + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * u * u
                                      + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * u ** 3) for k in (0, 1)))
    cum = [0.0]
    for i in range(1, len(dense)):
        cum.append(cum[-1] + math.dist(dense[i], dense[i - 1]))
    total = cum[-1] + math.dist(dense[-1], dense[0])
    return [p for p, c in zip(dense, cum) if c <= finish * total]


def main():
    random.seed(29)
    im = Image.new('RGB', (W * S, H * S))
    d = ImageDraw.Draw(im)
    for y in range(H * S):
        u = y / (H * S)
        top, mid, low = (52, 24, 20), (214, 104, 36), (92, 52, 30)
        a, b, k = (top, mid, u / 0.45) if u < 0.45 else (mid, low, (u - 0.45) / 0.55)
        d.line([(0, y), (W * S, y)], fill=tuple(int(a[i] + (b[i] - a[i]) * min(k, 1)) for i in range(3)))
    # ciudades en ruinas en los extremos y chatarra
    for bx, by in [(30, 262), (212, 70)]:
        for i in range(9):
            x = (bx - 36 + i * 9) * S
            h = random.randint(14, 44) * S
            d.rectangle([x, by * S - h, x + 7 * S, by * S], fill=(30, 16, 14))
            for _ in range(3):
                wx, wy = x + random.randint(1, 5) * S, by * S - random.randint(4, 30) * S
                d.rectangle([wx, wy, wx + S, wy + S], fill=(255, 170, 60))
    for _ in range(110):
        x, y = random.randint(0, W * S), random.randint(80 * S, H * S)
        r = random.randint(1, 4) * S
        d.polygon([(x, y - r), (x + r, y + r // 2), (x - r, y + r // 2)], fill=random.choice([(70, 40, 24), (45, 28, 20), (120, 70, 34)]))
    pts = track_points()
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    sc = min((W - 36) / (max(xs) - min(xs)), (H - 120) / (max(ys) - min(ys)))
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    line = [((W / 2 + (x - cx) * sc) * S, (H / 2 + 18 + (y - cy) * sc * 1.25) * S) for x, y in pts]
    d.line(line, fill=(240, 230, 210), width=17 * S, joint='curve')
    d.line(line, fill=(44, 38, 36), width=13 * S, joint='curve')
    for i in range(0, len(line) - 6, 14):
        d.line(line[i:i + 6], fill=(255, 190, 40), width=2 * S)
    for (x, y), text, color in [(line[0], 'A', (70, 200, 90)), (line[-1], 'B', (230, 60, 40))]:
        d.ellipse([x - 12 * S, y - 12 * S, x + 12 * S, y + 12 * S], fill=color, outline=(255, 255, 255), width=2 * S)
        f = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', 15 * S)
        d.text((x - d.textlength(text, font=f) / 2, y - 9 * S), text, font=f, fill='white')
    d.rounded_rectangle([6 * S, 5 * S, (W - 6) * S, 38 * S], radius=6 * S, fill=(150, 40, 18), outline=(255, 180, 60), width=2 * S)
    f = ImageFont.truetype('C:/Windows/Fonts/segoeuiz.ttf', 19 * S)
    title = '29. Escape TurboBros'
    d.text(((W * S - d.textlength(title, font=f)) / 2, 9 * S), title, font=f, fill='white', stroke_width=2 * S, stroke_fill=(20, 8, 6))
    im.resize((W, H), Image.LANCZOS).save(os.path.join(ROOT, 'assets', 'art', 'tracks', '29_escape.png'))
    print('ok')


main()
