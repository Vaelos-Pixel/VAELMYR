"""Icônes des objets (inventaire, artisanat), rendues dans Blender sur fond transparent.

Usage : blender --background --factory-startup --python tools/blender/render_icons.py [-- id ...]
Sortie : assets/icons/items/<id>.png (256 px)
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402
from vlib import box, cyl, limb, paint, rounded_box  # noqa: E402

OUT = os.path.join(vlib.ROOT, "assets", "icons", "items")


def ico(bm, r, loc, color, subdiv=1, jitter=0.0, rng=None):
    verts = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)["verts"]
    if jitter and rng:
        for v in verts:
            v.co += Vector([rng.uniform(-jitter, jitter) for _ in range(3)])
    bmesh.ops.translate(bm, verts=verts, vec=loc)
    paint(bm, vlib.faces_of(verts), color)
    return verts


def wood(bm):
    for k, (y, z) in enumerate(((-0.25, 0), (0.25, 0), (0, 0.42))):
        cyl(bm, 0.24, 0.24, 1.3, 8, (-0.65, y, z), "bark" if k != 1 else "bark_dark", rot=(0, math.pi / 2, 0))
        cyl(bm, 0.2, 0.2, 0.02, 8, (0.655, y, z), "wood_light", rot=(0, math.pi / 2, 0))


def stone(bm):
    rng = random.Random(4)
    v = ico(bm, 0.6, (0, 0, 0), "rock", 1, 0.12, rng)
    for f in vlib.faces_of(v):
        f.normal_update()
        paint(bm, [f], "rock_light" if f.normal.z > 0.3 else "rock_dark" if f.normal.z < -0.3 else "rock")
    ico(bm, 0.3, (0.5, 0.3, -0.25), "rock_dark", 1, 0.06, rng)


def hide(bm):
    pts = [(-0.7, 0.2), (-0.45, 0.55), (0.0, 0.45), (0.45, 0.6), (0.7, 0.25), (0.6, -0.3),
           (0.3, -0.6), (-0.1, -0.45), (-0.5, -0.6), (-0.65, -0.25)]
    top = [bm.verts.new((x, y, 0.05)) for x, y in pts]
    bot = [bm.verts.new((x, y, -0.05)) for x, y in pts]
    f1 = bm.faces.new(top)
    f2 = bm.faces.new(list(reversed(bot)))
    sides = [bm.faces.new((top[i], bot[i], bot[(i + 1) % 10], top[(i + 1) % 10])) for i in range(10)]
    paint(bm, [f1], "fur")
    paint(bm, [f2] + sides, "fur_dark")
    for k in range(5):
        box(bm, (0.5 - k * 0.06, 0.05, 0.02), (-0.1 + k * 0.05, -0.2 + k * 0.12, 0.06), "fur_dark", rot=(0, 0, 0.4))


def berries(bm):
    rng = random.Random(2)
    for k in range(9):
        a = k / 9 * math.tau
        r = 0.32 if k % 3 else 0.12
        ico(bm, 0.2, (math.cos(a) * r, math.sin(a) * r, rng.uniform(-0.05, 0.15)), "apple", 1)
    for s in (1, -1):
        box(bm, (0.5, 0.25, 0.04), (0.25 * s, 0.4, 0.25), "leaf", rot=(0.3, 0, 0.4 * s))


def plank(bm):
    for k in range(3):
        box(bm, (1.5, 0.45, 0.14), (0, -0.1 + k * 0.08, -0.2 + k * 0.17), "plank" if k % 2 == 0 else "plank_dark",
            rot=(0, 0, 0.12 * (k - 1)))


def leather(bm):
    cyl(bm, 0.32, 0.32, 1.1, 10, (-0.55, 0, 0), "leather", rot=(0, math.pi / 2, 0))
    cyl(bm, 0.2, 0.2, 0.02, 10, (0.56, 0, 0), "belt", rot=(0, math.pi / 2, 0))
    cyl(bm, 0.34, 0.34, 0.1, 10, (-0.05, 0, 0), "belt", rot=(0, math.pi / 2, 0))


def stone_sword(bm):
    v, _ = box(bm, (0.3, 0.08, 1.3), (0, 0, 0.35), "rock_light")
    for vert in v:
        if vert.co.z > 0.9:
            vert.co.x *= 0.15
    box(bm, (0.6, 0.12, 0.12), (0, 0, -0.32), "plank_dark")
    box(bm, (0.1, 0.1, 0.42), (0, 0, -0.58), "leather")
    ico(bm, 0.09, (0, 0, -0.82), "rock_dark", 1)


def leather_armor(bm):
    rounded_box(bm, (1.0, 0.55, 1.05), (0, 0, 0), "leather")
    box(bm, (1.04, 0.6, 0.14), (0, 0, -0.3), "belt")
    box(bm, (0.14, 0.05, 0.1), (0, 0.31, -0.3), "steel")
    for s in (1, -1):
        rounded_box(bm, (0.38, 0.5, 0.3), (0.55 * s, 0, 0.38), "fur_dark")
    box(bm, (0.06, 0.05, 0.6), (0, 0.29, 0.18), "belt")


def leather_cap(bm):
    v = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.6)["verts"]
    for vert in v:
        vert.co.z = max(vert.co.z, 0.0)
    paint(bm, vlib.faces_of(v), "leather")
    cyl(bm, 0.66, 0.66, 0.1, 10, (0, 0, -0.02), "belt")
    box(bm, (0.08, 0.6, 0.06), (0, 0.15, 0.55), "belt", rot=(0.5, 0, 0))


def leather_boots(bm):
    for s, off in ((1, 0.0), (-1, 0.15)):
        x = 0.33 * s
        box(bm, (0.36, 0.7, 0.25), (x, 0.15 + off, -0.4), "leather")
        cyl(bm, 0.2, 0.22, 0.6, 8, (x, -0.05 + off, -0.4), "leather")
        cyl(bm, 0.24, 0.24, 0.12, 8, (x, -0.05 + off, 0.15), "fur")
        box(bm, (0.38, 0.72, 0.06), (x, 0.15 + off, -0.52), "boots")


def wooden_shield(bm):
    """Bouclier rond tourné vers la caméra (côté -Y)."""
    cyl(bm, 0.75, 0.75, 0.12, 14, (0, 0, 0), "plank", rot=(math.pi / 2, 0, 0))
    for k in range(4):
        box(bm, (0.03, 0.02, 1.35 - abs(k - 1.5) * 0.3), (-0.42 + k * 0.28, -0.13, 0), "plank_dark")
    for k in range(18):
        a = k / 18 * math.tau
        box(bm, (0.28, 0.08, 0.1), (math.cos(a) * 0.74, -0.1, math.sin(a) * 0.74), "metal", rot=(0, -a + math.pi / 2, 0))
    box(bm, (1.3, 0.04, 0.12), (0, -0.14, 0.0), "metal_dark")
    ico(bm, 0.2, (0, -0.18, 0), "steel", 1)


def potion(bm, liquid):
    v = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=8, radius=0.48)["verts"]
    bmesh.ops.translate(bm, verts=v, vec=(0, 0, -0.25))
    for f in vlib.faces_of(v):
        f.normal_update()
        paint(bm, [f], liquid if f.calc_center_median().z < -0.15 else "bauble_silver")
    cyl(bm, 0.15, 0.13, 0.4, 8, (0, 0, 0.15), "bauble_silver")
    cyl(bm, 0.14, 0.15, 0.2, 8, (0, 0, 0.5), "plank")
    box(bm, (0.3, 0.05, 0.25), (0, 0.48, -0.3), "cloth_white")


def wolf_fang(bm):
    v, _ = cyl(bm, 0.22, 0.02, 1.1, 6, (0, 0, -0.5), "bauble_silver")
    for vert in v:
        t = (vert.co.z + 0.5) / 1.1
        vert.co.x += 0.35 * t * t
    paint(bm, vlib.faces_of(v), "cloth_white")
    cyl(bm, 0.24, 0.24, 0.16, 6, (0, 0, -0.6), "leather")
    box(bm, (0.04, 0.04, 0.5), (0, 0, -0.85), "rope")


ITEMS = {
    "wolf_fang": wolf_fang,
    "wood": wood, "stone": stone, "hide": hide, "berries": berries, "plank": plank, "leather": leather,
    "stone_sword": stone_sword, "leather_armor": leather_armor, "leather_cap": leather_cap,
    "leather_boots": leather_boots, "wooden_shield": wooden_shield,
    "potion_health": lambda bm: potion(bm, "bauble_red"), "potion_mana": lambda bm: potion(bm, "bauble_blue"),
}


# Armes de classe : on reprend l'arme du modèle de héros (build_character.py).
CLASS_WEAPONS = {"lame_gardien": "gardien", "baton_sacre": "pretre", "arc_chasseur": "archer",
                 "baton_givre": "mage", "hache_nord": "berserker", "dagues_ombre": "assassin"}


def class_weapon_bm(item):
    import build_character as bc
    body, weapon, offhand = bc.Skinned(), bc.Skinned(), bc.Skinned()
    bc.BUILDERS[CLASS_WEAPONS[item]](body, weapon, offhand)
    body.bm.free()
    offhand.bm.free()
    bm = weapon.bm
    # Les lames tenues à l'horizontale (le long de Y) sont redressées pour l'icône.
    ys = [v.co.y for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    if max(ys) - min(ys) > max(zs) - min(zs):
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(-90), 3, "X"))
    return bm


def main():
    mat = vlib.setup()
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
    cam.location = Vector((1.6, -2.6, 2.0)) * 1.5
    cam.rotation_euler = (-cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    for rot, energy in (((math.radians(40), 0, math.radians(20)), 5.0), ((math.radians(-60), 0, math.radians(200)), 1.8)):
        ld = bpy.data.lights.new("Sun", "SUN")
        ld.energy = energy
        lo = bpy.data.objects.new("Sun", ld)
        lo.rotation_euler = rot
        scene.collection.objects.link(lo)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.5
    scene.world = world
    os.makedirs(OUT, exist_ok=True)
    wanted = vlib.cli_args() or list(ITEMS) + list(CLASS_WEAPONS)
    for name in wanted:
        if name in CLASS_WEAPONS:
            bm = class_weapon_bm(name)
        else:
            bm = bmesh.new()
            ITEMS[name](bm)
        obj = vlib.new_object(name, bm, mat)
        if name in CLASS_WEAPONS:
            obj.rotation_euler = (0, math.radians(-40), math.radians(35 if name != "arc_chasseur" else -58))
        elif name == "stone_sword":
            obj.rotation_euler = (0, math.radians(-45), math.radians(20))
        elif name == "wooden_shield":
            obj.rotation_euler = (math.radians(-20), 0, math.radians(32))
        # Cadrage : centre l'objet et l'ajuste à la vue
        bpy.context.view_layer.update()
        pts = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
        center = sum(pts, Vector()) / 8
        size = max((max(p[i] for p in pts) - min(p[i] for p in pts)) for i in range(3))
        obj.location -= center
        obj.scale = Vector((1.55 / size,) * 3)
        obj.location = -center * (1.55 / size)
        scene.render.filepath = os.path.join(OUT, name + ".png")
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(obj)
        print(f"[Vaelmyr] icône {name}")


main()
