"""Pistas 21 a 32: trazados (px de las tarjetas de pistas3.jpg; la 29 en metros, es de A a B), elementos repartidos por
fracción y atajos / rutas alternas. Reutiliza las funciones de bake_new.py y escribe el bloque "# ULTIMAS (generado)" de
tools/generate_tracks.gd.
    python tools/_trace/bake_last.py
"""
import json, math, os, re, sys

sys.path.insert(0, os.path.dirname(__file__))
import bake_new as B

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')

T = {
    '21_garganta': dict(name='GARGANTA', length=2100, amp=(5.0, 2.0, 0.0), yk=1.35, pts=[
        (190, 525), (240, 548), (290, 588), (350, 603), (402, 580), (432, 528), (422, 470), (388, 438), (380, 402), (402, 368),
        (440, 338), (455, 288), (448, 228), (420, 192), (385, 166), (338, 162), (292, 175), (250, 178), (226, 205), (245, 232),
        (295, 235), (322, 262), (300, 296), (245, 322), (178, 350), (110, 388), (72, 435), (76, 482), (112, 515), (150, 520)]),
    '22_alpino': dict(name='ALPINO', length=2450, amp=(14.0, 1.0, 1.2), yk=1.35, pts=[
        (870, 590), (884, 538), (858, 488), (798, 466), (742, 455), (722, 420), (750, 372), (812, 340), (852, 298), (838, 255),
        (780, 236), (712, 238), (662, 215), (676, 185), (732, 170), (742, 138), (686, 116), (614, 128), (568, 168), (574, 215),
        (620, 250), (676, 280), (690, 330), (660, 372), (602, 404), (556, 452), (556, 512), (596, 560), (660, 592), (722, 604),
        (778, 636), (838, 640)]),
    '23_catacumbas': dict(name='CATACUMBAS', length=2300, amp=(5.0, 3.0, 0.0), yk=1.35, pts=[
        (1020, 480), (1026, 540), (1062, 584), (1128, 596), (1196, 576), (1258, 555), (1304, 520), (1292, 480), (1242, 458),
        (1228, 420), (1266, 390), (1336, 380), (1388, 350), (1392, 300), (1344, 266), (1266, 252), (1188, 222), (1118, 202),
        (1058, 214), (1028, 258), (1050, 300), (1100, 328), (1096, 370), (1054, 398), (1026, 432)]),
    '24_celeste': dict(name='CELESTE', length=2200, amp=(6.0, 2.0, 0.4), yk=1.35, pts=[
        (1522, 405), (1520, 468), (1540, 520), (1592, 546), (1645, 550), (1700, 548), (1800, 540), (1860, 514), (1872, 470),
        (1842, 436), (1782, 428), (1736, 402), (1730, 350), (1752, 302), (1802, 280), (1862, 262), (1886, 218), (1862, 183),
        (1782, 168), (1700, 164), (1622, 168), (1568, 192), (1544, 240), (1532, 300), (1526, 355)]),
    '25_mecanico': dict(name='MECANICO', length=2150, amp=(5.0, 3.0, 0.0), yk=1.8, pts=[
        (62, 250), (90, 202), (140, 162), (210, 140), (290, 132), (345, 150), (362, 188), (402, 214), (452, 232), (468, 278),
        (440, 328), (380, 345), (330, 318), (290, 282), (240, 288), (200, 318), (140, 328), (88, 300)]),
    '26_transcontinental': dict(name='TRANSCONTINENTAL', length=2600, amp=(3.0, 2.0, 0.0), yk=1.0, pts=[
        (0, 0), (125, 0), (235, 55), (345, 60), (450, -5), (560, -20), (675, 10), (775, 45), (815, 140), (755, 232), (645, 245),
        (540, 190), (430, 175), (325, 235), (215, 285), (105, 250), (10, 200), (-95, 245), (-185, 175), (-170, 70), (-100, 10)]),
    '27_vertical': dict(name='VERTICAL', length=2400, amp=(15.0, 1.0, 0.0), yk=1.35, pts=[
        (1090, 385), (1140, 350), (1166, 300), (1152, 250), (1176, 206), (1240, 188), (1300, 150), (1362, 148), (1388, 192),
        (1340, 232), (1298, 282), (1326, 324), (1390, 366), (1432, 430), (1420, 500), (1364, 544), (1294, 550), (1214, 524),
        (1140, 490), (1076, 445)]),
    '28_archipielago': dict(name='ARCHIPIELAGO', length=2050, amp=(6.0, 3.0, 0.8), yk=1.35, pts=[
        (1560, 480), (1550, 420), (1580, 370), (1640, 338), (1698, 300), (1668, 250), (1642, 200), (1690, 168), (1760, 163),
        (1820, 188), (1832, 238), (1786, 280), (1768, 322), (1812, 348), (1878, 368), (1902, 430), (1872, 498), (1792, 540),
        (1702, 556), (1622, 540)]),
    '29_escape': dict(name='ESCAPE', length=None, amp=(5.0, 7.0, 0.0), yk=1.0, open=True, end=(-440, -450), pts=None),
    '30_sabana': dict(name='SABANA', length=2250, amp=(7.0, 3.0, 0.0), yk=1.35, pts=[
        (80, 372), (100, 328), (150, 298), (150, 250), (180, 210), (240, 186), (298, 165), (330, 128), (390, 122), (424, 158),
        (394, 200), (332, 230), (318, 270), (370, 290), (420, 322), (420, 380), (380, 420), (302, 432), (262, 470), (278, 520),
        (248, 556), (170, 562), (108, 530), (72, 462)]),
    '31_megafabrica': dict(name='MEGAFABRICA', length=2500, amp=(2.0, 2.0, 0.0), yk=1.35, pts=[
        (545, 300), (548, 345), (566, 380), (620, 388), (660, 418), (648, 456), (598, 470), (590, 504), (624, 522), (700, 526),
        (800, 520), (852, 490), (882, 440), (900, 388), (898, 330), (866, 300), (826, 278), (822, 232), (868, 208), (868, 170),
        (820, 154), (760, 170), (702, 166), (660, 138), (600, 148), (566, 182), (548, 242)]),
    '32_colapso': dict(name='COLAPSO', length=2700, amp=(12.0, 3.0, 0.0), yk=1.35, pts=[
        (1180, 600), (1090, 572), (1048, 505), (1090, 442), (1170, 420), (1182, 370), (1120, 328), (1108, 270), (1158, 228),
        (1226, 208), (1208, 168), (1250, 130), (1322, 138), (1348, 198), (1290, 258), (1312, 308), (1398, 330), (1442, 388),
        (1434, 460), (1390, 522), (1308, 542), (1260, 586)]),
}

