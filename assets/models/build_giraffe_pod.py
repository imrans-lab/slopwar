"""One-unit escape pod for a Bastion pilot, nose along Blender +Y."""
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import finish, loft, material


def block(mat: bpy.types.Material, x: float, y: float, z: float, w: float, length: float, h: float) -> None:
    """Box with clipped corners and bevelled end plates."""
    corners = [(-.76, -1), (.76, -1), (1, -.76), (1, .76), (.76, 1), (-.76, 1), (-1, .76), (-1, -.76)]
    sections = [(-1, .84), (-.88, 1), (.88, 1), (1, .84)]
    loft(mat.name, [[Vector((x + w * dx * s, y + length * t, z + h * dz * s)) for dx, dz in corners]
                    for t, s in sections], mat)


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    hull = material("hull", (.135, .15, .155), .55, .50)
    plate = material("plate", (.27, .29, .275), .45, .46)
    paint = material("paint", (.72, .17, .025), .1, .5)
    light = material("light", (1, .56, .19), .1, .28, glow=1.55)
    block(hull, 0, 0, 0, .236, .483, .23)
    block(plate, 0, .42, 0, .25, .08, .25)
    block(hull, 0, .244, .225, .203, .106, .03)
    block(light, 0, .244, .249, .159, .064, .02)
    block(plate, 0, -.10, .214, .194, .229, .034)
    block(paint, 0, -.222, .245, .19, .034, .01)
    for side in (-1, 1):
        block(plate, side * .226, -.113, 0, .061, .351, .204)
        block(paint, side * .226, -.222, 0, .065, .034, .21)
        block(hull, side * .16, -.45, 0, .09, .05, .128)
        block(light, side * .16, -.495, 0, .066, .005, .082)
    finish("giraffe_pod", {"hull": hull, "plate": plate, "paint": paint, "light": light})


build()
