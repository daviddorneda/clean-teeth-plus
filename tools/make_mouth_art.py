#!/usr/bin/env python3
"""Genera la ilustración de la boca (líneas + dientes individuales) como datos Swift.

Modelo 3D sencillo (dos arcadas de 16 dientes) -> proyección en perspectiva -> polígonos 2D.
Cada diente es un contorno redondeado; se dibujan de lejos a cerca para que se solapen
como en un dibujo a mano. Cambia los parámetros de abajo y vuelve a ejecutar.

Uso: python3 tools/make_mouth_art.py [--preview preview.png]   (desde la raíz del proyecto)
"""
import math
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent

# --- Parámetros del modelo (unidades arbitrarias) ---
ARCH_A, ARCH_B = 2.35, 2.0          # semiejes del frente de la arcada
WIDTHS = [0.66, 0.52, 0.62, 0.54, 0.56, 0.78, 0.80, 0.66]
HEIGHTS = [1.10, 0.95, 1.05, 0.85, 0.85, 0.80, 0.80, 0.75]
DEPTHS = [0.46, 0.46, 0.50, 0.58, 0.60, 0.85, 0.85, 0.80]
BITE_HALF_GAP = 0.9                 # separación entre arcadas (boca abierta)
JAW_OPEN_DEG = 0                    # la mandíbula baja girando sobre el fondo
HINGE = np.array([0.0, 0.0, -3.2])
FOCAL = 1.0
# Cada arcada se dibuja con su propia cámara (como en una ilustración a mano):
# la superior casi de frente, la inferior vista desde arriba.
CAMERAS = {
    0: (np.array([0.0, -2.2, 10.5]), np.array([0.0, 1.8, 0.0])),
    1: (np.array([0.0, 8.5, 8.5]), np.array([0.0, 0.0, -0.6])),
}
ARCH_WIDTH = {0: 1000.0, 1: 930.0}   # ancho final de cada arcada en el lienzo
ARCH_OVERLAP = 0.04                  # cuánto sube la inferior sobre la superior (fracción de alto)
CAM = TARGET = FWD = RIGHT = UP = None


def arc_table(steps=600):
    tab = [(0.0, 0.0)]
    s, prev = 0.0, np.array([0.0, ARCH_B])
    for i in range(1, steps + 1):
        phi = i / steps * math.pi / 2
        p = np.array([ARCH_A * math.sin(phi), ARCH_B * math.cos(phi)])
        s += float(np.linalg.norm(p - prev))
        prev = p
        tab.append((phi, s))
    return tab


TABLE = arc_table()
QUARTER = TABLE[-1][1]


def arch_point(s, sx):
    """Posición (x,z) y normal exterior (x,z) a distancia s del incisivo central."""
    if s <= QUARTER:
        lo = 0
        while lo + 2 < len(TABLE) and TABLE[lo + 1][1] < s:
            lo += 1
        (p0, s0), (p1, s1) = TABLE[lo], TABLE[lo + 1]
        t = (s - s0) / (s1 - s0) if s1 > s0 else 0
        phi = p0 + (p1 - p0) * t
        pos = np.array([sx * ARCH_A * math.sin(phi), ARCH_B * math.cos(phi)])
        n = np.array([sx * math.sin(phi) / ARCH_A, math.cos(phi) / ARCH_B])
        return pos, n / np.linalg.norm(n)
    return np.array([sx * ARCH_A, -(s - QUARTER)]), np.array([float(sx), 0.0])


