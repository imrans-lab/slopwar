"""Build the living manta. Blender +Y is forward and +Z faces the player."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import Ring, finish, loft, material, tube
from ship_wreck import make_wreck

SPAN = 6.78  # Centre to wingtip.


def leading(x: float) -> float:
    # Round the bow across the centreline while keeping the same tip and wingspan.
    u = (math.hypot(x, .32) - .32) / (math.hypot(SPAN, .32) - .32)
    return 7 - 3.15 * (1 - math.exp(-10 * u)) - 1.4 * u - 4.4 * u**2.55


def trailing(x: float) -> float:
    u = abs(x) / SPAN
    return -1.06 - .17 * u - .62 * math.exp(-((u - .34) / .115)**2) - .79 * u**8


def surface(x: float, y: float, side: int = 1) -> Vector:
    """Elliptical sections along the chord. Ribs use the same surface as the membrane."""
    u = abs(x) / SPAN
    t = (leading(x) - y) / (leading(x) - trailing(x))
    arch = .18 * math.sin(math.pi * u)**2 - .29 * u**3 - .28 * (1 - u) * (1 - t)**4
    depth = .37 * (1 - u**2)**.7 + .41 * math.exp(-(x / 1.22)**2) + .012
    return Vector((x, y, arch + side * depth * math.sqrt(max(0, 4 * t * (1 - t)))))


def membrane(mat: bpy.types.Material) -> None:
    rings: list[Ring] = []
    for i in range(-56, 57):
        # Concentrate sections around the narrow nose.
        x = SPAN * (i / 56) * (.3 + .7 * abs(i / 56))
        ring = []
        for j in range(56):
            t = .5 - .5 * math.cos(math.tau * j / 56)
            y = (1 - t) * leading(x) + t * trailing(x)
            ring.append(surface(x, y, 1 if j < 28 else -1))
        rings.append(ring)
    loft("skin", rings, mat)


def rim(mat: bpy.types.Material) -> None:
    """A lighter fold just inside the leading edge, tapered at both ends."""
    rings: list[Ring] = []
    for i in range(45):
        x = .38 + 6.25 * i / 44
        taper = math.sin(math.pi * i / 44)
        width = .04 * (.05 + taper)
        relief = .014 + .075 * taper
        ring = []
        for j in range(12):
            angle = math.tau * j / 12
            t = .055 + width * math.cos(angle)
            p = surface(x, (1 - t) * leading(x) + t * trailing(x))
            p.z += relief * (.24 + math.sin(angle))
            ring.append(p)
        rings.append(ring)
    loft("rim", rings, mat, mirror=True)


def seed(mat: bpy.types.Material) -> None:
    rings: list[Ring] = []
    for i in range(33):
        angle = (i / 32 - .5) * (math.pi - .04)
        y = 1.78 + 2.05 * math.sin(angle)
        radius = math.cos(angle)**1.35
        rings.append([Vector((.92 * radius * math.cos(a), y, .47 + .85 * radius * math.sin(a)))
                      for a in (math.tau * j / 32 for j in range(32))])
    loft("core", rings, mat)


def rib(length: float, start: float, end: float, mat: bpy.types.Material) -> None:
    """A curved vein broad enough to read at game size."""
    points = []
    for i in range(31):
        t = i / 30
        x = .72 + length * t
        y = start + (end - start) * (.36 * t + .64 * t**2)
        points.append(surface(x, y))
    tube("rib", points, .084, mat, mirror=True)


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {
        "skin": material("skin", (.014, .115, .055), 0, .62, glow=.14, coat=.07),
        "rim": material("rim", (.07, .27, .12), 0, .52, glow=.24),
        "rib": material("rib", (.105, .37, .14), 0, .49, glow=.21, coat=.14),
        "core": material("core", (.034, .118, .001), 0, .56, glow=8.3),
        "drive": material("drive", (.132, .44, .065), 0, .63, glow=1.3),
    }
    membrane(mats["skin"])
    rim(mats["rim"])
    seed(mats["core"])
    rib(5.5, 2.85, -1.29, mats["rib"])
    rib(3.92, 2.10, -1.01, mats["rib"])
    rib(1.56, 1.25, -1.59, mats["rib"])
    edge = [surface(x, trailing(x)) for x in (.06 + .14 * i for i in range(45))]
    tube("drive", edge, .058, mats["drive"], mirror=True)
    finish("ship_c", mats)
    make_wreck("ship_c", [((1.13, 0, 0), (1, -.11, .24)), ((-1.18, 0, 0), (-1, -.11, -.21))])


build()
