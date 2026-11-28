"""Reescribe el rótulo de tarjetas renombradas (el arte original usa otro nombre). Ejecutar tras tools/crop_track_art.gd.
    python tools/retitle_cards.py
"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), '..')
# id: (texto, caja del texto en px de la tarjeta recortada, color de la banda)
CARDS = {'14_acueducto': ('14. Acueducto Titán', (34, 5, 238, 29), (22, 112, 200)),
         '16_bastion': ('16. Bastión Tenebroso', (36, 4, 214, 29), (72, 76, 90))}

for tid, (text, box, color) in CARDS.items():
    path = os.path.join(ROOT, 'assets', 'art', 'tracks', tid + '.png')
    im = Image.open(path).convert('RGB')
    d = ImageDraw.Draw(im)
    d.rounded_rectangle(box, radius=4, fill=color)
    size = 20
    while True:
        font = ImageFont.truetype('C:/Windows/Fonts/segoeuiz.ttf', size)
        w = d.textlength(text, font=font)
        if w <= box[2] - box[0] - 8 or size <= 9:
            break
        size -= 1
    x = (box[0] + box[2] - w) / 2
    y = (box[1] + box[3]) / 2 - size * 0.68
    d.text((x, y), text, font=font, fill='white', stroke_width=2, stroke_fill=(10, 10, 20))
    im.save(path)
    print(tid, 'ok', size)
