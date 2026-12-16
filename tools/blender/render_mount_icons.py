"""Icônes des montures (objets d'inventaire mount_<id>) et des skins, rendues depuis les .glb du jeu.

Usage : blender --background --factory-startup --python tools/blender/render_mount_icons.py
Sortie : assets/icons/items/mount_<id>.png et skin_<id>.png (256 px, fond transparent)
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402

OUT = os.path.join(vlib.ROOT, "assets", "icons", "items")
JOBS = [(os.path.join(vlib.MODELS_DIR, "mounts", f"{m}.glb"), f"mount_{m}") for m in ("ane", "cheval", "loup", "renne")]
JOBS.append((os.path.join(vlib.MODELS_DIR, "characters", "gardien_santa.glb"), "skin_pere_noel"))
for _cls, _skin in (("gardien", "ombre"), ("pretre", "solaire"), ("archer", "corsaire"), ("mage", "astral")):
    JOBS.append((os.path.join(vlib.MODELS_DIR, "characters", f"{_cls}_{_skin}.glb"), f"skin_{_skin}"))
ONLY = [a for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else []
if ONLY:
    JOBS = [j for j in JOBS if j[1] in ONLY]


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 256
    scene.view_settings.view_transform = "Standard"
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.0
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = Vector((2.6, 2.2, 1.4)) * 2.0
    cam.rotation_euler = (-cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    for rot, energy in (((math.radians(40), 0, math.radians(20)), 6.5), ((math.radians(-60), 0, math.radians(200)), 2.5)):
        ld = bpy.data.lights.new("Sun", "SUN")
        ld.energy = energy
        lo = bpy.data.objects.new("Sun", ld)
        lo.rotation_euler = rot
        scene.collection.objects.link(lo)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 2.0
    scene.world = world
    os.makedirs(OUT, exist_ok=True)
    for path, name in JOBS:
        if not os.path.exists(path):
            print(f"[Vaelmyr] manquant : {path}")
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        meshes = [o for o in new if o.type == "MESH" and not o.name.startswith(("Tool_", "Weapon", "Offhand"))]
        for o in new:
            if o.name.startswith(("Tool_", "Weapon", "Offhand")):
                o.hide_render = True
        for o in new:
            if o.type == "ARMATURE":
                o.data.pose_position = "REST"  # pose de repos : le cadrage suit bien le personnage
        roots = [o for o in new if o.parent is None]
        bpy.context.view_layer.update()
        pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        center = (lo + hi) / 2
        size = max(hi - lo)
        pivot = bpy.data.objects.new("Pivot", None)
        scene.collection.objects.link(pivot)
        for r in roots:
            r.parent = pivot
        pivot.scale = Vector((1.75 / size,) * 3)
        pivot.location = -center * (1.75 / size)
        new.append(pivot)
        for _ in range(3):  # recadrage : centre exact de ce qui est visible (meshes déformés compris)
            bpy.context.view_layer.update()
            depsgraph = bpy.context.evaluated_depsgraph_get()
            pts = []
            for o in meshes:
                ev = o.evaluated_get(depsgraph)
                pts += [ev.matrix_world @ v.co for v in ev.to_mesh().vertices]
                ev.to_mesh_clear()
            lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
            hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
            k = 1.75 / max(hi - lo)
            pivot.location = (pivot.location - (lo + hi) / 2) * k
            pivot.scale *= k
        scene.render.filepath = os.path.join(OUT, name + ".png")
        bpy.ops.render.render(write_still=True)
        for o in new:
            bpy.data.objects.remove(o, do_unlink=True)
        print(f"[Vaelmyr] icône {name}")


main()