# Elementos: turbos / rampas = cuántos; tramos = (tipo, inicio, largo, extra); obstáculos = (tipo, cuántos, lateral, amp, periodo)
F = {
    '21_garganta': dict(turbo=4, ramp=3, spans=[('bridge', 0.32, 55, 'void')], zones=[('conveyor', 0.60, 60, 9)],
                        obs=[('pillar', 4, 0.55, 0, 0), ('cart', 2, 0, 4.2, 4.4)]),
    '22_alpino': dict(turbo=4, ramp=2, spans=[('tunnel', 0.62, 85, ''), ('bridge', 0.86, 50, 'water')],
                      zones=[('ice', 0.12, 90, 0), ('ice', 0.34, 80, 0), ('ice', 0.50, 70, 0), ('ice', 0.76, 70, 0)],
                      obs=[('rock', 7, 0.5, 0, 0), ('animal', 2, 0, 4.4, 4.2)]),
    '23_catacumbas': dict(turbo=3, ramp=2, spans=[('tunnel', 0.24, 90, ''), ('tunnel', 0.66, 80, ''), ('bridge', 0.46, 55, 'void')],
                          zones=[('dark', 0.22, 150, 0), ('dark', 0.64, 140, 0)],
                          obs=[('vent', 5, 0.35, 0, 3.4), ('pillar', 5, 0.5, 0, 0), ('gear', 2, 0, 4.2, 4.6)]),
    '24_celeste': dict(turbo=4, ramp=2, spans=[('bridge', 0.20, 60, 'void'), ('bridge', 0.70, 60, 'void')],
                       zones=[('wind', 0.14, 100, 10), ('wind', 0.40, 90, -11), ('wind', 0.62, 80, 11), ('lowgrav', 0.84, 80, 0)],
                       obs=[('barrel', 5, 0.5, 0, 0), ('floatie', 2, 0, 4.4, 4.4)]),
    '25_mecanico': dict(turbo=3, ramp=3, spans=[('bridge', 0.55, 55, 'lava'), ('tunnel', 0.28, 75, '')], zones=[('conveyor', 0.70, 60, -7)],
                        obs=[('gear', 5, 0.05, 4.4, 4.2), ('pillar', 4, 0.5, 0, 0), ('laser', 2, 0.5, 3.4, 3.6)]),
    '26_transcontinental': dict(turbo=6, ramp=2, spans=[('tunnel', 0.10, 100, ''), ('tunnel', 0.58, 100, ''), ('bridge', 0.36, 65, 'water')],
                                zones=[('conveyor', 0.12, 90, 12), ('conveyor', 0.60, 90, 12)],
                                obs=[('buggy', 5, 0, 5.2, 4.2), ('barrel', 6, 0.55, 0, 0)]),
    '27_vertical': dict(turbo=4, ramp=3, spans=[('tunnel', 0.44, 75, '')], zones=[('lowgrav', 0.24, 90, 0), ('lowgrav', 0.68, 90, 0)],
                        obs=[('laser', 4, 0.5, 3.4, 3.6), ('barrel', 5, 0.5, 0, 0)]),
    '28_archipielago': dict(turbo=3, ramp=2, spans=[('bridge', 0.18, 65, 'water'), ('bridge', 0.48, 60, 'lava'), ('bridge', 0.76, 60, 'water')],
                            zones=[('water', 0.60, 60, -6)], obs=[('vent', 4, 0.35, 0, 3.4), ('barrel', 4, 0.5, 0, 0), ('buggy', 3, 0, 4.4, 4.0)]),
    '29_escape': dict(turbo=11, ramp=8, spans=[('tunnel', 0.20, 110, ''), ('tunnel', 0.47, 100, ''), ('bridge', 0.36, 65, 'lava'),
                      ('bridge', 0.62, 60, 'void'), ('bridge', 0.74, 55, 'lava')],
                      zones=[('dark', 0.195, 150, 0), ('toxic', 0.42, 60, 0), ('dark', 0.465, 140, 0), ('toxic', 0.69, 60, 0)],
                      obs=[('wreck', 22, 0.55, 0, 0), ('buggy', 11, 0, 5.0, 3.8), ('meteor', 7, 0.3, 0, 3.4), ('barrel', 12, 0.5, 0, 0)],
                      mercs=[(0.795 + 0.019 * i, 1 if i % 2 == 0 else -1) for i in range(8)]),
    '30_sabana': dict(turbo=3, ramp=4, spans=[('bridge', 0.50, 50, 'water')], zones=[('toxic', 0.28, 40, 0)],
                      obs=[('animal', 6, 0, 5.0, 4.4), ('rock', 7, 0.55, 0, 0)]),
    '31_megafabrica': dict(turbo=4, ramp=2, spans=[('tunnel', 0.40, 85, '')],
                           zones=[('conveyor', 0.08, 80, 10), ('conveyor', 0.27, 60, -5), ('conveyor', 0.56, 80, 11), ('conveyor', 0.80, 60, -5)],
                           obs=[('laser', 3, 0.55, 3.2, 3.8), ('gear', 2, 0.05, 4.0, 4.6), ('cart', 2, 0, 4.2, 4.2), ('vent', 2, 0.3, 0, 3.6)]),
    '32_colapso': dict(turbo=6, ramp=5, spans=[('bridge', 0.34, 55, 'void')],
                       zones=[('lowgrav', 0.14, 110, 0), ('lowgrav', 0.46, 110, 0), ('lowgrav', 0.74, 110, 0), ('wind', 0.62, 60, 9)],
                       obs=[('meteor', 6, 0.35, 0, 3.8), ('rock', 4, 0.55, 0, 0), ('gear', 1, 0.05, 4.0, 4.6)], portals=[(0.24, 0.30, 0.5)],
                       rain=[(0.20, 200, 1.0), (0.55, 320, 0.7)]),
}


