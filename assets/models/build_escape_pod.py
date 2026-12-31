"""A single-seat elven pod. One unit long, nose along Blender +Y."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from ship_kit import finish, loft, material, tube


def build() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = {
        "pearl": material("pearl", (.78, .73, .66), .22, .41),
        "indigo": material("indigo", (.015, .018, .14), .38, .23, glow=.36),
        "amber": material("amber", (.94, .37, .035), .24, .48),
    }
    angles = [math.tau * j / 20 for j in range(20)]
    for label, profile in [
        ("pearl", [(-.5, .065), (-.4, .14), (-.25, .21), (0, .255), (.16, .25), (.31, .21), (.44, .13), (.50, .025)]),
        ("amber", [(-.25, .215), (-.17, .23)]),
    ]:
        loft(label, [[Vector((r * math.cos(a), y, r * .88 * math.sin(a))) for a in angles]
                     for y, r in profile], mats[label])
    window = [(-.06, .04, .21), (.01, .105, .212), (.14, .15, .197), (.28, .125, .174),
              (.36, .06, .154), (.38, .018, .138)]
    loft("Canopy", [[Vector((r * math.cos(a), y, z + .57 * r * math.sin(a))) for a in angles]
                    for y, r, z in window], mats["indigo"])
    tube("Skid", [Vector((x, y, 0)) for x, y in [(.19, .30), (.26, .19), (.29, .06), (.292, -.08),
                                                (.261, -.24), (.23, -.37), (.224, -.47)]], .022, mats["pearl"], mirror=True)
    finish("escape_pod", mats)


build()
