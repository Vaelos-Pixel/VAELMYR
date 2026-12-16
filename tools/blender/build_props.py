"""Génère les décors low-poly de Vaelmyr : ressources (arbre, rocher), établi et la ville-hub.

Usage (depuis la racine du projet) :
    blender --background --factory-startup --python tools/blender/build_props.py
Options après "--" :
    --preview chemin.png       aperçu des ressources et de l'établi
    --hub-preview chemin.png   aperçu de la ville vue de haut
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
from vlib import box, cyl, faces_of, gable_roof, paint  # noqa: E402


def jitter(verts, amount, rng):
    for v in verts:
        v.co += Vector((rng.uniform(-amount, amount), rng.uniform(-amount, amount),
                        rng.uniform(-amount, amount)))


def shade_by_normal(bm, faces, top, mid, bottom, rng, up=0.45, down=-0.25):
    for f in faces:
        f.normal_update()
        nz = f.normal.z + rng.uniform(-0.15, 0.15)
        paint(bm, [f], top if nz > up else bottom if nz < down else mid)


def ring(bm, r_in, r_out, h, segs=8, z=0.0, color="stone", top_color=None):
    """Anneau épais (bord de bassin, jardinière)."""
    pts = []
    for i in range(segs):
        a = i / segs * math.tau + math.pi / segs
        c, s = math.cos(a), math.sin(a)
        pts.append([bm.verts.new((c * r, s * r, zz)) for r in (r_in, r_out) for zz in (z, z + h)])
    faces_top, faces_side = [], []
    for i in range(segs):
        a, b = pts[i], pts[(i + 1) % segs]
        # indices : 0 in-bas, 1 in-haut, 2 out-bas, 3 out-haut
        faces_top.append(bm.faces.new((a[1], a[3], b[3], b[1])))
        faces_side.append(bm.faces.new((a[2], b[2], b[3], a[3])))
        faces_side.append(bm.faces.new((a[0], a[1], b[1], b[0])))
        faces_side.append(bm.faces.new((a[0], b[0], b[2], a[2])))
    paint(bm, faces_side, color)
    paint(bm, faces_top, top_color or color)
    return [v for p in pts for v in p]


# --- Ressources et établi ----------------------------------------------------

def make_tree(mat, seed=7):
    """Sapin enneigé : tronc, étages d'aiguilles dentelés, neige posée sur chaque étage."""
    rng = random.Random(seed)
    bm = bmesh.new()
    cyl(bm, 0.2, 0.14, 0.9, 6, (0, 0, 0), "bark_dark")
    tiers = [(0.55, 1.45, 1.35), (1.35, 1.15, 1.2), (2.1, 0.85, 1.05), (2.75, 0.55, 0.95)]
    segs = 9
    for i, (z, r, h) in enumerate(tiers):
        ring = []
        for k in range(segs):
            a = k / segs * math.tau + i * 0.35
            rr = r * rng.uniform(0.86, 1.08)
            ring.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z - rng.uniform(0.0, 0.18))))
        # pointes entre les sommets du bord (aiguilles qui retombent)
        tips = []
        for k in range(segs):
            a = (k + 0.5) / segs * math.tau + i * 0.35
            rr = r * 0.78
            tips.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z + 0.12)))
        top = bm.verts.new((0, 0, z + h))
        mid = bm.verts.new((0, 0, z + 0.1))
        for k in range(segs):
            n = (k + 1) % segs
            f1 = bm.faces.new((ring[k], tips[k], top))
            f2 = bm.faces.new((tips[k], ring[n], top))
            f3 = bm.faces.new((ring[k], mid, ring[n], tips[k]))
            for f in (f1, f2):
                f.normal_update()
                paint(bm, [f], rng.choice(("pine", "pine", "pine_light")))
            paint(bm, [f3], "pine_dark")
        # neige : une calotte irrégulière sur le haut de l'étage
        cap = []
        cz = z + h * 0.55
        cr = r * 0.52
        for k in range(segs):
            a = k / segs * math.tau + i * 0.35 + 0.17
            rr = cr * rng.uniform(0.85, 1.12)
            cap.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, cz - rng.uniform(0.0, 0.12))))
        ctop = bm.verts.new((0, 0, z + h + 0.03))
        for k in range(segs):
            f = bm.faces.new((cap[k], cap[(k + 1) % segs], ctop))
            paint(bm, [f], "snow")
        # rebord de neige sur les pointes basses
        for k in range(0, segs, 2):
            v = tips[k].co
            box(bm, (0.22, 0.22, 0.06), (v.x * 1.05, v.y * 1.05, v.z + 0.02), "snow", rot=(0, 0, rng.uniform(0, 3)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return vlib.new_object("Tree", bm, mat)


def make_bush(mat, seed=9):
    """Buisson de baies rouges (ressource : baies pour les potions)."""
    rng = random.Random(seed)
    bm = bmesh.new()
    for center, r in (((0, 0, 0.45), 0.6), ((0.45, 0.2, 0.35), 0.42), ((-0.4, 0.25, 0.32), 0.4), ((0.05, -0.35, 0.3), 0.38)):
        verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)["verts"]
        jitter(verts, r * 0.12, rng)
        for v in verts:
            v.co.z = max(v.co.z * 0.85, -center[2] + 0.02)
            v.co += Vector(center)
        shade_by_normal(bm, faces_of(verts), "leaf_light", "leaf", "leaf_dark", rng, up=0.5, down=-0.2)
    for k in range(16):
        a = rng.uniform(0, math.tau)
        z = rng.uniform(0.2, 0.85)
        r = 0.62 * math.sqrt(max(0.05, 1 - ((z - 0.45) / 0.6) ** 2)) + 0.05
        verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.065)["verts"]
        bmesh.ops.translate(bm, verts=verts, vec=(math.cos(a) * r, math.sin(a) * r, z))
        paint(bm, faces_of(verts), "apple")
    return vlib.new_object("Bush", bm, mat)


def make_rock(mat, seed=3):
    rng = random.Random(seed)
    bm = bmesh.new()
    for center, radius, scale in [
        (Vector((0.0, 0.0, 0.5)), 0.8, (1.05, 0.95, 0.9)),
        (Vector((0.7, 0.35, 0.25)), 0.42, (1.0, 0.9, 0.85)),
        (Vector((-0.55, -0.45, 0.12)), 0.25, (1.0, 1.0, 0.7)),
    ]:
        verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=radius)["verts"]
        jitter(verts, radius * 0.2, rng)
        for v in verts:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
            v.co.z = max(v.co.z, -center.z)
            v.co += center
        for f in faces_of(verts):
            f.normal_update()
            nz = f.normal.z
            if nz > 0.82 and rng.random() < 0.55:
                paint(bm, [f], "moss")
            elif nz > 0.35:
                paint(bm, [f], "rock_light")
            elif nz < -0.2:
                paint(bm, [f], "rock_dark")
            else:
                paint(bm, [f], rng.choice(("rock", "rock", "rock_dark")))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
    return vlib.new_object("Rock", bm, mat)


def make_workbench(mat, seed=11):
    rng = random.Random(seed)
    bm = bmesh.new()
    for i, y in enumerate((-0.3, 0.0, 0.3)):
        box(bm, (1.85, 0.29, 0.12), (rng.uniform(-0.03, 0.03), y, 0.88),
            "plank" if i != 1 else "plank_dark", rot=(0, 0, rng.uniform(-0.015, 0.015)))
    for x in (-0.75, 0.75):
        for y in (-0.33, 0.33):
            box(bm, (0.13, 0.13, 0.82), (x, y, 0.41), "plank_dark")
        box(bm, (0.09, 0.62, 0.09), (x, 0.0, 0.22), "plank")
    box(bm, (1.45, 0.08, 0.08), (0.0, 0.33, 0.22), "plank")
    box(bm, (0.36, 0.26, 0.08), (0.42, 0.0, 0.98), "metal_dark")
    box(bm, (0.22, 0.16, 0.14), (0.42, 0.0, 1.09), "metal_dark")
    box(bm, (0.44, 0.24, 0.09), (0.42, 0.0, 1.2), "metal")
    cyl(bm, 0.09, 0.0, 0.22, 4, (0.64, 0.0, 1.2), "metal", rot=(0, math.pi / 2, math.pi / 4))
    box(bm, (0.05, 0.42, 0.05), (-0.25, 0.08, 0.97), "plank", rot=(0, 0, 0.5))
    box(bm, (0.16, 0.07, 0.07), (-0.36, 0.25, 0.99), "metal_dark", rot=(0, 0, 0.5))
    cyl(bm, 0.12, 0.12, 0.1, 6, (-0.65, -0.22, 0.94), "rope")
    box(bm, (0.4, 0.3, 0.02), (0.0, -0.2, 0.95), "cloth", rot=(0, 0, -0.2))
    return vlib.new_object("Workbench", bm, mat)


# --- Éléments de la ville (façade vers +Y) ----------------------------------

def ico_c(bm, r, loc, color, subdiv=1):
    verts = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)["verts"]
    bmesh.ops.translate(bm, verts=verts, vec=loc)
    paint(bm, faces_of(verts), color)
    return verts


def wreath(bm, loc, r=0.32):
    """Couronne de Noël (sapin + nœud rouge), dans le plan XZ."""
    x, y, z = loc
    for k in range(10):
        a = k / 10 * math.tau
        box(bm, (0.16, 0.08, 0.13), (x + math.cos(a) * r, y, z + math.sin(a) * r),
            "pine" if k % 2 else "pine_light", rot=(0, -a, 0))
    for k in range(4):
        a = k / 4 * math.tau + 0.4
        ico_c(bm, 0.045, (x + math.cos(a) * r, y + 0.05, z + math.sin(a) * r), "bauble_red")
    box(bm, (0.2, 0.06, 0.1), (x, y + 0.05, z - r), "ribbon")
    box(bm, (0.06, 0.05, 0.22), (x - 0.06, y + 0.05, z - r - 0.12), "ribbon", rot=(0, 0.3, 0))
    box(bm, (0.06, 0.05, 0.22), (x + 0.06, y + 0.05, z - r - 0.12), "ribbon", rot=(0, -0.3, 0))


