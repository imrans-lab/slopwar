"""Mesh, material and export helpers shared by the ship builders."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

Ring = list[Vector]


def material(name: str, colour: tuple[float, float, float], metal: float, rough: float,
             glow: float = 0, coat: float = 0) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*colour, 1)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Coat Roughness"].default_value = .12
    if glow:
        shader.inputs["Emission Color"].default_value = (*colour, 1)
        shader.inputs["Emission Strength"].default_value = glow
    return mat


def loft(name: str, rings: list[Ring], mat: bpy.types.Material, mirror: bool = False) -> None:
    """Skins a surface through rings of points and caps both ends."""
    n = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces: list[tuple[int, ...]] = [
        (r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i)
        for r in range(len(rings) - 1) for i in range(n)]
    faces += [tuple(range(n)), tuple(range((len(rings) - 1) * n, len(rings) * n))]
    add_mesh(name, verts, faces, mat)
    if mirror:
        add_mesh(name + "_L", [Vector((-p.x, p.y, p.z)) for p in verts], faces, mat)


def add_mesh(name: str, verts: list[Vector], faces: list[tuple[int, ...]], mat: bpy.types.Material) -> None:
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(38))
    mesh.materials.append(mat)


def tube(name: str, path: list[Vector], radius: float, mat: bpy.types.Material,
         closed: bool = False, mirror: bool = False) -> None:
    rings: list[Ring] = []
    count = len(path)
    for i, p in enumerate(path):
        before = path[i - 1] if closed or i else p
        after = path[(i + 1) % count] if closed or i < count - 1 else p
        ahead = (after - before).normalized()
        side = ahead.cross(Vector((.13, .21, 1))).normalized()
        up = side.cross(ahead)
        taper = 1 if closed else min(1, .15 + 6 * min(i, count - 1 - i) / count)
        rings.append([p + radius * taper * (side * math.cos(a) + up * math.sin(a))
                      for a in (math.tau * k / 8 for k in range(8))])
    if closed:
        rings.append(rings[0])
    loft(name, rings, mat, mirror)


def finish(name: str, mats: dict[str, bpy.types.Material]) -> None:
    """Joins the parts into one object per material, then writes NAME.glb into the folder given after "--"."""
    root = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(root)
    for label, mat in mats.items():
        group = [o for o in bpy.data.objects if o.type == "MESH" and o.data.materials[0] == mat]
        bpy.ops.object.select_all(action="DESELECT")
        for obj in group:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = group[0]
        bpy.ops.object.join()
        group[0].name = group[0].data.name = label
        group[0].parent = root

    glb = Path(sys.argv[sys.argv.index("--") + 1]) / f"{name}.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB")
    tris = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    print(f"{name}: {tris} triangles, {glb.stat().st_size // 1024} KB")
