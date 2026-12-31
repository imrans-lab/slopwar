"""The prize garden. Blender +Z faces the camera, the fountain has movable beads."""
import math
import random
import sys
from collections import defaultdict
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import material


def polar(radius: float, angle: float, height: float = 0) -> Vector:
    return Vector((radius * math.cos(angle), radius * math.sin(angle), height))


def surface(p: Vector) -> Vector:
    rise = 3.5 - .046 * (p.x**2 + p.y**2) + .28 * math.sin(.53 * p.x) * math.sin(.67 * p.y)
    return Vector((p.x, p.y, p.z + rise))


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = random.Random(613)
    palette = {
        "stone": (.068, .084, .121), "shade": (.037, .046, .067), "edge": (.116, .146, .19),
        "bed": (.035, .088, .052), "root": (.24, .13, .045), "inside": (.005, .003, .005),
        "cut": (.62, .227, .048), "fresh": (.93, .48, .136),
        "leaf": (.028, .20, .082), "crown": (.13, .48, .087), "tips": (.64, .86, .13),
        "water": (.004, .265, .94), "foam": (.12, .9, 1), "shallows": (.006, .23, .55),
    }
    palette.update(undrilled=palette["stone"], widened_bottom=palette["inside"], widened_edge=palette["cut"])
    meshes = defaultdict(bmesh.new)

    def face(part: str, points: list[Vector]) -> None:
        bm = meshes[part]
        bm.faces.new([bm.verts.new(point) for point in points])

    def lump(part: str, pos: Vector, x: float, y: float, z: float) -> None:
        matrix = Matrix.Translation(pos) @ Matrix.Rotation(rng.random() * math.tau, 4, "Z") @ Matrix.Diagonal((x, y, z, 1))
        bmesh.ops.create_icosphere(meshes[part], subdivisions=1, radius=1, matrix=matrix)

    def strip(labels: list[str], one: list[Vector], two: list[Vector]) -> None:
        for k in range(len(one)):
            face(rng.choice(labels), [one[k-1], two[k-1], two[k]])
            face(rng.choice(labels), [one[k-1], two[k], one[k]])

    # The garden follows an uneven dome. Radiate the surface mesh from the drill shaft.
    centre = Vector((-4.95, -1.7, 0))
    spring = Vector((4.05, 3.56, 0))
    angles = [j * math.tau / 48 for j in range(48)]
    outline = []
    for a in angles:
        r = 1 + .078 * math.cos(a * 3) + .036 * math.sin(a * 5) + rng.uniform(-.025, .025)
        outline.append(Vector((8.9 * math.cos(a) * r, 8.0 * math.sin(a) * r, 0)))
    directions = [(p - centre).normalized() for p in outline]
    bottom = [surface(centre) + d * .83 + Vector((0, 0, -1.85)) for d in directions]
    face("inside", bottom)
    lip = [surface(centre + d * 1.08) + Vector((0, 0, .13)) for d in directions]
    strip(["inside"], bottom, lip)
    rough = [surface(centre + d * rng.uniform(1.24, 1.52)) + Vector((0, 0, rng.uniform(.16, .38))) for d in directions]
    strip(["cut", "fresh"], lip, rough)
    outside = [centre + d * 1.62 for d in directions]

    previous = [surface(p) for p in outside]
    strip(["cut", "edge", "cut"], rough, previous)
    for i in range(1, 11):
        ring = [surface(a.lerp(b, i / 10)) for a, b in zip(outside, outline, strict=True)]
        strip(["stone"], previous, ring)
        previous = ring
    for scale, height, variance in [(1.12, -2.82, .41), (1.04, -4.8, .6), (.84, -6.9, .78), (.43, -8.26, .58)]:
        ring = [p * (scale + .08 * math.sin(p.x * .53) + rng.uniform(-.065, .065))
                + Vector((.6, -.61, height + rng.uniform(-variance, variance)))
                for p in outline]
        strip(["stone", "stone", "edge", "shade"], previous, ring)
        previous = ring
    face("shade", list(reversed(previous)))
    for i, p in enumerate(outline):
        size = rng.uniform(.43, 1.5)
        lump(rng.choice(["stone", "edge", "shade"]), surface(p * .97) - Vector((0, 0, .29)), size, size * .79, size)
        if i % 3 == 0:
            size *= 1.62
            lump("stone", p * 1.04 - Vector((0, 0, 3.45)), size, size * .87, size * 1.42)
    for i in range(20):
        size = rng.uniform(.04, .22)
        lump(rng.choice(["cut", "fresh"]), surface(centre + polar(rng.uniform(1.42, 1.88), i * 2.4, .03)), size, size, size)

    # Tiered bright water with a stony bank, visible even edge-on to the camera.
    pool = [polar(1 + .08 * math.sin(3 * a) + .043 * math.cos(5 * a), a) for a in angles]
    previous = [surface(spring + .62 * p) + Vector((0, 0, .22)) for p in pool]
    face("foam", previous)
    for size, height, colour in [(1.43, .21, "water"), (1.69, .17, "shallows"), (1.78, .13, "foam"), (1.95, -.08, "edge")]:
        ring = [surface(spring + size * p) + Vector((0, 0, height)) for p in pool]
        strip([colour], previous, ring)
        previous = ring
    for p in pool:
        s = rng.uniform(.07, .24)
        lump(rng.choice(["edge", "stone", "leaf"]), surface(spring + p * 1.92), s, s, s * .73)

    def tree(p: Vector, arm: int) -> None:
        s = rng.uniform(.88, 1.1)
        base = surface(p) - Vector((0, 0, .16))
        axis = Vector((.064 * p.x, .064 * p.y, 1)).normalized()
        treetop = base + axis * 2.46 * s
        trunk = Matrix.Translation((base + treetop) / 2) @ axis.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        bmesh.ops.create_cone(meshes["root"], cap_ends=True, segments=6, radius1=.128, radius2=.078, depth=2.46*s, matrix=trunk)
        for j in range(4):
            tip = treetop + polar(.259 * s, j * math.tau / 4 + p.y, -.08 * s)
            lump("leaf", tip, .35 * s, .35 * s, .57 * s)
        for j in range(3):
            tip = treetop + polar(.164 * s, j * math.tau / 3 + p.x, .27 * s)
            lump("crown" if arm else "tips", tip, .362 * s, .33 * s, .55 * s)
        lump("tips" if arm else "fresh", treetop + axis * .73 * s, .15 * s, .15 * s, .23 * s)

    for arm in range(2):
        arc = 0
        last = None
        while True:
            r = .6 + .67 * arc
            p = polar(r, arc + arm * math.pi)
            if r > 7.27:
                break
            if (p - centre).length > 1.79 and (p - spring).length > 2.04:
                tree(p, arm)
                if last is not None:
                    normal = Vector((last.y - p.y, p.x - last.x, 0)).normalized() * .32
                    corners = [surface(q) for q in (last-normal, p-normal, p+normal, last+normal)]
                    top = [v + Vector((0, 0, .071)) for v in corners]
                    face("bed", top)
                    for j in range(4):
                        low = Vector((0, 0, .18))
                        face("bed", [corners[j-1] - low, corners[j] - low, top[j], top[j-1]])
                last = p
            else:
                last = None
            arc += 1.19 / math.hypot(r, .67)

    # The story hides this skin when the drill breaks through, then shows it if the elves fill the hole.
    top = surface(centre) + Vector((0, 0, .53))
    covered = [surface(p) + Vector((0, 0, .43 + .05 * math.sin(i * 2.3))) for i, p in enumerate(outside)]
    for i, rim in enumerate(covered):
        face("undrilled", [top, covered[i - 1], rim])
    apron = [surface(centre + d * (2.01 + .10 * math.sin(i * 2.3))) + Vector((0, 0, .055))
             for i, d in enumerate(directions)]
    strip(["undrilled"], covered, apron)

    # Number Nine can cut through the same rim. This optional apron covers the smaller one.
    wide_lip = [surface(centre + d * 1.70) + Vector((0, 0, .47)) for d in directions]
    wide_rough = [surface(centre + d * 2.01) + Vector((0, 0, .41)) for d in directions]
    face("widened_bottom", wide_lip)
    strip(["widened_edge"], wide_lip, wide_rough)

    for part, bm in meshes.items():
        mesh = bpy.data.meshes.new(part)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(part, mesh)
        bpy.context.collection.objects.link(obj)
        obj.data.materials.append(material(part, palette[part], .02, .64, glow=.6 if part in ("foam", "water") else 0))

    fountain = bpy.data.objects.new("fountain", None)
    fountain.location = surface(spring) + Vector((0, 0, .23))
    bpy.context.collection.objects.link(fountain)
    water = material("globes", (.014, .74, 1), .27, .16, glow=.95, coat=.8)
    for i, (x, y, z, radius) in enumerate([
        (0, 0, .32, .39), (.44, .36, 1.43, .49), (1.21, .82, 2.84, .66),
        (2.09, 1.3, 4.47, .82), (2.12, -.14, 3.2, .39), (1.58, -.71, 1.65, .27),
    ]):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=radius)
        obj = bpy.context.object
        obj.name = f"globe_{i + 1}"
        obj.parent = fountain
        obj.location = (x, y, z)
        obj.data.shade_smooth()
        obj.data.materials.append(water)
    glb = Path(sys.argv[-1]) / "prize_garden.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB")


build()
