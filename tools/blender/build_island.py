"""Île personnelle (premium) : l'île principale, cinq îlots à débloquer et la passerelle qui les relie.

Usage (depuis tools/blender) :
    blender --background --factory-startup --python build_island.py -- [--no-bake] [--preview chemin.png]

Repères partagés avec scripts/world/island.gd : dessus des îles à z = 0, île principale de
rayon 22 m (ponton vers -Y, la maison au nord, dix parcelles carrées de 6 m au centre), îlots de rayon
6,5 m, passerelle de 11 m le long de +Y. Bâtiments posés sur les parcelles : maison, ferme, coffre, plants.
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

MAIN_R = 22.0
PLOT = 6.0
## Centres des parcelles (Blender : x, y ; Godot : x, -y), mêmes valeurs que Island.PLOTS
PLOTS = [(-4.25, 2.5), (4.25, 2.5), (-11.75, 2.5), (11.75, 2.5), (-4.25, -5.0), (4.25, -5.0),
         (-11.75, -5.0), (11.75, -5.0), (-4.25, -12.5), (4.25, -12.5)]
ISLET_R = 6.5
BRIDGE_LEN = 11.0


def landmass(bm, radius, seed, top="grass", rim="moss", cliff="rock", depth=4.0, beach=False):
    """Île low-poly : dessus plat (z = 0) au bord irrégulier, falaises qui plongent dans l'eau.
    beach : une plage de sable en pente douce remplace la falaise (île principale)."""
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
    if beach:
        rings = [
            (0.0, 0.0, None),
            (0.55, 0.0, top),
            (0.93, 0.0, top),
            (1.0, -0.04, rim),
            (1.07, -0.2, "sand"),
            (1.16, -0.75, "sand_wet"),
            (1.2, -1.6, cliff),
            (1.05, -depth, cliff),
        ]
    verts = []
    for k, (rel, z, _) in enumerate(rings):
        row = []
        for i in range(segs):
            a = math.tau * i / segs
            extra = jit[i] if rel > 0.0 else 0.0
            r = radius * rel + (extra if k >= 2 else extra * 0.4)
            if beach and k >= 2:
                r = radius * rel + extra * 0.6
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
    for _ in range(0 if beach else int(radius * 0.6)):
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


def plot_pad(bm, cx, cy, seed):
    """Parcelle carrée : terre battue, bordure de pierres et piquets d'angle."""
    rng = random.Random(seed)
    h = PLOT / 2
    box(bm, (PLOT - 0.3, PLOT - 0.3, 0.05), (cx, cy, 0.025), "soil")
    for i in range(14):  # mottes et cailloux
        box(bm, (rng.uniform(0.3, 0.7), rng.uniform(0.3, 0.7), 0.04), (cx + rng.uniform(-h + 0.6, h - 0.6), cy + rng.uniform(-h + 0.6, h - 0.6), 0.05),
            "soil_dark" if i % 2 else "path", rot=(0, 0, rng.uniform(0, 1.5)))
    for side in range(4):
        n = 9
        for k in range(n):
            t = (k + 0.5) / n
            if side < 2:
                x, y = cx - h + t * PLOT, cy + (h if side == 0 else -h)
            else:
                x, y = cx + (h if side == 2 else -h), cy - h + t * PLOT
            box(bm, (rng.uniform(0.5, 0.62), rng.uniform(0.32, 0.42), rng.uniform(0.1, 0.16)), (x, y, 0.05),
                "stone_light" if (k + side) % 3 else "stone", rot=(0, 0, (math.pi / 2 if side >= 2 else 0) + rng.uniform(-0.15, 0.15)))
    for sx in (-1, 1):
        for sy in (-1, 1):
            cyl(bm, 0.1, 0.08, 0.6, 5, (cx + sx * (h - 0.05), cy + sy * (h - 0.05), 0), "timber")
            cyl(bm, 0.12, 0.0, 0.12, 5, (cx + sx * (h - 0.05), cy + sy * (h - 0.05), 0.6), "rope")


