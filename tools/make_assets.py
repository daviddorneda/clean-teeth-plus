#!/usr/bin/env python3
"""Genera los sonidos (WAV) y el icono de la app. Todo original, sin assets de terceros.

Uso: python3 tools/make_assets.py   (desde la raíz del proyecto)
"""
import math
import struct
import wave
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RATE = 44100


def tone(freq, dur, vol=0.5):
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = min(1.0, i / (RATE * 0.01)) * min(1.0, (n - i) / (RATE * 0.12))
        out.append(vol * env * math.sin(2 * math.pi * freq * t))
    return out


def silence(dur):
    return [0.0] * int(RATE * dur)


def write_wav(path, samples):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))


def make_sounds():
    sounds = ROOT / "Resources" / "Sounds"
    # Cambio de zona: dos notas cortas ascendentes.
    write_wav(sounds / "next.wav", tone(880, 0.12) + silence(0.03) + tone(1175, 0.2))
    # Fin: arpegio ascendente.
    write_wav(sounds / "done.wav",
              tone(659, 0.14) + tone(784, 0.14) + tone(988, 0.14) + tone(1319, 0.45))


def make_icon():
    size = 1024
    img = Image.new("RGB", (size, size))
    px = img.load()
    top, bottom = (40, 190, 220), (20, 110, 200)
    for y in range(size):
        k = y / (size - 1)
        c = tuple(int(top[i] + (bottom[i] - top[i]) * k) for i in range(3))
        for x in range(size):
            px[x, y] = c
    d = ImageDraw.Draw(img)
    # Muela estilizada: dos lóbulos arriba y dos raíces abajo.
    white = (255, 255, 255)
    d.rounded_rectangle([212, 250, 812, 650], radius=170, fill=white)
    d.ellipse([212, 250, 512, 550], fill=white)
    d.ellipse([512, 250, 812, 550], fill=white)
    d.polygon([(262, 600), (462, 600), (432, 860), (352, 860)], fill=white)
    d.polygon([(562, 600), (762, 600), (672, 860), (592, 860)], fill=white)
    d.ellipse([352, 880, 392, 920], fill=white)  # destello
    # Destellos de limpieza
    for cx, cy, r in [(820, 230, 46), (900, 330, 28)]:
        d.polygon([(cx, cy - r), (cx + r * 0.3, cy - r * 0.3), (cx + r, cy), (cx + r * 0.3, cy + r * 0.3),
                   (cx, cy + r), (cx - r * 0.3, cy + r * 0.3), (cx - r, cy), (cx - r * 0.3, cy - r * 0.3)],
                  fill=white)
    out = ROOT / "Resources" / "Assets.xcassets" / "AppIcon.appiconset" / "icon.png"
    img.save(out)


if __name__ == "__main__":
    make_sounds()
    make_icon()
    print("Sonidos e icono generados.")
