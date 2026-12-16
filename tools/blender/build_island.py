"""Île personnelle (premium) : l'île principale, cinq îlots à débloquer et la passerelle qui les relie.

Usage (depuis tools/blender) :
    blender --background --factory-startup --python build_island.py -- [--no-bake] [--preview chemin.png]

Repères partagés avec scripts/world/island.gd : dessus des îles à z = 0, île principale de
rayon 15 m (ponton vers -Y, la maison au nord), îlots de rayon 6,5 m, passerelle de 11 m le long de +Y.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402
from vlib import box, cyl, faces_of, paint  # noqa: E402
import build_props as props  # noqa: E402

MAIN_R = 15.0
ISLET_R = 6.5
BRIDGE_LEN = 11.0


def landmass(bm, radius, seed, top="grass", rim="moss", cliff="rock", depth=4.0):
    """Île low-poly : dessus plat (z = 0) au bord irrégulier, falaises qui plongent dans l'eau."""
    rng = random.Random(seed)
    segs = max(14, int(radius * 2.2))
    jit = [rng.uniform(0.35, 1.1) for _ in range(segs)]
    rings = [  # (rayon relatif, z, couleur de la bande au-dessus)
        (0.0, 0.0, None),
        (0.55, 0.0, top),
        (1.0, 0.0, top),
        (1.0, -0.25, rim),
        (1.08, -1.2, cliff),
        (1.0, -2.4, cliff),
        (0.86, -depth, cliff),
    ]
    verts = []
    for k, (rel, z, _) in enumerate(rings):
        row = []
        for i in range(segs):
            a = math.tau * i / segs
            extra = jit[i] if rel > 0.0 else 0.0
            r = radius * rel + (extra if k >= 2 else extra * 0.4)
            if k >= 4:
                r += rng.uniform(-0.35, 0.45)
            zz = z + (rng.uniform(-0.25, 0.25) if k >= 4 else 0.0)
            row.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, zz)))
            if rel == 0.0:
                break
        verts.append(row)
    centre = verts[0][0]
    fan = [bm.faces.new((centre, verts[1][i], verts[1][(i + 1) % segs])) for i in range(segs)]
    paint(bm, fan, top)
    for k in range(1, len(rings) - 1):
        faces = []
        for i in range(segs):
            j = (i + 1) % segs
            faces.append(bm.faces.new((verts[k][i], verts[k + 1][i], verts[k + 1][j], verts[k][j])))
        paint(bm, faces, rings[k + 1][2] if k >= 2 else top)
    # Plaques de neige et de terre sur le dessus (plates, juste au-dessus du sol)
    for _ in range(int(radius * 0.6)):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.2, 0.8) * radius
        size = rng.uniform(0.8, 2.0)
        v, _f = cyl(bm, size, size * 0.9, 0.03, 7, (math.cos(a) * d, math.sin(a) * d, 0.0),
                    "snow" if rng.random() < 0.6 else "leaf_light")
    # Rochers au pied des falaises
    for _ in range(int(radius * 0.9)):
        a = rng.uniform(0, math.tau)
        d = radius + rng.uniform(0.6, 1.8)
        v, _f = vlib.box(bm, (rng.uniform(0.6, 1.4),) * 3, (math.cos(a) * d, math.sin(a) * d, rng.uniform(-1.6, -0.9)),
                         "rock_dark", rot=(rng.uniform(0, 1), rng.uniform(0, 1), rng.uniform(0, 1)))


def place(obj, loc, rot_z=0.0, scale=1.0):
    obj.location = loc
    obj.rotation_euler = (0, 0, rot_z)
    obj.scale = (scale, scale, scale)
    return obj


def stone_path(bm, a, b, width=1.6, seed=5):
    rng = random.Random(seed)
    a, b = Vector(a), Vector(b)
    n = int((b - a).length / 0.9)
    for i in range(n + 1):
        p = a.lerp(b, i / max(1, n))
        side = Vector((-(b - a).y, (b - a).x, 0)).normalized() * rng.uniform(-0.25, 0.25)
        box(bm, (rng.uniform(0.6, 0.9) * width * 0.6, rng.uniform(0.5, 0.7), 0.06), p + side + Vector((0, 0, 0.02)),
            "path", rot=(0, 0, rng.uniform(-0.4, 0.4)))