def make_xmas_tree(mat, seed=24):
    """Grand sapin de Noël décoré : boules, guirlande lumineuse, étoile, cadeaux."""
    rng = random.Random(seed)
    bm = bmesh.new()
    cyl(bm, 0.28, 0.24, 0.9, 7, (0, 0, 0), "bark_dark")
    tiers = [(0.7, 2.5, 2.1), (1.9, 2.05, 1.9), (3.0, 1.6, 1.7), (4.0, 1.15, 1.5), (4.9, 0.7, 1.3)]
    for z, r, hgt in tiers:
        v, f = cyl(bm, r, 0.05, hgt, 12, (0, 0, z), "pine")
        for vert in v:
            if vert.co.z < z + 0.05:  # bord inférieur dentelé
                vert.co.z -= rng.uniform(0.0, 0.25)
                vert.co.x *= rng.uniform(0.92, 1.08)
                vert.co.y *= rng.uniform(0.92, 1.08)
        for face in f:
            face.normal_update()
            paint(bm, [face], "pine_dark" if face.normal.z < -0.3 else rng.choice(("pine", "pine", "pine_light")))
        # Neige sur le dessus de l'étage
        sv, _ = cyl(bm, r * 0.42, 0.04, hgt * 0.32, 12, (0, 0, z + hgt * 0.62), "snow")
    # Boules
    colors = ("bauble_red", "bauble_blue", "gold", "bauble_silver", "bauble_red")
    for i, (z, r, hgt) in enumerate(tiers):
        n = int(7 + r * 4)
        for k in range(n):
            a = k / n * math.tau + rng.uniform(-0.2, 0.2) + i
            t = rng.uniform(0.05, 0.5)
            rr = r * (1 - t) + 0.08
            ico_c(bm, rng.uniform(0.11, 0.16), (math.cos(a) * rr, math.sin(a) * rr, z + hgt * t - 0.05),
                  colors[(k + i) % len(colors)])
    # Guirlande lumineuse en spirale
    for k in range(120):
        t = k / 119
        z = 0.75 + t * 5.4
        r = 2.4 * (1 - t) + 0.25
        a = t * math.tau * 4.5
        ico_c(bm, 0.06, (math.cos(a) * r, math.sin(a) * r, z), "light_warm" if k % 3 else "ribbon", 0)
    # Étoile
    pts = []
    for k in range(10):
        a = k / 10 * math.tau + math.pi / 2
        rr = 0.55 if k % 2 == 0 else 0.23
        pts.append((math.cos(a) * rr, math.sin(a) * rr))
    top = 6.45
    a_ = [bm.verts.new((u, 0.08, top + v)) for u, v in pts]
    b_ = [bm.verts.new((u, -0.08, top + v)) for u, v in pts]
    ca, cb = bm.verts.new((0, 0.14, top)), bm.verts.new((0, -0.14, top))
    faces = []
    for k in range(10):
        faces.append(bm.faces.new((ca, a_[k], a_[(k + 1) % 10])))
        faces.append(bm.faces.new((cb, b_[(k + 1) % 10], b_[k])))
        faces.append(bm.faces.new((a_[k], b_[k], b_[(k + 1) % 10], a_[(k + 1) % 10])))
    paint(bm, faces, "gold")
    # Cadeaux et neige au pied
    cyl(bm, 2.7, 2.5, 0.12, 12, (0, 0, 0), "snow")
    for k in range(9):
        a = k / 9 * math.tau + 0.3
        rr = rng.uniform(1.6, 2.3)
        sz = rng.uniform(0.35, 0.6)
        col = ("bauble_red", "gift_green", "bauble_blue", "gift_purple", "gold")[k % 5]
        ribbon = "gold" if col != "gold" else "ribbon"
        rot = rng.uniform(0, 1.5)
        c = (math.cos(a) * rr, math.sin(a) * rr, 0.12 + sz / 2)
        box(bm, (sz, sz, sz), c, col, rot=(0, 0, rot))
        box(bm, (sz + 0.02, 0.08, sz + 0.02), c, ribbon, rot=(0, 0, rot))
        box(bm, (0.08, sz + 0.02, sz + 0.02), c, ribbon, rot=(0, 0, rot))
        box(bm, (0.18, 0.18, 0.08), (c[0], c[1], c[2] + sz / 2 + 0.04), ribbon, rot=(0, 0, rot + 0.7))
    return vlib.new_object("ChristmasTree", bm, mat)


def make_snowman(mat):
    bm = bmesh.new()
    ico_c(bm, 0.5, (0, 0, 0.42), "snow", 2)
    ico_c(bm, 0.36, (0, 0, 1.08), "snow", 2)
    ico_c(bm, 0.26, (0, 0, 1.56), "snow", 2)
    for s in (1, -1):
        box(bm, (0.06, 0.04, 0.06), (0.09 * s, 0.24, 1.62), "eye")
        limb_c(bm, (0.32 * s, 0, 1.15), (0.7 * s, 0.05, 1.45), 0.025, "bark_dark")
    cyl(bm, 0.05, 0.0, 0.22, 5, (0, 0.24, 1.55), "cloth_yellow", rot=(-math.pi / 2, 0, 0))
    for k in range(3):
        box(bm, (0.05, 0.04, 0.05), (0, 0.35 - k * 0.01, 1.2 - k * 0.14), "eye")
    cyl(bm, 0.26, 0.28, 0.1, 10, (0, 0, 1.0), "ribbon")  # écharpe
    box(bm, (0.12, 0.05, 0.3), (0.15, 0.25, 0.86), "ribbon", rot=(0.1, 0, 0.2))
    cyl(bm, 0.28, 0.28, 0.04, 10, (0, 0, 1.76), "shadow")  # chapeau
    cyl(bm, 0.17, 0.17, 0.26, 10, (0, 0, 1.78), "shadow")
    cyl(bm, 0.175, 0.175, 0.05, 10, (0, 0, 1.82), "bauble_red")
    return vlib.new_object("Snowman", bm, mat)


def make_gate(mat):
    """Arche d'entrée de la ville, enneigée, avec une couronne."""
    bm = bmesh.new()
    for x in (-2.4, 2.4):
        box(bm, (0.7, 0.7, 0.4), (x, 0, 0.2), "stone_dark")
        box(bm, (0.5, 0.5, 4.2), (x, 0, 2.3), "timber")
        box(bm, (0.62, 0.62, 0.2), (x, 0, 4.4), "snow")
    box(bm, (5.8, 0.6, 0.5), (0, 0, 4.15), "timber")
    box(bm, (6.0, 0.7, 0.14), (0, 0, 4.45), "snow")
    box(bm, (2.6, 0.12, 0.7), (0, 0.32, 3.6), "plank")
    box(bm, (2.4, 0.04, 0.5), (0, 0.39, 3.6), "plank_dark")
    for k in range(9):
        a = k / 8
        box(bm, (0.08, 0.05, 0.08), (-0.9 + a * 1.8, 0.42, 3.6), "gold")
    wreath(bm, (0, 0.4, 2.85), r=0.38)
    # Guirlande lumineuse sous la poutre
    for k in range(17):
        t = k / 16
        ico_c(bm, 0.06, (-2.1 + 4.2 * t, 0.32, 3.85 - 0.3 * math.sin(t * math.pi)),
              ("light_warm", "bauble_red", "bauble_blue", "light_warm")[k % 4], 0)
    return vlib.new_object("Gate", bm, mat)


def limb_c(bm, a, b, r, color):
    return vlib.limb(bm, a, b, r, r, 5, color)


WALL_RADIUS = 31.0  # agrandie : un second anneau de quartiers (écurie, portail, maisons)
GATE_ANGLES = (0, 180, 270)  # est, ouest, sud (comme les routes)
GATE_HALF_GAP = 2.7          # demi-ouverture d'une porte, en mètres


def _in_gate(angle_deg, radius):
    for g in GATE_ANGLES:
        diff = (angle_deg - g + 180) % 360 - 180
        if abs(math.radians(diff) * radius) < GATE_HALF_GAP:
            return True
    return False


def make_palisade(mat, seed=31):
    """Palissade de pieux autour de la ville, poutres, tours de guet aux coins et congères."""
    rng = random.Random(seed)
    bm = bmesh.new()
    R = WALL_RADIUS
    n = int(math.tau * R / 0.42)
    for k in range(n):
        ang = k / n * 360.0
        if _in_gate(ang, R):
            continue
        a = math.radians(ang)
        x, y = math.cos(a) * R, math.sin(a) * R
        h = rng.uniform(2.3, 2.75)
        cyl(bm, 0.17, 0.16, h, 6, (x, y, 0), rng.choice(("timber", "plank_dark", "timber")))
        cyl(bm, 0.16, 0.0, 0.35, 6, (x, y, h), "plank_dark")
        if rng.random() < 0.55:
            cyl(bm, 0.12, 0.0, 0.2, 6, (x, y, h + 0.08), "snow")
    # Poutres horizontales (côté intérieur), par tronçons
    step = 6
    for k in range(0, 360, step):
        a0, a1 = math.radians(k), math.radians(k + step)
        mid = math.radians(k + step / 2)
        if _in_gate(k, R) or _in_gate(k + step, R) or _in_gate(k + step / 2, R):
            continue
        length = 2 * (R - 0.25) * math.sin((a1 - a0) / 2) + 0.05
        for z in (0.75, 1.9):
            c = Vector((math.cos(mid), math.sin(mid), 0)) * (R - 0.25)
            box(bm, (0.12, length, 0.14), (c.x, c.y, z), "timber", rot=(0, 0, mid))
            box(bm, (0.14, length, 0.05), (c.x, c.y, z + 0.09), "snow", rot=(0, 0, mid))
    # Tours de guet
    for ang in (45, 135, 225, 315):
        a = math.radians(ang)
        cx, cy = math.cos(a) * R, math.sin(a) * R
        for sx in (-1, 1):
            for sy in (-1, 1):
                box(bm, (0.28, 0.28, 4.4), (cx + sx * 1.05, cy + sy * 1.05, 2.2), "timber")
        box(bm, (2.7, 2.7, 0.18), (cx, cy, 3.4), "plank", rot=(0, 0, 0))
        for sx in (-1, 1):
            box(bm, (2.7, 0.1, 0.8), (cx, cy + sx * 1.3, 3.85), "plank_dark")
            box(bm, (0.1, 2.7, 0.8), (cx + sx * 1.3, cy, 3.85), "plank_dark")
        verts, _ = cyl(bm, 2.25, 0.0, 1.5, 4, (cx, cy, 4.4), "snow", rot=(0, 0, math.pi / 4))
        cyl(bm, 2.3, 2.3, 0.12, 4, (cx, cy, 4.36), "roof_red_dark", rot=(0, 0, math.pi / 4))
        box(bm, (0.1, 0.1, 1.1), (cx, cy, 6.3), "metal_dark")
        box(bm, (0.04, 0.7, 0.45), (cx, cy + 0.36, 6.6), "cloth", rot=(0, 0, 0))
    # Congères au pied de la palissade (côté intérieur et extérieur)
    for k in range(70):
        ang = rng.uniform(0, 360)
        if _in_gate(ang, R):
            continue
        a = math.radians(ang)
        side = rng.choice((-0.7, 0.7))
        c = Vector((math.cos(a), math.sin(a), 0)) * (R + side)
        verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)["verts"]
        sx, sy, sz = rng.uniform(0.9, 1.8), rng.uniform(0.5, 0.8), rng.uniform(0.25, 0.45)
        for v in verts:
            v.co = Vector((v.co.x * sy, v.co.y * sx, max(v.co.z * sz, -0.02)))
            v.co.rotate(Matrix.Rotation(a, 3, "Z"))
            v.co += c
        paint(bm, faces_of(verts), "snow")
    return vlib.new_object("Palisade", bm, mat)


