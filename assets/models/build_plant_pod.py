"""Closed seed with one trailing tendril. A unit long along Blender +Y."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import finish, loft, material, tube


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    skin = material("skin", (.022, .19, .074), 0, .59, glow=.18)
    glow = material("glow", (.32, .81, .099), 0, .5, glow=1.15)
    profile = [(-.24, .032), (-.20, .14), (-.11, .202), (.02, .238), (.15, .223), (.29, .16),
               (.40, .077), (.50, .004)]
    angles = [math.tau * j / 18 for j in range(18)]
    loft("Seed", [[Vector((r * math.cos(a), y, r * math.sin(a))) for a in angles] for y, r in profile], glow)
    for i in range(6):
        rings = []
        for y, r in profile:
            angle = math.tau * i / 6 + .36 * y
            rings.append([Vector((r * s * math.cos(angle + a), y, r * s * math.sin(angle + a)))
                          for a, s in [(-.47, .87), (-.45, 1.04), (-.24, 1.13), (0, 1.17),
                                       (.24, 1.13), (.45, 1.04), (.47, .87), (0, .76)]])
        loft("Husk", rings, skin)
    path = [Vector((.079 * math.sin(math.tau * t), -.175 - .325 * t, .025 * t)) for t in (i / 17 for i in range(18))]
    tube("Tendril", path, .023, glow)
    finish("plant_pod", {"skin": skin, "glow": glow})


build()