def rot_x(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def set_camera(arch):
    global CAM, TARGET, FWD, RIGHT, UP
    CAM, TARGET = CAMERAS[arch]
    FWD, RIGHT, UP = view_basis()


def view_basis():
    fwd = TARGET - CAM
    fwd /= np.linalg.norm(fwd)
    right = np.cross(fwd, [0, 1, 0])
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    return fwd, right, up



def project(p):
    d = p - CAM
    zc = float(d @ FWD)
    return np.array([FOCAL * float(d @ RIGHT) / zc, -FOCAL * float(d @ UP) / zc]), zc


def hull(points):
    pts = sorted(set(map(tuple, np.round(points, 6))))
    if len(pts) <= 2:
        return pts

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def rounded_hull(points, radius, samples=10):
    ring = []
    for (x, y) in points:
        for k in range(samples):
            a = 2 * math.pi * k / samples
            ring.append((x + radius * math.cos(a), y + radius * math.sin(a)))
    return hull(np.array(ring))


def sgnpow(x, e):
    return math.copysign(abs(x) ** e, x)


# Perfil por tipo de diente: (exponente de redondez, estrechamiento en la encía,
# estrechamiento en el borde de mordida, achatamiento de profundidad)
PROFILE = {
    0: dict(e=0.55, neck=0.80, edge=1.00, flat=0.75),   # incisivo central: pala
    1: dict(e=0.55, neck=0.78, edge=0.95, flat=0.75),   # incisivo lateral
    2: dict(e=0.60, neck=0.80, edge=0.55, flat=1.00),   # canino: punta
    3: dict(e=0.50, neck=0.85, edge=0.95, flat=1.00),   # premolares
    4: dict(e=0.50, neck=0.85, edge=0.95, flat=1.00),
    5: dict(e=0.42, neck=0.92, edge=1.00, flat=1.00),   # molares: cuadrados
    6: dict(e=0.42, neck=0.92, edge=1.00, flat=1.00),
    7: dict(e=0.45, neck=0.85, edge=0.92, flat=1.00),
}


def tooth_points(i, w, h, d, bite_sign, nu=26, nv=14):
    """Puntos de la superficie del diente en coordenadas locales (y = altura, +z = hacia fuera)."""
    pr = PROFILE[i]
    pts = []
    for a in range(nu):
        u = 2 * math.pi * a / nu
        for b in range(nv + 1):
            v = -math.pi / 2 + math.pi * b / nv
            cv, sv = sgnpow(math.cos(v), pr["e"]), sgnpow(math.sin(v), pr["e"])
            x = (w / 2) * cv * sgnpow(math.cos(u), pr["e"])
            z = (d / 2) * pr["flat"] * cv * sgnpow(math.sin(u), pr["e"])
            y = (h / 2) * sv
            t = (y * bite_sign) / (h / 2)            # -1 = encía, +1 = borde de mordida
            k = pr["neck"] + (pr["edge"] - pr["neck"]) * (t + 1) / 2
            if i == 2:                               # el canino sube de ancho y acaba en punta
                k = pr["neck"] + (1.0 - pr["neck"]) * min(1.0, (t + 1) / 1.2)
                if t > 0.35:
                    k *= max(pr["edge"], 1.0 - (t - 0.35) * 0.9)
            pts.append(np.array([x * k, y, z * k]))
    return pts


def build():
    teeth = []
    for arch in (0, 1):                    # 0 = superior, 1 = inferior
        set_camera(arch)
        for flank in (0, 1):               # 0 = derecha del usuario (izquierda en pantalla)
            sx = -1 if flank == 0 else 1
            cursor = 0.0
            for i, w in enumerate(WIDTHS):
                center = cursor + w / 2
                cursor += w + 0.02
                pos2, n2 = arch_point(center, sx)
                h, d = HEIGHTS[i], DEPTHS[i]
                yaw = math.atan2(n2[0], n2[1])
                cy, sy_ = math.cos(yaw), math.sin(yaw)
                yaw_m = np.array([[cy, 0, sy_], [0, 1, 0], [-sy_, 0, cy]])
                y0 = BITE_HALF_GAP + h / 2
                center3 = np.array([pos2[0], y0 if arch == 0 else -y0, pos2[1]])
                bite_sign = -1 if arch == 0 else 1

                def to_world(local):
                    return yaw_m @ local + center3

                surf = tooth_points(i, w * 1.12, h, d, bite_sign)
                proj = [project(to_world(q)) for q in surf]
                centre_w = to_world(np.zeros(3))
                _, zc = project(centre_w)
                outline = hull(np.array([p for p, _ in proj]))

                # Cara de mordida (visible si mira a la cámara): parche + surcos
                face_center = to_world(np.array([0, bite_sign * h / 2, 0]))
                face_normal = np.array([0, float(bite_sign), 0])
                occlusal, details = [], []
                if float(face_normal @ (CAM - face_center)) > 0:
                    cap = [project(to_world(q))[0] for q in surf if q[1] * bite_sign > h / 2 * 0.80]
                    c0 = np.mean(cap, axis=0)
                    occlusal = hull(np.array([c0 + (c - c0) * 0.80 for c in cap]))
                    ww, dd = w * 0.30, d * 0.30
                    yb = bite_sign * h / 2 * 0.97
                    if i >= 3:   # surcos en cruz en premolares y molares
                        a1 = project(to_world(np.array([-ww, yb, 0])))[0]
                        a2 = project(to_world(np.array([ww, yb, 0])))[0]
                        b1 = project(to_world(np.array([0, yb, -dd])))[0]
                        b2 = project(to_world(np.array([0, yb, dd])))[0]
                        details = [[a1, a2], [b1, b2]]
                    elif i <= 2:  # borde incisal
                        a1 = project(to_world(np.array([-ww, yb, dd * 0.4])))[0]
                        a2 = project(to_world(np.array([ww, yb, dd * 0.4])))[0]
                        details = [[a1, a2]]
                gum = None
                normal_w = yaw_m @ np.array([0, 0, 1.0])
                if float(normal_w @ (CAM - centre_w)) > 0:
                    gum = project(to_world(np.array([0, -bite_sign * h / 2 * 0.80, d / 2 * 0.9])))[0]
                teeth.append(dict(arch=arch, flank=flank, index=i, zc=zc, outline=outline,
                                  occlusal=occlusal, details=details, gum=gum,
                                  centre=project(centre_w)[0]))
    return teeth


def normalise(teeth):
    """Escala cada arcada a su ancho, las apila (superior arriba) y reordena de lejos a cerca."""
    placed = {}
    top = 0.0
    for arch in (0, 1):
        group = [t for t in teeth if t["arch"] == arch]
        xs = [p[0] for t in group for p in t["outline"]]
        ys = [p[1] for t in group for p in t["outline"]]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        k = ARCH_WIDTH[arch] / (x1 - x0)
        ox = (1000.0 - ARCH_WIDTH[arch]) / 2
        oy = top
        for t in group:
            tr = lambda p: ((p[0] - x0) * k + ox, (p[1] - y0) * k + oy)
            t["outline"] = [tr(p) for p in t["outline"]]
            t["occlusal"] = [tr(p) for p in t["occlusal"]]
            t["details"] = [[tr(p) for p in line] for line in t["details"]]
            t["centre"] = tr(t["centre"])
            if t["gum"] is not None:
                t["gum"] = tr(t["gum"])
        height = (y1 - y0) * k
        top = oy + height * (1 - ARCH_OVERLAP)
        placed[arch] = group
    # superior primero (detrás), inferior delante; dentro de cada una, de lejos a cerca
    ysq = 0.86
    for t in teeth:
        for key in ("outline", "occlusal"):
            t[key] = [(x, y * ysq) for x, y in t[key]]
        t["details"] = [[(x, y * ysq) for x, y in line] for line in t["details"]]
    ordered = sorted(placed[0], key=lambda t: -t["zc"]) + sorted(placed[1], key=lambda t: -t["zc"])
    ys = [p[1] for t in ordered for p in t["outline"]]
    return ordered, 1000.0, max(ys)


def gum_lines(teeth):
    """Dos polilíneas (una por arcada) uniendo el borde de la encía de los dientes visibles."""
    lines = []
    for arch in (0, 1):
        order = sorted((t for t in teeth if t["arch"] == arch and t["gum"] is not None),
                       key=lambda t: (t["flank"], -t["index"] if t["flank"] == 0 else t["index"]))
        lines.append([t["gum"] for t in order])
    return lines


def swift(teeth, width, height, gums):
    def flat(ps):
        return "[" + ", ".join(f"{c:.1f}" for p in ps for c in p) + "]"

    out = ["// Generado por tools/make_mouth_art.py. No editar a mano.",
           "import CoreGraphics", "",
           "enum MouthArtData {",
           "    struct Tooth {",
           "        let arch: Int      // 0 superior, 1 inferior",
           "        let flank: Int     // 0 derecha del usuario (izquierda en pantalla), 1 izquierda",
           "        let index: Int     // 0 incisivo central ... 7 muela del juicio",
           "        let outline: [CGPoint]",
           "        let occlusal: [CGPoint]",
           "        let details: [[CGPoint]]",
           "    }", "",
           f"    static let size = CGSize(width: {width:.1f}, height: {height:.1f})", "",
           "    /// Convierte [x0, y0, x1, y1, ...] en puntos (así el compilador no sufre con literales enormes).",
           "    private static func pts(_ v: [Double]) -> [CGPoint] {",
           "        stride(from: 0, to: v.count - 1, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) }",
           "    }", "",
           "    /// De lejos a cerca: dibujar en este orden.",
           "    static let teeth: [Tooth] = ["]
    for t in teeth:
        det = "[" + ", ".join(f"pts({flat(l)})" for l in t["details"]) + "]"
        out.append(f"        Tooth(arch: {t['arch']}, flank: {t['flank']}, index: {t['index']},")
        out.append(f"              outline: pts({flat(t['outline'])}),")
        out.append(f"              occlusal: pts({flat(t['occlusal'])}),")
        out.append(f"              details: {det}),")
    out.append("    ]")
    out.append("}")
    return "\n".join(out) + "\n"


def preview(teeth, width, height, gums, path):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Polygon

    fig, ax = plt.subplots(figsize=(6, 6 * height / width + 0.4), dpi=130)
    fig.patch.set_facecolor("white")
    ax.set_facecolor("white")
    for t in teeth:
        ax.add_patch(Polygon(t["outline"], closed=True, fc="white", ec="#111", lw=1.3, joinstyle="round"))
        if t["occlusal"]:
            ax.add_patch(Polygon(t["occlusal"], closed=True, fc="#f1f1f1", ec="#999", lw=0.5))
        for line in t["details"]:
            xs, ys = zip(*line)
            ax.plot(xs, ys, color="#888", lw=0.7, solid_capstyle="round")
    for g in gums:
        if len(g) > 1:
            xs, ys = zip(*g)
            ax.plot(xs, ys, color="#e8837f", lw=1.2)
    ax.set_xlim(-30, width + 30)
    ax.set_ylim(height + 30, -30)
    ax.set_aspect("equal")
    ax.axis("off")
    fig.savefig(path, bbox_inches="tight", facecolor=fig.get_facecolor())


if __name__ == "__main__":
    teeth = build()
    teeth, width, height = normalise(teeth)
    gums = []
    if "--preview" in sys.argv:
        preview(teeth, width, height, gums, sys.argv[sys.argv.index("--preview") + 1])
    dest = ROOT / "Sources" / "Generated" / "MouthArtData.swift"
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_text(swift(teeth, width, height, gums))
    print(f"{len(teeth)} dientes, tamaño {width:.0f}x{height:.0f}, escrito {dest.relative_to(ROOT)}")