def make_drift(mat, seed=40):
    """Petite congère (posée contre les murs, les bancs...)."""
    rng = random.Random(seed)
    bm = bmesh.new()
    for k in range(3):
        verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)["verts"]
        sx, sy, sz = rng.uniform(0.6, 1.1), rng.uniform(0.4, 0.7), rng.uniform(0.22, 0.35)
        for v in verts:
            v.co = Vector((v.co.x * sx + (k - 1) * 0.6, v.co.y * sy, max(v.co.z * sz, -0.02)))
        paint(bm, faces_of(verts), "snow")
    return vlib.new_object("Drift", bm, mat)


def make_house(mat, name, w, d, h, roof, roof_dark, seed):
    rng = random.Random(seed)
    bm = bmesh.new()
    z0 = 0.3
    box(bm, (w + 0.25, d + 0.25, z0), (0, 0, z0 / 2), "stone_dark")
    box(bm, (w, d, h), (0, 0, z0 + h / 2), "plaster")
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(bm, (0.18, 0.18, h), (sx * w / 2, sy * d / 2, z0 + h / 2), "timber")
    for zz in (z0 + 0.07, z0 + h * 0.5, z0 + h - 0.07):
        box(bm, (w + 0.06, d + 0.06, 0.14), (0, 0, zz), "timber")
    # Croisillons sur la façade (étage)
    for sx in (-1, 1):
        box(bm, (0.12, 0.05, h * 0.62), (sx * w * 0.25, d / 2 + 0.02, z0 + h * 0.75),
            "timber", rot=(0, sx * 0.75, 0))
    # Porte et fenêtres
    box(bm, (1.0, 0.1, 1.75), (0.0, d / 2 + 0.02, z0 + 0.88), "door")
    for sx in (-1, 1):
        box(bm, (0.62, 0.08, 0.62), (sx * w * 0.3, d / 2 + 0.02, z0 + h * 0.3 + 0.1), "window")
        box(bm, (0.78, 0.12, 0.1), (sx * w * 0.3, d / 2 + 0.05, z0 + h * 0.3 - 0.25), "plank_dark")
        box(bm, (0.08, 0.62, 0.62), (sx * (w / 2 + 0.02), 0, z0 + h * 0.75), "window")
    rh = d * 0.45
    gable_roof(bm, w, d, rh, 0.35, (0, 0, z0 + h), "snow", roof, "plaster_shade")  # toit enneigé
    door_x = 0.0
    wreath(bm, (door_x, d / 2 + 0.09, z0 + 2.15))
    box(bm, (0.5, 0.5, rh + 0.9), (w * 0.28, -d * 0.18, z0 + h + (rh + 0.9) / 2), "stone")
    box(bm, (0.62, 0.62, 0.15), (w * 0.28, -d * 0.18, z0 + h + rh + 0.9), "stone_dark")
    if rng.random() < 0.6:  # auvent au-dessus de la porte
        box(bm, (1.6, 0.8, 0.08), (0, d / 2 + 0.4, z0 + 2.05), roof_dark, rot=(-0.3, 0, 0))
    obj = vlib.new_object(name, bm, mat)
    obj["footprint"] = (w + 0.25, d + 0.25)
    return obj


def make_bank(mat):
    bm = bmesh.new()
    w, d, h = 8.0, 6.0, 4.6
    for i, (sw, sd) in enumerate(((9.6, 8.6), (9.0, 8.0), (8.4, 7.4))):
        box(bm, (sw, sd, 0.2), (0, 0.6, 0.1 + i * 0.2), ("stone_dark", "stone", "stone_light")[i])
    z0 = 0.6
    box(bm, (w, d, h), (0, -0.3, z0 + h / 2), "stone_light")
    for zz in (z0 + 0.15, z0 + h - 0.2):
        box(bm, (w + 0.1, d + 0.1, 0.3), (0, -0.3, zz), "stone")
    # Portique à colonnes
    fy = d / 2 - 0.3 + 1.5
    for x in (-3.0, -1.0, 1.0, 3.0):
        box(bm, (0.7, 0.7, 0.25), (x, fy, z0 + 0.12), "stone")
        cyl(bm, 0.3, 0.26, h - 0.5, 8, (x, fy, z0 + 0.25), "stone_light")
        box(bm, (0.7, 0.7, 0.25), (x, fy, z0 + h - 0.12), "stone")
    box(bm, (w + 0.4, 2.2, 0.5), (0, fy - 0.4, z0 + h + 0.25), "stone")
    gable_roof(bm, 2.2, w + 0.4, 1.3, 0.05, (0, fy - 0.4, z0 + h + 0.5), "snow", "slate_dark",
               "stone_light", rot=(0, 0, math.pi / 2))
    gable_roof(bm, w, d, 2.4, 0.35, (0, -0.3, z0 + h), "snow", "slate_dark", "stone")
    # Guirlande lumineuse entre les colonnes
    for k in range(25):
        t = k / 24
        x = -3.6 + 7.2 * t
        sag = 0.35 * math.sin(t * math.pi * 3) ** 2
        ico_c(bm, 0.07, (x, fy + 0.45, z0 + h - 0.35 - sag), ("light_warm", "bauble_red", "light_warm", "gift_green")[k % 4])
    # Porte, enseigne (pièce d'or) et bannières
    box(bm, (1.8, 0.15, 2.6), (0, d / 2 - 0.25, z0 + 1.3), "door")
    box(bm, (2.1, 0.18, 0.2), (0, d / 2 - 0.22, z0 + 2.7), "gold_dark")
    cyl(bm, 0.55, 0.55, 0.14, 10, (0, fy + 0.72, z0 + h + 1.0), "gold", rot=(math.pi / 2, 0, 0))
    cyl(bm, 0.35, 0.35, 0.16, 10, (0, fy + 0.74, z0 + h + 1.0), "gold_dark", rot=(math.pi / 2, 0, 0))
    for x in (-2.0, 2.0):
        box(bm, (0.9, 0.05, 1.8), (x, d / 2 - 0.25, z0 + h - 1.4), "cloth_blue")
        box(bm, (1.05, 0.1, 0.1), (x, d / 2 - 0.22, z0 + h - 0.45), "gold_dark")
        box(bm, (0.5, 0.06, 0.5), (x, d / 2 - 0.2, z0 + h - 1.5), "gold", rot=(0, math.pi / 4, 0))
    for x in (-2.6, 2.6):
        box(bm, (0.7, 0.08, 1.0), (x * 1.35, d / 2 - 0.27, z0 + 1.6), "window")
    return vlib.new_object("Bank", bm, mat)


def make_stall(mat, name, canopy, goods, seed):
    rng = random.Random(seed)
    bm = bmesh.new()
    box(bm, (2.4, 0.9, 0.9), (0, 0.2, 0.45), "plank")
    box(bm, (2.5, 1.0, 0.08), (0, 0.2, 0.92), "plank_dark")
    for x in (-1.15, 1.15):
        for y in (-0.35, 0.75):
            box(bm, (0.12, 0.12, 2.4 if y < 0 else 2.0), (x, y, 1.2 if y < 0 else 1.0), "plank_dark")
    for i in range(5):
        x = -1.08 + i * 0.54
        box(bm, (0.54, 1.75, 0.06), (x, 0.3, 2.2), canopy if i % 2 == 0 else "cloth_white",
            rot=(0.32, 0, 0))
        box(bm, (0.54, 0.05, 0.28), (x, 1.15, 1.83), canopy if i % 2 == 0 else "cloth_white")
    for i in range(4):
        x = -0.85 + i * 0.57
        box(bm, (0.45, 0.4, 0.14), (x, 0.3, 1.03), "plank_dark")
        for _ in range(5):
            c = rng.choice(goods)
            box(bm, (0.12, 0.12, 0.1), (x + rng.uniform(-0.13, 0.13), 0.3 + rng.uniform(-0.1, 0.1),
                                        1.14 + rng.uniform(0, 0.05)), c, rot=(0, 0, rng.uniform(0, 1)))
    # Caisses et tonneau derrière l'étal
    box(bm, (0.6, 0.6, 0.6), (-0.7, -0.8, 0.3), "plank", rot=(0, 0, rng.uniform(-0.3, 0.3)))
    cyl(bm, 0.3, 0.3, 0.75, 8, (0.6, -0.85, 0), "plank_dark")
    return vlib.new_object(name, bm, mat)


def make_stable(mat, seed=50):
    """Écurie : grange en planches ouverte devant, trois stalles, foin, abreuvoir, enseigne au fer à cheval."""
    rng = random.Random(seed)
    bm = bmesh.new()
    w, d, h = 9.0, 4.6, 3.0
    box(bm, (w + 0.3, d + 0.3, 0.2), (0, 0, 0.1), "stone_dark")
    box(bm, (w, 0.25, h), (0, -d / 2, h / 2), "plank")  # mur du fond
    for sx in (-1, 1):
        box(bm, (0.25, d, h), (sx * w / 2, 0, h / 2), "plank")
    for k in range(int(w / 0.5)):  # planches verticales du fond
        box(bm, (0.04, 0.05, h), (-w / 2 + 0.25 + k * 0.5, -d / 2 + 0.14, h / 2), "plank_dark")
    for x in (-w / 2, -w / 6, w / 6, w / 2):  # poteaux de façade et cloisons des stalles
        box(bm, (0.26, 0.26, h + 0.1), (x, d / 2 - 0.1, (h + 0.1) / 2), "timber")
        if -w / 2 < x < w / 2:
            box(bm, (0.12, d * 0.8, 1.3), (x, 0, 0.65), "plank_dark")
    box(bm, (w + 0.2, 0.3, 0.3), (0, d / 2 - 0.1, h), "timber")
    gable_roof(bm, w + 0.6, d + 0.8, 1.6, 0.4, (0, 0, h), "snow", "roof_red", "plank")
    for k in range(3):  # bottes de foin, mangeoires
        x = -w / 3 + k * w / 3
        box(bm, (1.2, 0.7, 0.55), (x, -d / 2 + 0.6, 0.47), "cloth_yellow", rot=(0, 0, rng.uniform(-0.1, 0.1)))
        box(bm, (1.0, 0.4, 0.3), (x + 0.2, -d / 2 + 0.6, 0.9), "cloth_yellow", rot=(0, 0, rng.uniform(-0.2, 0.2)))
    box(bm, (2.4, 0.6, 0.5), (w / 2 + 1.5, d / 2 + 0.2, 0.25), "plank_dark")  # abreuvoir
    box(bm, (2.2, 0.45, 0.05), (w / 2 + 1.5, d / 2 + 0.2, 0.48), "water_light")
    box(bm, (1.4, 0.12, 0.7), (0, d / 2 + 0.05, h + 0.75), "plank_dark")  # enseigne
    for k in range(7):
        a = math.pi * (0.1 + 0.8 * k / 6)
        box(bm, (0.1, 0.06, 0.1), (math.cos(a) * 0.28, d / 2 + 0.13, h + 0.65 + math.sin(a) * 0.28), "metal")
    for k in range(4):  # barrière devant les stalles
        box(bm, (0.12, 0.12, 1.0), (-w / 2 - 2.6 + k * 0.85, d / 2 + 1.4, 0.5), "timber")
    box(bm, (2.8, 0.08, 0.1), (-w / 2 - 1.3, d / 2 + 1.4, 0.8), "timber")
    obj = vlib.new_object("Stable", bm, mat)
    obj["footprint"] = (w + 0.6, d + 0.6)
    return obj