def make_main(mat, tree, bush, rock):
    """Grande île principale : plage, maison au nord, campement, dix parcelles et chemins de pierre."""
    objs = []
    bm = bmesh.new()
    landmass(bm, MAIN_R, 3, beach=True)
    # Ponton vers le sud (-Y) : on y accoste en barque
    for i in range(14):
        y = -MAIN_R + 1.2 - i * 0.8
        box(bm, (3.0, 0.7, 0.12), (0, y, 0.02 - max(0, i - 3) * 0.0), "plank" if i % 3 else "plank_dark")
    for x in (-1.45, 1.45):
        for k in range(4):
            y = -MAIN_R - 0.6 - k * 3.0
            cyl(bm, 0.14, 0.14, 2.6, 6, (x, y, -2.0), "timber")
    box(bm, (0.1, 9.4, 0.1), (-1.45, -MAIN_R - 4.3, 0.55), "rope")
    box(bm, (0.1, 9.4, 0.1), (1.45, -MAIN_R - 4.3, 0.55), "rope")
    v, _f = cyl(bm, 0.75, 0.55, 0.5, 8, (2.6, -MAIN_R - 8.0, -0.45), "plank_dark")  # barque amarrée
    for vert in v:
        vert.co.y = -MAIN_R - 8.0 + (vert.co.y + MAIN_R + 8.0) * 2.4
    box(bm, (1.2, 0.18, 0.08), (2.6, -MAIN_R - 8.0, -0.05), "plank")
    # Chemins : l'allée centrale du ponton à la maison, et les allées entre les parcelles
    stone_path(bm, (0, -MAIN_R + 1.0, 0), (0, 11.0, 0), width=2.0, seed=7)
    for y, seed in ((-1.25, 8), (-8.75, 9), (6.5, 10)):
        stone_path(bm, (-15.0, y, 0), (15.0, y, 0), width=1.4, seed=seed)
    stone_path(bm, (-8.0, -8.0, 0), (-8.0, 6.0, 0), width=1.2, seed=11)
    stone_path(bm, (8.0, -8.0, 0), (8.0, 6.0, 0), width=1.2, seed=12)
    for i, (x, y) in enumerate(PLOTS):
        plot_pad(bm, x, y, 100 + i)
    # Campement : feu, bancs, bûches
    cyl(bm, 0.9, 1.0, 0.18, 8, (-7.0, 10.0, 0), "stone_dark")
    for k in range(5):
        box(bm, (0.9, 0.18, 0.18), (-7.0, 10.0, 0.25), "bark", rot=(0, 0, k * math.tau / 5))
    cyl(bm, 0.35, 0.0, 0.7, 5, (-7.0, 10.0, 0.25), "lamp_glow")
    # Fleurs et touffes d'herbe hors des parcelles
    rng = random.Random(15)
    def free(x, y, margin=1.0):
        if abs(x) < 2.2 and y < 12.0:
            return False
        for px, py in PLOTS:
            if abs(x - px) < PLOT / 2 + margin and abs(y - py) < PLOT / 2 + margin:
                return False
        if abs(x) < 4.5 and y > 11.0:
            return False
        return math.hypot(x, y) < MAIN_R - 1.5
    for _ in range(140):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(3.0, MAIN_R - 1.5)
        x, y = math.cos(a) * d, math.sin(a) * d
        if not free(x, y, 0.4):
            continue
        if rng.random() < 0.5:
            for k in range(3):
                box(bm, (0.08, 0.08, rng.uniform(0.25, 0.45)), (x + rng.uniform(-0.2, 0.2), y + rng.uniform(-0.2, 0.2), 0.15),
                    rng.choice(["leaf_light", "leaf", "moss"]), rot=(rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0))
        else:
            cyl(bm, 0.05, 0.05, 0.3, 4, (x, y, 0), "leaf")
            cyl(bm, 0.14, 0.1, 0.1, 5, (x, y, 0.3), rng.choice(["apple", "cloth_yellow", "cloth_white", "gift_purple"]))
    land = vlib.new_object("IslandMain", bm, mat)
    objs.append(land)
    house = props.make_house(mat, "IslandHouse", 6.5, 5.0, 3.4, "roof_blue", "roof_blue_dark", 61)
    objs.append(place(house, (0, 14.5, 0), math.pi))
    objs.append(place(props.make_lamp(mat), (1.8, -MAIN_R + 1.4, 0), math.pi / 2))
    objs.append(place(props.make_lamp(mat), (-1.8, 9.0, 0), -math.pi / 2))
    objs.append(place(props.make_lamp(mat), (1.8, -9.5, 0), math.pi / 2))
    objs.append(place(props.make_barrel_group(mat), (4.6, 12.5, 0), 0.4))
    objs.append(place(props.make_woodpile(mat), (-4.4, 13.0, 0), 0.2))
    objs.append(place(props.make_bench(mat), (-7.0, 11.9, 0), math.pi))
    objs.append(place(props.make_bench(mat), (-5.1, 10.0, 0), math.pi / 2))
    # Arbres et buissons tout autour, sur le pourtour
    rng = random.Random(14)
    k = 0
    for i in range(30):
        a = math.tau * i / 30 + rng.uniform(-0.05, 0.05)
        d = rng.uniform(16.0, 19.5)
        x, y = math.cos(a) * d, math.sin(a) * d
        if not free(x, y, 1.2) or (abs(x) < 4.0 and y < 0):
            continue
        src = (tree, tree, bush)[k % 3]
        k += 1
        t = src.copy()
        t.data = src.data.copy()
        bpy.context.scene.collection.objects.link(t)
        objs.append(place(t, (x, y, 0), rng.uniform(0, math.tau), rng.uniform(0.85, 1.25)))
    for x, y in ((12.5, 11.0), (-17.0, -4.5), (16.5, -9.0)):
        r = rock.copy()
        r.data = rock.data.copy()
        bpy.context.scene.collection.objects.link(r)
        objs.append(place(r, (x, y, 0), rng.uniform(0, math.tau), 0.9))
    return objs


