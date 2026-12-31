"""Build the 28-unit Slow Harvest. Blender +Y points forward, +Z is up."""
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import Ring, add_mesh, finish, loft, material, tube

Mat = bpy.types.Material
Profile = list[tuple[float, float]]
BASKETS = (1.95, -2.90, -7.75)
CAB = [(4.05, .30), (4.55, .58), (5.4, 1.13), (6.4, 1.59), (7.5, 1.84), (8.4, 1.88),
       (9.35, 1.75), (10.2, 1.47), (11, 1.05), (11.7, .58), (12.05, .12)]
BELL = [(-13.52, 2.48), (-13.25, 2.44), (-12.45, 2.08), (-11.8, 1.73),
        (-11.12, 1.17), (-10.6, .56), (-10.35, .30)]


def radial(y: float, r: float, a: float) -> Vector:
    return Vector((r * math.cos(a), y, r * math.sin(a)))


def turned(mat: Mat, profile: Profile, sides: int = 24, z: float = 0) -> None:
    rings = [[radial(y, r, math.tau * i / sides) + Vector((0, 0, z)) for i in range(sides)]
             for y, r in profile]
    loft(mat.name, rings, mat)


def plate(mat: Mat, profile: Profile, angle: float, half_width: float, depth: float,
          tapered: bool = False) -> None:
    """Raised curved panels follow the hull profile."""
    rings: list[Ring] = []
    for i, (y, r) in enumerate(profile):
        w = half_width
        if tapered:
            w *= .08 + .92 * math.sin(math.pi * i / (len(profile) - 1))**.55
        arc = [angle + w * (j / 2 - 1) for j in range(5)]
        rings.append([radial(y, r + depth, a) for a in arc] + [radial(y, r - .04, a) for a in reversed(arc)])
    loft(mat.name, rings, mat)


def pivot_parts(mat: Mat, centre: Vector) -> None:
    """Keep world positions while giving each joined part a useful local origin."""
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH" and obj.data.materials[0] == mat:
            obj.data.transform(Matrix.Translation(-centre))
            obj.location = centre


def auger(mat: Mat, z: float, hand: int) -> None:
    turned(mat, [(11.65, .52), (11.86, .53), (11.92, .4), (13.88, .075), (14, .01)], 20, z)
    rings: list[Ring] = []
    for i in range(97):
        t = i / 96
        angle = hand * 4.4 * math.tau * t
        y = 11.98 + 1.86 * t
        r = .39 - .31 * t
        h = .19 - .15 * t
        rings.append([radial(y + h * dy, r + h * dr, angle) + Vector((0, 0, z))
                      for dy, dr in [(-.66, -.4), (-.13, 1), (.06, 1), (.46, -.4)]])
    loft("Flight", rings, mat)
    pivot_parts(mat, Vector((0, 11.65, z)))


def ore(mat: Mat, y: float, seed: int) -> None:
    """Pack three reusable, irregular icosahedra around a solid rocky core."""
    rng = random.Random(seed)
    shapes = []
    for _ in range(3):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1)
        obj = bpy.context.object
        shapes.append(([v.co * rng.uniform(.78, 1.19) for v in obj.data.vertices],
                       [tuple(p.vertices) for p in obj.data.polygons]))
        bpy.data.objects.remove(obj, do_unlink=True)

    verts: list[Vector] = []
    faces: list[tuple[int, ...]] = []
    for i in range(45):
        # Spiral the outer layer around the axis at roughly equal distances.
        u = 1 - 2 * (i + .5) / 44 if i < 44 else 0
        p = radial(u, math.sqrt(1 - u * u), i * 2.4)
        size = rng.uniform(.47, .65) if i < 44 else 1.7
        centre = Vector((0, y, 0)) + p * (1.4 if i < 44 else 0)
        rotation = Matrix.Rotation(rng.random() * math.tau, 3, p)
        points, triangles = shapes[i % len(shapes)]
        start = len(verts)
        faces.extend(tuple(start + j for j in face) for face in triangles)
        verts.extend(centre + rotation @ v * size for v in points)
    add_mesh("Rocks", verts, faces, mat)
    mesh = bpy.context.object.data
    mesh.shade_flat()
    colours = mesh.color_attributes.new(name="Ore", type="BYTE_COLOR", domain="POINT")
    for i in range(45):
        tint = rng.choice([(.11, .026, .012, 1), (.39, .095, .026, 1), (.25, .056, .022, 1), (.16, .044, .023, 1)])
        for j in range(12):
            colours.data[12 * i + j].color = tint
    mesh.color_attributes.active_color = colours
    colour = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "Ore"
    shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    mat.node_tree.links.new(colour.outputs["Color"], shader.inputs["Base Color"])
    pivot_parts(mat, Vector((0, y, 0)))