def make_main(mat, tree, bush, rock):
    objs = []
    bm = bmesh.new()
    landmass(bm, MAIN_R, 3)
    # Ponton vers le sud (-Y) : on y accoste en barque
    for i in range(13):
        y = -MAIN_R + 1.2 - i * 0.8
        box(bm, (3.0, 0.7, 0.12), (0, y, 0.02), "plank" if i % 3 else "plank_dark")
    for x in (-1.45, 1.45):
        for k in range(4):
            y = -MAIN_R - 0.2 - k * 3.0
            cyl(bm, 0.14, 0.14, 2.6, 6, (x, y, -2.0), "timber")
    box(bm, (0.1, 9.4, 0.1), (-1.45, -MAIN_R - 3.9, 0.55), "rope")
    box(bm, (0.1, 9.4, 0.1), (1.45, -MAIN_R - 3.9, 0.55), "rope")
    # Barque amarrée
    v, _f = cyl(bm, 0.75, 0.55, 0.5, 8, (2.6, -MAIN_R - 8.0, -0.45), "plank_dark")
    for vert in v:
        vert.co.y = -MAIN_R - 8.0 + (vert.co.y + MAIN_R + 8.0) * 2.4
    box(bm, (1.2, 0.18, 0.08), (2.6, -MAIN_R - 8.0, -0.05), "plank")
    stone_path(bm, (0, -MAIN_R + 1.0, 0), (0, 3.6, 0), seed=7)
    # Feu de camp et bancs
    cyl(bm, 0.9, 1.0, 0.18, 8, (-5.0, -3.5, 0), "stone_dark")
    for k in range(5):
        box(bm, (0.9, 0.18, 0.18), (-5.0, -3.5, 0.25), "bark", rot=(0, 0, k * math.tau / 5))
    cyl(bm, 0.35, 0.0, 0.7, 5, (-5.0, -3.5, 0.25), "lamp_glow")
    land = vlib.new_object("IslandMain", bm, mat)
    objs.append(land)
    house = props.make_house(mat, "IslandHouse", 6.5, 5.0, 3.4, "roof_blue", "roof_blue_dark", 61)
    objs.append(place(house, (0, 7.0, 0), math.pi))
    objs.append(place(props.make_lamp(mat), (1.8, -MAIN_R + 1.4, 0), math.pi / 2))
    objs.append(place(props.make_lamp(mat), (-1.8, 3.0, 0), -math.pi / 2))
    objs.append(place(props.make_barrel_group(mat), (4.6, 5.2, 0), 0.4))
    objs.append(place(props.make_bench(mat), (-5.0, -1.6, 0), math.pi))
    objs.append(place(props.make_bench(mat), (-3.1, -3.5, 0), math.pi / 2))
    rng = random.Random(14)
    spots = [(-9.5, 6.0), (-11.0, -1.0), (9.8, 7.5), (11.5, 1.5), (-7.5, 10.5), (7.0, 11.0), (-11.0, -7.0)]
    for i, (x, y) in enumerate(spots):
        src = tree if i % 3 != 2 else bush
        t = src.copy()
        t.data = src.data.copy()
        bpy.context.scene.collection.objects.link(t)
        objs.append(place(t, (x, y, 0), rng.uniform(0, math.tau), rng.uniform(0.9, 1.25)))
    for x, y in ((8.5, -6.0), (-12.0, 3.5)):
        r = rock.copy()
        r.data = rock.data.copy()
        bpy.context.scene.collection.objects.link(r)
        objs.append(place(r, (x, y, 0), rng.uniform(0, math.tau), 0.9))
    return objs


def islet_base(mat, name, seed):
    bm = bmesh.new()
    landmass(bm, ISLET_R, seed, depth=3.4)
    return bm


def make_islet_garden(mat):
    bm = islet_base(mat, "garden", 21)
    rng = random.Random(22)
    for row in range(3):
        y = -2.6 + row * 2.2
        box(bm, (5.2, 1.3, 0.25), (0, y, 0.12), "bark_dark")
        for k in range(6):
            x = -2.1 + k * 0.84
            c = ("leaf", "leaf_light", "pine_light")[row]
            v, _f = vlib.box(bm, (0.5, 0.5, 0.5), (x, y, 0.45), c, rot=(0, 0, rng.uniform(0, 1)))
            if row == 1:
                cyl(bm, 0.12, 0.12, 0.12, 5, (x + 0.15, y + 0.1, 0.65), "apple")
            if row == 2:
                cyl(bm, 0.1, 0.1, 0.1, 5, (x - 0.1, y, 0.7), "bauble_blue")
    for k in range(10):  # clôture basse
        a = math.tau * k / 10
        box(bm, (0.12, 0.12, 0.8), (math.cos(a) * 4.6, math.sin(a) * 4.6, 0.4), "timber")
    box(bm, (0.9, 0.7, 0.7), (3.2, 3.0, 0.35), "plank", rot=(0, 0, 0.4))  # caisse de récolte
    cyl(bm, 0.25, 0.3, 0.9, 6, (-3.4, 2.8, 0), "metal")  # arrosoir / puits
    return [vlib.new_object("IsletGarden", bm, mat)]