# --- Bâtiments des parcelles (origine au centre de la parcelle, façade vers -Y) -----------

def make_plot_house(mat):
    """Maison de parcelle : petite maison à colombages au fond, cour devant avec un appentis."""
    house = props.make_house(mat, "PlotHouse", 4.4, 3.4, 2.7, "roof_red", "roof_red_dark", 73)
    place(house, (0, 1.1, 0), math.pi)
    bm = bmesh.new()
    rng = random.Random(74)
    for k in range(5):  # dallage de la cour
        for j in range(3):
            box(bm, (1.0, 0.8, 0.05), (-2.0 + k * 1.0, -1.4 - j * 0.85, 0.06), "stone_light" if (k + j) % 2 else "stone",
                rot=(0, 0, rng.uniform(-0.05, 0.05)))
    for x in (-2.7, 2.7):  # haie basse
        for k in range(5):
            box(bm, (0.5, 0.55, 0.5), (x, -2.6 + k * 1.05, 0.25), "leaf_dark" if k % 2 else "leaf")
    yard = vlib.new_object("PlotYard", bm, mat)
    return [house, yard]


def make_plot_farm(mat):
    """Ferme : sillons de terre labourée dans une clôture, épouvantail et puits."""
    bm = bmesh.new()
    rng = random.Random(81)
    for row in range(5):
        y = -2.0 + row * 1.0
        box(bm, (4.6, 0.55, 0.16), (0.2, y, 0.08), "soil_dark")
        box(bm, (4.6, 0.25, 0.1), (0.2, y + 0.42, 0.05), "soil")
    for side in range(4):  # clôture à claire-voie, ouverte devant
        for k in range(7):
            t = -2.7 + k * 0.9
            x, y = ((t, 2.75) if side == 0 else (-2.75, t) if side == 1 else (2.75, t) if side == 2 else (t, -2.75))
            if side == 3 and abs(t) < 1.0:
                continue
            cyl(bm, 0.07, 0.06, 0.85, 5, (x, y, 0), "timber")
    for z in (0.35, 0.65):
        box(bm, (5.5, 0.06, 0.08), (0, 2.75, z), "plank_dark")
        box(bm, (0.06, 5.5, 0.08), (-2.75, 0, z), "plank_dark")
        box(bm, (0.06, 5.5, 0.08), (2.75, 0, z), "plank_dark")
        for sx in (-1, 1):
            box(bm, (1.75, 0.06, 0.08), (sx * 1.88, -2.75, z), "plank_dark")
    # Épouvantail
    cyl(bm, 0.05, 0.05, 1.6, 5, (-2.2, 2.2, 0), "timber")
    box(bm, (0.9, 0.06, 0.06), (-2.2, 2.2, 1.25), "timber")
    box(bm, (0.5, 0.25, 0.6), (-2.2, 2.2, 1.05), "cloth_blue")
    cyl(bm, 0.18, 0.18, 0.3, 6, (-2.2, 2.2, 1.45), "rope")
    cyl(bm, 0.32, 0.0, 0.25, 6, (-2.2, 2.2, 1.72), "bread")
    # Petit puits
    cyl(bm, 0.45, 0.45, 0.6, 8, (2.2, 2.2, 0), "stone")
    cyl(bm, 0.35, 0.35, 0.02, 8, (2.2, 2.2, 0.6), "water")
    for sx in (-1, 1):
        cyl(bm, 0.05, 0.05, 1.1, 4, (2.2 + sx * 0.4, 2.2, 0.5), "timber")
    box(bm, (1.0, 0.7, 0.08), (2.2, 2.2, 1.55), "roof_red", rot=(0, 0, 0))
    return [vlib.new_object("PlotFarm", bm, mat)]


