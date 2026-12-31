"""Builds ship B. tools/build.py runs this in Blender and gets ship_b.glb.

The nose points along Blender +Y, which is Godot's forward (-Z) after export.
"""
import itertools
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import Ring, add_mesh, finish, loft, material, tube
from ship_wreck import make_wreck

Section = tuple[float, float, float, float, float]  # y, centre x, centre z, half width, half height
Mat = bpy.types.Material
RNG = random.Random(7)  # Fixed seed: every build gives the same surface detail.
DECK = .66  # Height of the main hull's flat top.


def block(name: str, sections: list[Section], mat: Mat, chamfer: float = .12, mirror: bool = False,
          bevel: float = .018) -> None:
    """A slab-sided solid through chamfered rectangles, with thin bevels to catch the light."""
    mesh = bmesh.new()
    rings = []
    for y, cx, cz, w, h in sections:
        c = min(chamfer, w * .8, h * .8)
        corners = [(w, h - c), (w - c, h), (c - w, h), (-w, h - c), (-w, c - h), (c - w, -h), (w - c, -h), (w, c - h)]
        rings.append([mesh.verts.new((cx + x, y, cz + z)) for x, z in corners])
    for a, b in itertools.pairwise(rings):
        for i in range(8):
            mesh.faces.new((a[i], a[(i + 1) % 8], b[(i + 1) % 8], b[i]))
    mesh.faces.new(rings[0])
    mesh.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(mesh, faces=mesh.faces)
    if bevel:
        bmesh.ops.bevel(mesh, geom=[e for e in mesh.edges if e.calc_face_angle(0) > .5], offset=bevel,
                        segments=1, affect="EDGES", clamp_overlap=True)
    mesh.verts.index_update()
    verts = [v.co.copy() for v in mesh.verts]
    faces = [tuple(v.index for v in f.verts) for f in mesh.faces]
    mesh.free()
    add_mesh(name, verts, faces, mat)
    if mirror:
        add_mesh(name, [Vector((-v.x, v.y, v.z)) for v in verts], faces, mat)


def box(name: str, at: tuple[float, float, float], size: tuple[float, float, float], mat: Mat,
        mirror: bool = False, chamfer: float = .02, bevel: float = 0) -> None:
    x, y, z = at
    w, d, h = (s / 2 for s in size)
    block(name, [(y - d, x, z, w, h), (y + d, x, z, w, h)], mat, chamfer, mirror, bevel)


def cylinder(name: str, at: tuple[float, float, float], stops: list[tuple[float, float]], mat: Mat,
             mirror: bool = False, sides: int = 20) -> None:
    """A turned part along the ship's axis. Stops are (distance forward of at, radius)."""
    rings: list[Ring] = [[Vector((at[0] + r * math.cos(a), at[1] + y, at[2] + r * math.sin(a)))
                          for a in (math.tau * k / sides for k in range(sides))] for y, r in stops]
    loft(name, rings, mat, mirror)


def plating(x: tuple[float, float], y: tuple[float, float], z: float, rows: int, cols: int,
            mats: dict[str, Mat]) -> None:
    """Uneven armour tiles on a flat face, mirrored to the other side of the ship and facing up or down."""
    cuts = sorted([y[0], y[1], *(y[0] + (y[1] - y[0]) * (i + RNG.uniform(-.25, .25)) / rows for i in range(1, rows))])
    wide = (x[1] - x[0]) / cols
    for near, far in itertools.pairwise(cuts):
        for c in range(cols):
            mat = mats["plate"] if RNG.random() < .78 else mats["hull"]
            box("tile", (x[0] + wide * (c + .5), (near + far) / 2, z), (wide - .035, far - near - .035,
                RNG.uniform(.05, .10)), mat, mirror=True, bevel=.012)


def clutter(x: tuple[float, float], y: tuple[float, float], z: float, count: int, mats: dict[str, Mat],
            mirror: bool = False) -> None:
    """Pipes, boxes and vents packed into a strip."""
    for _ in range(count):
        size = (RNG.uniform(.05, .16), RNG.uniform(.08, .42), RNG.uniform(.06, .17))
        at = (RNG.uniform(*x), RNG.uniform(*y), z)
        box("clutter", at, size, mats[RNG.choice(["hull", "hull", "dark", "plate"])], mirror)


