"""Pistas 11 en adelante: trazados en px de la hoja de tarjetas (pistas2.jpg ampliada, ver docstring de cada una) ->
metros, con comprobación de separación y radio, y los elementos por fracción de vuelta. Escribe los bloques entre las marcas
"# NUEVAS (generado)" de tools/generate_tracks.gd.
    python tools/_trace/bake_new.py
"""
import json, math, os, re

ROOT = os.path.join(os.path.dirname(__file__), '..', '..')
YK = 1.35   # deshace la perspectiva de las tarjetas (el eje vertical está comprimido)

# Cada pista: puntos (px) en orden de carrera; el primero es la meta.
TRACKS = {
    '11_cuarzo': dict(name='CUARZO', length=2100, hw=8.0, amp=(4.0, 2.0, 0.0), pts=[
        (420, 405), (420, 330), (419, 265), (412, 222), (385, 192), (342, 174), (300, 180), (272, 204), (245, 224), (205, 234),
        (155, 230), (105, 213), (68, 192), (40, 199), (36, 237), (70, 250), (115, 268), (155, 298), (200, 322), (250, 330),
        (300, 312), (338, 305), (362, 325), (350, 352), (305, 368), (240, 372), (170, 378), (120, 395), (92, 425), (102, 462),
        (145, 500), (205, 540), (275, 566), (345, 568), (398, 540), (418, 480)]),
    '12_engranajes': dict(name='ENGRANAJES', length=1950, hw=8.0, amp=(2.0, 2.0, 0.6), pts=[
        (567, 440), (568, 385), (577, 325), (598, 285), (638, 264), (688, 262), (720, 248), (738, 218), (758, 193), (795, 183),
        (842, 195), (872, 232), (862, 272), (825, 292), (790, 312), (772, 348), (782, 388), (815, 418), (862, 442), (882, 485),
        (868, 532), (820, 568), (745, 588), (675, 580), (620, 553), (585, 515), (570, 478)]),
    '13_reactor': dict(name='REACTOR', length=2150, hw=8.0, amp=(5.0, 2.0, 1.2), pts=[
        (1022, 495), (1032, 458), (1065, 428), (1100, 397), (1116, 352), (1098, 305), (1062, 282), (1022, 264), (1003, 232),
        (1018, 197), (1060, 177), (1112, 174), (1152, 190), (1184, 226), (1215, 258), (1262, 262), (1312, 250), (1362, 255),
        (1402, 282), (1416, 320), (1395, 350), (1348, 362), (1310, 386), (1300, 422), (1320, 458), (1322, 495), (1297, 522),
        (1250, 531), (1200, 546), (1150, 570), (1092, 578), (1042, 562), (1016, 532)]),
    '14_acueducto': dict(name='ACUEDUCTO', length=2050, hw=8.0, amp=(3.0, 3.0, 0.0), pts=[
        (1515, 430), (1515, 375), (1522, 332), (1558, 315), (1612, 318), (1652, 298), (1668, 252), (1685, 205), (1725, 182),
        (1790, 176), (1850, 178), (1884, 205), (1888, 265), (1890, 330), (1912, 378), (1935, 440), (1930, 515), (1892, 548),
        (1835, 552), (1792, 522), (1782, 460), (1760, 405), (1710, 388), (1660, 402), (1628, 440), (1625, 500), (1605, 545),
        (1560, 560), (1522, 535), (1512, 485)]),
    '15_alcantarillas': dict(name='ALCANTARILLAS', length=1880, hw=8.0, amp=(2.0, 2.0, 0.0), pts=[
        (72, 445), (72, 392), (80, 342), (103, 306), (142, 292), (190, 300), (228, 292), (264, 264), (302, 252), (355, 254),
        (400, 272), (430, 308), (434, 352), (415, 392), (408, 440), (416, 486), (424, 522), (406, 552), (368, 562), (322, 556),
        (288, 536), (248, 532), (214, 546), (180, 566), (132, 558), (96, 532), (76, 494)]),
    '16_bastion': dict(name='BASTION', length=2450, hw=8.0, amp=(3.0, 2.0, 0.8), pts=[
        (592, 365), (588, 420), (584, 462), (598, 488), (632, 496), (690, 497), (760, 498), (830, 497), (882, 494), (908, 482),
        (916, 456), (915, 415), (912, 360), (912, 300), (908, 262), (892, 240), (866, 232), (850, 212), (852, 188), (836, 168),
        (800, 160), (745, 158), (700, 162), (668, 176), (660, 200), (645, 218), (620, 226), (604, 246), (598, 290), (595, 330)]),
    '17_laboratorio': dict(name='LABORATORIO', length=2200, hw=8.0, amp=(6.0, 2.0, 0.0), pts=[
        (130, 470), (92, 428), (82, 370), (92, 320), (128, 285), (188, 272), (240, 262), (268, 232), (298, 202), (345, 192),
        (396, 205), (428, 245), (434, 300), (418, 340), (385, 352), (372, 388), (380, 432), (356, 478), (306, 508), (258, 540),
        (205, 535), (160, 505)]),
    '18_antigravedad': dict(name='ANTIGRAVEDAD', length=2300, hw=8.0, amp=(0.0, 1.0, 0.0), pts=[
        (810, 530), (720, 556), (632, 532), (590, 472), (618, 412), (690, 370), (762, 328), (842, 282), (886, 222), (868, 158),
        (800, 116), (720, 104), (642, 124), (592, 176), (610, 240), (680, 284), (752, 326), (830, 374), (882, 432), (868, 494)],
        ys=[0, 0, 1, 2, 6, 10, 11, 8, 5, 4, 3, 2, 1, 1, 0, 0, 0, 0, 0, 0]),
    '19_mansion': dict(name='MANSION', length=1980, hw=8.0, amp=(5.0, 3.0, 0.5), pts=[
        (1085, 458), (1126, 496), (1192, 510), (1262, 498), (1300, 470), (1350, 462), (1398, 430), (1412, 375), (1388, 328),
        (1340, 312), (1318, 278), (1330, 238), (1300, 208), (1240, 198), (1188, 215), (1176, 252), (1138, 268), (1092, 258),
        (1052, 288), (1040, 345), (1066, 382), (1056, 420)]),
    '20_acuatico': dict(name='ACUATICO', length=2020, hw=8.0, amp=(7.0, 3.0, 0.0), pts=[
        (1560, 520), (1632, 550), (1728, 548), (1815, 524), (1878, 482), (1892, 425), (1860, 385), (1798, 372), (1764, 335),
        (1778, 278), (1840, 250), (1868, 205), (1838, 162), (1768, 164), (1726, 205), (1700, 275), (1650, 305), (1592, 282),
        (1535, 292), (1502, 345), (1528, 398), (1522, 462)]),
}


