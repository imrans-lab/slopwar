"""Builds the missile, styled on an AIM-9L. tools/build.py runs this in Blender and gets missile.glb.

Real proportions at 4 units per metre: 3.02 m long, 127 mm across, 630 mm fin span.
The nose points along Blender +Y, which is Godot's forward (-Z) after export.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import add_mesh, finish, loft, material

M = 4.0  # Units per metre.
R = .0635 * M
NOSE = 1.51 * M
Mat = bpy.types.Material


def turned(name: str, stops: list[tuple[float, float]], mat: Mat) -> None:
    """A round part. Stops are (metres behind the nose, radius as a fraction of the body's)."""
    loft(name, [[Vector((R * r * math.cos(a), NOSE - back * M, R * r * math.sin(a)))
                 for a in (math.tau * k / 40 for k in range(40))] for back, r in stops], mat)


def fins(name: str, outline: list[tuple[float, float]], thick: float, mat: Mat, inset: float = .86) -> None:
    """Four fins in an X. Outline points are (metres behind the nose, metres out from the axis)."""
    n = len(outline)
    mid = (sum(p[0] for p in outline) / n, sum(p[1] for p in outline) / n)
    verts: list[Vector] = []
    for side in (-1, 1):  # Sharp rim, thicker middle: a flat diamond section.
        for shrink, half in ((1.0, .0012), (inset, thick / 2)):
            verts += [Vector(((mid[1] + (out - mid[1]) * shrink) * M, NOSE - (mid[0] + (back - mid[0]) * shrink) * M,
                              side * half * M)) for back, out in outline]
    faces: list[tuple[int, ...]] = [tuple(range(n, 2 * n)), tuple(range(3 * n, 4 * n))]
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, n + j, n + i), (2 * n + i, 2 * n + j, 3 * n + j, 3 * n + i), (i, j, 2 * n + j, 2 * n + i)]
    for k in range(4):
        spin = Matrix.Rotation(math.radians(45 + 90 * k), 4, "Y")
        add_mesh(name, [spin @ v for v in verts], faces, mat)


def slab(name: str, back: float, length: float, wide: float, low: float, high: float, mat: Mat) -> None:
    """A small block standing on top of the body. All sizes in metres."""
    corners = [(x * wide / 2, y, z) for y in (back, back + length) for x, z in ((-1, low), (1, low), (1, high), (-1, high))]
    add_mesh(name, [Vector((x * M, NOSE - y * M, z * M)) for x, y, z in corners],
             [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat)


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {
        "body": material("body", (.50, .53, .55), .1, .42),
        "metal": material("metal", (.17, .18, .19), .85, .38),
        "glass": material("glass", (.015, .012, .02), .2, .05, coat=1),
        "yellow": material("yellow", (.80, .52, .02), 0, .5),
        "brown": material("brown", (.20, .09, .035), 0, .5),
        "drive": material("drive", (1, .52, .18), 0, .4, glow=8),
    }
    # Seeker dome, then the tapering guidance section.
    turned("dome", [(.048 * (1 - math.cos(a)), .56 * math.sin(a) + .002) for a in (math.pi / 2 * i / 14 for i in range(15))],
           mats["glass"])
    turned("dome_ring", [(.046, .58), (.050, .61), (.062, .64), (.066, .63)], mats["metal"])
    turned("seeker", [(.064, .63), (.12, .74), (.18, .84), (.25, .93), (.32, .985), (.38, 1), (.60, 1)], mats["metal"])
    turned("fuze", [(.60, .99), (.605, 1), (.76, 1), (.765, .99)], mats["body"])
    for k in range(8):  # Dark windows of the optical fuze.
        a = math.tau * k / 8
        spin = Matrix.Rotation(a, 4, "Y")
        w, r = .011 * M, R * 1.012
        add_mesh("fuze_window", [spin @ Vector((x, NOSE - y * M, r)) for x, y in
                                 ((-w, .665), (w, .665), (w, .715), (-w, .715))], [(0, 1, 2, 3)], mats["glass"])
    turned("warhead", [(.765, .985), (.77, 1), (1.05, 1), (1.055, .985)], mats["body"])
    turned("warhead_band", [(.80, 1.0), (.801, 1.012), (.835, 1.012), (.836, 1.0)], mats["yellow"])
    turned("motor", [(1.055, .985), (1.06, 1), (2.99, 1), (3.0, .97)], mats["body"])
    turned("motor_band", [(1.12, 1.0), (1.121, 1.012), (1.17, 1.012), (1.171, 1.0)], mats["brown"])
    for joint in (.60, .767, 1.057, 2.42):
        turned("joint", [(joint - .005, 1.0), (joint - .004, 1.02), (joint + .004, 1.02), (joint + .005, 1.0)], mats["metal"])
    turned("nozzle", [(2.995, .97), (3.02, .90), (3.02, .72), (2.96, .45)], mats["metal"])
    turned("flame", [(2.98, .45), (3.03, .66), (3.14, .74), (3.34, .52), (3.62, .22), (3.90, .01)], mats["drive"])

    # Pointed double-delta steering fins, on hubs.
    fins("canard", [(.37, .062), (.445, .135), (.535, .28), (.56, .28), (.545, .062)], .012, mats["metal"])
    # Clipped tail fins with a rolleron, the air-spun stabilising wheel, in each outer corner.
    fins("tail", [(2.44, .060), (2.72, .315), (2.985, .315), (2.985, .060)], .012, mats["body"], .93)
    for k in range(4):
        spin = Matrix.Rotation(math.radians(45 + 90 * k), 4, "Y")
        for radius, half, mat in ((.034, .010, mats["metal"]), (.014, .013, mats["yellow"])):
            rings = [[spin @ Vector(((.270 + radius * math.cos(a)) * M, NOSE - (2.95 + radius * math.sin(a)) * M, z * M))
                      for a in (math.tau * i / 20 for i in range(20))] for z in (-half, half)]
            loft("rolleron", rings, mat)
    # Hangers that hold it on the launch rail, and the cable cover along the motor.
    for back, length in ((.90, .05), (1.40, .07), (2.28, .05)):
        slab("hanger", back, length, .030, .060, .077, mats["metal"])
        slab("hanger_top", back, length, .046, .077, .083, mats["metal"])
    slab("cable_cover", 1.62, .52, .016, .060, .069, mats["body"])
    finish("missile", mats)


build()
