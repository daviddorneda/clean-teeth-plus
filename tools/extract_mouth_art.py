#!/usr/bin/env python3
"""Extrae de la ilustración de la boca (tools/source/mouth_light.jpg):

  1. Resources/Assets.xcassets/MouthLines.imageset/mouth.png : solo las líneas, con
     transparencia (se tiñe de negro o blanco según el modo claro/oscuro).
  2. Sources/Generated/MouthArtData.swift : el polígono de cada diente, para iluminarlo.

Cada diente es una región cerrada entre líneas. La imagen original puede tener un
contorno rojo de ejemplo: se ignora al extraer las líneas.

Uso: python3 tools/extract_mouth_art.py [--debug debug.png]   (desde la raíz del proyecto)
"""
import sys
from pathlib import Path

import cv2
import numpy as np
from scipy import ndimage as ndi

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tools" / "source" / "mouth_light.jpg"
OUT_PNG = ROOT / "Resources" / "Assets.xcassets" / "MouthLines.imageset" / "mouth.png"
OUT_SWIFT = ROOT / "Sources" / "Generated" / "MouthArtData.swift"

TARGET_WIDTH = 1600     # ancho final del PNG de líneas
MARGIN = 0.03           # margen alrededor del dibujo (fracción)

# Orden de los dientes desde la línea media hacia atrás, por el número de región
# (las regiones se numeran de forma estable al recorrer la imagen).
# flank 0 = derecha del usuario (izquierda en pantalla), 1 = izquierda.
SEQUENCES = {
    (0, 0): [0, 2, 5, 7, 8, 9, 10],
    (0, 1): [1, 3, 4, 6, 11, 12, 13, 14, 15],
    (1, 0): [29, 27, 24, 22, 20, 18, 16],
    (1, 1): [30, 31, 28, 26, 25, 23, 21, 19, 17],
}


def load():
    bgr = cv2.imread(str(SRC))
    if bgr is None:
        sys.exit(f"No encuentro {SRC}")
    return bgr


def tooth_regions(bgr):
    gray = cv2.cvtColor(bgr, cv2.COLOR_BGR2GRAY)
    ink = (gray < 120).astype(np.uint8)
    sealed = cv2.dilate(ink, np.ones((3, 3), np.uint8), iterations=1)   # cierra huecos del trazo
    lab, n = ndi.label(sealed == 0)
    h, w = gray.shape
    regions = []
    for i in range(1, n + 1):
        ys, xs = np.where(lab == i)
        if ys.min() == 0 or xs.min() == 0 or ys.max() == h - 1 or xs.max() == w - 1:
            continue
        if not (600 < len(ys) < 40000):
            continue
        regions.append(lab == i)
    return regions, gray


def line_alpha(bgr, gray):
    """Solo líneas: oscuras y no rojas. El halo rojo de ejemplo se descarta."""
    b, g, r = [bgr[:, :, k].astype(int) for k in range(3)]
    alpha = np.clip((200 - gray.astype(float)) / 140, 0, 1)
    reddish = (r - g > 35) & (r - b > 35)
    alpha[reddish] = 0
    return (alpha * 255).astype(np.uint8)


def main():
    bgr = load()
    regions, gray = tooth_regions(bgr)
    if len(regions) != 32:
        sys.exit(f"Se esperaban 32 dientes y salieron {len(regions)}")
    alpha = line_alpha(bgr, gray)

    # recorte al dibujo
    ys, xs = np.where(alpha > 40)
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    mx, my = int((x1 - x0) * MARGIN), int((y1 - y0) * MARGIN)
    x0, y0 = max(0, x0 - mx), max(0, y0 - my)
    x1, y1 = min(alpha.shape[1] - 1, x1 + mx), min(alpha.shape[0] - 1, y1 + my)
    cw, ch = x1 - x0 + 1, y1 - y0 + 1
    scale = TARGET_WIDTH / cw

    # PNG de líneas (negro con alfa), ampliado con suavizado
    crop = alpha[y0:y1 + 1, x0:x1 + 1]
    big = cv2.resize(crop, (TARGET_WIDTH, int(round(ch * scale))), interpolation=cv2.INTER_CUBIC)
    rgba = np.zeros((big.shape[0], big.shape[1], 4), np.uint8)
    rgba[:, :, 3] = big
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    cv2.imwrite(str(OUT_PNG), rgba)

    # polígonos de los dientes, normalizados a un lienzo de 1000 de ancho
    k = 1000.0 / cw
    height = ch * k
    by_label = {i: m for i, m in enumerate(regions)}
    polys = {}
    for i, mask in by_label.items():
        grown = cv2.dilate(mask.astype(np.uint8), np.ones((3, 3), np.uint8), iterations=2)
        cs, _ = cv2.findContours(grown, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
        c = max(cs, key=cv2.contourArea)
        c = cv2.approxPolyDP(c, 0.9, True)[:, 0, :].astype(float)
        polys[i] = [((x - x0) * k, (y - y0) * k) for x, y in c]

    teeth = []
    for (arch, flank), seq in SEQUENCES.items():
        for rank, label in enumerate(seq):
            teeth.append((arch, flank, min(rank, 7), polys[label]))
    assert sorted(l for s in SEQUENCES.values() for l in s) == list(range(32))

    out = ["// Generado por tools/extract_mouth_art.py. No editar a mano.",
           "import CoreGraphics", "",
           "enum MouthArtData {",
           "    struct Tooth {",
           "        let arch: Int      // 0 superior, 1 inferior",
           "        let flank: Int     // 0 derecha del usuario (izquierda en pantalla), 1 izquierda",
           "        let index: Int     // 0 incisivo central ... 7 muela del juicio",
           "        let outline: [CGPoint]",
           "    }", "",
           f"    static let size = CGSize(width: 1000.0, height: {height:.1f})", "",
           "    /// Convierte [x0, y0, x1, y1, ...] en puntos.",
           "    private static func pts(_ v: [Double]) -> [CGPoint] {",
           "        stride(from: 0, to: v.count - 1, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) }",
           "    }", "",
           "    static let teeth: [Tooth] = ["]
    for arch, flank, idx, poly in teeth:
        flat = ", ".join(f"{c:.1f}" for p in poly for c in p)
        out.append(f"        Tooth(arch: {arch}, flank: {flank}, index: {idx}, outline: pts([{flat}])),")
    out += ["    ]", "}"]
    OUT_SWIFT.parent.mkdir(parents=True, exist_ok=True)
    OUT_SWIFT.write_text("\n".join(out) + "\n")

    if "--debug" in sys.argv:
        dbg = sys.argv[sys.argv.index("--debug") + 1]
        canvas = np.full((int(height) + 1, 1000, 3), 30, np.uint8)
        rng = np.random.default_rng(5)
        for arch, flank, idx, poly in teeth:
            col = [int(v) for v in rng.integers(90, 200, 3)] if (arch, flank) != (1, 0) else [200, 170, 80]
            pts = np.array(poly, np.int32)
            cv2.fillPoly(canvas, [pts], col if idx < 3 else [int(c * 0.6) for c in col])
        lines = cv2.resize(big, (1000, int(height)))
        white = np.full_like(canvas[:lines.shape[0]], 255)
        a = (lines.astype(float) / 255)[:, :, None]
        canvas[:lines.shape[0]] = (canvas[:lines.shape[0]] * (1 - a) + white * a).astype(np.uint8)
        cv2.imwrite(dbg, canvas)
    print(f"32 dientes. PNG {big.shape[1]}x{big.shape[0]}  lienzo 1000x{height:.0f}")


if __name__ == "__main__":
    main()