def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return tuple(0.5 * (2 * p1[k] + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                        + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in (0, 1))


def dense(P, sub=40):
    n = len(P)
    return [catmull(P[i - 1], P[i], P[(i + 1) % n], P[(i + 2) % n], s / sub) for i in range(n) for s in range(sub)]


def resample(d, step=3.0):
    cum = [0.0]
    for i in range(len(d)):
        cum.append(cum[-1] + math.dist(d[i], d[(i + 1) % len(d)]))
    total = cum[-1]
    cnt = round(total / step)
    out, seg = [], 0
    for k in range(cnt):
        t = k * total / cnt
        while cum[seg + 1] < t:
            seg += 1
        f = (t - cum[seg]) / max(cum[seg + 1] - cum[seg], 1e-9)
        a, b = d[seg % len(d)], d[(seg + 1) % len(d)]
        out.append((a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f))
    return out, total


def check(res, total, hw):
    n = len(res)
    step = total / n
    gap = 1e9
    for i in range(0, n, 2):
        for j in range(i + 2, n, 2):
            arc = min(j - i, n - (j - i)) * step
            if arc > 70:
                gap = min(gap, math.dist(res[i], res[j]))
    turn = []
    for i in range(n):
        a = math.atan2(res[i][1] - res[i - 1][1], res[i][0] - res[i - 1][0])
        b = math.atan2(res[(i + 1) % n][1] - res[i][1], res[(i + 1) % n][0] - res[i][0])
        turn.append((b - a + math.pi) % (2 * math.pi) - math.pi)
    rad = min(5 * step / max(abs(sum(turn[(i + k) % n] for k in range(5))), 1e-6) for i in range(n))
    return gap, rad, turn


def calm(turn, f, win=0.012, search=0.05):
    """Fracción cercana a f con la menor curvatura (para poner rampas y obstáculos en tramos rectos)."""
    n = len(turn)
    best, bf = 1e9, f
    for k in range(-int(search * n), int(search * n) + 1):
        i = (int(f * n) + k) % n
        c = sum(abs(turn[(i + j) % n]) for j in range(-int(win * n), int(win * n) + 1)) + abs(k) * 0.002
        if c < best and 0.05 < i / n < 0.95:
            best, bf = c, i / n
    return round(bf, 4)


def near_f(res, p):
    return min(range(len(res)), key=lambda i: math.dist(res[i], p)) / len(res)


def ob(kind, f, lat, amp=0.0, period=3.0, phase=0.0):
    return '{"type": "obstacle", "f": %.4f, "kind": "%s", "lat": %.2f, "amp": %.1f, "period": %.1f, "phase": %.2f}' % (f, kind, lat, amp, period, phase)


def zone(kind, f, length, push=0.0):
    return '{"type": "zone", "f": %.4f, "len": %.1f, "kind": "%s", "push": %.1f}' % (f, length, kind, push)


def turbo(f, lat=0.0):
    return '{"type": "turbo", "f": %.4f, "lat": %.1f}' % (f, lat)


def ramp(f, length=9, lat=0.0):
    return '{"type": "ramp", "f": %.4f, "lat": %.1f, "len": %d}' % (f, lat, length)


def span(kind, f, length, hazard=''):
    return '{"type": "%s", "f": %.4f, "len": %.1f, "hazard": "%s"}' % (kind, f, length, hazard)


def features(tid, res, conv, turn):
    c = lambda f: calm(turn, f)
    at = lambda px: near_f(res, conv(px))
    if tid == '11_cuarzo':
        a, b = at((338, 305)), at((115, 400))   # el tramo oculto es un túnel a oscuras
        total_len = len(res) * 3.0
        out = [span('tunnel', a, (b - a) * total_len), zone('dark', a - 0.02, (b - a + 0.04) * total_len)]
        out += [turbo(c(0.10)), turbo(c(0.50)), turbo(c(0.90)), ramp(c(0.82))]
        out += [ob('cart', c(0.22), 0.0, 5.0, 3.6, 0.0), ob('cart', c(0.44), 0.0, 5.0, 3.0, 0.4), ob('cart', c(0.76), 0.0, 4.6, 4.2, 0.2)]
        for f, lat in [(0.07, 0.55), (0.17, -0.55), (0.34, 0.5), (0.37, -0.5), (0.60, 0.0), (0.68, -0.55), (0.86, 0.55)]:
            out.append(ob('crystal', c(f), lat))
        return out
    if tid == '12_engranajes':
        out = [turbo(c(0.08)), turbo(c(0.55)), turbo(c(0.80)), ramp(c(0.62)), zone('conveyor', c(0.30), 70, -7.0), zone('conveyor', c(0.70), 60, 9.0)]
        out += [ob('gear', c(0.17), 0.0, 4.6, 5.0, 0.0), ob('gear', c(0.43), 0.1, 4.4, 4.0, 0.3), ob('gear', c(0.66), -0.1, 4.4, 4.4, 0.6), ob('gear', c(0.90), 0.0, 4.2, 3.6, 0.1)]
        out += [ob('laser', c(0.24), -0.5, 3.6, 3.4, 0.0), ob('laser', c(0.50), 0.5, 3.6, 3.0, 0.5)]
        out += [ob('pillar', c(0.35), 0.45), ob('pillar', c(0.37), -0.45), ob('pillar', c(0.75), 0.0), ob('pillar', c(0.86), -0.5)]
        return out
    if tid == '13_reactor':
        a = at((1116, 352)); b = at((1215, 535))
        out = [ramp(c(a), 10), ramp(c(at((1250, 531))), 10), ramp(c(0.50), 9), turbo(c(0.07)), turbo(c(0.45)), turbo(c(0.73))]
        out += [zone('lowgrav', c(a) + 0.005, 70), span('bridge', c(0.34), 55, 'void'), zone('toxic', c(0.61), 40)]
        for f, ph, lat in [(0.18, 0.0, -0.4), (0.21, 0.5, 0.4), (0.55, 0.2, 0.0), (0.58, 0.7, -0.45), (0.92, 0.3, 0.4)]:
            out.append(ob('vent', c(f), lat, 0.0, 3.2, ph))
        for f, lat in [(0.12, 0.5), (0.28, -0.5), (0.40, 0.55), (0.66, -0.5), (0.68, 0.1), (0.80, 0.5)]:
            out.append(ob('barrel', c(f), lat))
        return out
    if tid == '14_acueducto':
        out = [zone('water', c(0.14), 90, 10.0), zone('water', c(0.47), 80, -5.0), zone('water', c(0.74), 70, 11.0)]
        out += [span('tunnel', c(0.27), 85), span('tunnel', c(0.62), 75), span('bridge', c(0.37), 55, 'water'), span('bridge', c(0.84), 50, 'water')]
        out += [turbo(c(0.06)), turbo(c(0.55)), turbo(c(0.93)), ramp(c(0.44))]
        for f, lat in [(0.18, 0.5), (0.23, -0.5), (0.50, -0.55), (0.53, 0.4), (0.69, 0.0), (0.79, -0.5), (0.90, 0.5)]:
            out.append(ob('pillar', c(f), lat))
        out += [ob('cart', c(0.33), 0.0, 4.2, 4.6, 0.0), ob('cart', c(0.66), 0.0, 4.2, 4.2, 0.5)]
        return out
    if tid == '15_alcantarillas':
        out = [zone('toxic', c(0.13), 55), zone('toxic', c(0.45), 50), zone('toxic', c(0.76), 55), span('tunnel', c(0.32), 80),
               zone('water', c(0.62), 60, 8.0)]
        out += [turbo(c(0.07)), turbo(c(0.54)), turbo(c(0.90)), ramp(c(at((414, 395))), 9), ramp(c(0.70))]
        for f, ph, lat in [(0.18, 0.0, 0.4), (0.27, 0.5, -0.4), (0.50, 0.25, 0.0), (0.84, 0.7, 0.35)]:
            out.append(ob('vent', c(f), lat, 0.0, 3.4, ph))
        for f, lat in [(0.10, -0.5), (0.23, 0.55), (0.39, -0.45), (0.41, 0.35), (0.66, -0.55), (0.80, 0.5), (0.93, -0.4)]:
            out.append(ob('barrel', c(f), lat))
        return out
    if tid == '16_bastion':
        out = [ramp(c(at((912, 330))), 9), span('bridge', c(0.30), 55, 'water'), span('tunnel', c(0.66), 90)]
        out += [turbo(c(0.08)), turbo(c(0.38)), turbo(c(0.83))]
        for f, lat, ph in [(0.12, -0.5, 0.0), (0.22, 0.5, 0.5), (0.47, -0.5, 0.25), (0.50, 0.5, 0.75), (0.77, -0.5, 0.1), (0.90, 0.5, 0.6)]:
            out.append(ob('laser', c(f), lat, 3.7, 3.2, ph))
        for f, lat in [(0.17, 0.0), (0.42, -0.45), (0.55, 0.45), (0.57, -0.45), (0.73, 0.0), (0.95, 0.5)]:
            out.append(ob('pillar', c(f), lat))
        out += [ob('cart', c(0.35), 0.0, 4.2, 4.4, 0.0)]
        return out
    if tid == '17_laboratorio':
        out = [zone('lowgrav', c(0.20), 110), zone('lowgrav', c(0.66), 100), span('tunnel', c(0.46), 90)]
        out += [ramp(c(0.22), 9), turbo(c(0.70)), turbo(c(0.06)), turbo(c(0.40)), turbo(c(0.88))]
        out += ['{"type": "portal", "f": %.4f, "to": %.4f, "lat": %.2f}' % (c(a), c(b), lat)
                for a, b, lat in [(0.12, 0.19, -0.5), (0.54, 0.62, 0.5)]]
        for f, lat, ph in [(0.30, -0.5, 0.0), (0.34, 0.5, 0.5), (0.75, -0.5, 0.25), (0.82, 0.5, 0.75)]:
            out.append(ob('laser', c(f), lat, 3.3, 3.8, ph))
        for f, lat in [(0.15, 0.4), (0.50, -0.45), (0.58, -0.5), (0.93, 0.0)]:
            out.append(ob('pillar', c(f), lat))
        return out
    if tid == '18_antigravedad':
        out = [zone('conveyor', c(0.08), 80, 12.0), zone('conveyor', c(0.43), 80, 12.0), zone('conveyor', c(0.86), 70, 12.0), zone('lowgrav', c(0.52), 80)]
        out += [turbo(c(0.04)), turbo(c(0.20)), turbo(c(0.37), 0.5), turbo(c(0.62), -0.5), turbo(c(0.93)), ramp(c(0.53), 9)]
        for f, lat in [(0.13, 0.5), (0.16, -0.5), (0.47, 0.0), (0.58, 0.5), (0.79, -0.45), (0.89, 0.45)]:
            out.append(ob('barrel', c(f), lat))
        out += [ob('cart', c(0.40), 0.0, 4.4, 3.6, 0.0), ob('cart', c(0.83), 0.0, 4.4, 3.2, 0.5)]
        return out
    if tid == '19_mansion':
        out = [zone('dark', c(0.16), 170), zone('dark', c(0.60), 190), zone('lowgrav', c(0.37), 90), zone('lowgrav', c(0.80), 70)]
        out += [ramp(c(0.38), 9), turbo(c(0.07)), turbo(c(0.52)), turbo(c(0.92)), span('tunnel', c(0.46), 75)]
        for f, ph, per in [(0.12, 0.0, 4.2), (0.25, 0.4, 3.4), (0.33, 0.7, 3.8), (0.57, 0.2, 3.2), (0.68, 0.55, 4.0), (0.75, 0.9, 3.0), (0.88, 0.3, 3.6)]:
            out.append(ob('ghost', c(f), 0.0, 4.8, per, ph))
        for f, lat in [(0.20, 0.5), (0.29, -0.5), (0.64, 0.45), (0.71, -0.45), (0.95, 0.5)]:
            out.append(ob('rock', c(f), lat))
        return out
    if tid == '20_acuatico':
        out = [zone('water', c(0.10), 100, 10.0), zone('water', c(0.40), 90, 11.0), zone('water', c(0.64), 70, -5.0), zone('water', c(0.80), 80, 10.0)]
        out += [span('tunnel', c(0.27), 85), span('tunnel', c(0.55), 70), ramp(c(0.33), 9), ramp(c(0.72), 9)]
        out += [turbo(c(0.05)), turbo(c(0.47)), turbo(c(0.93))]
        for f, ph, per in [(0.15, 0.0, 4.4), (0.22, 0.5, 3.8), (0.44, 0.25, 4.0), (0.68, 0.7, 4.6), (0.86, 0.1, 3.6)]:
            out.append(ob('floatie', c(f), 0.0, 4.6, per, ph))
        for f, lat in [(0.36, 0.5), (0.50, -0.5), (0.90, 0.45)]:
            out.append(ob('pillar', c(f), lat))
        return out
    return []


def rot(v, a):
    c, s = math.cos(a), math.sin(a)
    return (v[0] * c - v[1] * s, v[0] * s + v[1] * c)


def hermite(A, B, ta, tb, m, n):
    pts = []
    for i in range(n + 1):
        t = i / n
        h = (2 * t**3 - 3 * t**2 + 1, t**3 - 2 * t**2 + t, -2 * t**3 + 3 * t**2, t**3 - t**2)
        pts.append(tuple(h[0] * A[k] + h[1] * m * ta[k] + h[2] * B[k] + h[3] * m * tb[k] for k in (0, 1)))
    return pts


def plen(p):
    return sum(math.dist(p[i], p[i + 1]) for i in range(len(p) - 1))


def min_radius(p):
    best = 1e9
    for i in range(1, len(p) - 6):
        a = math.atan2(p[i + 1][1] - p[i][1], p[i + 1][0] - p[i][0])
        b = math.atan2(p[i + 6][1] - p[i + 5][1], p[i + 6][0] - p[i + 5][0])
        d = abs((b - a + math.pi) % (2 * math.pi) - math.pi)
        if d > 1e-4:
            best = min(best, 15.0 / d)
    return best


def shortcut(res, total, hw, feats, relax=False, avoid=(), min_save=0):
    """Camino que sale de la carretera, ahorra 45-130 m y vuelve; sin zonas, rampas, puentes ni túneles en ese tramo ni
    obstáculos cerca de las bocas."""
    cnt = len(res)
    tang = []
    for i in range(cnt):
        v = (res[(i + 1) % cnt][0] - res[i - 1][0], res[(i + 1) % cnt][1] - res[i - 1][1])
        L = math.hypot(*v)
        tang.append((v[0] / L, v[1] / L))
    step = total / cnt
    best = None
    for ia in range(int(cnt * 0.08), int(cnt * 0.90), 2):
        for arc in range(57, 150, 3):
            ib = ia + arc
            if ib >= cnt * 0.94:
                continue
            fa, fb = ia / cnt, ib / cnt
            if any(abs(fa - x) < 0.07 for x in avoid):
                continue
            bad = False
            for ft in feats:
                f0 = ft['f']
                f1 = f0 + ft.get('len', 12.0) / total
                if ft['type'] in ('zone', 'tunnel', 'bridge', 'ramp') and not (relax and ft['type'] == 'zone'):
                    bad = bad or (f1 > fa - 14 / cnt and f0 < fb + 14 / cnt)
                else:
                    bad = bad or abs(f0 - fa - 4 / cnt) < 12 / cnt or abs(f0 - fb + 4 / cnt) < 12 / cnt
            if bad:
                continue
            A, B = res[ia], res[ib]
            chord = (B[0] - A[0], B[1] - A[1])
            s = 1.0 if tang[ia][0] * chord[1] - tang[ia][1] * chord[0] > 0 else -1.0
            for ang in (24, 16, 32, 40):
                ta = rot(tang[ia], s * math.radians(ang))
                tb = rot(tang[ib], -s * math.radians(ang))
                m = math.hypot(*chord) * 1.05
                path = hermite(A, B, ta, tb, m, 60)
                n = max(int(plen(path) / 3.0), 8)
                path = hermite(A, B, ta, tb, m, n)
                L = plen(path)
                saving = arc * step - L
                if not ((min_save or (42 if relax else 45)) <= saving <= (150 if relax else 130)) or L < 80 or min_radius(path) < (17 if relax else 18):
                    continue
                mind = 1e9
                for k, q in enumerate(path):
                    along = k * L / n
                    if 40 < along < L - 40:
                        mind = min(mind, min(math.dist(q, c) for c in res))
                if mind < 2 * hw + (7 if relax else 9):
                    continue
                score = -abs(saving - 80) + mind * 0.05
                if best is None or score > best[0]:
                    best = (score, fa, fb, path[1:-1][::8], saving, mind)
                break
    return best


# Salidas de atajo descartadas (fracción de vuelta) y pistas sin atajo
AVOID = {}
SIN_ATAJO = ('16_bastion', '17_laboratorio', '18_antigravedad', '19_mansion', '20_acuatico')   # su arte no tiene atajo y el único posible hacía reaparecer a los bots


def main():
    layouts, feats, shorts, heights = [], [], [], []
    for tid, t in TRACKS.items():
        P = [(x, y * YK) for x, y in t['pts']]
        _, tot = resample(dense(P))
        s = t['length'] / tot
        P2 = [(x * s, y * s) for x, y in P]
        cx = sum(p[0] for p in P2) / len(P2)
        cy = sum(p[1] for p in P2) / len(P2)
        P3 = [(x - cx, y - cy) for x, y in P2]
        if 'ys' in t:
            heights.append('\t"%s": [%s],' % (tid, ', '.join('%.1f' % v for v in t['ys'])))
        res, total = resample(dense(P3))
        gap, rad, turn = check(res, total, t['hw'])
        print('%s: largo %.0f m, separacion minima %.1f m, radio minimo %.1f m' % (tid, total, gap, rad))
        conv = lambda q: (q[0] * s - cx, q[1] * YK * s - cy)
        layouts.append('const LAYOUT_%s := [%s]' % (t['name'], ', '.join('[%.1f, %.1f]' % p for p in P3)))
        fl = features(tid, res, conv, turn)
        feats.append('\t"%s": [%s],' % (tid, ', '.join(fl)))
        sc = shortcut(res, total, t['hw'], [json.loads(q) for q in fl], avoid=AVOID.get(tid, ()))
        if sc is None:
            sc = shortcut(res, total, t['hw'], [json.loads(q) for q in fl], True, AVOID.get(tid, ()))
        if tid in SIN_ATAJO:
            sc = None
        if sc is None:
            print('   sin atajo')
        else:
            print('   atajo: ahorro %.0f m, separacion %.0f m' % (sc[4], sc[5]))
            shorts.append('\t"%s": [{"fa": %.5f, "fb": %.5f, "pts": [%s]}],' % (tid, sc[1], sc[2], ', '.join('[%.1f, %.1f]' % p for p in sc[3])))
    block = '# NUEVAS (generado) {\n' + '\n'.join(layouts) + '\n\nconst NEW_FEATURES := {\n' + '\n'.join(feats) + '\n}\nconst NEW_SHORTCUTS := {\n' + '\n'.join(shorts) + '\n}\nconst NEW_HEIGHTS := {\n' + '\n'.join(heights) + '\n}\n# } NUEVAS'
    path = os.path.join(ROOT, 'tools', 'generate_tracks.gd')
    src = open(path, encoding='utf-8').read()
    if '# NUEVAS (generado) {' in src:
        src = re.sub(r'# NUEVAS \(generado\) \{.*?# \} NUEVAS', lambda m: block, src, flags=re.S)
    else:
        src = src.replace('\n\nfunc _points(', '\n\n' + block + '\n\n\nfunc _points(', 1)
    open(path, 'w', encoding='utf-8').write(src)


if __name__ == "__main__":
    main()
