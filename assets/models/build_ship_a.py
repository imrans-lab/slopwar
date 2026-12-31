"""Builds ship A. tools/build.py runs this in Blender and gets ship_a.glb.

The nose points along Blender +Y, which is Godot's forward (-Z) after export.
"""
import itertools
import math
import sys
from collections.abc import Callable
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import Ring, add_mesh, finish, loft, material, tube
from ship_wreck import make_wreck

Keys = list[tuple[float, float]]

# Hull profile: y position -> half width, half height, centreline height.
WIDTH: Keys = [(-5.0, .34), (-4.2, .52), (-2.6, .80), (-.8, .88), (1.2, .66), (3.6, .36), (5.8, .15), (7.2, .012)]
HEIGHT: Keys = [(-5.0, .30), (-4.2, .46), (-2.6, .66), (-.8, .62), (1.2, .42), (3.6, .22), (5.8, .09), (7.2, .010)]
RISE: Keys = [(-5.0, .10), (-2.6, .10), (0, .04), (3.6, -.04), (7.2, -.16)]
AROUND = 72


def curve(keys: Keys, x: float) -> float:
    """Smooth interpolation through keys, with slopes limited so it never overshoots."""
    if x <= keys[0][0]:
        return keys[0][1]
    if x >= keys[-1][0]:
        return keys[-1][1]
    slopes = [(b[1] - a[1]) / (b[0] - a[0]) for a, b in itertools.pairwise(keys)]

    def tangent(i: int) -> float:
        if i == 0:
            return slopes[0]
        if i == len(slopes):
            return slopes[-1]
        a, b = slopes[i - 1], slopes[i]
        return 0.0 if a * b <= 0 else 2 * a * b / (a + b)

    i = next(n for n in range(len(slopes)) if x <= keys[n + 1][0])
    (x0, y0), (x1, y1) = keys[i], keys[i + 1]
    h = x1 - x0
    t = (x - x0) / h
    return ((2 * t**3 - 3 * t**2 + 1) * y0 + (t**3 - 2 * t**2 + t) * h * tangent(i)
            + (-2 * t**3 + 3 * t**2) * y1 + (t**3 - t**2) * h * tangent(i + 1))


def spline(points: list[tuple[float, float, float]], s: float) -> Vector:
    keys = [i / (len(points) - 1) for i in range(len(points))]
    return Vector([curve([(k, p[axis]) for k, p in zip(keys, points, strict=True)], s) for axis in range(3)])


def lens(t: float) -> tuple[float, float]:
    """Cross-section: round on top and bottom, a crisp edge at each side."""
    return math.cos(t), math.sin(t) * abs(math.sin(t))**.35


def hull_point(y: float, t: float, scale: float = 1.0) -> Vector:
    x, z = lens(t)
    return Vector((curve(WIDTH, y) * x * scale, y, curve(RISE, y) + curve(HEIGHT, y) * z * scale))


def shell(name: str, front: float, back: float, point: float,
          plate: bpy.types.Material, trim: bpy.types.Material) -> None:
    """One hull scale. Its trailing edge sweeps to a point along the spine and keel."""
    angles = [math.tau * i / AROUND for i in range(AROUND)]

    def edge(y: float, t: float) -> float:
        # The nose tip itself stays closed; every other edge is swept.
        return y if y == WIDTH[-1][0] else y - point * abs(math.sin(t))**1.5

    rings = []
    for step in range(33):
        u = step / 32
        rings.append([hull_point(edge(front, t) * (1 - u) + edge(back, t) * u, t, 1 + .055 * u**2)
                      for t in angles])
    rings.append([hull_point(edge(back, t) + .01, t, .94) for t in angles])
    loft(name, rings, plate)
    tube(name + "_trim", [hull_point(edge(back, t), t, 1.05) for t in angles], .024, trim, closed=True)


def blade(name: str, points: list[tuple[float, float, float]], chord: Keys, thick: float,
          up: tuple[float, float, float], mats: dict[str, bpy.types.Material], mirror: bool = True) -> None:
    """A curved blade with a dark inlay down its face and gold along its leading edge."""
    def frame(s: float) -> tuple[Vector, Vector, Vector]:
        ahead = (spline(points, min(1, s + .01)) - spline(points, max(0, s - .01))).normalized()
        side = ahead.cross(Vector(up)).normalized()
        return spline(points, s), side, side.cross(ahead)

    def section(s: float, wide: float, tall: float) -> Ring:
        mid, side, high = frame(s)
        c = curve(chord, s)
        return [mid + side * c * wide * lens(t)[0] + high * thick * tall * (c + .04) * lens(t)[1]
                for t in (math.tau * i / 32 for i in range(32))]

    loft(name, [section(i / 64, 1, 1) for i in range(65)], mats["pearl"], mirror)
    loft(name + "_inlay", [section(.16 + .66 * i / 48, .62 * math.sin(math.pi * i / 48)**.5 + .002, 1.07)
                           for i in range(49)], mats["indigo"], mirror)
    for sign, label in ((1, "a"), (-1, "b")):
        path = []
        for i in range(61):
            s = .04 + .94 * i / 60
            mid, side, _ = frame(s)
            path.append(mid + side * sign * curve(chord, s))
        tube(f"{name}_edge_{label}", path, .024, mats["gold"], mirror=mirror)


def teardrop(name: str, at: tuple[float, float, float], length: float, radius: float,
             mat: bpy.types.Material, mirror: bool = False, flat: float = 1) -> None:
    """A round-nosed drop tapering aft."""
    rings = []
    for i in range(33):
        u = .001 + .998 * i / 32
        r = radius * 2.1 * math.sqrt(u) * (1 - u)**.9 * 1.15
        rings.append([Vector((at[0] + r * math.cos(a), at[1] - u * length, at[2] + flat * r * math.sin(a)))
                      for a in (math.tau * k / 32 for k in range(32))])
    loft(name, rings, mat, mirror)