def make_crop(mat):
    """Un plant (mûr) : on l'étire en hauteur dans le jeu selon la pousse."""
    bm = bmesh.new()
    for k in range(5):
        a = math.tau * k / 5
        box(bm, (0.08, 0.22, 0.42), (math.cos(a) * 0.1, math.sin(a) * 0.1, 0.22), "leaf_light" if k % 2 else "leaf",
            rot=(math.cos(a) * 0.4, math.sin(a) * 0.4, a))
    cyl(bm, 0.11, 0.09, 0.14, 6, (0, 0, 0.42), "cloth_yellow")
    return [vlib.new_object("Crop", bm, mat)]


def make_chest_small(mat):
    bm = bmesh.new()
    box(bm, (0.9, 0.6, 0.5), (0, 0, 0.25), "plank")
    v, _f = cyl(bm, 0.3, 0.3, 0.9, 8, (0, 0, 0.5), "plank_dark", rot=(0, math.pi / 2, 0))
    for vert in v:
        vert.co.x = vert.co.x - 0.45
    for x in (-0.3, 0.3):
        box(bm, (0.08, 0.64, 0.56), (x, 0, 0.3), "metal_dark")
    box(bm, (0.14, 0.06, 0.16), (0, -0.32, 0.42), "gold")
    return [vlib.new_object("ChestSmall", bm, mat)]


def make_bed(mat):
    bm = bmesh.new()
    box(bm, (1.0, 2.0, 0.35), (0, 0, 0.25), "plank_dark")
    box(bm, (0.92, 1.9, 0.16), (0, 0, 0.5), "cloth_white")
    box(bm, (0.94, 1.2, 0.18), (0, -0.35, 0.54), "cloth")
    box(bm, (0.7, 0.35, 0.14), (0, 0.72, 0.62), "cloth_white")
    box(bm, (1.0, 0.1, 0.8), (0, 1.0, 0.4), "timber")
    return [vlib.new_object("Bed", bm, mat)]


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
        ("plot_house", make_plot_house(mat), 2048, 3.6),
        ("plot_farm", make_plot_farm(mat), 2048, 1.8),
        ("crop", make_crop(mat), 512, 0.6),
        ("chest_small", make_chest_small(mat), 512, 0.8),
        ("bed", make_bed(mat), 512, 0.9),
    ]
    only = args[args.index("--only") + 1].split(",") if "--only" in args else None
    if only:
        builds = [b for b in builds if b[0] in only]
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
                    angle = ([0, 0, math.pi, math.pi / 2, math.pi / 4, 3 * math.pi / 4, 0] + [0] * 6)[i]
                    d = MAIN_R + BRIDGE_LEN + ISLET_R - 1.0
                    if name == "bridge":
                        o.location = (0, MAIN_R - 0.5, 0)
                    else:
                        o.location += Vector((math.cos(angle) * d, math.sin(angle) * d, 0))
        vlib.preview_setup(args[args.index("--preview") + 1], (0, -62, 52), (0, 6, 0), res=(1600, 1000), lens=35,
                           ground=1)
        bpy.ops.render.render(write_still=True)


main()
