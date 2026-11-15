"""Regenerates ONLY the terrain / mineral textures changed in the Walt + terrain polish sprint, writing just their PNGs
(no .import / .tres rewrites, no other textures). Run with Blender's bundled Python (numpy, no Pillow needed):

    blender -b --factory-startup -P tools/regen_terrain_textures.py
"""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import qd_textures as Q

ONLY = {"T_QD_RockLimestone", "T_QD_RockCoal", "T_QD_RockIron", "T_QD_CutLimestone", "T_QD_QuarryFloor", "T_QD_ExcavatedDirt", "T_QD_RockGravel"}
written = []

def save_only(name, a, *args, **kwargs):
    if name in ONLY:
        Q.Image.fromarray(a).save(os.path.join(Q.TEX, name + ".png"), optimize=True)
        written.append(name)
    return None

Q.save = save_only
Q.main()
print("regenerated:", sorted(written))