def basket(y: float, mats: dict[str, Mat]) -> None:
    for i in range(8):
        a = i * math.tau / 8
        rings: list[Ring] = []
        for j in range(17):
            t = math.pi * (.035 + .93 * j / 16)
            centre = radial(y + 2.10 * math.cos(t), 2.10 * math.sin(t), a)
            tangent = radial(0, 1, a + math.pi / 2)
            normal = radial(math.cos(t), math.sin(t), a)
            rings.append([centre + tangent * x + normal * z for x, z in
                          [(-.15, -.08), (.15, -.08), (.15, .04), (.11, .08), (-.11, .08), (-.15, .04)]])
        loft("Rib", rings, mats["pearl"])
    hoop = [(-.18, 2), (-.18, 2.16), (-.13, 2.22), (.13, 2.22), (.18, 2.16), (.18, 2)]
    loft("Hoop", [[radial(y + dy, r, math.tau * i / 32) for dy, r in hoop] for i in range(33)], mats["pearl"])
    for i in range(4):
        a = i * math.pi / 2
        plate(mats["amber"], [(y - .16, 2.22), (y + .16, 2.22)], a, .185, .15)
    for end in (-2.2, 2.2):
        turned(mats["alloy"], [(y + end - .10, .38), (y + end + .10, .38)], 12)