# --- Escape TurboBros: serpentina de 4 tramos de A a B, con 3 eses cubiertas por puentes -------------------------------
ROW_X = 560.0
ROW_Z = (450.0, 150.0, -150.0, -450.0)
S_LEN, S_AMP = 330.0, 46.0
BRIDGES = [(0, -150.0), (1, 200.0), (2, -240.0)]   # (tramo, x donde empieza la ese según el sentido de la marcha)


def escape_points():
    pts = []

    def row(i, x0, x1):
        d = 1.0 if x1 > x0 else -1.0
        n = int(abs(x1 - x0) / 26.0)
        for k in range(n + 1):
            x = x0 + (x1 - x0) * k / n
            z = ROW_Z[i]
            for r, sx in BRIDGES:
                if r == i:
                    w = (x - sx) * d / S_LEN
                    if 0.0 < w < 1.0:
                        z += S_AMP * math.sin(2 * math.pi * w) * math.sin(math.pi * w) * 1.3
            pts.append((x, z))

    def turn(xc, za, zb, d):
        zc, rad = (za + zb) / 2, abs(za - zb) / 2
        for k in range(1, 7):
            a = math.pi * k / 7
            pts.append((xc + d * rad * math.sin(a), zc + rad * math.cos(a)))

    row(0, -ROW_X, ROW_X)
    turn(ROW_X, ROW_Z[0], ROW_Z[1], 1)
    row(1, ROW_X, -ROW_X)
    turn(-ROW_X, ROW_Z[1], ROW_Z[2], -1)
    row(2, -ROW_X, ROW_X)
    turn(ROW_X, ROW_Z[2], ROW_Z[3], 1)
    row(3, ROW_X, -440.0)
    # pista de frenada y regreso (no se construye) hasta quedar detrás de la salida
    pts += [(-520, -450), (-620, -448), (-720, -430), (-840, -330), (-890, -150), (-895, 60), (-880, 260), (-830, 390),
            (-740, 446), (-660, 450), (-610, 450)]
    return pts


