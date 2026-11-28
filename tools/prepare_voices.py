"""Prepara grabaciones de voz para el juego: recorta el silencio, pasa a mono y empareja el volumen.

  python tools/prepare_voices.py <carpeta con grabaciones> <personaje> [sufijo]

Toma los .wav de 16 bits llamados <tipo>_<1..3><sufijo>.wav (p. ej. taunt_1b.wav con sufijo "b") y los guarda como
assets/audio/voices/<personaje>/<tipo>_<1..3>.wav. Los originales no se modifican.
"""
import array
import os
import re
import sys
import wave

KINDS = ('hurt', 'taunt', 'boost', 'crash', 'complain', 'cheer')
PEAK = 0.92          # volumen máximo de salida
LEAD, TAIL = 0.03, 0.12   # s de margen antes y después de la voz
FADE = 0.01


def prepare(src, dst):
    with wave.open(src, 'rb') as w:
        ch, width, rate = w.getnchannels(), w.getsampwidth(), w.getframerate()
        if width != 2:
            raise SystemExit('%s: solo WAV de 16 bits' % src)
        a = array.array('h', w.readframes(w.getnframes()))
    mono = [sum(a[i:i + ch]) / ch for i in range(0, len(a), ch)]
    peak = max(abs(x) for x in mono)
    if peak < 300:
        raise SystemExit('%s: está en silencio' % src)
    loud = [i for i, x in enumerate(mono) if abs(x) > max(650.0, peak * 0.06)]
    start = max(loud[0] - int(rate * LEAD), 0)
    end = min(loud[-1] + int(rate * TAIL), len(mono))
    seg = mono[start:end]
    gain = PEAK * 32767 / max(abs(x) for x in seg)
    n, f = len(seg), int(rate * FADE)
    out = array.array('h', (int(x * gain * min(1.0, i / f, (n - 1 - i) / f)) for i, x in enumerate(seg)))
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with wave.open(dst, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(out.tobytes())
    return n / rate


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    folder, character = sys.argv[1], sys.argv[2]
    suffix = sys.argv[3] if len(sys.argv) > 3 else ''
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if not os.path.exists(os.path.join(root, 'data', 'characters', character + '.tres')):
        raise SystemExit('No existe el personaje ' + character)
    pattern = re.compile(r'^(%s)_([123])%s\.wav$' % ('|'.join(KINDS), re.escape(suffix)), re.IGNORECASE)
    done = 0
    for name in sorted(os.listdir(folder)):
        m = pattern.match(name)
        if not m:
            continue
        out = '%s_%s.wav' % (m.group(1).lower(), m.group(2))
        secs = prepare(os.path.join(folder, name), os.path.join(root, 'assets', 'audio', 'voices', character, out))
        print('%s -> %s/%s (%.2f s)' % (name, character, out, secs))
        done += 1
    print('Preparadas:', done)


if __name__ == '__main__':
    main()
