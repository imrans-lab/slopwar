"""Cut lighter wreck meshes from the intact models after their normal export."""
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector
from ship_kit import material

Point = tuple[float, float, float]
Plane = tuple[Point, Point]
TRIANGLES = 22_000


def clip(mesh: bmesh.types.BMesh, plane: Plane, outer: bool, fracture: int) -> None:
    point, normal = plane
    cut = bmesh.ops.bisect_plane(mesh, geom=[*mesh.verts, *mesh.edges, *mesh.faces],
                                dist=.0001, plane_co=point, plane_no=normal,
                                clear_outer=outer, clear_inner=not outer)
    edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge) and e.is_boundary]
    if edges:
        for face in bmesh.ops.holes_fill(mesh, edges=edges, sides=0)["faces"]:
            face.material_index = fracture
            face.smooth = False
    mesh.normal_update()


def make_wreck(name: str, planes: list[Plane]) -> None:
    # Keep the intact export and omit its engine flames from the drifting wreck.
    hull = bpy.data.objects[name]
    parts = [obj for obj in hull.children if obj.name != "drive"]
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    source = parts[0]
    bpy.context.view_layer.objects.active = source
    bpy.ops.object.join()
    source.data.calc_loop_triangles()
    if len(source.data.loop_triangles) > TRIANGLES:
        reduce = source.modifiers.new("Wreck detail", "DECIMATE")
        reduce.ratio = TRIANGLES / len(source.data.loop_triangles)
        bpy.ops.object.modifier_apply(modifier=reduce.name)
    source.data.materials.append(material("fracture", (.16, .12, .09), .22, .63))
    fracture = len(source.data.materials) - 1

    centre = bmesh.new()
    centre.from_mesh(source.data)
    fragments = [centre]
    for plane in planes:
        outer = centre.copy()
        clip(centre, plane, True, fracture)
        clip(outer, plane, False, fracture)
        fragments.append(outer)

    bpy.ops.object.select_all(action="DESELECT")
    for i, fragment in enumerate(fragments):
        lo = Vector(min(v.co[k] for v in fragment.verts) for k in range(3))
        hi = Vector(max(v.co[k] for v in fragment.verts) for k in range(3))
        pivot = (lo + hi) * .5
        for vert in fragment.verts:
            vert.co -= pivot
        mesh = bpy.data.meshes.new(f"piece_{i}")
        for mat in source.data.materials:
            mesh.materials.append(mat)
        fragment.to_mesh(mesh)
        fragment.free()
        obj = bpy.data.objects.new(mesh.name, mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = pivot
        obj.select_set(True)
    glb = Path(sys.argv[sys.argv.index("--") + 1]) / f"{name}_wreck.glb"
    bpy.ops.export_scene.gltf(filepath=str(glb), export_format="GLB", use_selection=True)
    print(f"{glb.name}: {len(fragments)} pieces, {glb.stat().st_size // 1024} KB")