def make_fountain(mat):
    bm = bmesh.new()
    ring(bm, 1.75, 2.1, 0.6, 8, 0, "stone", "stone_light")
    cyl(bm, 1.8, 1.8, 0.45, 8, (0, 0, 0), "water", rot=(0, 0, math.pi / 8))
    cyl(bm, 0.4, 0.32, 1.5, 8, (0, 0, 0.3), "stone_light")
    ring(bm, 0.25, 0.85, 0.25, 8, 1.55, "stone", "stone_light")
    cyl(bm, 0.6, 0.6, 0.18, 8, (0, 0, 1.6), "water_light")
    cyl(bm, 0.18, 0.1, 0.6, 6, (0, 0, 1.78), "stone_light")
    cyl(bm, 0.14, 0.0, 0.3, 6, (0, 0, 2.38), "gold")
    return vlib.new_object("Fountain", bm, mat)


def make_lamp(mat):
    bm = bmesh.new()
    box(bm, (0.35, 0.35, 0.25), (0, 0, 0.12), "stone_dark")
    cyl(bm, 0.07, 0.06, 2.6, 6, (0, 0, 0.2), "metal_dark")
    box(bm, (0.5, 0.06, 0.06), (0.2, 0, 2.7), "metal_dark")
    box(bm, (0.26, 0.26, 0.34), (0.42, 0, 2.45), "lamp_glow")
    cyl(bm, 0.22, 0.0, 0.18, 4, (0.42, 0, 2.62), "metal_dark", rot=(0, 0, math.pi / 4))
    return vlib.new_object("Lamp", bm, mat)


def make_banner(mat, name, color):
    bm = bmesh.new()
    box(bm, (0.3, 0.3, 0.2), (0, 0, 0.1), "stone_dark")
    cyl(bm, 0.06, 0.05, 4.2, 6, (0, 0, 0.1), "plank_dark")
    box(bm, (1.0, 0.06, 0.06), (0, 0.05, 4.0), "plank_dark")
    v, _ = box(bm, (0.85, 0.04, 1.6), (0, 0.08, 3.15), color)
    for vert in v:  # pointe en V en bas
        if vert.co.z < 2.5 and abs(vert.co.x) < 0.01:
            vert.co.z += 0.3
    box(bm, (0.32, 0.05, 0.32), (0, 0.11, 3.3), "gold", rot=(0, math.pi / 4, 0))
    cyl(bm, 0.1, 0.1, 0.12, 6, (0, 0, 4.25), "gold")
    return vlib.new_object(name, bm, mat)


def make_barrel_group(mat):
    bm = bmesh.new()
    for x, y in ((0, 0), (0.65, 0.1)):
        cyl(bm, 0.3, 0.3, 0.8, 8, (x, y, 0), "plank")
        for z in (0.15, 0.6):
            cyl(bm, 0.315, 0.315, 0.06, 8, (x, y, z), "metal_dark")
    box(bm, (0.6, 0.6, 0.6), (0.3, -0.7, 0.3), "plank", rot=(0, 0, 0.3))
    box(bm, (0.62, 0.1, 0.62), (0.3, -0.7, 0.3), "plank_dark", rot=(0, 0, 0.3))
    box(bm, (0.45, 0.45, 0.45), (0.3, -0.68, 0.82), "plank_dark", rot=(0, 0, -0.2))
    return vlib.new_object("Barrels", bm, mat)


def make_bench(mat):
    bm = bmesh.new()
    box(bm, (1.8, 0.45, 0.1), (0, 0, 0.48), "plank")
    box(bm, (1.8, 0.08, 0.4), (0, -0.22, 0.75), "plank_dark", rot=(-0.15, 0, 0))
    for x in (-0.75, 0.75):
        box(bm, (0.12, 0.4, 0.45), (x, 0, 0.22), "metal_dark")
    return vlib.new_object("Bench", bm, mat)


def make_planter(mat):
    bm = bmesh.new()
    ring(bm, 0.75, 0.95, 0.45, 8, 0, "stone", "stone_light")
    cyl(bm, 0.8, 0.8, 0.38, 8, (0, 0, 0), "grass", rot=(0, 0, math.pi / 8))
    return vlib.new_object("Planter", bm, mat)


def make_woodpile(mat):
    bm = bmesh.new()
    for row in range(3):
        for i in range(4 - row):
            cyl(bm, 0.13, 0.13, 1.1, 6, (-0.42 + i * 0.27 + row * 0.135, -0.55, 0.13 + row * 0.23),
                "bark" if (i + row) % 2 else "bark_dark", rot=(-math.pi / 2, 0, 0))
    cyl(bm, 0.3, 0.3, 0.5, 7, (1.0, 0, 0), "plank_dark")
    box(bm, (0.05, 0.05, 0.5), (1.0, 0.05, 0.62), "plank", rot=(0.4, 0, 0))
    box(bm, (0.18, 0.04, 0.12), (1.0, 0.15, 0.85), "metal", rot=(0.4, 0, 0))
    return vlib.new_object("Woodpile", bm, mat)


def make_plaza(mat, seed=5):
    """Place pavée : vrais pavés en anneaux (joints, pavés usés, neige sur les bords) et routes."""
    rng = random.Random(seed)
    bm = bmesh.new()
    # Sous-couche sombre : les joints entre les pavés
    base = [bm.verts.new((math.cos(i / 48 * math.tau) * 11.1, math.sin(i / 48 * math.tau) * 11.1, 0.012))
            for i in range(48)]
    paint(bm, [bm.faces.new(base)], "stone_dark")
    r = 2.25
    row = 0
    while r < 10.9:
        depth = 0.55 if r < 9.6 else 0.5
        n = max(8, int(math.tau * (r + depth / 2) / 0.62))
        off = rng.uniform(0, 1) / n * math.tau
        for i in range(n):
            a0 = i / n * math.tau + off + 0.012
            a1 = (i + 1) / n * math.tau + off - 0.012
            r0, r1 = r + 0.03, r + depth - 0.03
            h = rng.uniform(0.04, 0.075)
            pts = [(a0, r0), (a1, r0), (a1, r1), (a0, r1)]
            top = [bm.verts.new((math.cos(aa) * rr, math.sin(aa) * rr, h)) for aa, rr in pts]
            bot = [bm.verts.new((math.cos(aa) * rr, math.sin(aa) * rr, 0.012)) for aa, rr in pts]
            faces = [bm.faces.new(top)]
            for k in range(4):
                faces.append(bm.faces.new((bot[k], bot[(k + 1) % 4], top[(k + 1) % 4], top[k])))
            # neige en plaques douces (champ de bruit), surtout vers le bord de la place
            am = (a0 + a1) / 2
            rm = r + depth / 2
            px, py = math.cos(am) * rm, math.sin(am) * rm
            field = (math.sin(px * 0.55 + 1.3) + math.sin(py * 0.47 - 0.7) + math.sin((px + py) * 0.31 + 2.1)) / 3
            field += max(0.0, (rm - 8.5) / 2.5) * 0.9 - 0.25
            if field > 0.55:
                color = "snow"
            elif field > 0.42:
                color = "snow_shade"
            else:
                color = rng.choice(("stone",) * 8 + ("stone_light",) * 2 + ("stone_dark",))
            paint(bm, faces[:1], color)
            paint(bm, faces[1:], "stone_dark")
        r += depth
        row += 1
    ring(bm, 11.0, 11.45, 0.12, 48, 0, "stone_dark")
    ring(bm, 11.05, 11.4, 0.14, 48, 0.12, "snow")
    for ang in (0, 180, 270):  # routes : est, ouest, sud (terre tassée, bords enneigés)
        a = math.radians(ang)
        d, nrm = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        for i in range(14):
            s0, s1 = 11.2 + i * 2.2, 11.2 + (i + 1) * 2.2
            wob = rng.uniform(-0.2, 0.2)
            quad = [d * s0 - nrm * (1.7 + wob), d * s1 - nrm * 1.7, d * s1 + nrm * 1.7, d * s0 + nrm * (1.7 - wob)]
            f = bm.faces.new([bm.verts.new((q.x, q.y, 0.02)) for q in quad])
            paint(bm, [f], "path")
            for side in (-1, 1):  # bourrelets de neige le long de la route
                c = d * (s0 + s1) / 2 + nrm * side * 2.0
                verts = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)["verts"]
                for v in verts:
                    v.co = Vector((v.co.x * 1.45, v.co.y * 0.55, max(v.co.z * 0.16, -0.02)))
                    v.co.rotate(Matrix.Rotation(a, 3, "Z"))
                    v.co += Vector((c.x, c.y, 0.0))
                paint(bm, faces_of(verts), "snow")
    return vlib.new_object("Plaza", bm, mat)

# --- Ressources des zones ------------------------------------------------------

def make_fiber(mat, seed=13):
    """Touffe de coton / lin : tiges fines, capsules blanches, neige au pied."""
    rng = random.Random(seed)
    bm = bmesh.new()
    for k in range(9):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.0, 0.35)
        base = Vector((math.cos(a) * r, math.sin(a) * r, 0))
        h = rng.uniform(0.7, 1.15)
        tip = base + Vector((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), h))
        vlib.limb(bm, base, tip, 0.025, 0.015, 4, "forest_dark" if k % 2 else "forest")
        for j in range(2):
            leaf_c = base.lerp(tip, 0.35 + j * 0.25)
            box(bm, (0.2, 0.04, 0.03), (leaf_c.x, leaf_c.y, leaf_c.z), "forest", rot=(0, 0.5, a + j * 2))
        ico_c(bm, rng.uniform(0.07, 0.1), (tip.x, tip.y, tip.z), "cloth_white", 1)
    verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)["verts"]
    for v in verts:
        v.co = Vector((v.co.x * 0.6, v.co.y * 0.55, max(v.co.z * 0.12, -0.02)))
    paint(bm, faces_of(verts), "snow")
    return vlib.new_object("Fiber", bm, mat)


def make_fishing_hole(mat, seed=17):
    """Trou dans la glace : eau sombre, bord de glace fendu, petit poisson qui saute."""
    rng = random.Random(seed)
    bm = bmesh.new()
    ring(bm, 0.75, 1.25, 0.12, 12, 0.0, "snow_shade", "snow")
    cyl(bm, 0.8, 0.8, 0.05, 12, (0, 0, 0.02), "water", rot=(0, 0, 0.13))
    for k in range(6):
        a = k / 6 * math.tau + rng.uniform(-0.2, 0.2)
        box(bm, (0.5, 0.18, 0.1), (math.cos(a) * 1.35, math.sin(a) * 1.35, 0.05), "crystal", rot=(0, 0, a + 0.3))
    # piquet et petite ligne de pêche abandonnée
    box(bm, (0.06, 0.06, 0.8), (1.1, 0.6, 0.4), "plank_dark", rot=(0.25, 0, 0))
    box(bm, (0.03, 0.03, 0.9), (0.8, 0.3, 0.55), "rope", rot=(0.0, 0.7, 0.5))
    return vlib.new_object("FishingHole", bm, mat)