def turret(at: tuple[float, float, float], size: float, mats: dict[str, Mat], mirror: bool = False) -> None:
    x, y, z = at
    s = size * (1 if z > 0 else -1)
    box("turret_base", (x, y, z), (size * 1.25, size * 1.25, size * .35), mats["dark"], mirror, chamfer=.05)
    block("turret", [(y - size * .7, x, z + s * .33, size * .42, size * .2),
                     (y + size * .15, x, z + s * .33, size * .5, size * .24),
                     (y + size * .75, x, z + s * .25, size * .3, size * .1)], mats["plate"], .05, mirror, .012)
    for side in (-1, 1):
        cylinder("barrel", (x + side * size * .2, y + size * .5, z + s * .3),
                 [(0, size * .085), (size * 1.35, size * .065), (size * 1.36, size * .1), (size * 1.6, size * .1)],
                 mats["hull"], mirror, 10)


def build_hull(mats: dict[str, Mat]) -> None:
    hull, plate, dark = mats["hull"], mats["plate"], mats["dark"]
    block("keel", [(-4.7, 0, 0, 1.0, .60), (-4.2, 0, 0, 1.12, DECK), (1.6, 0, 0, 1.12, DECK),
                   (3.2, 0, 0, .95, .50)], hull, .28)
    # The bow is a two-pronged armoured ram with the main gun slung between the prongs.
    block("bow", [(2.4, .98, 0, .48, .60), (3.3, 1.02, 0, .52, .62), (4.9, .92, 0, .42, .46),
                  (6.3, .74, 0, .20, .20)], plate, .16, mirror=True, bevel=.03)
    block("bow_cheek", [(2.7, 1.52, 0, .10, .34), (3.4, 1.58, 0, .10, .36), (4.7, 1.38, 0, .07, .24)], hull, .05, True)
    block("bow_stripe", [(3.62, 1.01, 0, .53, .605), (3.92, .99, 0, .51, .572)], mats["paint"], .15, True, 0)
    box("bow_bridge", (0, 3.0, 0), (1.3, .9, .72), dark)
    for y in (3.7, 4.35):
        box("gun_clamp", (0, y, 0), (1.2, .16, .34), hull, chamfer=.05, bevel=.012)
    cylinder("gun", (0, 2.8, 0), [(0, .22), (1.2, .22), (1.25, .15), (2.6, .13), (2.62, .19), (3.0, .19)], hull)
    cylinder("gun_core", (0, 5.72, 0), [(0, .11), (.12, .11), (.20, .05)], mats["emitter"])
    for i in range(5):
        cylinder("gun_coil", (0, 4.15 + i * .22, 0), [(0, .18), (.08, .18)], mats["paint" if i == 4 else "dark"])

    # Armour deck above and below, split by a spine trench full of machinery.
    for z in (DECK + .02, -DECK - .02):
        plating((.24, .86), (-4.1, 1.55), z, 8, 2, mats)
        box("trench", (0, -1.2, z), (.42, 5.4, .03), dark)
        clutter((-.13, .13), (-3.9, 1.3), z, 46, mats)
    for z in (.22, -.22):
        for y in range(9):
            box("rib", (1.13, -3.9 + y * .62, z), (.07, .42, .28), plate, mirror=True, bevel=.012)


def build_sponsons(mats: dict[str, Mat]) -> None:
    hull, plate, dark = mats["hull"], mats["plate"], mats["dark"]
    for y in (-2.9, -1.4, .1, 1.0):
        box("pylon", (1.45, y, 0), (.8, .34, .42), hull, True, .08, .015)
        box("pylon_cap", (1.36, y, .23), (.34, .22, .08), mats["paint"], True)
    clutter((1.22, 1.50), (-3.3, 1.2), 0, 34, mats, mirror=True)
    for z in (.16, -.16):
        tube("pipe", [Vector((1.33, -3.4 + i * .5, z)) for i in range(10)], .045, dark, mirror=True)

    block("sponson", [(-4.0, 2.12, 0, .40, .32), (-3.5, 2.16, 0, .56, .50), (.9, 2.16, 0, .56, .50),
                      (2.0, 1.98, -.04, .34, .28)], hull, .16, True)
    for z in (.51, -.51):
        plating((1.76, 2.56), (-3.4, -1.75), z, 3, 2, mats)
    # Torpedo cells: two rows of hatches on each sponson.
    box("cell_deck", (2.16, -.45, .50), (.86, 2.35, .07), dark, True)
    for row in range(6):
        for col in (-.2, .2):
            box("hatch", (2.16 + col, -1.4 + row * .38, .54), (.31, .30, .07), plate, True, .03, .012)
            box("hatch_mark", (2.16 + col, -1.4 + row * .38, .578), (.16, .05, .012), mats["paint"], True, .002)
    block("sponson_armour", [(-3.2, 2.76, 0, .06, .30), (.7, 2.76, 0, .06, .30), (1.5, 2.56, 0, .04, .18)],
          plate, .04, True)
    box("sponson_stripe", (2.79, -.2, 0), (.09, .36, .56), mats["paint"], True)
    turret((2.16, -2.55, .62), .30, mats, mirror=True)
    turret((2.16, -1.0, -.60), .30, mats, mirror=True)