def escape_bridges(res, conv):
    """Un puente recto por encima de cada ese: sale antes de ella y cae en la recta de después."""
    out = []
    for r, sx in BRIDGES:
        d = 1.0 if r % 2 == 0 else -1.0
        a = (sx - d * 25.0, ROW_Z[r])
        b = (sx + d * (S_LEN + 95.0), ROW_Z[r])
        mids = [conv((a[0] + (b[0] - a[0]) * k / 6.0, ROW_Z[r])) for k in range(1, 6)]
        out.append((B.near_f(res, conv(a)), B.near_f(res, conv(b)), mids))
    return out


# Salidas de atajo descartadas porque los bots reaparecían al tomarlas
AVOID = {'21_garganta': (0.620,), '31_megafabrica': (0.663,)}
SIN_ATAJO = ('32_colapso',)   # su arte no tiene atajo


def features(tid, turn, finish):
    spec = F[tid]
    lim = finish - 0.045   # en recorridos abiertos todo va antes de la meta
    sc = lambda f: f * (lim / 0.955)
    out = []
    used = []

    def place(f):
        g = B.calm(turn, f, search=0.025)
        for _ in range(8):
            if all(abs(g - u) > 0.018 for u in used):
                break
            g = round(g + 0.022, 4)
        g = min(g, round(lim, 4))
        used.append(g)
        return g

    for kind, f, length, extra in spec.get('spans', []):
        out.append(B.span(kind, sc(f), length, extra))
        used.append(sc(f))
    for kind, f, length, push in spec.get('zones', []):
        out.append(B.zone(kind, sc(f), length, push))
    n = spec['ramp']
    for i in range(n):
        out.append(B.ramp(place(sc(0.16 + 0.72 * i / max(n - 1, 1))), 9))
    n = spec['turbo']
    for i in range(n):
        out.append(B.turbo(place(sc(0.06 + 0.87 * i / max(n - 1, 1)))))
    items = []
    for kind, count, lat, amp, per in spec['obs']:
        for i in range(count):
            items.append((kind, (i + 0.5) / count, lat, amp, per, i))
    items.sort(key=lambda t: (t[1], t[0]))
    total = len(items)
    for j, (kind, _, lat, amp, per, i) in enumerate(items):
        f = place(sc(0.10 + 0.82 * j / max(total - 1, 1)))
        side = 1 if j % 2 == 0 else -1
        l = lat * side if lat > 0.1 else lat
        out.append(B.ob(kind, f, l, amp, per if per else 3.0, (j * 0.37) % 1.0))
    for f, side in spec.get('mercs', []):
        out.append('{"type": "mercenary", "f": %.4f, "lat": %.1f, "period": 3.4, "phase": %.2f}' % (sc(f), side, (f * 7.3) % 1.0))
    for f, length, every in spec.get('rain', []):
        out.append('{"type": "meteor_rain", "f": %.4f, "len": %.1f, "every": %.2f}' % (sc(f), length, every))
    for a, b, lat in spec.get('portals', []):
        out.append('{"type": "portal", "f": %.4f, "to": %.4f, "lat": %.2f}' % (sc(a), sc(b), lat))
    return out