def make_crystal(mat, seed=21):
    """Amas de cristaux de givre (décor du nord)."""
    rng = random.Random(seed)
    bm = bmesh.new()
    for k in range(6):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.0, 0.5)
        h = rng.uniform(0.8, 2.2)
        tilt = (rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), 0)
        cyl(bm, rng.uniform(0.15, 0.3), 0.0, h, 5, (math.cos(a) * r, math.sin(a) * r, -0.1), "crystal", rot=tilt)
    verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)["verts"]
    for v in verts:
        v.co = Vector((v.co.x * 0.9, v.co.y * 0.9, max(v.co.z * 0.2, -0.02)))
    paint(bm, faces_of(verts), "snow")
    return vlib.new_object("Crystal", bm, mat)


def make_signpost(mat):
    """Poteau indicateur aux entrées des zones."""
    bm = bmesh.new()
    cyl(bm, 0.09, 0.08, 2.6, 6, (0, 0, 0), "plank_dark")
    box(bm, (1.5, 0.08, 0.42), (0.45, 0, 2.05), "plank", rot=(0, 0, 0))
    v, _ = cyl(bm, 0.3, 0.0, 0.42, 3, (1.2, 0, 2.05), "plank", rot=(0, math.pi / 2, 0))
    box(bm, (1.55, 0.1, 0.06), (0.45, 0, 2.28), "snow")
    cyl(bm, 0.12, 0.0, 0.16, 6, (0, 0, 2.6), "snow")
    box(bm, (1.2, 0.08, 0.32), (-0.3, 0, 1.45), "plank_dark", rot=(0, 0, 0))
    verts = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)["verts"]
    for vv in verts:
        vv.co = Vector((vv.co.x * 0.5, vv.co.y * 0.5, max(vv.co.z * 0.15, -0.02)))
    paint(bm, faces_of(verts), "snow")
    return vlib.new_object("Signpost", bm, mat)


# --- Ateliers d'artisans (façade vers +Y) ------------------------------------

def _hammer_shape(bm, loc, rot):
    x, y, z = loc
    box(bm, (0.05, 0.05, 0.5), (x, y, z), "plank", rot=rot)
    box(bm, (0.2, 0.08, 0.08), (x, y, z + 0.24), "metal_dark", rot=rot)


def _tool_shapes(bm, y, z):
    """Hache, pioche, faucille et canne accrochées au mur du fond."""
    box(bm, (0.05, 0.05, 0.75), (-1.2, y, z), "plank")
    box(bm, (0.22, 0.04, 0.18), (-1.1, y + 0.02, z + 0.28), "steel")
    box(bm, (0.05, 0.05, 0.75), (-0.5, y, z), "plank")
    box(bm, (0.55, 0.04, 0.07), (-0.5, y + 0.02, z + 0.33), "steel", rot=(0, 0.2, 0))
    box(bm, (0.05, 0.05, 0.45), (0.2, y, z - 0.12), "plank")
    for k in range(5):
        a = k / 5 * math.pi
        box(bm, (0.1, 0.04, 0.04), (0.2 + math.cos(a) * 0.2, y + 0.02, z + 0.2 + math.sin(a) * 0.2), "steel", rot=(0, -a, 0))
    box(bm, (0.04, 0.04, 1.3), (0.95, y, z + 0.1), "plank_dark", rot=(0, 0.15, 0))
    cyl(bm, 0.07, 0.07, 0.05, 8, (0.88, y + 0.04, z - 0.2), "metal_dark", rot=(math.pi / 2, 0, 0))


