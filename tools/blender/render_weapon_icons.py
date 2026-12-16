"""Icônes des armes de classe (Arsenal), rendues depuis assets/models/weapons/<id>.glb.

Usage : blender --background --factory-startup --python tools/blender/render_weapon_icons.py [-- id1 id2 ...]
Sortie : assets/icons/items/<id>.png (256 px, fond transparent), arme en diagonale.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402

OUT = os.path.join(vlib.ROOT, "assets", "icons", "items")
SRC = os.path.join(vlib.MODELS_DIR, "weapons")
ONLY = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def _verts(meshes):
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in meshes:
        ev = o.evaluated_get(depsgraph)
        pts += [ev.matrix_world @ v.co for v in ev.to_mesh().vertices]
        ev.to_mesh_clear()
    return pts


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
    cam.location = Vector((6.0, 0.0, 0.0))  # de côté : les armes sont dans le plan YZ
    cam.rotation_euler = (-cam.location).to_track_quat("-Z", "Z").to_euler()
    scene.camera = cam
    for rot, energy in (((math.radians(30), math.radians(50), math.radians(20)), 5.0),
                        ((math.radians(-50), math.radians(-40), math.radians(200)), 2.0)):
        ld = bpy.data.lights.new("Sun", "SUN")
        ld.energy = energy
        lo = bpy.data.objects.new("Sun", ld)
        lo.rotation_euler = rot
        scene.collection.objects.link(lo)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 2.2
    scene.world = world
    os.makedirs(OUT, exist_ok=True)
    jobs = []
    if "--gear" in ONLY:  # équipement de base des classes : arme et pièce de main gauche du héros
        for hero in ("berserker", "assassin", "archer", "mage", "pretre"):
            path = os.path.join(vlib.MODELS_DIR, "characters", hero + ".glb")
            jobs.append((f"gear_{hero}_weapon", path, ("Weapon",)))
            jobs.append((f"gear_{hero}_offhand", path, ("Offhand",)))
    else:
        for name in sorted(f[:-4] for f in os.listdir(SRC) if f.endswith(".glb")):
            if not ONLY or name in ONLY:
                jobs.append((name, os.path.join(SRC, name + ".glb"), ("Weapon", "Offhand")))
    for name, path, keep in jobs:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        for o in [o for o in new if o.type == "MESH" and not o.name.startswith(keep)]:
            new.remove(o)
            bpy.data.objects.remove(o, do_unlink=True)  # reste de la cuisson (sphère d'éclairage)
        meshes = [o for o in new if o.type == "MESH"]
        for o in new:
            if o.type == "ARMATURE":
                o.data.pose_position = "REST"
        off = [o for o in meshes if o.name.startswith("Offhand")]
        if len(meshes) > 1:
            for o in off:  # deuxième dague : à côté de la première
                o.location += Vector((0.0, 0.16, -0.16))
        pivot = bpy.data.objects.new("Pivot", None)
        scene.collection.objects.link(pivot)
        for r in [o for o in new if o.parent is None]:
            r.parent = pivot
        new.append(pivot)
        # Axe principal dans le plan YZ (analyse en composantes principales), puis diagonale à 45°
        pts = _verts(meshes)
        if not pts:
            for o in new:
                bpy.data.objects.remove(o, do_unlink=True)
            continue
        cy = sum(p.y for p in pts) / len(pts)
        cz = sum(p.z for p in pts) / len(pts)
        syy = sum((p.y - cy) ** 2 for p in pts)
        szz = sum((p.z - cz) ** 2 for p in pts)
        syz = sum((p.y - cy) * (p.z - cz) for p in pts)
        angle = 0.5 * math.atan2(2 * syz, syy - szz)
        # La tête de l'arme (le côté le plus haut) va en haut à droite
        pivot.rotation_euler.x = math.radians(45) - angle
        bpy.context.view_layer.update()
        pts = _verts(meshes)
        top = max(pts, key=lambda p: p.z)
        if top.y < sum(p.y for p in pts) / len(pts):
            pivot.rotation_euler.x += math.pi
        for _ in range(3):
            pts = _verts(meshes)
            lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
            hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
            size = max(hi.y - lo.y, hi.z - lo.z)
            k = 1.78 / size
            pivot.location = (pivot.location - (lo + hi) / 2) * k
            pivot.location.x = 0.0
            pivot.scale *= k
        scene.render.filepath = os.path.join(OUT, name + ".png")
        bpy.ops.render.render(write_still=True)
        for o in new:
            bpy.data.objects.remove(o, do_unlink=True)
        print(f"[Vaelmyr] icône {name}")


main()