def spine_plate(sign: int, mats: dict[str, bpy.types.Material]) -> None:
    """A raised dark spearhead along the spine (sign 1) or keel (sign -1)."""
    rings, left, right = [], [], []
    for i in range(61):
        u = i / 60
        y = 4.6 - 5.4 * u
        half = .012 + .62 * math.sin(math.pi * u**1.3)**.9
        across = [sign * (math.pi / 2 - half + 2 * half * k / 12) for k in range(13)]
        rings.append([hull_point(y, t, 1.075) for t in across] + [hull_point(y, t, .98) for t in reversed(across)])
        left.append(hull_point(y, across[0], 1.07))
        right.append(hull_point(y, across[-1], 1.07))
    loft("spine_plate", rings, mats["indigo"])
    for path in (left, right):
        tube("spine_trim", path, .020, mats["gold"])


def windows(rows: list[tuple[float, float, float, int]], mat: bpy.types.Material) -> None:
    verts: list[Vector] = []
    faces: list[tuple[int, ...]] = []
    where: Callable[[float, float], Vector] = lambda y, t: hull_point(y, t, 1.062)
    for start, end, angle, count in rows:
        for i in range(count):
            if i % 7 == 5:
                continue
            y = start + (end - start) * i / (count - 1)
            for t in (angle, math.pi - angle, -angle, math.pi + angle):
                base = len(verts)
                verts += [where(y - .022, t - .012), where(y + .022, t - .012),
                          where(y + .022, t + .012), where(y - .022, t + .012)]
                faces.append((base, base + 1, base + 2, base + 3))
    add_mesh("windows", verts, faces, mat)
    mat.use_backface_culling = False


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {
        "pearl": material("pearl", (.56, .57, .66), .35, .34, coat=.6),
        "indigo": material("indigo", (.030, .032, .11), .55, .32, coat=.5),
        "gold": material("gold", (.86, .58, .24), 1, .24),
        "drive": material("drive", (.22, .55, 1), 0, .4, glow=7),
        "light": material("light", (1, .80, .48), 0, .5, glow=3),
    }
    angles = [math.tau * i / AROUND for i in range(AROUND)]
    loft("core", [[hull_point(-5 + 11.6 * i / 80, t, .965) for t in angles] for i in range(81)], mats["indigo"])
    for i, (front, back, point) in enumerate(
            [(7.2, 3.75, .75), (3.66, 1.45, .70), (1.36, -.75, .62), (-.84, -2.65, .50), (-2.74, -4.15, .32)]):
        shell(f"scale_{i}", front, back, point, mats["pearl"], mats["gold"])
    windows([(3.2, 1.9, .30, 17), (.9, -.5, .24, 21), (.9, -.5, .40, 21), (-1.2, -2.4, .26, 18)], mats["light"])

    # Aft crescents: the main silhouette, curling around the drive.
    blade("crescent", [(.45, .9, .02), (1.55, .15, .06), (2.45, -1.7, .20), (2.55, -4.0, .30), (1.75, -6.5, .22)],
          [(0, .50), (.25, .46), (.55, .36), (.8, .20), (1, .012)], .24, (-.18, 0, 1), mats)
    # Forward prongs: the beam emitters.
    blade("prong", [(.75, -.5, -.06), (1.30, .7, -.14), (1.42, 2.4, -.18), (1.02, 4.3, -.16)],
          [(0, .24), (.4, .17), (.8, .085), (1, .012)], .34, (0, 0, 1), mats)
    # Dorsal and ventral fins lie in the ship's vertical plane.
    blade("dorsal", [(0, -.9, .50), (0, -2.3, 1.05), (0, -4.1, 1.38), (0, -6.0, 1.22)],
          [(0, .20), (.35, .27), (.7, .16), (1, .012)], .26, (1, 0, 0), mats, mirror=False)
    blade("ventral", [(0, -1.5, -.42), (0, -2.8, -.80), (0, -4.2, -.98), (0, -5.5, -.88)],
          [(0, .16), (.35, .20), (.7, .12), (1, .012)], .26, (1, 0, 0), mats, mirror=False)
    # Struts carry the side drives between hull and crescent.
    blade("strut", [(.55, -2.5, .10), (1.15, -2.75, .16), (1.8, -3.1, .22), (2.5, -3.7, .28)],
          [(0, .26), (.5, .17), (1, .10)], .26, (0, 0, 1), mats)

    for sign in (1, -1):
        spine_plate(sign, mats)
    teardrop("bridge", (0, .95, .50), 1.5, .15, mats["pearl"], flat=.9)
    teardrop("bridge_glass", (0, 1.0, .53), .55, .10, mats["light"], flat=.9)
    teardrop("pod", (1.45, -2.2, .19), 2.1, .20, mats["pearl"], mirror=True)
    teardrop("pod_glow", (1.45, -3.35, .19), 1.7, .115, mats["drive"], mirror=True)
    teardrop("drive", (0, -4.75, .10), 2.1, .27, mats["drive"])
    for y, scale in ((-4.50, .98), (-4.72, .98), (-4.94, .99)):
        tube("drive_ring", [hull_point(y, t, scale) for t in angles], .028, mats["gold"], closed=True)
    teardrop("emitter", (1.02, 4.46, -.16), .5, .035, mats["drive"], mirror=True)
    finish("ship_a", mats)
    make_wreck("ship_a", [((.86, 0, 0), (1, .075, .12)), ((-.87, 0, 0), (-1, .04, -.09))])


build()