def build_aft(mats: dict[str, Mat]) -> None:
    hull, plate, dark = mats["hull"], mats["plate"], mats["dark"]
    block("engine_block", [(-5.5, 0, 0, 1.62, .62), (-5.2, 0, 0, 1.78, .78), (-4.3, 0, 0, 1.78, .78),
                           (-3.9, 0, 0, 1.30, .66)], hull, .24, bevel=.03)
    for z in (.79, -.79):
        plating((.06, 1.50), (-5.15, -4.35), z, 1, 3, mats)
    box("engine_stripe", (0, -4.25, 0), (3.60, .10, 1.10), mats["paint"], chamfer=.2)
    for x in (.46, 1.24):
        for z in (.31, -.31):
            cylinder("bell", (x, -5.4, z), [(-.95, .29), (-.90, .33), (-.35, .24), (0, .27)], dark, True, 24)
            cylinder("bell_ring", (x, -5.4, z), [(-.72, .325), (-.64, .315)], plate, True, 24)
            cylinder("flame", (x, -6.33, z), [(-1.15, .015), (-.55, .13), (-.1, .22), (0, .235)], mats["drive"], True)

    # Radiators: canted panels that glow with waste heat and widen the stern.
    for sign in (1, -1):
        def panel(name: str, inner: float, outer: float, inset: float, thick: float, mat: Mat,
                  sign: int = sign) -> None:
            def aft(x: float) -> float:
                return -5.2 - .13 * (x - 1.65) + inset

            def fore(x: float) -> float:
                return -3.75 - .45 * (x - 1.65) - inset

            verts = []
            for lift in (-thick, thick):
                for x, y in ((inner, aft(inner)), (outer, aft(outer)), (outer, fore(outer)), (inner, fore(inner))):
                    verts.append(Vector((x, y, sign * (.28 + (x - 1.7) * .42) + lift)))
            faces = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
            add_mesh(name, verts, faces, mat)
            add_mesh(name, [Vector((-v.x, v.y, v.z)) for v in verts], faces, mat)

        panel("radiator", 1.65, 3.55, 0, .035, hull)
        panel("radiator_edge", 3.50, 3.64, -.12, .06, plate)
        for i in range(5):
            panel("radiator_line", 1.95 + i * .30, 2.02 + i * .30, .12, .045, mats["heat"])

    # Command tower.
    block("tower_base", [(-3.5, 0, .88, .52, .24), (-1.7, 0, .84, .50, .20), (-1.1, 0, .74, .34, .08)], hull, .1)
    block("tower", [(-3.2, 0, 1.24, .34, .20), (-2.15, 0, 1.24, .38, .20), (-1.85, 0, 1.16, .30, .10)], plate, .08)
    box("tower_wing", (0, -2.7, 1.34), (1.5, .30, .13), hull, chamfer=.04, bevel=.012)
    box("tower_windows", (0, -2.2, 1.29), (.785, .30, .055), mats["light"])
    for x, high in ((.62, .75), (.30, 1.05)):
        tube("mast", [Vector((x, -2.8 - .05 * i, 1.35 + high * i / 6)) for i in range(7)], .018, hull, mirror=x > .5)
    box("dish", (0, -3.05, 1.52), (.46, .07, .24), plate, chamfer=.06)

    turret((0, .75, DECK + .12), .52, mats)
    turret((0, -.35, -DECK - .12), .52, mats)
    for y in range(26):
        if y % 6 != 4:
            for z in (.03, -.03):
                box("window", (1.135, -3.8 + y * .2, z), (.03, .06, .022), mats["light"], True, .004)


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {
        "hull": material("hull", (.135, .15, .155), .55, .50),
        "plate": material("plate", (.27, .29, .275), .45, .46),
        "dark": material("dark", (.022, .024, .028), .6, .55),
        "paint": material("paint", (.72, .17, .025), .1, .5),
        "drive": material("drive", (1, .34, .07), 0, .4, glow=7),
        "heat": material("heat", (1, .20, .03), 0, .5, glow=1.3),
        "emitter": material("emitter", (1, .42, .12), 0, .4, glow=6),
        "light": material("light", (1, .86, .62), 0, .5, glow=2.5),
    }
    build_hull(mats)
    build_sponsons(mats)
    build_aft(mats)
    finish("ship_b", mats)
    make_wreck("ship_b", [((0, -3.81, 0), (.04, -1, .18)), ((1.39, 0, 0), (1, -.07, -.10)), ((-1.40, 0, 0), (-1, -.06, .11))])


build()