def rail(a: float, mat: Mat) -> None:
    path = [radial(y, r, a) for y, r in [(12.1, 1.36), (11.5, 1.43), (10.4, 1.65), (9.4, 1.92),
                                        (8.35, 2.04), (7.5, 2.02), (6.5, 1.82), (5.4, 1.49)]]
    for i in range(49):
        t = i / 16
        path.append(radial(BASKETS[0] + 4.85 * (.5 - t), 1.30 + .99 * math.sin(math.pi * t)**2, a))
    path.extend(radial(y, r, a) for y, r in [(-10.8, 1.42), (-11.6, 1.75), (-12.4, 2.05)])
    tube("Rail", path, .073, mat)


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {
        "pearl": material("pearl", (.72, .675, .61), .22, .41),
        "alloy": material("alloy", (.25, .25, .29), .52, .39),
        "iron": material("iron", (.085, .076, .084), .53, .44),
        "amber": material("amber", (.94, .37, .035), .24, .48),
        "indigo": material("indigo", (.017, .018, .115), .38, .23, glow=.36),
        "drive_glow": material("drive_glow", (.20, .49, 1), 0, .38, glow=4),
    }
    pearl, alloy, iron, amber = (mats[key] for key in ("pearl", "alloy", "iron", "amber"))
    turned(iron, [(-10.9, .25), (4.9, .25)], 12)
    for i, y in enumerate(BASKETS):
        basket(y, mats)
        name = f"ore_{i + 1}"
        mats[name] = material(name, (1, 1, 1), .32, .61)
        ore(mats[name], y, 34 + i)

    turned(pearl, CAB, 32)
    turned(pearl, BELL, 32)
    # Hull seams, replacement panels and the drive lip.
    for y, r, slope in [(5.4, 1.13, .54), (8.4, 1.88, 0), (10.2, 1.47, -.42), (-12.45, 2.08, -.5)]:
        turned(alloy, [(y - .024, r + .012 - .024 * slope), (y + .024, r + .012 + .024 * slope)], 32)
    turned(alloy, [(-13.56, 2.49), (-13.44, 2.50)], 32)
    for y in (4.29, -10.44):
        turned(iron, [(y - .1, .34), (y + .1, .34)], 16)
    for i in range(8):
        a = i * math.pi / 4
        plate(alloy, [(10.2, 1.47), (11, 1.05), (11.7, .58)], a, .021, .023)
        plate(pearl, [(-13.75, 1.68), (-13.55, 2.13), (-13.32, 2.38)], a, .12, .05)
        plate(iron, [(-13.9, 1.67), (-13.6, 1.84)], a, .066, .065)
        plate(amber, [(5.46, 1.16), (5.70, 1.28)], a + .12, .055, .04)
        plate(alloy, [(6.58, 1.64), (6.91, 1.71)], a + .15, .053, .035)
    # The two lower maintenance lockers flank the keel.
    for side in (-1, 1):
        a = -math.pi / 2 + .48 * side
        plate(iron, CAB[3:6], a, .19, .19)
        plate(alloy, [(6.72, 1.70), (7.5, 1.84), (8.23, 1.88)], a, .15, .24)
        plate(amber, [(7.91, 1.88), (8.23, 1.88)], a, .16, .26)
    turned(amber, [(7.07, 1.80), (7.50, 1.87)], 32)
    turned(amber, [(-12.0, 1.88), (-11.73, 1.72)], 32)
    for i in range(4):
        a = i * math.pi / 2
        rail(a, pearl)
        plate(alloy, CAB[2:4], a + .36, .22, .045)
        plate(alloy, BELL[1:4], a - .29, .12, .055)
        plate(pearl, BELL, a, .125, .08)
    # Two roof windows and one on either side.
    for window in (.32, math.pi / 2 - .32, math.pi / 2 + .32, math.pi - .32):
        plate(iron, CAB[5:-1], window, .143, .04, tapered=True)
        plate(mats["indigo"], CAB[5:-1], window, .113, .061, tapered=True)
        for y, r, slope in [(9.35, 1.75, -.17), (10.2, 1.47, -.42)]:
            plate(alloy, [(y - .018, r - slope * .018), (y + .018, r + slope * .018)], window, .12, .076)
    # Long scrapes through the ceramic near the drills and across the bell.
    rng = random.Random(159)
    for profile in (CAB[4:6], CAB[6:8], BELL[1:3], CAB[2:4]):
        (start, r1), (end, r2) = profile
        for _ in range(14):
            a = rng.uniform(0, math.tau)
            t = rng.uniform(.06, .47)
            length = rng.uniform(.12, .46)
            plate(alloy, [(start + k * (end - start), r1 + k * (r2 - r1))
                          for k in (t, t + .26 * length, t + length)], a, rng.uniform(.009, .021), .015, tapered=True)

    for name, hand in (("auger_upper", 1), ("auger_lower", -1)):
        z = .71 * hand
        turned(iron, [(10.45, .59), (11.6, .59), (11.72, .5)], 20, z)
        for y in (10.96, 11.58):
            turned(alloy, [(y, .625), (y + .075, .625)], 20, z)
        turned(amber, [(11.3, .60), (11.49, .60)], 20, z)
        mats[name] = material(name, (.165, .138, .124), .68, .32)
        auger(mats[name], z, hand)

    turned(iron, [(-13.95, 1.64), (-13.32, 1.89)])
    turned(alloy, [(-13.84, 1.76), (-13.59, 1.86)])
    turned(mats["drive_glow"], [(-14, 1.32), (-13.92, 1.44)])
    finish("slow_harvest", mats)


build()