def make_workshop(mat, kind, seed=1):
    """Atelier ouvert : estrade, mur du fond à colombages, toit en appentis enneigé,
    enseigne pendue et accessoires du métier (scierie, taille, tissage, outils, pêche, forge)."""
    rng = random.Random(seed)
    bm = bmesh.new()
    w, d = 5.2, 4.0
    roof_col = {"forge": "roof_red", "sawmill": "roof_red", "mason": "slate", "weaver": "roof_blue",
                "toolmaker": "slate", "fisher": "roof_blue", "tanner": "roof_red", "alchemist": "slate"}[kind]
    sign_col = {"forge": "cloth", "sawmill": "forest", "mason": "stone_light", "weaver": "purple",
                "toolmaker": "metal", "fisher": "cloth_blue", "tanner": "leather", "alchemist": "gift_green"}[kind]
    box(bm, (w + 0.3, d + 0.3, 0.25), (0, 0, 0.125), "stone_dark")
    for i in range(7):  # plancher en planches
        box(bm, (w / 7 - 0.03, d, 0.05), (-w / 2 + (i + 0.5) * w / 7, 0, 0.27), "plank" if i % 2 else "plank_dark")
    # Mur du fond et murets latéraux
    box(bm, (w, 0.3, 3.4), (0, -d / 2 + 0.15, 0.25 + 1.7), "plaster")
    for x in (-w / 2, 0, w / 2):
        box(bm, (0.2, 0.34, 3.4), (x, -d / 2 + 0.15, 0.25 + 1.7), "timber")
    box(bm, (w + 0.1, 0.34, 0.16), (0, -d / 2 + 0.15, 1.6), "timber")
    for sx in (-1, 1):
        box(bm, (0.25, d, 1.1), (sx * (w / 2 - 0.12), 0, 0.25 + 0.55), "plaster_shade")
        box(bm, (0.3, d + 0.05, 0.14), (sx * (w / 2 - 0.12), 0, 1.38), "timber")
        box(bm, (0.24, 0.24, 3.0), (sx * (w / 2 - 0.12), d / 2 - 0.12, 0.25 + 1.5), "timber")
    box(bm, (w + 0.2, 0.26, 0.24), (0, d / 2 - 0.12, 3.3), "timber")
    # Toit en appentis
    # Toit en appentis sur la moitié arrière : on voit l'artisan travailler depuis la caméra
    rd = d * 0.62
    roof_rot = -math.atan2(0.9, rd)
    ry = -d / 2 + rd / 2 - 0.1
    box(bm, (w + 0.8, rd + 0.6, 0.14), (0, ry, 4.05), roof_col, rot=(roof_rot, 0, 0))
    box(bm, (w + 0.85, rd + 0.5, 0.12), (0, ry - 0.02, 4.17), "snow", rot=(roof_rot, 0, 0))
    for sx in (-1, 1):  # poutres qui portent le toit jusqu'aux poteaux avant
        box(bm, (0.16, d, 0.16), (sx * (w / 2 - 0.12), 0, 3.4), "timber")
    for k in range(9):  # glaçons au bord du toit
        x = -w / 2 + 0.2 + k * (w - 0.4) / 8
        cyl(bm, 0.05, 0.0, rng.uniform(0.15, 0.35), 4, (x, ry + rd / 2 + 0.25, 3.55), "crystal", rot=(math.pi, 0, 0))
    # Enseigne pendue à une potence, à droite
    box(bm, (0.08, 1.0, 0.08), (w / 2 - 0.12, d / 2 + 0.45, 3.0), "metal_dark")
    box(bm, (0.05, 0.05, 0.25), (w / 2 - 0.12, d / 2 + 0.85, 2.85), "rope")
    box(bm, (0.08, 0.9, 0.62), (w / 2 - 0.12, d / 2 + 0.85, 2.42), "plank_dark")
    box(bm, (0.1, 0.7, 0.44), (w / 2 - 0.12, d / 2 + 0.85, 2.42), sign_col)
    # Lanterne à gauche
    box(bm, (0.06, 0.5, 0.06), (-w / 2 + 0.12, d / 2 + 0.2, 2.9), "metal_dark")
    box(bm, (0.2, 0.2, 0.28), (-w / 2 + 0.12, d / 2 + 0.4, 2.66), "lamp_glow")

    bz = 0.3  # niveau du plancher
    if kind == "forge":
        # Foyer en pierre avec braises, hotte et cheminée, enclume, seau
        box(bm, (1.6, 1.2, 1.0), (-1.4, -1.2, bz + 0.5), "stone_dark")
        box(bm, (1.2, 0.9, 0.12), (-1.4, -1.15, bz + 1.02), "lamp_glow")
        for k in range(6):
            ico_c(bm, 0.09, (-1.8 + k * 0.16, -1.1 + rng.uniform(-0.2, 0.2), bz + 1.1), "bauble_red")
        cyl(bm, 0.9, 0.4, 1.0, 4, (-1.4, -1.25, bz + 1.6), "stone", rot=(0, 0, math.pi / 4))
        box(bm, (0.7, 0.7, 3.2), (-1.4, -1.5, bz + 3.0), "stone")
        box(bm, (0.85, 0.85, 0.2), (-1.4, -1.5, bz + 4.6), "stone_dark")
        box(bm, (0.45, 0.3, 0.5), (0.5, 0.3, bz + 0.25), "plank_dark")
        box(bm, (0.75, 0.3, 0.2), (0.5, 0.3, bz + 0.6), "metal_dark")
        cyl(bm, 0.15, 0.0, 0.3, 4, (0.95, 0.3, bz + 0.6), "metal_dark", rot=(0, math.pi / 2, 0))
        _hammer_shape(bm, (0.4, 0.35, bz + 0.85), (0, 1.2, 0.3))
        cyl(bm, 0.22, 0.2, 0.4, 8, (1.4, -0.3, bz), "plank")
        cyl(bm, 0.19, 0.19, 0.02, 8, (1.4, -0.3, bz + 0.38), "water")
        for k in range(3):  # épées exposées au mur
            box(bm, (0.08, 0.05, 1.1), (1.0 + k * 0.45, -d / 2 + 0.34, bz + 1.6), "steel")
            box(bm, (0.3, 0.06, 0.06), (1.0 + k * 0.45, -d / 2 + 0.35, bz + 1.15), "gold_dark")
    elif kind == "sawmill":
        # Chevalet avec une bûche, grande scie, piles de planches et de bûches
        for x in (-0.9, 0.9):
            box(bm, (0.08, 0.7, 0.9), (x, 0.1, bz + 0.45), "plank_dark", rot=(0.3, 0, 0))
            box(bm, (0.08, 0.7, 0.9), (x, 0.1, bz + 0.45), "plank_dark", rot=(-0.3, 0, 0))
        cyl(bm, 0.28, 0.28, 2.6, 8, (-1.3, 0.1, bz + 0.95), "bark", rot=(0, math.pi / 2, 0))
        cyl(bm, 0.24, 0.24, 0.02, 8, (1.31, 0.1, bz + 0.95), "wood_light", rot=(0, math.pi / 2, 0))
        box(bm, (0.04, 0.9, 0.3), (0.2, 0.1, bz + 1.35), "steel")
        box(bm, (0.08, 0.1, 0.5), (0.2, 0.6, bz + 1.45), "plank_dark")
        for row in range(4):
            box(bm, (2.0, 0.5, 0.1), (-0.8, -1.4, bz + 0.06 + row * 0.11), "plank" if row % 2 else "wood_light",
                rot=(0, 0, rng.uniform(-0.04, 0.04)))
        for row in range(3):
            for i in range(3 - row):
                cyl(bm, 0.16, 0.16, 1.1, 6, (1.3 + i * 0.32 + row * 0.16, -1.2, bz + 0.16 + row * 0.28),
                    "bark_dark" if (i + row) % 2 else "bark", rot=(-math.pi / 2, 0, 0))
        cyl(bm, 0.45, 0.45, 0.06, 12, (-1.6, -d / 2 + 0.36, bz + 2.2), "steel", rot=(math.pi / 2, 0, 0))
        cyl(bm, 0.12, 0.12, 0.08, 8, (-1.6, -d / 2 + 0.38, bz + 2.2), "metal_dark", rot=(math.pi / 2, 0, 0))
    elif kind == "mason":
        # Blocs taillés, statue à moitié sculptée, établi avec ciseaux
        for i, (x, y) in enumerate(((-1.5, -1.2), (-0.9, -1.3), (-1.2, -0.7), (1.6, -1.3))):
            box(bm, (0.55, 0.55, 0.45), (x, y, bz + 0.23), "stone_light" if i % 2 else "stone", rot=(0, 0, rng.uniform(-0.2, 0.2)))
        box(bm, (0.5, 0.5, 0.4), (-1.2, -1.2, bz + 0.65), "stone_light", rot=(0, 0, 0.3))
        box(bm, (0.7, 0.7, 0.3), (0.8, -0.8, bz + 0.15), "stone_dark")
        cyl(bm, 0.28, 0.24, 1.1, 6, (0.8, -0.8, bz + 0.3), "stone_light")
        ico_c(bm, 0.24, (0.8, -0.8, bz + 1.55), "stone_light")
        box(bm, (0.9, 0.12, 0.15), (0.8, -0.8, bz + 1.2), "stone_light")
        box(bm, (1.4, 0.6, 0.08), (0.4, 0.6, bz + 0.85), "plank")
        for x in (-0.2, 1.0):
            box(bm, (0.1, 0.5, 0.8), (x, 0.6, bz + 0.42), "plank_dark")
        for k in range(3):
            box(bm, (0.04, 0.04, 0.28), (0.1 + k * 0.2, 0.6, bz + 0.95), "steel", rot=(math.pi / 2, 0, 0.3 * k))
        ico_c(bm, 0.15, (-0.4, 0.9, bz + 0.12), "rock")
    elif kind == "weaver":
        # Métier à tisser, peaux tendues sur un cadre, rouleaux de tissu
        for x in (-1.6, -0.4):
            box(bm, (0.1, 0.1, 1.6), (x, -0.9, bz + 0.8), "plank_dark")
        box(bm, (1.3, 0.1, 0.1), (-1.0, -0.9, bz + 1.6), "plank_dark")
        box(bm, (1.1, 0.04, 1.0), (-1.0, -0.88, bz + 0.95), "cloth_blue")
        for k in range(6):
            box(bm, (0.015, 0.05, 1.1), (-1.5 + k * 0.2, -0.86, bz + 0.95), "cloth_white")
        for x in (0.6, 1.8):
            box(bm, (0.08, 0.08, 1.8), (x, -1.5, bz + 0.9), "plank_dark")
        box(bm, (1.4, 0.08, 0.08), (1.2, -1.5, bz + 1.75), "plank_dark")
        box(bm, (1.0, 0.04, 1.2), (1.2, -1.48, bz + 1.0), "fur")
        box(bm, (0.7, 0.05, 0.7), (1.2, -1.45, bz + 1.0), "fur_dark")
        for k, col in enumerate(("cloth", "cloth_yellow", "cloth_green", "purple")):
            cyl(bm, 0.14, 0.14, 0.9, 8, (0.2 + k * 0.32, 0.8, bz + 0.14), col, rot=(0, math.pi / 2, 0))
        cyl(bm, 0.25, 0.25, 0.4, 8, (-1.6, 0.8, bz), "plank")
        ico_c(bm, 0.18, (-1.6, 0.8, bz + 0.5), "cloth_white")
    elif kind == "toolmaker":
        # Établi, outils accrochés au mur, meule à aiguiser
        box(bm, (2.2, 0.8, 0.1), (-0.5, -1.2, bz + 0.88), "plank")
        for x in (-1.5, 0.5):
            box(bm, (0.1, 0.7, 0.85), (x, -1.2, bz + 0.43), "plank_dark")
        _tool_shapes(bm, -d / 2 + 0.36, bz + 1.9)
        _hammer_shape(bm, (-0.8, -1.1, bz + 0.98), (math.pi / 2, 0, 0.6))
        box(bm, (0.3, 0.2, 0.08), (0.0, -1.2, bz + 0.97), "metal_dark")
        cyl(bm, 0.4, 0.4, 0.14, 12, (1.5, 0.2, bz + 0.85), "stone", rot=(0, math.pi / 2, 0))
        for y in (0.05, 0.35):
            box(bm, (0.08, 0.08, 0.85), (1.5, y, bz + 0.42), "plank_dark")
        box(bm, (0.04, 0.5, 0.04), (1.3, 0.2, bz + 0.85), "metal_dark")
        box(bm, (0.5, 0.5, 0.5), (1.6, -1.3, bz + 0.25), "plank", rot=(0, 0, 0.2))
    elif kind == "fisher":
        # Filets au mur, tonneaux de poissons, séchoir, cannes appuyées, barque retournée
        for k in range(5):
            box(bm, (0.02, 0.05, 1.2), (-1.8 + k * 0.3, -d / 2 + 0.34, bz + 1.9), "rope")
            box(bm, (1.3, 0.05, 0.02), (-1.2, -d / 2 + 0.34, bz + 1.4 + k * 0.25), "rope")
        for x in (-1.6, -0.9):
            cyl(bm, 0.3, 0.3, 0.75, 8, (x, -0.9, bz), "plank")
            for k in range(3):
                box(bm, (0.3, 0.1, 0.08), (x + rng.uniform(-0.1, 0.1), -0.9 + rng.uniform(-0.1, 0.1), bz + 0.8),
                    "bauble_silver", rot=(0, 0, rng.uniform(0, 3)))
        box(bm, (1.8, 0.06, 0.06), (1.0, 0.0, bz + 1.7), "plank_dark")
        for x in (0.15, 1.85):
            box(bm, (0.08, 0.08, 1.7), (x, 0.0, bz + 0.85), "plank_dark")
        for k in range(4):
            box(bm, (0.12, 0.05, 0.4), (0.4 + k * 0.4, 0.0, bz + 1.42), "bauble_silver")
            box(bm, (0.16, 0.05, 0.1), (0.4 + k * 0.4, 0.0, bz + 1.2), "steel_dark")
        for k in range(3):
            box(bm, (0.04, 0.04, 2.2), (2.2 - k * 0.12, -1.6, bz + 1.1), "plank_dark", rot=(0.25, -0.2 + k * 0.1, 0))
        v, _ = cyl(bm, 0.6, 0.6, 2.2, 8, (1.0, -1.35, bz + 0.05), "plank_dark", rot=(0, math.pi / 2, 0))
    elif kind == "tanner":
        # Cadres où sèchent les peaux, cuve de tannage, piles de cuir
        for fx in (-1.6, -0.3):
            for x in (fx - 0.55, fx + 0.55):
                box(bm, (0.08, 0.08, 1.9), (x, -1.2, bz + 0.95), "plank_dark")
            box(bm, (1.25, 0.08, 0.08), (fx, -1.2, bz + 1.85), "plank_dark")
            box(bm, (1.25, 0.08, 0.08), (fx, -1.2, bz + 0.35), "plank_dark")
            box(bm, (0.95, 0.04, 1.25), (fx, -1.18, bz + 1.1), "fur" if fx < -1 else "leather")
            box(bm, (0.6, 0.05, 0.7), (fx, -1.15, bz + 1.15), "fur_dark" if fx < -1 else "bark")
        cyl(bm, 0.55, 0.5, 0.7, 10, (1.2, -0.9, bz), "plank")
        cyl(bm, 0.5, 0.5, 0.03, 10, (1.2, -0.9, bz + 0.62), "bark_dark")
        box(bm, (0.05, 0.05, 1.0), (1.35, -0.85, bz + 0.85), "plank_dark", rot=(0.4, 0.3, 0))
        for k in range(4):
            box(bm, (0.8, 0.55, 0.06), (0.1, 0.8, bz + 0.04 + k * 0.07), "leather" if k % 2 else "fur_dark",
                rot=(0, 0, rng.uniform(-0.15, 0.15)))
        box(bm, (0.9, 0.5, 0.08), (1.4, 0.7, bz + 0.8), "plank")
        for x in (1.0, 1.8):
            box(bm, (0.08, 0.45, 0.8), (x, 0.7, bz + 0.4), "plank_dark")
        box(bm, (0.03, 0.18, 0.02), (1.4, 0.7, bz + 0.86), "steel")
    elif kind == "alchemist":
        # Chaudron fumant sur un feu, étagères de fioles, herbes séchées
        cyl(bm, 0.6, 0.45, 0.75, 10, (-0.9, -0.6, bz + 0.2), "metal_dark")
        cyl(bm, 0.5, 0.5, 0.05, 10, (-0.9, -0.6, bz + 0.92), "gift_green")
        for k in range(4):
            ico_c(bm, 0.12, (-0.9 + rng.uniform(-0.3, 0.3), -0.6 + rng.uniform(-0.3, 0.3), bz + 1.0), "crystal")
        for k in range(5):
            a = k / 5 * math.tau
            box(bm, (0.5, 0.1, 0.1), (-0.9 + math.cos(a) * 0.45, -0.6 + math.sin(a) * 0.45, bz + 0.08), "bark", rot=(0, 0, a))
        box(bm, (0.6, 0.6, 0.12), (-0.9, -0.6, bz + 0.1), "lamp_glow")
        for row in range(3):
            box(bm, (2.0, 0.35, 0.06), (1.0, -d / 2 + 0.5, bz + 0.7 + row * 0.6), "plank_dark")
            for k in range(6):
                col = ("bauble_red", "bauble_blue", "gift_green", "crystal", "gold", "purple")[(k + row) % 6]
                cyl(bm, 0.07, 0.05, 0.22, 6, (0.2 + k * 0.32, -d / 2 + 0.5, bz + 0.74 + row * 0.6), col)
        for x in (0.0, 2.0):
            box(bm, (0.08, 0.35, 1.9), (x, -d / 2 + 0.5, bz + 0.95), "plank_dark")
        for k in range(5):
            box(bm, (0.12, 0.08, 0.5), (-1.9 + k * 0.3, -d / 2 + 0.36, bz + 2.6), "forest" if k % 2 else "gift_green")
        box(bm, (1.0, 0.6, 0.08), (1.2, 0.8, bz + 0.85), "plank")
        for x in (0.8, 1.6):
            box(bm, (0.08, 0.55, 0.85), (x, 0.8, bz + 0.42), "plank_dark")
        cyl(bm, 0.12, 0.1, 0.12, 8, (1.0, 0.8, bz + 0.9), "stone")
        cyl(bm, 0.06, 0.04, 0.25, 6, (1.4, 0.8, bz + 0.9), "bauble_blue")
    obj = vlib.new_object("Workshop_" + kind, bm, mat)
    obj["footprint"] = (w + 0.6, d + 0.4)
    return obj


