"""Rend les six héros côte à côte (aperçu) à partir des .glb exportés.
Usage : blender --background --factory-startup --python tools/blender/preview_heroes.py -- chemin.png
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402

CLASSES = ["gardien", "pretre", "archer", "mage", "berserker", "assassin"]
bpy.ops.wm.read_factory_settings(use_empty=True)
for i, name in enumerate(CLASSES):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(vlib.MODELS_DIR, "characters", name + ".glb"))
    for o in set(bpy.data.objects) - before:
        if o.parent is None:
            o.location.x += (i - 2.5) * 1.15
vlib.preview_setup(vlib.cli_args()[0], (0, 7.5, 2.4), (0, 0, 1.0), res=(1800, 800), lens=42, ground=30, sun_z=160)
bpy.ops.render.render(write_still=True)