def make_islet_workshop(mat):
    bm = islet_base(mat, "workshop", 31)
    rng = random.Random(32)
    for k in range(6):  # tas de bûches
        cyl(bm, 0.25, 0.25, 1.8, 7, (-3.0 + (k % 3) * 0.5, 2.5, 0.25 + (k // 3) * 0.45), "bark",
            rot=(0, math.pi / 2, 0))
    box(bm, (1.6, 0.9, 0.5), (2.6, -2.6, 0.25), "stone", rot=(0, 0, 0.3))  # bloc de pierre
    objs = [vlib.new_object("IsletWorkshop", bm, mat)]
    shed = bmesh.new()
    box(shed, (4.0, 3.0, 0.2), (0, 0, 0.1), "stone_dark")
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(shed, (0.2, 0.2, 2.6), (sx * 1.8, sy * 1.3, 1.4), "timber")
    vlib.gable_roof(shed, 4.4, 3.4, 1.2, 0.3, (0, 0, 2.7), "snow", "roof_red", "plank")
    objs.append(place(vlib.new_object("Shed", shed, mat), (0.5, 2.6, 0), rng.uniform(-0.2, 0.2)))
    return objs


def make_islet_vault(mat):
    bm = islet_base(mat, "vault", 41)
    w, d, h = 4.2, 3.4, 2.6
    box(bm, (w + 0.6, d + 0.6, 0.25), (0, 1.0, 0.12), "stone_dark")
    box(bm, (w, d, h), (0, 1.0, 0.25 + h / 2), "stone_light")
    for sx in (-1, 1):
        cyl(bm, 0.32, 0.32, h + 0.5, 8, (sx * w / 2, 1.0 - d / 2, 0.2), "stone")
    box(bm, (w + 0.4, d + 0.4, 0.3), (0, 1.0, 0.25 + h + 0.15), "stone")
    v, _f = cyl(bm, 2.0, 0.0, 1.2, 4, (0, 1.0, 0.25 + h + 0.3), "slate", rot=(0, 0, math.pi / 4))
    box(bm, (1.3, 0.12, 1.8), (0, 1.0 - d / 2 - 0.02, 1.15), "door")
    box(bm, (0.5, 0.1, 0.5), (0, 1.0 - d / 2 - 0.08, 2.3), "gold", rot=(0, math.pi / 4, 0))
    box(bm, (1.0, 0.7, 0.7), (-2.2, -2.2, 0.35), "plank_dark")  # coffre devant la porte
    box(bm, (1.04, 0.74, 0.12), (-2.2, -2.2, 0.62), "gold_dark")
    return [vlib.new_object("IsletVault", bm, mat)]


def make_islet_stable(mat):
    bm = islet_base(mat, "stable", 51)
    for k in range(14):  # enclos rond
        a = math.tau * k / 14
        box(bm, (0.14, 0.14, 1.0), (math.cos(a) * 5.2, math.sin(a) * 5.2, 0.5), "timber")
        b = a + math.tau / 28
        box(bm, (0.08, 2.3, 0.1), (math.cos(b) * 5.1, math.sin(b) * 5.1, 0.8), "plank_dark", rot=(0, 0, b))
    box(bm, (1.6, 0.6, 0.5), (-2.8, -1.8, 0.25), "plank_dark")
    box(bm, (1.4, 0.45, 0.05), (-2.8, -1.8, 0.48), "water_light")
    objs = [vlib.new_object("IsletStable", bm, mat)]
    barn = props.make_stable(mat, 52)
    objs.append(place(barn, (0.8, 2.4, 0), math.pi, 0.62))
    return objs


def make_islet_lighthouse(mat):
    bm = islet_base(mat, "lighthouse", 61)
    for k in range(5):  # tour en tronçons qui s'affinent
        r = 1.7 - k * 0.18
        cyl(bm, r, r - 0.12, 1.6, 10, (0, 0, k * 1.6), "stone_light" if k % 2 == 0 else "cloth")
    box(bm, (1.0, 0.1, 1.6), (0, -1.65, 0.8), "door")
    cyl(bm, 1.45, 1.45, 0.25, 10, (0, 0, 8.0), "stone_dark")
    for k in range(6):
        a = math.tau * k / 6
        box(bm, (0.12, 0.12, 1.4), (math.cos(a) * 1.15, math.sin(a) * 1.15, 8.95), "metal_dark")
    cyl(bm, 1.5, 0.2, 1.1, 10, (0, 0, 9.6), "roof_red")
    v, _f = cyl(bm, 0.55, 0.0, 1.2, 6, (0, 0, 8.3), "crystal")  # cristal du phare
    v2, _f = cyl(bm, 0.0, 0.55, 0.6, 6, (0, 0, 7.7 + 0.6 - 0.6), "crystal")
    return [vlib.new_object("IsletLighthouse", bm, mat)]


def make_bridge(mat):
    """Passerelle de cordes et de planches, de y = 0 à y = BRIDGE_LEN, légèrement creusée au milieu."""
    bm = bmesh.new()
    rng = random.Random(71)
    n = 18
    for i in range(n):
        t = (i + 0.5) / n
        y = t * BRIDGE_LEN
        sag = -0.12 * math.sin(math.pi * t)
        box(bm, (2.4, 0.5, 0.1), (rng.uniform(-0.05, 0.05), y, 0.02 + sag), "plank" if i % 4 else "plank_dark",
            rot=(0, 0, rng.uniform(-0.04, 0.04)))
    for sx in (-1.25, 1.25):
        for y in (0.2, BRIDGE_LEN - 0.2):
            cyl(bm, 0.13, 0.11, 1.4, 6, (sx, y, -0.2), "timber")
        prev = None
        for k in range(9):  # main courante en corde, qui pend
            t = k / 8
            p = Vector((sx, 0.2 + t * (BRIDGE_LEN - 0.4), 1.05 - 0.3 * math.sin(math.pi * t)))
            if prev is not None:
                vlib.limb(bm, prev, p, 0.05, 0.05, 5, "rope")
            prev = p
    return [vlib.new_object("Bridge", bm, mat)]


def main():
    args = vlib.cli_args()
    mat = vlib.setup()
    tree, rock, bush = props.make_tree(mat), props.make_rock(mat), props.make_bush(mat)
    for o in (tree, rock, bush):
        o.location = (-500, 0, 0)
        o.hide_render = True
    os.makedirs(os.path.join(vlib.MODELS_DIR, "island"), exist_ok=True)
    builds = [
        ("island_main", make_main(mat, tree, bush, rock), 4096, 6.0),
        ("islet_garden", make_islet_garden(mat), 2048, 2.0),
        ("islet_workshop", make_islet_workshop(mat), 2048, 3.0),
        ("islet_vault", make_islet_vault(mat), 2048, 3.0),
        ("islet_stable", make_islet_stable(mat), 2048, 3.0),
        ("islet_lighthouse", make_islet_lighthouse(mat), 2048, 9.0),
        ("bridge", make_bridge(mat), 1024, 1.2),
    ]
    for i, (name, objs, size, height) in enumerate(builds):
        offset = Vector((i * 80.0, 300.0, 0))
        for o in objs:
            o.location += offset
    for i, (name, objs, size, height) in enumerate(builds):
        if "--no-bake" not in args:
            for other in bpy.context.scene.objects:
                other.hide_render = other not in objs
            vlib.painted_bake(objs, name + "_paint", size=size, height=height, ao_dist=0.9, samples=12)
    for i, (name, objs, size, height) in enumerate(builds):
        offset = Vector((i * 80.0, 300.0, 0))
        for o in objs:
            o.location -= offset
        vlib.export_glb(objs, "island/%s.glb" % name)
        print("[Vaelmyr] %s.glb : %d objets" % (name, len(objs)))
    if "--preview" in args:
        for i, (name, objs, size, height) in enumerate(builds):
            for o in objs:
                o.hide_render = False
                if name != "island_main":
                    angle = [0, 0, math.pi, math.pi / 2, math.pi / 4, 3 * math.pi / 4, 0][i]
                    d = MAIN_R + BRIDGE_LEN + ISLET_R - 1.0
                    if name == "bridge":
                        o.location = (0, MAIN_R - 0.5, 0)
                    else:
                        o.location += Vector((math.cos(angle) * d, math.sin(angle) * d, 0))
        vlib.preview_setup(args[args.index("--preview") + 1], (0, -62, 52), (0, 6, 0), res=(1600, 1000), lens=35,
                           ground=1)
        bpy.ops.render.render(write_still=True)


main()