def make_garland(mat, a, b, sag=0.6, n=14, colors=("light_warm", "bauble_red", "light_warm", "gift_green", "light_warm", "bauble_blue")):
    """Guirlande lumineuse tendue entre deux points (positions monde)."""
    bm = bmesh.new()
    a, b = Vector(a), Vector(b)
    prev = None
    for k in range(n + 1):
        t = k / n
        p = a.lerp(b, t)
        p.z -= sag * 4 * t * (1 - t)
        if prev is not None:
            vlib.limb(bm, prev, p, 0.012, 0.012, 3, "metal_dark")
        if 0 < k < n:
            ico_c(bm, 0.075, (p.x, p.y, p.z - 0.07), colors[k % len(colors)], 1)
        prev = p
    return vlib.new_object("Garland", bm, mat)


def collider(name, size, loc, rot_z=0.0, coll=None):
    """Boîte invisible : le suffixe -colonly crée un StaticBody3D à l'import Godot."""
    bm = bmesh.new()
    verts = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    bmesh.ops.scale(bm, vec=size, verts=verts)  # taille dans le maillage : pas d'échelle sur le corps physique
    me = bpy.data.meshes.new(name + "-colonly")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name + "-colonly", me)
    obj.location = loc
    obj.rotation_euler.z = rot_z
    (coll or bpy.context.scene.collection).objects.link(obj)
    return obj


def facing_center(x, y):
    """Rotation Z pour que la façade (+Y local) regarde le centre de la place."""
    d = Vector((-x, -y)).normalized()
    return math.atan2(-d.x, d.y)


def place(proto, name, loc, rot_z, coll, scale=1.0):
    obj = bpy.data.objects.new(name, proto.data)
    obj.location = (loc[0], loc[1], 0)
    obj.rotation_euler.z = rot_z
    obj.scale = (scale, scale, scale)
    coll.objects.link(obj)
    return obj


def build_hub(mat, tree):
    coll = bpy.data.collections.new("Hub")
    bpy.context.scene.collection.children.link(coll)
    protos = bpy.data.collections.new("Protos")
    bpy.context.scene.collection.children.link(protos)

    def proto(obj):
        bpy.context.scene.collection.objects.unlink(obj)
        protos.objects.link(obj)
        return obj

    houses = [
        proto(make_house(mat, "HouseA", 5.0, 4.0, 3.0, "roof_red", "roof_red_dark", 1)),
        proto(make_house(mat, "HouseB", 4.2, 3.6, 3.4, "roof_blue", "roof_blue_dark", 2)),
        proto(make_house(mat, "HouseC", 5.6, 4.2, 2.8, "roof_red", "roof_red_dark", 3)),
    ]
    bank = proto(make_bank(mat))
    fountain, lamp = proto(make_fountain(mat)), proto(make_lamp(mat))
    banners = [proto(make_banner(mat, "BannerBlue", "cloth_blue")), proto(make_banner(mat, "BannerRed", "cloth"))]
    barrels, bench = proto(make_barrel_group(mat)), proto(make_bench(mat))
    planter, woodpile = proto(make_planter(mat)), proto(make_woodpile(mat))
    plaza = proto(make_plaza(mat))
    xmas, snowman, gate = proto(make_xmas_tree(mat)), proto(make_snowman(mat)), proto(make_gate(mat))
    drift = proto(make_drift(mat))
    stable = proto(make_stable(mat))
    stalls = [proto(make_stall(mat, "StallA", "cloth", ("apple", "bread", "gold"), 3)),
              proto(make_stall(mat, "StallB", "cloth_green", ("bauble_red", "gift_green", "light_warm"), 4))]
    workshops = {kind: proto(make_workshop(mat, kind, i + 1)) for i, kind in
                 enumerate(("forge", "sawmill", "mason", "weaver", "toolmaker", "fisher", "tanner", "alchemist"))}
    tree_proto = tree

    objs = [place(plaza, "Plaza", (0, 0), 0, coll), place(fountain, "Fountain", (0, 0), 0, coll)]
    objs.append(collider("FountainCol", (4.0, 4.0, 1.2), (0, 0, 0.6), math.pi / 8, coll))

    # Banque au nord (haut de l'écran dans le jeu)
    by = 16.0
    objs.append(place(bank, "Bank", (0, by), math.pi, coll))
    objs.append(collider("BankCol", (9.0, 8.0, 6.0), (0, by + 0.3, 3.0), 0, coll))
    for x in (-5.8, 5.8):
        objs.append(place(banners[0], f"BankBanner{x:+.0f}", (x, by - 4.4), math.pi, coll))

    # Points d'apparition des habitants (vides) : +Y local tourné vers la place.
    def spot(name, x, y, rz):
        e = bpy.data.objects.new("Spot_" + name, None)
        e.location = (x, y, 0)
        e.rotation_euler.z = rz
        coll.objects.link(e)
        objs.append(e)

    # Ateliers des artisans tout autour de la place, chacun avec son artisan devant
    workshop_spots = [(125, "toolmaker", "Olaf"), (152, "forge", "Brann"), (208, "sawmill", "Sven"),
                      (240, "mason", "Mara"), (300, "weaver", "Ysolde"), (332, "fisher", "Nils"),
                      (24, "tanner", "Gunnar"), (62, "alchemist", "Elva")]
    for ang, kind, npc in workshop_spots:
        a = math.radians(ang)
        r = 16.2
        x, y = math.cos(a) * r, math.sin(a) * r
        rz = facing_center(x, y)
        ws = workshops[kind]
        objs.append(place(ws, f"Workshop_{kind}", (x, y), rz, coll))
        fw, fd = ws["footprint"]
        objs.append(collider(f"Workshop_{kind}Col", (fw, fd, 4.0), (x, y, 2.0), rz, coll))
        sx, sy = math.cos(a) * 13.0, math.sin(a) * 13.0
        spot(npc, sx, sy, rz)
        st = bpy.data.objects.new("Station_" + kind, None)
        st.location = (math.cos(a) * 14.2, math.sin(a) * 14.2, 0)
        coll.objects.link(st)
        objs.append(st)
    ox, oy = math.cos(math.radians(50)) * 9.0, math.sin(math.radians(50)) * 9.0
    spot("Oswin", ox, oy, facing_center(ox, oy))  # devant ses tonneaux
    spot("Aldric", 0.0, 10.4, facing_center(0.0, 10.4))  # au pied des marches de la banque
    gr = WALL_RADIUS - 3.0  # gardes juste devant les portes
    spot("Hilda", gr, -2.6, facing_center(gr, -2.6))
    spot("Bertil", -gr, 2.6, facing_center(-gr, 2.6))
    spot("Edwin", 2.6, -gr, facing_center(2.6, -gr))

    # --- Second anneau : quartiers de la ville agrandie -------------------------------
    # Écurie de Rurik au nord-est, portail des donjons au nord (derrière la banque),
    # maisons tout autour, deux étals du marché de Noël.
    sa = math.radians(32)
    sx_, sy_ = math.cos(sa) * 25.0, math.sin(sa) * 25.0
    rz = facing_center(sx_, sy_)
    objs.append(place(stable, "Stable", (sx_, sy_), rz, coll))
    objs.append(collider("StableCol", (9.6, 5.2, 4.0), (sx_, sy_, 2.0), rz, coll))
    ra = math.radians(42)  # Rurik devant, entre la grange et l'enclos
    rx, ry = math.cos(ra) * 21.6, math.sin(ra) * 21.6
    spot("Rurik", rx, ry, facing_center(rx, ry))
    pa_ = math.radians(53)  # enclos (barrières, foin, chevaux : posés par le jeu)
    e = bpy.data.objects.new("Pen_Stable", None)
    e.location = (math.cos(pa_) * 25.0, math.sin(pa_) * 25.0, 0)
    e.rotation_euler.z = facing_center(e.location.x, e.location.y)
    coll.objects.link(e)
    objs.append(e)
    pa = math.radians(302)  # portail des donjons au sud-est : visible depuis la place (la caméra regarde vers le nord)
    e = bpy.data.objects.new("Portal_Spot", None)
    e.location = (math.cos(pa) * 24.5, math.sin(pa) * 24.5, 0)
    e.rotation_euler.z = facing_center(e.location.x, e.location.y)
    coll.objects.link(e)
    objs.append(e)
    outer_houses = [(118, 0), (146, 2), (212, 1), (238, 0), (328, 1)]
    for i, (ang, kind) in enumerate(outer_houses):
        if ang % 360 in (0, 90, 180, 270):
            continue
        a = math.radians(ang)
        x, y = math.cos(a) * 26.0, math.sin(a) * 26.0
        rz = facing_center(x, y)
        h = houses[kind]
        objs.append(place(h, f"OuterHouse{i}", (x, y), rz, coll))
        fw, fd = h["footprint"]
        objs.append(collider(f"OuterHouse{i}Col", (fw, fd, 5.0), (x, y, 2.5), rz, coll))
        objs.append(place(drift, f"OuterDrift{i}", (math.cos(a + 0.12) * 23.6, math.sin(a + 0.12) * 23.6), a + math.pi / 2, coll))
    for k, ang in enumerate((196, 344)):
        a = math.radians(ang)
        x, y = math.cos(a) * 22.5, math.sin(a) * 22.5
        rz = facing_center(x, y)
        objs.append(place(stalls[k], f"Stall{k}", (x, y), rz, coll))
        objs.append(collider(f"Stall{k}Col", (2.6, 2.0, 2.5), (x, y, 1.25), rz, coll))
    for k in range(12):  # lampadaires du second anneau
        ang = 15 + k * 30
        a = math.radians(ang)
        objs.append(place(lamp, f"OuterLamp{k}", (math.cos(a) * 21.0, math.sin(a) * 21.0), a + math.pi, coll))

    # Maisons au nord-est, derrière le marché
    house_spots = []  # les maisons du nord-est ont laissé la place au tanneur et à l'alchimiste
    for i, (ang, kind) in enumerate(house_spots):
        a = math.radians(ang)
        r = 17.0 if kind != 2 else 17.5
        x, y = math.cos(a) * r, math.sin(a) * r
        rz = facing_center(x, y)
        h = houses[kind]
        objs.append(place(h, f"House{i}", (x, y), rz, coll))
        fw, fd = h["footprint"]
        objs.append(collider(f"House{i}Col", (fw, fd, 5.0), (x, y, 2.5), rz, coll))
        if i % 2 == 0:
            objs.append(place(barrels, f"Barrels{i}", (x * 0.8 + math.cos(a + 1.6) * 2.2,
                                                       y * 0.8 + math.sin(a + 1.6) * 2.2), rz, coll))

    # Plus d'étals : Oswin vend devant quelques tonneaux
    oa = math.radians(50)
    objs.append(place(barrels, "BarrelsOswin", (math.cos(oa) * 10.6 + math.cos(oa + 1.57) * 1.4,
                                                math.sin(oa) * 10.6 + math.sin(oa + 1.57) * 1.4), oa + 1.57, coll))

    # Bois de chauffage près de la scierie, tonneaux près de la pêche
    objs.append(place(woodpile, "Woodpile", (math.cos(math.radians(195)) * 18.2, math.sin(math.radians(195)) * 18.2),
                      math.radians(195 + 90), coll))
    objs.append(place(barrels, "BarrelsFisher", (math.cos(math.radians(343)) * 17.6, math.sin(math.radians(343)) * 17.6),
                      math.radians(343 + 90), coll))

    # Noël : grand sapin, bonshommes de neige, arches d'entrée
    objs.append(place(xmas, "ChristmasTree", (-5.5, 6.5), 0.4, coll))
    objs.append(collider("ChristmasTreeCol", (3.2, 3.2, 4.0), (-5.5, 6.5, 2.0), 0.4, coll))
    for k, (x, y, rz) in enumerate(((4.6, -4.4, 2.6), (-12.8, -1.5, -1.3), (7.0, 12.6, 2.4))):
        objs.append(place(snowman, f"Snowman{k}", (x, y), rz, coll))
    for k, ang in enumerate((0, 180, 270)):
        a = math.radians(ang)
        p = Vector((math.cos(a), math.sin(a))) * (WALL_RADIUS - 0.4)
        objs.append(place(gate, f"Gate{k}", (p.x, p.y), facing_center(p.x, p.y), coll))

    # Palissade et tours de guet (un seul objet, déjà à sa place) + collisions
    palisade = make_palisade(mat)
    bpy.context.scene.collection.objects.unlink(palisade)
    coll.objects.link(palisade)
    objs.append(palisade)
    step = 8
    for k in range(0, 360, step):
        mid = k + step / 2
        if _in_gate(k, WALL_RADIUS) or _in_gate(k + step, WALL_RADIUS) or _in_gate(mid, WALL_RADIUS):
            # tronçon partiel près d'une porte : petits blocs
            for sub in range(4):
                ang = k + (sub + 0.5) * step / 4
                if _in_gate(ang, WALL_RADIUS):
                    continue
                a = math.radians(ang)
                objs.append(collider(f"WallCol{k}_{sub}", (0.6, 2 * WALL_RADIUS * math.sin(math.radians(step / 8)) + 0.1, 3.0),
                                     (math.cos(a) * WALL_RADIUS, math.sin(a) * WALL_RADIUS, 1.5), a, coll))
            continue
        a = math.radians(mid)
        length = 2 * WALL_RADIUS * math.sin(math.radians(step / 2)) + 0.1
        objs.append(collider(f"WallCol{k}", (0.6, length, 3.0), (math.cos(a) * WALL_RADIUS, math.sin(a) * WALL_RADIUS, 1.5), a, coll))
    for ang in (45, 135, 225, 315):
        a = math.radians(ang)
        objs.append(collider(f"TowerCol{ang}", (2.7, 2.7, 4.0), (math.cos(a) * WALL_RADIUS, math.sin(a) * WALL_RADIUS, 2.0), 0, coll))
    # Congères contre les maisons et les ateliers
    rng = random.Random(77)
    for i, (ang, kind) in enumerate(house_spots + [(w[0], 0) for w in workshop_spots]):
        a = math.radians(ang + rng.choice((-1, 1)) * rng.uniform(9, 13))
        r = 15.2
        objs.append(place(drift, f"HouseDrift{i}", (math.cos(a) * r, math.sin(a) * r), a + math.pi / 2, coll))

    # Lampadaires, bancs, jardinières, bannières d'entrée
    for k in range(8):
        a = math.radians(22.5 + k * 45)
        objs.append(place(lamp, f"Lamp{k}", (math.cos(a) * 10.4, math.sin(a) * 10.4), a + math.pi, coll))
    for k, ang in enumerate((135, 225, 315)):
        a = math.radians(ang)
        x, y = math.cos(a) * 3.6, math.sin(a) * 3.6
        objs.append(place(bench, f"Bench{k}", (x, y), facing_center(x, y) + math.pi, coll))
    for k, ang in enumerate((168, 192, 258, 282, 348, 12)):
        a = math.radians(ang)
        x, y = math.cos(a) * 14.6, math.sin(a) * 14.6
        objs.append(place(planter, f"Planter{k}", (x, y), 0, coll))
        t = place(tree_proto, f"PlanterTree{k}", (x, y), k * 1.3, coll, scale=0.55)
        t.location.z = 0.35
        objs.append(t)
    for k, ang in enumerate((0, 180, 270)):
        a = math.radians(ang)
        d, n = Vector((math.cos(a), math.sin(a))), Vector((-math.sin(a), math.cos(a)))
        for s in (-1, 1):
            p = d * 11.8 + n * 2.3 * s
            objs.append(place(banners[1], f"RoadBanner{k}{s:+d}", (p.x, p.y), facing_center(p.x, p.y), coll))
    # Guirlandes lumineuses d'un lampadaire à l'autre, et vers le sapin
    for k in range(8):
        a0, a1 = math.radians(22.5 + k * 45), math.radians(22.5 + (k + 1) * 45)
        p0 = (math.cos(a0) * 10.4 + math.cos(a0) * 0.42 * 0, math.sin(a0) * 10.4, 2.75)
        p1 = (math.cos(a1) * 10.4, math.sin(a1) * 10.4, 2.75)
        g = make_garland(mat, p0, p1, sag=0.7, n=16)
        bpy.context.scene.collection.objects.unlink(g)
        coll.objects.link(g)
        objs.append(g)
    return objs