def conv_of(s, cx, cy, yk):
    return lambda q: (q[0] * s - cx, q[1] * yk * s - cy)


def main():
    layouts, feats, shorts, finishes = [], [], [], []
    for tid, t in T.items():
        if tid == '29_escape':
            t['pts'] = escape_points()
        P = [(x, y * t['yk']) for x, y in t['pts']]
        if t['length']:
            _, tot = B.resample(B.dense(P))
            s = t['length'] / tot
        else:
            s = 1.0
        P2 = [(x * s, y * s) for x, y in P]
        cx = sum(p[0] for p in P2) / len(P2)
        cy = sum(p[1] for p in P2) / len(P2)
        P3 = [(x - cx, y - cy) for x, y in P2]
        res, total = B.resample(B.dense(P3))
        gap, rad, turn = B.check(res, total, 8.0)
        finish = 1.0
        if t.get('open'):
            e = (t['end'][0] * s - cx, t['end'][1] * t['yk'] * s - cy)
            finish = B.near_f(res, e)
            finishes.append('\t"%s": %.5f,' % (tid, finish))
        print('%s: largo %.0f m (carrera %.0f), separacion %.1f m, radio %.1f m' % (tid, total, total * finish, gap, rad))
        layouts.append('const LAYOUT_%s := [%s]' % (t['name'], ', '.join('[%.1f, %.1f]' % p for p in P3)))
        fl = features(tid, turn, finish)
        found = []
        parsed = [json.loads(q) for q in fl]
        if t.get('open'):
            for fa, fb, mids in escape_bridges(res, conv_of(s, cx, cy, t['yk'])):
                found.append((0.0, fa, fb, mids, (fb - fa) * total, 0.0))
        else:
            skip = AVOID.get(tid, ())
            best = B.shortcut(res, total, 8.0, parsed, avoid=skip) or B.shortcut(res, total, 8.0, parsed, True, skip)
            if best is not None:
                found.append(best)
        if tid in SIN_ATAJO:
            found = []
        found.sort(key=lambda b: b[1])
        for k, sh in enumerate(found):
            print('   atajo %.3f-%.3f: ahorro %.0f m' % (sh[1], sh[2], sh[4]))
            if t.get('open'):   # por arriba se va más recto, pero hay que esquivar lo que hay en el puente
                for u, kind, lat in [(0.34, 'wreck', 0.45), (0.52, 'barrel', -0.45), (0.68, 'meteor' if k % 2 else 'wreck', 0.2 if k % 2 else -0.4)]:
                    fl.append('{"type": "obstacle", "f": %.4f, "alt": %d, "u": %.2f, "kind": "%s", "lat": %.2f, "amp": 0.0, "period": 3.4, "phase": %.2f}'
                              % ((sh[1] + sh[2]) / 2, k, u, kind, lat, (k * 0.3 + u) % 1.0))
        feats.append('\t"%s": [%s],' % (tid, ', '.join(fl)))
        if found:
            extra = ', "height": 7.0' if t.get('open') else ''
            shorts.append('\t"%s": [%s],' % (tid, ', '.join('{"fa": %.5f, "fb": %.5f, "pts": [%s]%s}' % (
                sh[1], sh[2], ', '.join('[%.1f, %.1f]' % p for p in sh[3]), extra) for sh in found)))
    block = ('# ULTIMAS (generado) {\n' + '\n'.join(layouts) + '\n\nconst LAST_FEATURES := {\n' + '\n'.join(feats)
             + '\n}\nconst LAST_SHORTCUTS := {\n' + '\n'.join(shorts) + '\n}\nconst OPEN_FINISH := {\n' + '\n'.join(finishes) + '\n}\n# } ULTIMAS')
    path = os.path.join(ROOT, 'tools', 'generate_tracks.gd')
    src = open(path, encoding='utf-8').read()
    if '# ULTIMAS (generado) {' in src:
        src = re.sub(r'# ULTIMAS \(generado\) \{.*?# \} ULTIMAS', lambda m: block, src, flags=re.S)
    else:
        src = src.replace('\n\nfunc _points(', '\n\n' + block + '\n\n\nfunc _points(', 1)
    open(path, 'w', encoding='utf-8').write(src)


main()