def bake_hub():
    """Cuit tous les éléments de la ville (sauf la place pavée) dans un atlas commun."""
    protos = [o for o in bpy.data.collections["Protos"].objects if o.name not in ("Plaza", "Tree")]
    garlands = [o for o in bpy.data.collections["Hub"].objects if o.name.startswith("Garland")]
    for o in bpy.data.collections["Hub"].objects:
        o.hide_render = True
    for o in ("Tree", "Rock", "Workbench", "Bush", "Fiber", "FishingHole", "Crystal", "Signpost"):
        if o in bpy.data.objects:
            bpy.data.objects[o].hide_render = True
    for i, o in enumerate(protos):  # écartés pour que l'occlusion ne se mélange pas
        o.location = (300 + (i % 6) * 25, (i // 6) * 25, 0)
    vlib.painted_bake(protos, "hub_atlas", size=4096, height=8.0, ao_dist=1.2, samples=16)
    for o in protos:
        o.location = (0, 0, 0)
    for o in bpy.data.collections["Hub"].objects:
        o.hide_render = False
    # Place et palissade : cuites en place, pour recevoir l'ombre douce (occlusion) des
    # fontaine, bancs, étals, maisons... Les prototypes (à l'origine) sont cachés.
    for o in bpy.data.collections["Protos"].objects:
        o.hide_render = True
    plaza = bpy.data.objects["Plaza"]
    plaza_instance = next((o for o in bpy.data.collections["Hub"].objects if o.data == plaza.data and o != plaza), None)
    if plaza_instance:
        plaza_instance.hide_render = True
    plaza.hide_render = False
    vlib.painted_bake([plaza], "plaza_paint", size=4096, height=1.0, ao_dist=1.6, samples=24)
    if plaza_instance:
        plaza_instance.hide_render = False
    plaza.hide_render = True
    vlib.painted_bake([bpy.data.objects["Palisade"]], "palisade_paint", size=4096, height=4.0, ao_dist=1.0, samples=16)
    for g in garlands:
        g.hide_render = False
    vlib.painted_bake(garlands, "garland_paint", size=1024, height=3.0, ao_dist=0.1, samples=8)
    for o in bpy.data.collections["Protos"].objects:
        o.hide_render = False
    for o in ("Tree", "Rock", "Workbench", "Bush"):
        if o in bpy.data.objects:
            bpy.data.objects[o].hide_render = False


def main():
    args = vlib.cli_args()
    mat = vlib.setup()
    tree, rock, bench, bush = make_tree(mat), make_rock(mat), make_workbench(mat), make_bush(mat)
    hub_only = "--hub-only" in args  # ne refait que la ville
    if "--no-bake" not in args and not hub_only:
        for i, (obj, name) in enumerate(((tree, "tree_paint"), (rock, "rock_paint"), (bench, "workbench_paint"),
                                         (bush, "bush_paint"))):
            obj.location.x = -200 - i * 20  # isolés pendant la cuisson
            vlib.painted_bake([obj], name, size=1024, height=3.8 if obj is tree else 1.6, ao_dist=0.5)
            obj.location.x = 0
    for obj, fn in ((tree, "tree.glb"), (rock, "rock.glb"), (bench, "workbench.glb"), (bush, "bush.glb")):
        if hub_only:
            continue
        vlib.export_glb([obj], fn)
        print(f"[Vaelmyr] {fn}: {len(obj.data.polygons)} faces")
    extras = [(make_fiber(mat), "fiber"), (make_fishing_hole(mat), "fishing_hole"), (make_crystal(mat), "crystal"),
              (make_signpost(mat), "signpost")]
    for i, (obj, name) in enumerate(extras):
        if hub_only:
            obj.hide_render = True
            continue
        if "--no-bake" not in args:
            obj.location.x = -300 - i * 20
            vlib.painted_bake([obj], name + "_paint", size=1024, height=2.0, ao_dist=0.4)
            obj.location.x = 0
        vlib.export_glb([obj], name + ".glb")
        obj.hide_render = True
        print(f"[Vaelmyr] {name}.glb: {len(obj.data.polygons)} faces")
    hub = build_hub(mat, tree)
    if "--no-bake" not in args:
        bake_hub()
    vlib.export_glb(hub, "hub.glb")
    print(f"[Vaelmyr] hub.glb: {len(hub)} objets")

    if "--hub-preview" in args:
        for o in (rock, bench):
            o.hide_render = True
        tree.location = (40, 40, 0)
        for o in bpy.data.collections["Protos"].objects:
            o.hide_render = True
        for o in hub:
            if o.name.endswith("-colonly"):
                o.hide_render = True
        vlib.preview_setup(args[args.index("--hub-preview") + 1], (0, -30, 30), (0, 2, 0),
                           res=(1600, 1100), lens=32, ground=120)
        bpy.ops.render.render(write_still=True)
    elif "--preview" in args:
        for i, obj in enumerate((tree, rock, bench)):
            obj.location.x = (i - 1) * 3.2
        for o in list(bpy.data.collections["Hub"].objects) + list(bpy.data.collections["Protos"].objects):
            o.hide_render = True
        vlib.preview_setup(args[args.index("--preview") + 1], (0, -11.5, 8), (0, 0, 1.4))
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
