"""Les six héros jouables de Vaelmyr, avec squelette, animations et texture « peinte » cuite.

Usage : blender --background --factory-startup --python tools/blender/build_character.py
        -- --class gardien|pretre|archer|mage|berserker|assassin|all
           [--no-bake] [--preview chemin.png [--pose idle|run|work|select] [--frame N]]

Sorties : assets/models/characters/<classe>.glb
Le personnage regarde vers +Y dans Blender (soit -Z dans Godot). Tous partagent le même
squelette, donc les mêmes animations. Chaque pièce suit un seul os (skinning rigide).
Objets : « Body » (corps et tenue), « Weapon » (main droite), « Offhand » (main gauche,
optionnel). Le jeu affiche les armes quand une arme est équipée.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402
from vlib import box, paint  # noqa: E402

# --- Formes de base plus fines (refonte des héros) -----------------------------------
# Les cylindres à 6-8 côtés passent à 10-12 côtés, les boîtes arrondies sont subdivisées
# en 3x3 par face : silhouettes plus rondes, sans perdre le style low-poly (les pointes
# à 3-5 côtés restent facettées).


def _segs(segs):
    return {6: 10, 7: 10, 8: 12}.get(segs, segs)


def cyl(bm, r1, r2, depth, segs=8, loc=(0, 0, 0), color=None, rot=(0, 0, 0), matrix=None):
    return vlib.cyl(bm, r1, r2, depth, _segs(segs), loc, color, rot, matrix)


def limb(bm, a, b, r1, r2, segs=6, color=None):
    return vlib.limb(bm, a, b, r1, r2, _segs(segs), color)


def rounded_box(bm, size, loc=(0, 0, 0), color=None, roundness=0.35, rot=(0, 0, 0), n=3):
    """Cube subdivisé (n x n par face) puis arrondi vers une sphère."""
    grid = {}

    def vert(p):
        if p not in grid:
            co = Vector(p) / n * 2.0
            grid[p] = bm.verts.new(co.lerp(co.normalized() * math.sqrt(3) * 0.82, roundness))
        return grid[p]

    half = n / 2.0
    steps = [i - half for i in range(n + 1)]
    for axis in range(3):
        for sign in (-1, 1):
            a, b = [i for i in range(3) if i != axis]
            for i in range(n):
                for j in range(n):
                    quad = []
                    for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        q = [0.0, 0.0, 0.0]
                        q[axis], q[a], q[b] = sign * half, steps[i + di], steps[j + dj]
                        quad.append(vert(tuple(q)))
                    if sign < 0:
                        quad.reverse()
                    bm.faces.new(quad)
    verts = list(grid.values())
    return vlib._finish(bm, verts, color, vlib.xf(loc, rot, (size[0] / 2, size[1] / 2, size[2] / 2)))

FPS = 30
OUT_DIR = os.path.join(vlib.MODELS_DIR, "characters")
CLASSES = ["gardien", "pretre", "archer", "mage", "berserker", "assassin"]

BONES = {
    "hips": ((0, 0, 0.92), (0, 0, 1.02), None),
    "spine": ((0, 0, 1.02), (0, 0, 1.36), "hips"),
    "head": ((0, 0, 1.40), (0, 0, 1.80), "spine"),
    "upper_arm.L": ((0.26, 0, 1.33), (0.29, 0, 1.06), "spine"),
    "forearm.L": ((0.29, 0, 1.06), (0.31, 0, 0.80), "upper_arm.L"),
    "upper_arm.R": ((-0.26, 0, 1.33), (-0.29, 0, 1.06), "spine"),
    "forearm.R": ((-0.29, 0, 1.06), (-0.31, 0, 0.80), "upper_arm.R"),
    "thigh.L": ((0.11, 0, 0.90), (0.11, 0, 0.50), "hips"),
    "shin.L": ((0.11, 0, 0.50), (0.11, 0, 0.10), "thigh.L"),
    "thigh.R": ((-0.11, 0, 0.90), (-0.11, 0, 0.50), "hips"),
    "shin.R": ((-0.11, 0, 0.50), (-0.11, 0, 0.10), "thigh.R"),
    "cape": ((0, -0.15, 1.34), (0, -0.22, 0.75), "spine"),
}
GROUPS = list(BONES.keys())
HAND_Z = 0.78
HAND_X = 0.315
STAFF_TILT = -48.0  # degrés : compense le bras levé de la pose « tenir le bâton »


class Skinned:
    def __init__(self):
        self.bm = bmesh.new()
        self.dl = self.bm.verts.layers.deform.verify()

    def bind(self, result, bone):
        verts = result[0] if isinstance(result, tuple) else result
        gi = GROUPS.index(bone)
        for v in verts:
            v[self.dl][gi] = 1.0
        return verts


# --- Petites formes ----------------------------------------------------------

def slab(bm, pts, thickness, plane="YZ", center=(0, 0, 0), front="steel", rim="steel_dark"):
    """Plaque épaisse à partir d'un contour 2D (bouclier, lame de hache…).
    plane YZ : le contour est en (y, z), l'épaisseur selon X. plane XZ : (x, z), épaisseur Y."""
    cx, cy, cz = center
    h = thickness / 2

    def p3(u, v, w):
        return (cx + w, cy + u, cz + v) if plane == "YZ" else (cx + u, cy + w, cz + v)

    a = [bm.verts.new(p3(u, v, h)) for u, v in pts]
    b = [bm.verts.new(p3(u, v, -h)) for u, v in pts]
    fa = bm.faces.new(a)
    fb = bm.faces.new(list(reversed(b)))
    n = len(pts)
    sides = [bm.faces.new((a[i], b[i], b[(i + 1) % n], a[(i + 1) % n])) for i in range(n)]
    paint(bm, [fa, fb], front)
    paint(bm, sides, rim)
    return a + b


def ico(bm, r, loc, color, subdiv=1):
    verts = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)["verts"]
    bmesh.ops.translate(bm, verts=verts, vec=loc)
    paint(bm, vlib.faces_of(verts), color)
    return verts


# --- Corps de base -----------------------------------------------------------

def legs(sk, pants, boots, thick=1.0, cuff=None, greaves=None):
    bm = sk.bm
    for side, s in (("L", 1), ("R", -1)):
        x = 0.11 * s
        sk.bind(rounded_box(bm, (0.15 * thick, 0.27, 0.13), (x, 0.04, 0.075), boots, roundness=0.3), f"shin.{side}")
        sk.bind(box(bm, (0.16 * thick, 0.29, 0.035), (x, 0.045, 0.018), "leather_dark"), f"shin.{side}")  # semelle
        sk.bind(rounded_box(bm, (0.13 * thick, 0.09, 0.08), (x, 0.15, 0.07), boots, roundness=0.5), f"shin.{side}")
        sk.bind(cyl(bm, 0.085 * thick, 0.09 * thick, 0.14, 6, (x, 0, 0.11), boots), f"shin.{side}")
        if cuff:
            sk.bind(cyl(bm, 0.1 * thick, 0.105 * thick, 0.07, 6, (x, 0, 0.24), cuff), f"shin.{side}")
        sk.bind(limb(bm, (x, 0, 0.22), (x, 0, 0.53), 0.07 * thick, 0.08 * thick, 6, pants), f"shin.{side}")
        if greaves:
            sk.bind(limb(bm, (x, 0.012, 0.22), (x, 0.012, 0.5), 0.078 * thick, 0.088 * thick, 6, greaves),
                    f"shin.{side}")
            sk.bind(rounded_box(bm, (0.13, 0.12, 0.1), (x, 0.05, 0.52), greaves), f"shin.{side}")
        sk.bind(limb(bm, (x, 0, 0.5), (x * 1.04, 0, 0.92), 0.085 * thick, 0.105 * thick, 6, pants),
                f"thigh.{side}")


def arms(sk, sleeve, skin, bracer=None, thick=1.0, shoulder=None, shoulder_size=(0.17, 0.17, 0.14),
         wide_sleeve=None, glove=None):
    bm = sk.bm
    for side, s in (("L", 1), ("R", -1)):
        if shoulder:
            sk.bind(rounded_box(bm, shoulder_size, (0.25 * s, 0, 1.33), shoulder), "spine")
        sk.bind(limb(bm, (0.26 * s, 0, 1.31), (0.29 * s, 0, 1.05), 0.066 * thick, 0.06 * thick, 6, sleeve),
                f"upper_arm.{side}")
        sk.bind(limb(bm, (0.29 * s, 0, 1.07), (0.31 * s, 0, 0.84), 0.055 * thick, 0.05 * thick, 6, skin),
                f"forearm.{side}")
        if wide_sleeve:
            sk.bind(limb(bm, (0.29 * s, 0, 1.09), (0.315 * s, 0, 0.87), 0.075, 0.13, 7, wide_sleeve),
                    f"forearm.{side}")
        elif bracer:
            sk.bind(limb(bm, (0.293 * s, 0, 1.0), (0.31 * s, 0, 0.86), 0.066 * thick, 0.062 * thick, 6, bracer),
                    f"forearm.{side}")
        sk.bind(rounded_box(bm, (0.1 * thick, 0.11, 0.12), (HAND_X * s, 0.01, HAND_Z), glove or skin, roundness=0.45),
                f"forearm.{side}")
        sk.bind(rounded_box(bm, (0.035, 0.05, 0.06), (HAND_X * s - 0.045 * s, 0.05, HAND_Z + 0.02), glove or skin,
                            roundness=0.5), f"forearm.{side}")  # pouce


def torso(sk, color, pants, belt, buckle="gold", width=1.0, skirt=None, skirt_len=0.17, trim=None):
    bm = sk.bm
    sk.bind(rounded_box(bm, (0.36 * width, 0.25, 0.2), (0, 0, 0.93), pants), "hips")
    if skirt:
        bottom = 0.92 - skirt_len
        sk.bind(cyl(bm, 0.22 * width + skirt_len * 0.12, 0.2 * width, skirt_len, 8, (0, 0, bottom), skirt), "hips")
        if trim:
            sk.bind(cyl(bm, 0.225 * width + skirt_len * 0.12, 0.222 * width + skirt_len * 0.11, 0.05, 8,
                        (0, 0, bottom), trim), "hips")
    sk.bind(box(bm, (0.41 * width, 0.28, 0.07), (0, 0, 1.0), belt), "hips")
    sk.bind(box(bm, (0.08, 0.03, 0.06), (0, 0.145, 1.0), buckle), "hips")
    sk.bind(rounded_box(bm, (0.40 * width, 0.26, 0.22), (0, 0, 1.1), color, roundness=0.3), "spine")  # taille
    sk.bind(rounded_box(bm, (0.46 * width, 0.3, 0.28), (0, 0.005, 1.25), color, roundness=0.4), "spine")  # poitrine
    sk.bind(cyl(bm, 0.11, 0.1, 0.06, 8, (0, 0, 1.37), color), "spine")


def head(sk, skin="skin", hair="hair", style="short", brows=None, eyes=True, ears=True):
    bm = sk.bm
    sk.bind(cyl(bm, 0.06, 0.06, 0.1, 6, (0, 0, 1.37), skin), "head")
    sk.bind(rounded_box(bm, (0.34, 0.32, 0.34), (0, 0, 1.6), skin), "head")
    if eyes:
        sk.bind(rounded_box(bm, (0.05, 0.06, 0.07), (0, 0.17, 1.575), skin, roundness=0.5), "head")  # nez
        sk.bind(box(bm, (0.08, 0.015, 0.018), (0, 0.163, 1.515), "lips"), "head")  # bouche
        for s in (1, -1):
            sk.bind(box(bm, (0.06, 0.012, 0.06), (0.078 * s, 0.161, 1.605), "eye_white"), "head")
            sk.bind(box(bm, (0.032, 0.02, 0.05), (0.072 * s, 0.166, 1.6), "eye"), "head")
            sk.bind(box(bm, (0.08, 0.02, 0.022), (0.078 * s, 0.163, 1.68), brows or hair, rot=(0, 0.12 * s, 0)),
                    "head")
    if ears:
        for s in (1, -1):
            sk.bind(box(bm, (0.04, 0.07, 0.09), (0.175 * s, 0.0, 1.585), skin), "head")
        sk.bind(box(bm, (0.05, 0.05, 0.07), (0, 0.172, 1.545), skin), "head")
    if style in ("short", "long"):
        sk.bind(rounded_box(bm, (0.37, 0.35, 0.18), (0, -0.015, 1.725), hair, roundness=0.5), "head")
        sk.bind(rounded_box(bm, (0.36, 0.13, 0.26), (0, -0.115, 1.6), hair), "head")
        sk.bind(box(bm, (0.31, 0.06, 0.07), (0, 0.15, 1.705), hair, rot=(0.25, 0, 0)), "head")
    if style == "long":
        sk.bind(rounded_box(bm, (0.36, 0.12, 0.38), (0, -0.13, 1.45), hair), "head")
        for s in (1, -1):
            sk.bind(box(bm, (0.06, 0.1, 0.28), (0.17 * s, 0.02, 1.5), hair), "head")


def beard(sk, color, long=False):
    bm = sk.bm
    sk.bind(rounded_box(bm, (0.3, 0.12, 0.18 if not long else 0.34), (0, 0.13, 1.5 if not long else 1.42),
                        color), "head")
    sk.bind(box(bm, (0.2, 0.04, 0.04), (0, 0.18, 1.53), color), "head")  # moustache


def cape(sk, outer, inner, length=0.68, width=1.0):
    bm = sk.bm
    tw, bw = 0.19 * width, 0.27 * width
    bot = 1.36 - length
    pts = [(-tw, -0.15, 1.36), (tw, -0.15, 1.36), (bw, -0.15 - length * 0.18, bot), (-bw, -0.15 - length * 0.18, bot)]
    t = 0.035
    o = [bm.verts.new((x, y - t, z)) for x, y, z in pts]
    i = [bm.verts.new(p) for p in pts]
    fo = bm.faces.new((o[0], o[3], o[2], o[1]))
    fi = bm.faces.new((i[0], i[1], i[2], i[3]))
    sides = [bm.faces.new((o[k], o[(k + 1) % 4], i[(k + 1) % 4], i[k])) for k in range(4)]
    paint(bm, [fo], outer)
    paint(bm, [fi] + sides, inner)
    sk.bind(o + i, "cape")


def hood(sk, color, dark, pointy=True):
    bm = sk.bm
    sk.bind(rounded_box(bm, (0.43, 0.4, 0.45), (0, -0.085, 1.65), color, roundness=0.45), "head")
    sk.bind(box(bm, (0.38, 0.04, 0.05), (0, 0.11, 1.84), dark), "head")
    if pointy:
        sk.bind(cyl(bm, 0.11, 0.0, 0.25, 5, (0, -0.2, 1.72), color, rot=(-1.9, 0, 0)), "head")
    sk.bind(cyl(bm, 0.26, 0.2, 0.12, 8, (0, -0.02, 1.33), color), "spine")  # col du capuchon


def robe(sk, color, trim, width=1.0):
    """Longue robe jusqu'aux chevilles (suit le bassin)."""
    bm = sk.bm
    sk.bind(cyl(bm, 0.33 * width, 0.21 * width, 0.78, 8, (0, 0, 0.14), color), "hips")
    sk.bind(cyl(bm, 0.335 * width, 0.33 * width, 0.06, 8, (0, 0, 0.13), trim), "hips")
    sk.bind(box(bm, (0.12, 0.05, 0.7), (0, 0.23 * width, 0.5), trim, rot=(0.15, 0, 0)), "hips")


# --- Armes ---------------------------------------------------------------------

def sword(sk, bone="forearm.R", s=-1, length=0.62, blade="steel", guard="gold_dark"):
    bm = sk.bm
    hx = HAND_X * s
    sk.bind(box(bm, (0.035, 0.16, 0.035), (hx, 0.01, HAND_Z), "leather"), bone)
    sk.bind(box(bm, (0.05, 0.05, 0.05), (hx, -0.09, HAND_Z), "gold"), bone)
    sk.bind(box(bm, (0.05, 0.04, 0.22), (hx, 0.11, HAND_Z), guard), bone)
    v, _ = box(bm, (0.02, length, 0.075), (hx, 0.13 + length / 2, HAND_Z), blade)
    for vert in v:
        if vert.co.y > 0.13 + length * 0.8:
            vert.co.z = HAND_Z + (vert.co.z - HAND_Z) * 0.2
    sk.bind(v, bone)


def dagger(sk, bone, s):
    bm = sk.bm
    hx = HAND_X * s
    sk.bind(box(bm, (0.035, 0.13, 0.035), (hx, 0.01, HAND_Z), "shadow_light"), bone)
    sk.bind(box(bm, (0.04, 0.035, 0.16), (hx, 0.09, HAND_Z), "steel_dark"), bone)
    v, _ = box(bm, (0.018, 0.32, 0.06), (hx, 0.26, HAND_Z + 0.01), "steel")
    for vert in v:
        if vert.co.y > 0.36:
            vert.co.z = HAND_Z + 0.04
    sk.bind(v, bone)


def kite_shield(sk):
    bm = sk.bm
    pts = [(-0.26, 0.33), (0.26, 0.33), (0.27, -0.05), (0.0, -0.42), (-0.27, -0.05)]
    c = (HAND_X + 0.11, 0.02, 0.96)
    sk.bind(slab(bm, pts, 0.05, "YZ", c, "royal", "steel"), "forearm.L")
    inner = [(u * 0.78, v * 0.78 + 0.01) for u, v in pts]
    sk.bind(slab(bm, inner, 0.02, "YZ", (c[0] + 0.03, c[1], c[2]), "royal", "royal_dark"), "forearm.L")
    sk.bind(box(bm, (0.02, 0.08, 0.42), (c[0] + 0.045, c[1], c[2] - 0.02), "gold"), "forearm.L")
    sk.bind(box(bm, (0.02, 0.3, 0.08), (c[0] + 0.045, c[1], c[2] + 0.08), "gold"), "forearm.L")
    sk.bind(ico(bm, 0.04, (c[0] + 0.055, c[1], c[2] + 0.08), "gold_dark", 1), "forearm.L")


def staff(sk, top="holy"):
    bm = sk.bm
    hx = -HAND_X
    y = 0.03
    first = len(bm.verts)
    sk.bind(limb(bm, (hx, y, 0.06), (hx, y, 1.86), 0.025, 0.03, 6, "wood_light" if top == "holy" else "bark"),
            "forearm.R")
    sk.bind(cyl(bm, 0.038, 0.038, 0.12, 6, (hx, y, HAND_Z - 0.06), "leather"), "forearm.R")
    if top == "holy":
        for k in range(10):
            a = k / 10 * math.tau
            sk.bind(box(bm, (0.035, 0.06, 0.035), (hx, y + math.cos(a) * 0.14, 2.0 + math.sin(a) * 0.14),
                        "gold", rot=(-a, 0, 0)), "forearm.R")
        sk.bind(ico(bm, 0.07, (hx, y, 2.0), "holy", 1), "forearm.R")
        for a in (0, math.pi / 2):
            sk.bind(box(bm, (0.02, 0.03, 0.2), (hx, y, 2.0), "holy", rot=(a, 0, 0)), "forearm.R")
    else:
        for k in range(3):
            a = k / 3 * math.tau
            p = Vector((hx + math.cos(a) * 0.09, y + math.sin(a) * 0.09, 2.02))
            sk.bind(limb(bm, (hx, y, 1.82), p, 0.028, 0.012, 5, "bark_dark"), "forearm.R")
        sk.bind(ico(bm, 0.1, (hx, y, 1.98), "crystal", 1), "forearm.R")
    # Le bras qui tient le bâton est levé vers l'avant dans la pose de repos du jeu (idle) :
    # on incline le bâton vers l'arrière autour de la main pour qu'il se tienne droit en jeu.
    bm.verts.ensure_lookup_table()
    bmesh.ops.rotate(bm, verts=list(bm.verts[first:]), cent=(hx, y, HAND_Z),
                     matrix=Matrix.Rotation(math.radians(STAFF_TILT), 3, "X"))


def bow(sk):
    bm = sk.bm
    hx, hz = HAND_X, HAND_Z
    pts = []
    for k in range(9):
        t = -1 + k / 4
        pts.append(Vector((hx, 0.08 - 0.14 * t * t, hz + 0.62 * t)))
    for k in range(8):
        r = 0.032 if 2 <= k <= 5 else 0.022
        sk.bind(limb(bm, pts[k], pts[k + 1], r, r, 5, "wood_light" if k in (3, 4) else "plank_dark"), "forearm.L")
    sk.bind(box(bm, (0.045, 0.05, 0.14), (hx, 0.08, hz), "leather"), "forearm.L")
    sk.bind(limb(bm, pts[0], pts[8], 0.006, 0.006, 4, "cloth_white"), "forearm.L")


def quiver(sk):
    bm = sk.bm
    a, b = Vector((0.1, -0.19, 0.92)), Vector((-0.12, -0.22, 1.45))
    sk.bind(limb(bm, a, b, 0.07, 0.075, 7, "leather"), "spine")
    for k in range(4):
        off = Vector(((k - 1.5) * 0.025, (k % 2) * 0.02, 0))
        tip = b + (b - a).normalized() * 0.18 + off
        sk.bind(limb(bm, b + off, tip, 0.008, 0.008, 4, "wood_light"), "spine")
        sk.bind(box(bm, (0.01, 0.05, 0.07), tip, "cloth" if k % 2 else "cloth_white"), "spine")
    sk.bind(limb(bm, (0.19, 0.12, 1.33), (-0.19, -0.14, 0.98), 0.02, 0.02, 4, "belt"), "spine")


def axe(sk):
    bm = sk.bm
    hx, y = -HAND_X, 0.03
    sk.bind(limb(bm, (hx, y, 0.3), (hx, y, 1.72), 0.03, 0.032, 6, "bark"), "forearm.R")
    for z in (HAND_Z - 0.04, 1.05):
        sk.bind(cyl(bm, 0.04, 0.04, 0.08, 6, (hx, y, z), "leather"), "forearm.R")
    blade = [(0.04, 0.14), (0.3, 0.24), (0.36, 0.0), (0.3, -0.24), (0.04, -0.12)]
    sk.bind(slab(bm, blade, 0.04, "YZ", (hx, y, 1.56), "steel", "steel_dark"), "forearm.R")
    sk.bind(slab(bm, [(-u, v) for u, v in reversed(blade)], 0.04, "YZ", (hx, y, 1.56), "steel", "steel_dark"),
            "forearm.R")
    sk.bind(box(bm, (0.07, 0.1, 0.3), (hx, y, 1.56), "metal_dark"), "forearm.R")
    sk.bind(cyl(bm, 0.035, 0.0, 0.12, 5, (hx, y, 1.72), "steel_dark"), "forearm.R")


def mana_orb(sk):
    """Orbe de mana du mage : sphère de cristal qui flotte au-dessus de la main gauche, deux anneaux d'or."""
    bm = sk.bm
    c = Vector((HAND_X + 0.04, 0.14, HAND_Z + 0.3))
    b = "forearm.L"
    sk.bind(ico(bm, 0.1, c, "crystal", 2), b)
    sk.bind(ico(bm, 0.05, c + Vector((0.0, 0.02, 0.0)), "mana_core", 1), b)
    for k in range(24):
        a = k / 24 * math.tau
        sk.bind(box(bm, (0.016, 0.045, 0.016), c + Vector((math.cos(a) * 0.15, math.sin(a) * 0.15, 0)), "gold",
                    rot=(0, 0, a)), b)
        sk.bind(box(bm, (0.012, 0.012, 0.04), c + Vector((math.cos(a) * 0.13, 0, math.sin(a) * 0.13)), "nebula_light",
                    rot=(0, -a, 0)), b)
    for k in range(3):
        a = k / 3 * math.tau + 0.4
        sk.bind(ico(bm, 0.022, c + Vector((math.cos(a) * 0.2, math.sin(a) * 0.2, 0.04)), "crystal", 1), b)


def relic(sk):
    """Reliquaire du prêtre : lanterne d'or qui pend à une chaîne, cœur de lumière."""
    bm = sk.bm
    top = Vector((HAND_X + 0.03, 0.06, HAND_Z - 0.06))
    c = top + Vector((0, 0, -0.2))
    b = "forearm.L"
    sk.bind(vlib.limb(bm, top, c + Vector((0, 0, 0.1)), 0.008, 0.008, 4, "gold"), b)
    sk.bind(cyl(bm, 0.07, 0.08, 0.03, 6, c + Vector((0, 0, 0.09)), "gold"), b)
    sk.bind(cyl(bm, 0.08, 0.06, 0.03, 6, c + Vector((0, 0, -0.1)), "gold"), b)
    for k in range(6):
        a = k / 6 * math.tau
        sk.bind(box(bm, (0.014, 0.014, 0.18), c + Vector((math.cos(a) * 0.07, math.sin(a) * 0.07, 0)), "gold_dark"), b)
    sk.bind(ico(bm, 0.055, c, "holy", 2), b)
    sk.bind(cyl(bm, 0.03, 0.0, 0.08, 4, c + Vector((0, 0, 0.13)), "gold"), b)
    sk.bind(box(bm, (0.015, 0.015, 0.08), c + Vector((0, 0, -0.17)), "gold"), b)


def rage_bracer(sk):
    """Brassard de rage du berserker : cuir épais, fourrure et pointes d'acier."""
    bm = sk.bm
    b = "forearm.L"
    sk.bind(limb(bm, (0.293, 0, 1.0), (0.31, 0, 0.84), 0.085, 0.08, 8, "leather_dark"), b)
    sk.bind(cyl(bm, 0.1, 0.095, 0.05, 8, (0.296, 0, 1.0), "fur"), b)
    for k in range(4):
        a = k / 4 * math.tau + 0.4
        d = Vector((math.cos(a), math.sin(a), 0))
        base = Vector((0.302, 0, 0.92)) + d * 0.08
        sk.bind(vlib.limb(bm, base, base + d * 0.08, 0.025, 0.0, 4, "steel"), b)
    sk.bind(rounded_box(bm, (0.04, 0.16, 0.12), (0.39, 0, 0.92), "steel_dark", roundness=0.3), b)
    sk.bind(ico(bm, 0.03, (0.415, 0, 0.92), "blood", 1), b)


OFFHAND_GEAR = {"mage": mana_orb, "pretre": relic, "berserker": rage_bracer, "archer": quiver}


# --- Les six classes ---------------------------------------------------------

def build_gardien(body, weapon, offhand):
    legs(body, "steel_dark", "steel", greaves="steel")
    torso(body, "steel", "steel_dark", "belt", skirt="royal", skirt_len=0.26, trim="gold", width=1.08)
    bm = body.bm
    body.bind(box(bm, (0.24, 0.04, 0.5), (0, 0.15, 1.05), "royal"), "spine")  # tabard
    body.bind(box(bm, (0.1, 0.05, 0.1), (0, 0.17, 1.22), "gold", rot=(0, math.pi / 4, 0)), "spine")
    arms(body, "royal_dark", "steel_dark", bracer="steel", thick=1.08, shoulder="steel",
         shoulder_size=(0.24, 0.25, 0.16), glove="steel_dark")
    for s in (1, -1):
        body.bind(box(bm, (0.2, 0.22, 0.03), (0.27 * s, 0, 1.42), "gold"), "spine")
    head(body, "skin", "hair", "none", eyes=False, ears=False)
    body.bind(rounded_box(bm, (0.41, 0.41, 0.43), (0, 0.0, 1.63), "steel", roundness=0.3), "head")
    body.bind(box(bm, (0.32, 0.06, 0.055), (0, 0.19, 1.63), "shadow"), "head")  # visière
    for k in range(3):
        body.bind(box(bm, (0.025, 0.05, 0.1), (-0.05 + k * 0.05, 0.19, 1.52), "shadow"), "head")
    body.bind(box(bm, (0.05, 0.05, 0.36), (0, 0.2, 1.6), "steel_dark"), "head")  # arête
    body.bind(box(bm, (0.07, 0.36, 0.16), (0, -0.03, 1.88), "blood"), "head")  # plumet
    body.bind(box(bm, (0.08, 0.12, 0.2), (0, -0.2, 1.8), "blood", rot=(0.5, 0, 0)), "head")
    cape(body, "royal", "royal_dark", length=0.85)
    sword_of(weapon, "steel", "gold_dark", "royal", gem="gold")
    kite_shield(offhand)


def build_pretre(body, weapon, offhand):
    legs(body, "robe_shade", "leather")
    robe(body, "robe_white", "gold")
    torso(body, "robe_white", "robe_white", "gold", buckle="holy")
    bm = body.bm
    for s in (1, -1):  # étole
        body.bind(box(bm, (0.07, 0.03, 0.42), (0.09 * s, 0.145, 1.17), "gold"), "spine")
    body.bind(box(bm, (0.12, 0.04, 0.04), (0, 0.16, 1.25), "holy"), "spine")
    body.bind(box(bm, (0.04, 0.04, 0.14), (0, 0.16, 1.25), "holy"), "spine")
    arms(body, "robe_white", "skin", wide_sleeve="robe_shade")
    body.bind(rounded_box(bm, (0.48, 0.34, 0.14), (0, -0.01, 1.36), "gold"), "spine")  # camail doré
    head(body, "skin", "hair_blond", "long")
    cape(body, "robe_shade", "robe_white", length=0.95, width=1.1)
    body.bind(box(bm, (0.14, 0.1, 0.18), (-0.2, 0.06, 0.88), "blood"), "hips")  # livre de prières
    body.bind(box(bm, (0.15, 0.08, 0.02), (-0.2, 0.06, 0.98), "gold"), "hips")
    staff_of(weapon, "wood_light", "sun", "holy", "gold")


def build_archer(body, weapon, offhand):
    legs(body, "pants", "leather", cuff="forest_dark")
    torso(body, "leather", "pants", "belt", skirt="forest", skirt_len=0.22, trim="forest_dark")
    bm = body.bm
    body.bind(box(bm, (0.3, 0.04, 0.3), (0, 0.14, 1.17), "forest"), "spine")
    arms(body, "forest_dark", "skin", bracer="leather", glove="leather")
    head(body, "skin", "hair_blond", "short")
    hood(body, "forest", "forest_dark")
    cape(body, "forest", "forest_dark", length=0.6, width=0.95)
    body.bind(box(bm, (0.1, 0.06, 0.12), (0.18, 0.1, 0.93), "leather"), "hips")
    bow_of(weapon, "plank_dark", "leather", "wood_light", "forest", "feather")


def build_mage(body, weapon, offhand):
    legs(body, "purple_dark", "boots")
    robe(body, "purple", "gold")
    torso(body, "purple", "purple_dark", "gold", buckle="crystal")
    bm = body.bm
    body.bind(box(bm, (0.08, 0.04, 0.4), (0, 0.145, 1.17), "gold"), "spine")
    arms(body, "purple", "skin", wide_sleeve="purple_dark")
    head(body, "skin", "hair_white", "long", brows="hair_white")
    beard(body, "hair_white", long=True)
    body.bind(cyl(bm, 0.34, 0.33, 0.04, 10, (0, 0, 1.73), "purple_dark"), "head")
    body.bind(cyl(bm, 0.2, 0.18, 0.06, 8, (0, 0, 1.76), "gold"), "head")
    v, _ = cyl(bm, 0.19, 0.0, 0.5, 8, (0, 0, 1.77), "purple")
    for vert in v:  # pointe du chapeau penchée vers l'arrière
        k = max(0.0, vert.co.z - 1.9) / 0.4
        vert.co.y -= 0.22 * k * k
    body.bind(v, "head")
    cape(body, "purple_dark", "purple", length=0.9, width=1.05)
    body.bind(box(bm, (0.1, 0.07, 0.12), (0.2, 0.08, 0.9), "leather"), "hips")
    body.bind(ico(bm, 0.035, (0.2, 0.12, 0.85), "crystal", 1), "hips")
    staff_of(weapon, "bark_dark", "frostshard", "crystal", "steel")


def build_berserker(body, weapon, offhand):
    legs(body, "leather", "fur_dark", thick=1.15, cuff="fur")
    torso(body, "skin_tan", "leather", "belt", buckle="steel", width=1.2, skirt="fur_dark", skirt_len=0.2)
    bm = body.bm
    for s in (1, -1):  # peintures de guerre
        body.bind(box(bm, (0.04, 0.02, 0.16), (0.1 * s, 0.142, 1.22), "warpaint", rot=(0, 0.3 * s, 0)), "spine")
    body.bind(limb(bm, (0.24, 0.14, 1.36), (-0.22, 0.14, 1.02), 0.025, 0.025, 4, "belt"), "spine")
    arms(body, "skin_tan", "skin_tan", bracer="leather", thick=1.3, shoulder="fur", shoulder_size=(0.3, 0.3, 0.2),
         glove="skin_tan")
    body.bind(rounded_box(bm, (0.62, 0.4, 0.18), (0, -0.04, 1.39), "fur", roundness=0.5), "spine")
    head(body, "skin_tan", "beard", "long", brows="beard")
    beard(body, "beard", long=True)
    body.bind(box(bm, (0.07, 0.05, 0.16), (0, 0.17, 1.28), "beard"), "head")  # tresse
    body.bind(box(bm, (0.04, 0.04, 0.04), (0, 0.17, 1.2), "steel"), "head")
    body.bind(rounded_box(bm, (0.38, 0.37, 0.18), (0, -0.01, 1.74), "steel_dark"), "head")
    body.bind(box(bm, (0.04, 0.04, 0.14), (0, 0.19, 1.66), "steel_dark"), "head")
    for s in (1, -1):
        body.bind(limb(bm, (0.17 * s, 0, 1.76), (0.27 * s, 0.04, 1.88), 0.055, 0.04, 6, "horn"), "head")
        body.bind(limb(bm, (0.27 * s, 0.04, 1.88), (0.29 * s, 0.1, 2.02), 0.04, 0.008, 5, "horn"), "head")
    axe_of(weapon, "bark", "steel", "steel_dark", "metal_dark", "double")


def build_assassin(body, weapon, offhand):
    legs(body, "shadow", "shadow_light", thick=0.92)
    torso(body, "shadow_light", "shadow", "belt", buckle="steel", width=0.92, skirt="shadow", skirt_len=0.3,
          trim="blood")
    bm = body.bm
    for k in range(3):  # sangles et couteaux
        body.bind(box(bm, (0.36, 0.02, 0.03), (0, 0.13, 1.08 + k * 0.1), "belt", rot=(0, 0.4, 0)), "spine")
        body.bind(box(bm, (0.02, 0.04, 0.12), (-0.12 + k * 0.06, 0.15, 1.0), "steel"), "hips")
    arms(body, "shadow", "shadow_light", bracer="belt", thick=0.92, glove="shadow")
    head(body, "skin", "hair_black", "short", brows="hair_black")
    body.bind(rounded_box(bm, (0.36, 0.2, 0.16), (0, 0.08, 1.5), "blood"), "head")  # masque
    body.bind(box(bm, (0.08, 0.05, 0.28), (0.12, -0.16, 1.36), "blood", rot=(0.4, 0, 0.3)), "head")
    hood(body, "shadow", "shadow_light", pointy=True)
    cape(body, "shadow", "blood", length=0.78, width=0.9)
    dagger_of(weapon, "forearm.R", -1, "steel", "shadow_light", "steel_dark", curved=True)
    dagger_of(offhand, "forearm.L", 1, "steel", "shadow_light", "steel_dark", curved=True)


# --- PNJ de la ville ----------------------------------------------------------

def hammer(sk):
    bm = sk.bm
    hx = -HAND_X
    sk.bind(limb(bm, (hx, -0.02, HAND_Z - 0.08), (hx, 0.06, HAND_Z + 0.4), 0.025, 0.025, 6, "wood_light"), "forearm.R")
    sk.bind(box(bm, (0.1, 0.22, 0.1), (hx, 0.07, HAND_Z + 0.42), "metal_dark", rot=(0.2, 0, 0)), "forearm.R")


def build_artisan(body, weapon, offhand):
    legs(body, "pants", "boots", thick=1.1)
    torso(body, "cloth_white", "pants", "belt", buckle="steel", width=1.15)
    bm = body.bm
    body.bind(box(bm, (0.36, 0.05, 0.62), (0, 0.15, 1.02), "leather"), "spine")  # tablier
    body.bind(box(bm, (0.3, 0.05, 0.3), (0, 0.16, 0.8), "leather"), "hips")
    body.bind(box(bm, (0.12, 0.03, 0.1), (0.08, 0.18, 1.0), "plank_dark"), "spine")
    arms(body, "cloth_white", "skin_tan", bracer="leather", thick=1.25, glove="leather")
    head(body, "skin_tan", "hair_dark", "none", brows="hair_dark")
    beard(body, "hair_dark", long=False)
    body.bind(rounded_box(bm, (0.36, 0.34, 0.08), (0, -0.02, 1.71), "hair_dark"), "head")  # couronne de cheveux
    body.bind(box(bm, (0.36, 0.06, 0.06), (0, 0.0, 1.72), "cloth"), "head")  # bandeau
    hammer(weapon)


def build_marchand(body, weapon, offhand):
    legs(body, "pants", "boots")
    torso(body, "cloth_yellow", "pants", "belt", skirt="cloth_green", skirt_len=0.3, trim="gold", width=1.15)
    bm = body.bm
    body.bind(box(bm, (0.14, 0.08, 0.16), (-0.2, 0.08, 0.9), "leather"), "hips")
    body.bind(ico(bm, 0.05, (-0.2, 0.14, 0.86), "gold", 1), "hips")
    arms(body, "cloth_green", "skin", bracer="cloth_yellow")
    head(body, "skin", "hair", "short")
    beard(body, "hair")
    body.bind(cyl(bm, 0.3, 0.3, 0.04, 10, (0, 0, 1.74), "cloth_green"), "head")
    body.bind(cyl(bm, 0.2, 0.18, 0.16, 8, (0, 0, 1.76), "cloth_green"), "head")
    body.bind(box(bm, (0.04, 0.3, 0.06), (0.16, -0.05, 1.92), "cloth", rot=(0.6, 0, 0.2)), "head")  # plume


def build_banquier(body, weapon, offhand):
    legs(body, "royal_dark", "boots")
    robe(body, "royal", "gold")
    torso(body, "royal", "royal_dark", "gold")
    bm = body.bm
    for k in range(7):  # chaîne en or
        a = -0.9 + k * 0.3
        body.bind(box(bm, (0.04, 0.03, 0.04), (math.sin(a) * 0.17, 0.15, 1.3 - math.cos(a) * 0.12), "gold"), "spine")
    body.bind(ico(bm, 0.05, (0, 0.16, 1.15), "gold", 1), "spine")
    arms(body, "royal", "skin", wide_sleeve="royal_dark")
    head(body, "skin", "hair_white", "short")
    for s in (1, -1):  # lunettes
        body.bind(box(bm, (0.07, 0.02, 0.05), (0.075 * s, 0.175, 1.6), "gold"), "head")
    body.bind(box(bm, (0.12, 0.08, 0.02), (0.31, 0.05, HAND_Z), "robe_white"), "forearm.L")  # registre


def build_garde(body, weapon, offhand):
    legs(body, "steel_dark", "boots", greaves="steel")
    torso(body, "steel", "steel_dark", "belt", skirt="cloth", skirt_len=0.26, trim="gold", width=1.05)
    bm = body.bm
    body.bind(box(bm, (0.24, 0.04, 0.48), (0, 0.15, 1.06), "cloth"), "spine")
    body.bind(box(bm, (0.1, 0.05, 0.1), (0, 0.17, 1.22), "gold", rot=(0, math.pi / 4, 0)), "spine")
    arms(body, "cloth", "skin", bracer="steel", shoulder="steel", shoulder_size=(0.22, 0.22, 0.14), glove="steel_dark")
    head(body, "skin", "hair", "short")
    body.bind(rounded_box(bm, (0.38, 0.37, 0.2), (0, 0, 1.74), "steel"), "head")
    body.bind(cyl(bm, 0.24, 0.24, 0.03, 10, (0, 0, 1.66), "steel_dark"), "head")
    body.bind(box(bm, (0.04, 0.04, 0.12), (0, 0.19, 1.64), "steel_dark"), "head")
    hx = -HAND_X  # lance
    weapon.bind(limb(weapon.bm, (hx, 0.03, 0.05), (hx, 0.03, 2.25), 0.022, 0.022, 6, "plank_dark"), "forearm.R")
    weapon.bind(cyl(weapon.bm, 0.05, 0.0, 0.28, 4, (hx, 0.03, 2.25), "steel"), "forearm.R")
    weapon.bind(box(weapon.bm, (0.03, 0.08, 0.16), (hx, 0.07, 2.12), "cloth"), "forearm.R")
    kite_shield(offhand)


def hand_axe(sk):
    bm = sk.bm
    hx = -HAND_X
    sk.bind(limb(bm, (hx, 0.0, HAND_Z - 0.1), (hx, 0.06, HAND_Z + 0.5), 0.022, 0.024, 6, "wood_light"), "forearm.R")
    sk.bind(box(bm, (0.03, 0.2, 0.16), (hx, 0.12, HAND_Z + 0.44), "steel"), "forearm.R")


def build_bucheron(body, weapon, offhand):
    """Sven, le scieur : chemise à carreaux rouge, bonnet, grosse barbe, hachette."""
    legs(body, "pants", "boots", thick=1.15, cuff="fur")
    torso(body, "cloth", "pants", "belt", buckle="steel", width=1.2)
    bm = body.bm
    for k in range(3):
        body.bind(box(bm, (0.43 * 1.2, 0.285, 0.03), (0, 0, 1.06 + k * 0.12), "cape_dark"), "spine")
    arms(body, "cloth", "skin_tan", bracer="fur", thick=1.3, glove="leather")
    head(body, "skin_tan", "beard", "none", brows="beard")
    beard(body, "beard", long=True)
    body.bind(rounded_box(bm, (0.37, 0.36, 0.2), (0, -0.01, 1.76), "cloth_green", roundness=0.5), "head")
    body.bind(cyl(bm, 0.19, 0.19, 0.06, 8, (0, -0.01, 1.66), "cloth_white"), "head")
    body.bind(ico(bm, 0.06, (0, -0.02, 1.9), "cloth_white", 1), "head")
    hand_axe(weapon)


def build_tailleuse(body, weapon, offhand):
    """Mara, tailleuse de pierre : tablier gris, foulard, cheveux noués, maillet."""
    legs(body, "pants", "boots", thick=1.05)
    torso(body, "cloth_blue", "pants", "belt", buckle="steel", width=1.05)
    bm = body.bm
    body.bind(box(bm, (0.34, 0.05, 0.6), (0, 0.15, 1.02), "stone_dark"), "spine")
    body.bind(box(bm, (0.3, 0.05, 0.3), (0, 0.16, 0.8), "stone_dark"), "hips")
    arms(body, "cloth_blue", "skin", bracer="leather", thick=1.1, glove="leather")
    head(body, "skin", "hair_black", "short", brows="hair_black")
    body.bind(rounded_box(bm, (0.38, 0.36, 0.12), (0, -0.01, 1.76), "cloth_yellow", roundness=0.5), "head")
    body.bind(ico(bm, 0.09, (0, -0.2, 1.62), "hair_black", 1), "head")
    hammer(weapon)


def build_outilleur(body, weapon, offhand):
    """Olaf, l'outilleur : petit, trapu, lunettes de forge, gilet de cuir, clé à molette."""
    legs(body, "pants", "boots", thick=1.2)
    torso(body, "cloth_yellow", "pants", "belt", buckle="steel", width=1.25)
    bm = body.bm
    body.bind(box(bm, (0.46, 0.29, 0.38), (0, 0.0, 1.17), "leather"), "spine")
    for x in (-0.12, 0.12):
        body.bind(box(bm, (0.06, 0.04, 0.12), (x, 0.16, 1.02), "metal"), "hips")
    arms(body, "cloth_yellow", "skin", bracer="leather", thick=1.3, glove="leather")
    head(body, "skin", "hair_white", "none", brows="hair_white")
    beard(body, "hair_white", long=False)
    for sx in (1, -1):
        body.bind(cyl(bm, 0.05, 0.05, 0.04, 8, (0.075 * sx, 0.17, 1.66), "crystal", rot=(math.pi / 2, 0, 0)), "head")
    body.bind(box(bm, (0.36, 0.03, 0.04), (0, 0.16, 1.66), "leather"), "head")
    body.bind(rounded_box(bm, (0.36, 0.34, 0.1), (0, -0.01, 1.74), "hair_white"), "head")
    hx = -HAND_X
    weapon.bind(box(weapon.bm, (0.03, 0.05, 0.4), (hx, 0.04, HAND_Z + 0.12), "steel"), "forearm.R")
    weapon.bind(box(weapon.bm, (0.03, 0.14, 0.06), (hx, 0.06, HAND_Z + 0.33), "steel"), "forearm.R")


def build_tisserande(body, weapon, offhand):
    """Ysolde, tisserande et tanneuse : longue robe violette, châle, longs cheveux blonds."""
    legs(body, "pants", "boots")
    robe(body, "purple", "gold")
    torso(body, "purple", "purple_dark", "belt", buckle="gold")
    bm = body.bm
    body.bind(cyl(bm, 0.3, 0.24, 0.24, 8, (0, 0, 1.18), "cloth_white"), "spine")
    arms(body, "purple", "skin", wide_sleeve="purple_dark")
    head(body, "skin", "hair_blond", "long", brows="hair_blond")
    body.bind(cyl(bm, 0.2, 0.19, 0.05, 8, (0, -0.01, 1.77), "cloth_white"), "head")
    body.bind(box(bm, (0.14, 0.1, 0.02), (0.31, 0.05, HAND_Z), "cloth_blue"), "forearm.L")


def build_pecheur(body, weapon, offhand):
    """Nils, le pêcheur : ciré jaune, bottes hautes, chapeau de pluie, canne à pêche."""
    legs(body, "pants", "boots", thick=1.1, cuff="boots")
    torso(body, "cloth_yellow", "pants", "belt", buckle="steel", width=1.15, skirt="cloth_yellow", skirt_len=0.22)
    bm = body.bm
    for k in range(3):
        body.bind(box(bm, (0.04, 0.03, 0.04), (0, 0.15, 1.08 + k * 0.1), "metal_dark"), "spine")
    arms(body, "cloth_yellow", "skin_tan", bracer="cloth_yellow", thick=1.15)
    head(body, "skin_tan", "hair_dark", "short", brows="hair_dark")
    beard(body, "hair_dark", long=False)
    body.bind(cyl(bm, 0.3, 0.33, 0.05, 10, (0, -0.03, 1.73), "cloth_yellow"), "head")
    body.bind(cyl(bm, 0.2, 0.17, 0.14, 8, (0, -0.01, 1.75), "cloth_yellow"), "head")
    hx = -HAND_X
    weapon.bind(limb(weapon.bm, (hx, -0.05, HAND_Z - 0.15), (hx, 0.75, HAND_Z + 1.25), 0.02, 0.01, 5, "plank_dark"), "forearm.R")
    weapon.bind(limb(weapon.bm, (hx, 0.75, HAND_Z + 1.25), (hx, 0.85, HAND_Z + 0.4), 0.004, 0.004, 3, "cloth_white"), "forearm.R")
    weapon.bind(ico(weapon.bm, 0.03, (hx, 0.85, HAND_Z + 0.38), "bauble_red", 1), "forearm.R")


def build_brigand(body, weapon, offhand):
    """Brigand des collines (monstre) : capuche rouge sombre, masque, cuir usé, sabre."""
    legs(body, "pants", "boots", greaves="leather")
    torso(body, "leather", "pants", "belt", buckle="steel", skirt="blood", skirt_len=0.24, width=1.05)
    bm = body.bm
    body.bind(box(bm, (0.1, 0.03, 0.55), (0.1, 0.15, 1.15), "belt", rot=(0, 0.6, 0)), "spine")
    arms(body, "blood", "skin_tan", bracer="leather", thick=1.1, glove="hair_black")
    head(body, "skin_tan", "hair_black", "none", brows="hair_black")
    body.bind(box(bm, (0.3, 0.05, 0.12), (0, 0.16, 1.54), "shadow"), "head")
    hood(body, "blood", "shadow", pointy=False)
    cape(body, "blood", "shadow", length=0.6)
    sword(weapon, length=0.55, blade="steel_dark", guard="metal_dark")


# --- Outils de récolte (cachés en jeu, montrés pendant la récolte) ---------------

def build_tanneur(body, weapon, offhand):
    """Gunnar, le tanneur : grand tablier de cuir épais, gilet de fourrure, crâne rasé, couteau à écharner."""
    legs(body, "pants", "boots", thick=1.2, cuff="fur")
    torso(body, "cloth_green", "pants", "belt", buckle="steel", width=1.25)
    bm = body.bm
    body.bind(box(bm, (0.46, 0.3, 0.36), (0, 0.0, 1.18), "fur"), "spine")
    body.bind(box(bm, (0.38, 0.05, 0.66), (0, 0.16, 1.0), "leather"), "spine")
    body.bind(box(bm, (0.34, 0.05, 0.34), (0, 0.17, 0.78), "leather"), "hips")
    arms(body, "cloth_green", "skin_tan", bracer="leather", thick=1.35, glove="leather")
    head(body, "skin_tan", "hair_black", "none", brows="hair_black")
    beard(body, "hair_black", long=True)
    hx = -HAND_X
    weapon.bind(box(weapon.bm, (0.035, 0.13, 0.035), (hx, 0.01, HAND_Z), "plank_dark"), "forearm.R")
    weapon.bind(box(weapon.bm, (0.015, 0.26, 0.07), (hx, 0.2, HAND_Z + 0.02), "steel"), "forearm.R")


def build_alchimiste(body, weapon, offhand):
    """Elva, l'alchimiste : robe verte à fioles, chapeau pointu, longs cheveux blancs, fiole lumineuse."""
    legs(body, "pants", "boots")
    robe(body, "forest", "gold")
    torso(body, "forest", "forest_dark", "belt", buckle="gold")
    bm = body.bm
    for k, col in enumerate(("bauble_red", "bauble_blue", "crystal")):
        body.bind(cyl(bm, 0.035, 0.03, 0.1, 6, (-0.12 + k * 0.12, 0.17, 0.9), col), "hips")
    arms(body, "forest", "skin", wide_sleeve="forest_dark")
    head(body, "skin", "hair_white", "long", brows="hair_white")
    body.bind(cyl(bm, 0.3, 0.3, 0.04, 10, (0, -0.01, 1.74), "purple_dark"), "head")
    body.bind(cyl(bm, 0.18, 0.0, 0.42, 8, (0, -0.03, 1.76), "purple_dark", rot=(-0.15, 0, 0)), "head")
    body.bind(cyl(bm, 0.185, 0.17, 0.06, 8, (0, -0.02, 1.77), "gold"), "head")
    hx = -HAND_X
    weapon.bind(cyl(weapon.bm, 0.05, 0.04, 0.12, 8, (hx, 0.06, HAND_Z - 0.02), "gift_green"), "forearm.R")
    weapon.bind(cyl(weapon.bm, 0.02, 0.02, 0.06, 6, (hx, 0.06, HAND_Z + 0.1), "crystal"), "forearm.R")


TOOL_TILT = math.radians(35)  # le manche part vers l'avant et un peu vers le bas


def _tool_axis():
    return Vector((0, math.cos(TOOL_TILT), -math.sin(TOOL_TILT)))


def _along(dist, up=0.0):
    """Point à `dist` le long du manche depuis la main, décalé de `up` perpendiculairement (vers le haut du manche)."""
    d = _tool_axis()
    n = Vector((0, math.sin(TOOL_TILT), math.cos(TOOL_TILT)))
    return Vector((-HAND_X, 0.0, HAND_Z)) + d * dist + n * up


def _tool_rot():
    return (-TOOL_TILT, 0, 0)


def tool_hatchet(sk):
    bm = sk.bm
    sk.bind(limb(bm, tuple(_along(-0.08)), tuple(_along(0.5)), 0.022, 0.02, 6, "wood_light"), "forearm.R")
    sk.bind(box(bm, (0.035, 0.1, 0.2), tuple(_along(0.44, 0.06)), "steel", rot=_tool_rot()), "forearm.R")
    sk.bind(box(bm, (0.02, 0.04, 0.22), tuple(_along(0.44, 0.17)), "steel_dark", rot=_tool_rot()), "forearm.R")


def tool_pickaxe(sk):
    bm = sk.bm
    sk.bind(limb(bm, tuple(_along(-0.08)), tuple(_along(0.6)), 0.024, 0.022, 6, "plank_dark"), "forearm.R")
    head_center = _along(0.56)
    d = _tool_axis()
    n = Vector((0, math.sin(TOOL_TILT), math.cos(TOOL_TILT)))
    sk.bind(limb(bm, tuple(head_center), tuple(head_center + n * 0.26 - d * 0.08), 0.035, 0.008, 5, "steel"), "forearm.R")
    sk.bind(limb(bm, tuple(head_center), tuple(head_center - n * 0.24 - d * 0.08), 0.035, 0.008, 5, "steel"), "forearm.R")
    sk.bind(box(bm, (0.06, 0.07, 0.07), tuple(head_center), "metal_dark", rot=_tool_rot()), "forearm.R")


def tool_sickle(sk):
    bm = sk.bm
    sk.bind(limb(bm, tuple(_along(-0.06)), tuple(_along(0.16)), 0.02, 0.022, 6, "wood_light"), "forearm.R")
    prev = _along(0.16)
    for k in range(1, 7):
        a = k / 6 * math.pi * 0.95
        pt = _along(0.16 + 0.13 * math.sin(a), 0.13 * (1 - math.cos(a)))
        sk.bind(limb(bm, tuple(prev), tuple(pt), 0.012, 0.009, 4, "steel"), "forearm.R")
        prev = pt


def tool_knife(sk):
    bm = sk.bm
    sk.bind(limb(bm, tuple(_along(-0.05)), tuple(_along(0.07)), 0.018, 0.018, 6, "leather"), "forearm.R")
    v, _ = box(bm, (0.012, 0.2, 0.04), tuple(_along(0.17)), "steel", rot=_tool_rot())
    sk.bind(v, "forearm.R")


def tool_rod(sk):
    bm = sk.bm
    tip = _along(1.15, 0.35)
    sk.bind(limb(bm, tuple(_along(-0.12)), tuple(tip), 0.022, 0.008, 5, "plank_dark"), "forearm.R")
    sk.bind(limb(bm, tuple(tip), tuple(tip + Vector((0, 0.1, -1.0))), 0.004, 0.004, 3, "cloth_white"), "forearm.R")
    sk.bind(ico(bm, 0.035, tuple(tip + Vector((0, 0.1, -1.0))), "bauble_red", 1), "forearm.R")


TOOLS = {"hatchet": tool_hatchet, "pickaxe": tool_pickaxe, "sickle": tool_sickle, "knife": tool_knife, "rod": tool_rod}


def santa_body(body):
    """Tenue du Père Noël (skin) : manteau rouge bordé de fourrure blanche, grosse ceinture noire,
    bottes noires, barbe blanche et bonnet à pompon."""
    bm = body.bm
    legs(body, "cloth", "shadow", thick=1.1, cuff="cloth_white")
    torso(body, "cloth", "cloth", "shadow", buckle="gold", width=1.2, skirt="cloth", skirt_len=0.24, trim="cloth_white")
    body.bind(box(bm, (0.12, 0.05, 0.42), (0, 0.15, 1.18), "cloth_white"), "spine")  # fourrure du devant
    for z in (1.08, 1.2, 1.3):
        body.bind(box(bm, (0.04, 0.03, 0.04), (0, 0.18, z), "shadow"), "spine")  # boutons
    body.bind(cyl(bm, 0.24, 0.22, 0.08, 10, (0, 0, 1.36), "cloth_white"), "spine")  # col de fourrure
    arms(body, "cloth", "skin", bracer="cloth_white", thick=1.15, glove="shadow")
    head(body, "skin", "cloth_white", "short", brows="cloth_white")
    body.bind(ico(bm, 0.045, (0, 0.18, 1.57), "apple", 1), "head")  # nez rouge
    beard(body, "cloth_white", long=True)
    body.bind(rounded_box(bm, (0.32, 0.12, 0.2), (0, 0.15, 1.34), "cloth_white"), "head")  # bout de la barbe
    # Bonnet : bord de fourrure, cône rouge qui retombe, pompon
    body.bind(cyl(bm, 0.2, 0.2, 0.08, 10, (0, 0, 1.75), "cloth_white"), "head")
    body.bind(cyl(bm, 0.18, 0.05, 0.36, 8, (0, -0.02, 1.8), "cloth", rot=(-0.55, 0, 0)), "head")
    body.bind(ico(bm, 0.065, (0, 0.18, 2.1), "cloth_white", 1), "head")
    # Hotte de cadeaux dans le dos
    body.bind(rounded_box(bm, (0.36, 0.22, 0.4), (0, -0.25, 1.22), "leather"), "spine")
    for k, c in enumerate(("bauble_red", "gift_green", "gold")):
        body.bind(box(bm, (0.12, 0.1, 0.12), (-0.11 + k * 0.11, -0.24, 1.47 + 0.02 * k), c), "spine")


def build_joailliere(body, weapon, offhand):
    """Séraphine, la joaillière : robe prune bordée d'or, tablier de cuir à outils, chignon roux, loupe
    sur l'œil, collier de gemmes ; une gemme brillante dans la main."""
    legs(body, "pants", "boots")
    robe(body, "purple_dark", "gold")
    torso(body, "purple", "purple_dark", "leather", buckle="gold")
    bm = body.bm
    body.bind(box(bm, (0.3, 0.04, 0.42), (0, 0.17, 0.92), "leather"), "hips")  # tablier
    for k, col in enumerate(("crystal", "bauble_red", "gift_green")):
        body.bind(box(bm, (0.03, 0.03, 0.1), (-0.08 + k * 0.08, 0.2, 1.02), col), "hips")
    arms(body, "purple", "skin", bracer="gold")
    head(body, "skin", "beard", "short", brows="beard")
    body.bind(ico(bm, 0.12, (0, -0.13, 1.82), "beard", 1), "head")  # chignon
    body.bind(cyl(bm, 0.05, 0.05, 0.03, 8, (0.075, 0.18, 1.6), "gold", rot=(math.pi / 2, 0, 0)), "head")  # loupe
    body.bind(cyl(bm, 0.035, 0.035, 0.031, 8, (0.075, 0.181, 1.6), "crystal", rot=(math.pi / 2, 0, 0)), "head")
    for k, col in enumerate(("water_light", "lava", "wind", "nebula")):
        a = (k - 1.5) * 0.35
        body.bind(ico(bm, 0.03, (math.sin(a) * 0.13, 0.15 + math.cos(a) * 0.02, 1.3 - abs(k - 1.5) * 0.02), col, 1), "spine")
    hx = -HAND_X
    weapon.bind(ico(weapon.bm, 0.06, (hx, 0.08, HAND_Z + 0.04), "astral", 1), "forearm.R")


def shadow_knight_body(body):
    """Chevalier de l'Ombre (skin) : armure d'obsidienne aux liserés violets, heaume cornu aux yeux
    luisants et cape en lambeaux."""
    bm = body.bm
    legs(body, "shadow", "obsidian", thick=1.12, greaves="obsidian")
    torso(body, "obsidian", "shadow", "shadow_light", buckle="astral", width=1.14, skirt="shadow",
          skirt_len=0.28, trim="purple")
    body.bind(box(bm, (0.26, 0.05, 0.3), (0, 0.15, 1.2), "shadow_light"), "spine")  # plastron
    body.bind(box(bm, (0.08, 0.04, 0.16), (0, 0.18, 1.2), "astral", rot=(0, math.pi / 4, 0)), "spine")
    for z in (1.04, 1.12):
        body.bind(box(bm, (0.34, 0.04, 0.03), (0, 0.15, z), "purple"), "spine")
    arms(body, "shadow", "obsidian", bracer="shadow_light", thick=1.12, shoulder="obsidian",
         shoulder_size=(0.26, 0.26, 0.18), glove="obsidian")
    for s in (1, -1):
        body.bind(cyl(bm, 0.05, 0.0, 0.2, 5, (0.3 * s, 0, 1.43), "purple_dark", rot=(0, 0.5 * s, 0)), "spine")
    head(body, "skin", "hair", "none", eyes=False, ears=False)
    body.bind(rounded_box(bm, (0.42, 0.42, 0.44), (0, 0.0, 1.63), "obsidian", roundness=0.25), "head")
    body.bind(box(bm, (0.32, 0.06, 0.06), (0, 0.19, 1.63), "shadow"), "head")
    for s in (1, -1):
        body.bind(box(bm, (0.07, 0.03, 0.035), (0.08 * s, 0.215, 1.635), "astral"), "head")  # yeux
        body.bind(cyl(bm, 0.055, 0.0, 0.34, 5, (0.19 * s, 0, 1.8), "horn", rot=(0, 0.75 * s, 0)), "head")
    body.bind(box(bm, (0.05, 0.4, 0.06), (0, 0, 1.86), "purple"), "head")
    cape(body, "shadow", "purple_dark", length=0.95, width=1.15)
    for k in range(4):
        body.bind(box(bm, (0.08, 0.03, 0.12), (-0.18 + 0.12 * k, -0.33, 0.44 + 0.05 * (k % 2)), "shadow"), "cape")


def solar_paladin_body(body):
    """Paladin solaire (skin) : armure blanche et or, soleil sur le torse, couronne de rayons et cape crème."""
    bm = body.bm
    legs(body, "robe_white", "gold_dark", thick=1.1, greaves="steel")
    torso(body, "robe_white", "robe_shade", "gold_dark", buckle="holy", width=1.12, skirt="robe_white",
          skirt_len=0.3, trim="gold")
    body.bind(box(bm, (0.3, 0.05, 0.34), (0, 0.15, 1.2), "steel"), "spine")
    body.bind(cyl(bm, 0.1, 0.1, 0.03, 10, (0, 0.18, 1.22), "holy", rot=(math.pi / 2, 0, 0)), "spine")
    for k in range(8):
        a = k * math.pi / 4
        body.bind(box(bm, (0.03, 0.02, 0.07), (math.sin(a) * 0.14, 0.18, 1.22 + math.cos(a) * 0.14), "gold",
                      rot=(0, a, 0)), "spine")
    arms(body, "robe_white", "steel", bracer="gold", thick=1.1, shoulder="gold",
         shoulder_size=(0.25, 0.25, 0.15), glove="steel")
    head(body, "skin", "hair_blond", "long")
    for k in range(7):
        a = (k - 3) * 0.32
        body.bind(box(bm, (0.04, 0.03, 0.16 if k % 2 == 0 else 0.11), (math.sin(a) * 0.2, -0.06 + math.cos(a) * 0.02,
                  1.83 + math.cos(a) * 0.06), "holy", rot=(0, a, 0)), "head")
    body.bind(cyl(bm, 0.2, 0.2, 0.04, 10, (0, -0.01, 1.77), "gold"), "head")
    cape(body, "robe_white", "gold", length=0.9, width=1.1)


def corsair_body(body):
    """Corsaire des marées (skin) : long manteau bleu nuit à revers corail, ceinture rouge, bottes hautes
    et tricorne."""
    bm = body.bm
    legs(body, "cloth_white", "boots", thick=1.08, cuff="leather")
    torso(body, "abyss", "cloth_white", "cloth", buckle="gold", width=1.1, skirt="abyss", skirt_len=0.36,
          trim="coral")
    body.bind(box(bm, (0.16, 0.05, 0.36), (0, 0.15, 1.2), "cloth_white"), "spine")  # chemise
    for s in (1, -1):
        body.bind(box(bm, (0.07, 0.04, 0.38), (0.1 * s, 0.16, 1.18), "coral", rot=(0, 0.15 * s, 0)), "spine")
    body.bind(box(bm, (0.44, 0.3, 0.09), (0, 0, 1.0), "cloth"), "hips")  # écharpe
    body.bind(box(bm, (0.08, 0.04, 0.24), (0.16, 0.15, 0.86), "cloth", rot=(0, 0.2, 0)), "hips")
    arms(body, "abyss", "skin", bracer="coral", thick=1.08, glove="leather")
    head(body, "skin", "hair_black", "long", brows="hair_black")
    body.bind(box(bm, (0.2, 0.05, 0.04), (0, 0.18, 1.53), "hair_black"), "head")
    body.bind(cyl(bm, 0.3, 0.3, 0.04, 3, (0, -0.02, 1.76), "abyss"), "head")  # tricorne
    body.bind(cyl(bm, 0.17, 0.15, 0.17, 8, (0, -0.02, 1.78), "abyss"), "head")
    body.bind(cyl(bm, 0.175, 0.175, 0.04, 8, (0, -0.02, 1.8), "gold"), "head")
    body.bind(box(bm, (0.04, 0.2, 0.24), (0.14, -0.05, 1.95), "foam", rot=(0.4, 0, -0.3)), "head")  # plume


def astral_body(body):
    """Arcaniste astral (skin) : robe nébuleuse étoilée, haut col, épaulières de cristal et couronne
    d'étoiles flottantes."""
    bm = body.bm
    legs(body, "void", "void", thick=1.0)
    torso(body, "nebula", "void", "astral", buckle="star", width=1.04)
    robe(body, "nebula", "star", width=1.08)
    for k in range(6):
        a = k * math.pi / 3
        body.bind(ico(bm, 0.025, (math.sin(a) * 0.27, math.cos(a) * 0.27, 0.36 + (k % 3) * 0.14), "star", 1), "hips")
    body.bind(cyl(bm, 0.24, 0.3, 0.12, 8, (0, -0.05, 1.33), "void"), "spine")  # haut col
    arms(body, "nebula", "skin", wide_sleeve="void")
    for s in (1, -1):
        body.bind(cyl(bm, 0.07, 0.0, 0.18, 5, (0.27 * s, 0, 1.37), "crystal", rot=(0, 0.6 * s, 0)), "spine")
    head(body, "skin", "hair_white", "long", brows="hair_white")
    for k in range(5):
        a = (k - 2) * 0.5
        body.bind(ico(bm, 0.04 if k != 2 else 0.06, (math.sin(a) * 0.24, -0.02 + math.cos(a) * 0.04,
                  1.95 + math.cos(a) * 0.04), "star", 1), "head")
    cape(body, "void", "nebula_light", length=0.8)


SKINS = {"santa": santa_body, "ombre": shadow_knight_body, "solaire": solar_paladin_body,
         "corsaire": corsair_body, "astral": astral_body}

NPC_BUILDERS = {
    "artisan": build_artisan, "marchand": build_marchand, "banquier": build_banquier, "garde": build_garde,
    "bucheron": build_bucheron, "tailleuse": build_tailleuse, "outilleur": build_outilleur,
    "tisserande": build_tisserande, "pecheur": build_pecheur, "brigand": build_brigand,
    "tanneur": build_tanneur, "alchimiste": build_alchimiste, "joailliere": build_joailliere,
}

BUILDERS = {
    "gardien": build_gardien, "pretre": build_pretre, "archer": build_archer,
    "mage": build_mage, "berserker": build_berserker, "assassin": build_assassin,
}


# --- Squelette et animations ----------------------------------------------

def make_armature():
    arm_data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    vlib.select_only([arm])
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    for name, (h, t, parent) in BONES.items():
        b = arm_data.edit_bones.new(name)
        b.head, b.tail = h, t
        b.roll = 0.0
        if parent:
            b.parent = eb[parent]
            b.use_connect = Vector(h) == Vector(BONES[parent][1])
        eb[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return arm


def skinned_object(name, sk, mat, arm):
    obj = vlib.new_object(name, sk.bm, mat)
    for g in GROUPS:
        obj.vertex_groups.new(name=g)
    obj.parent = arm
    obj.modifiers.new("Armature", "ARMATURE").object = arm
    return obj


def world_rot(arm, bone, axis, deg):
    m = arm.data.bones[bone].matrix_local.to_3x3().inverted()
    return Quaternion((m @ Vector(axis)).normalized(), math.radians(deg))


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def pose(arm, frame, rots, hips_z=0.0):
    for pb in arm.pose.bones:
        q = Quaternion()
        for axis, deg in rots.get(pb.name, []):
            q = world_rot(arm, pb.name, axis, deg) @ q
        pb.rotation_quaternion = q
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.location = (0, hips_z, 0) if pb.name == "hips" else (0, 0, 0)
        pb.keyframe_insert("location", frame=frame)


def new_action(arm, name):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act


def anim_idle(arm, staff_hold=False):
    new_action(arm, "idle")
    n = 60
    for f in range(0, n + 1, 5):
        t = f / n * math.tau
        b = math.sin(t)
        r_arm = [(Y, 7 + 2 * b), (X, 3)] if not staff_hold else [(Y, 4), (X, 12 + 1.5 * b)]
        pose(arm, f, {
            "spine": [(X, -2 - 1.5 * b)],
            "head": [(X, 1.5 * b), (Z, 3 * math.sin(t * 0.5))],
            "upper_arm.L": [(Y, -7 - 2 * b), (X, 3)],
            "upper_arm.R": r_arm,
            "forearm.L": [(X, 14 + 3 * b)],
            "forearm.R": [(X, 14 + 3 * b)] if not staff_hold else [(X, 22)],
            "cape": [(X, -7 - 3 * b)],
        }, hips_z=-0.008 * (1 + b))


def anim_run(arm):
    new_action(arm, "run")
    n = 14
    for f in range(0, n + 1):
        t = f / n * math.tau
        s, c = math.sin(t), math.cos(t)
        pose(arm, f, {
            "hips": [(Z, 6 * s)],
            "spine": [(X, -12), (Z, -10 * s)],
            "head": [(X, 8), (Z, 4 * s)],
            "thigh.L": [(X, 42 * s)],
            "thigh.R": [(X, -42 * s)],
            "shin.L": [(X, -12 - 55 * max(0.0, c))],
            "shin.R": [(X, -12 - 55 * max(0.0, -c))],
            "upper_arm.L": [(X, -38 * s), (Y, -8)],
            "upper_arm.R": [(X, 38 * s), (Y, 8)],
            "forearm.L": [(X, 55 + 15 * s)],
            "forearm.R": [(X, 55 - 15 * s)],
            "cape": [(X, -32 - 8 * math.sin(2 * t))],
        }, hips_z=0.035 * abs(math.sin(t)) - 0.04)


def anim_work(arm):
    new_action(arm, "work")
    keys = [(0, 20, 30, 0, -4), (8, 165, 40, -18, 6), (11, 170, 30, -20, 8),
            (15, 25, 5, 14, -16), (18, 15, 15, 10, -12), (26, 20, 30, 0, -4)]
    for f, arm_deg, elbow, twist, lean in keys:
        pose(arm, f, {
            "spine": [(X, lean), (Z, twist)],
            "head": [(X, -lean * 0.5)],
            "upper_arm.R": [(X, arm_deg), (Y, 10)],
            "forearm.R": [(X, elbow)],
            "upper_arm.L": [(X, 35), (Y, -15)],
            "forearm.L": [(X, 50)],
            "thigh.L": [(X, 18)],
            "thigh.R": [(X, -12)],
            "shin.L": [(X, -14)],
            "shin.R": [(X, -6)],
            "cape": [(X, -10 - lean * 0.6)],
        }, hips_z=-0.04)


def _loop_keys(arm, name, keys):
    new_action(arm, name)
    for f, rots, hz in keys:
        pose(arm, f, rots, hips_z=hz)


def anim_gather(arm):
    """Animations de récolte : couper du bois, miner, faucher, dépecer, pêcher."""
    stance = {"thigh.L": [(X, 18)], "thigh.R": [(X, -12)], "shin.L": [(X, -14)], "shin.R": [(X, -6)]}

    def k(rots, legs=stance):
        out = dict(legs)
        out.update(rots)
        return out
    # Bûcheron : grand coup en diagonale, à deux mains, dans le tronc
    _loop_keys(arm, "chop", [
        (0, k({"spine": [(Z, 35), (X, 4)], "upper_arm.R": [(X, 120), (Y, 40)], "forearm.R": [(X, 30)],
               "upper_arm.L": [(X, 110), (Y, -10), (Z, 30)], "forearm.L": [(X, 60)], "head": [(Z, -15)], "cape": [(X, -8)]}), -0.03),
        (9, k({"spine": [(Z, -20), (X, -12)], "upper_arm.R": [(X, 70), (Y, -15)], "forearm.R": [(X, 10)],
               "upper_arm.L": [(X, 65), (Y, -25), (Z, -10)], "forearm.L": [(X, 25)], "head": [(Z, 10)], "cape": [(X, -22)]}), -0.07),
        (13, k({"spine": [(Z, -22), (X, -14)], "upper_arm.R": [(X, 66), (Y, -18)], "forearm.R": [(X, 12)],
                "upper_arm.L": [(X, 62), (Y, -25), (Z, -12)], "forearm.L": [(X, 28)], "cape": [(X, -20)]}), -0.08),
        (24, k({"spine": [(Z, 35), (X, 4)], "upper_arm.R": [(X, 120), (Y, 40)], "forearm.R": [(X, 30)],
                "upper_arm.L": [(X, 110), (Y, -10), (Z, 30)], "forearm.L": [(X, 60)], "head": [(Z, -15)], "cape": [(X, -8)]}), -0.03),
    ])
    # Mineur : pioche levée au-dessus de la tête puis abattue sur le rocher
    wide = {"thigh.L": [(X, 24), (Y, -8)], "thigh.R": [(X, -16), (Y, 8)], "shin.L": [(X, -24)], "shin.R": [(X, -10)]}
    _loop_keys(arm, "mine", [
        (0, k({"spine": [(X, 10)], "head": [(X, -8)], "upper_arm.R": [(X, 175), (Y, 8)], "forearm.R": [(X, 35)],
               "upper_arm.L": [(X, 165), (Y, -20)], "forearm.L": [(X, 50)], "cape": [(X, -5)]}, wide), -0.02),
        (8, k({"spine": [(X, -28)], "head": [(X, 10)], "upper_arm.R": [(X, 60), (Y, 5)], "forearm.R": [(X, 5)],
               "upper_arm.L": [(X, 55), (Y, -22)], "forearm.L": [(X, 30)], "cape": [(X, -30)]}, wide), -0.12),
        (12, k({"spine": [(X, -30)], "upper_arm.R": [(X, 58), (Y, 5)], "forearm.R": [(X, 6)],
                "upper_arm.L": [(X, 54), (Y, -22)], "forearm.L": [(X, 30)], "cape": [(X, -28)]}, wide), -0.13),
        (24, k({"spine": [(X, 10)], "head": [(X, -8)], "upper_arm.R": [(X, 175), (Y, 8)], "forearm.R": [(X, 35)],
                "upper_arm.L": [(X, 165), (Y, -20)], "forearm.L": [(X, 50)], "cape": [(X, -5)]}, wide), -0.02),
    ])
    # Cueilleur : accroupi, la faucille tranche les tiges, l'autre main les ramasse
    crouch = {"thigh.L": [(X, 85)], "shin.L": [(X, -115)], "thigh.R": [(X, 35), (Y, 10)], "shin.R": [(X, -110)]}
    _loop_keys(arm, "harvest", [
        (0, k({"spine": [(X, -30)], "head": [(X, 15)], "upper_arm.R": [(X, 55), (Y, 35)], "forearm.R": [(X, 25)],
               "upper_arm.L": [(X, 45), (Y, -10)], "forearm.L": [(X, 35)], "cape": [(X, -45)]}, crouch), -0.36),
        (8, k({"spine": [(X, -34), (Z, -12)], "head": [(X, 18)], "upper_arm.R": [(X, 50), (Y, -30)], "forearm.R": [(X, 15)],
               "upper_arm.L": [(X, 35), (Y, -5)], "forearm.L": [(X, 20)], "cape": [(X, -48)]}, crouch), -0.37),
        (16, k({"spine": [(X, -26)], "upper_arm.R": [(X, 40), (Y, 0)], "forearm.R": [(X, 30)],
                "upper_arm.L": [(X, 70), (Y, -15)], "forearm.L": [(X, 60)], "cape": [(X, -42)]}, crouch), -0.35),
        (24, k({"spine": [(X, -30)], "head": [(X, 15)], "upper_arm.R": [(X, 55), (Y, 35)], "forearm.R": [(X, 25)],
                "upper_arm.L": [(X, 45), (Y, -10)], "forearm.L": [(X, 35)], "cape": [(X, -45)]}, crouch), -0.36),
    ])
    # Dépeceur : un genou à terre, le couteau va et vient le long de la bête
    kneel = {"thigh.L": [(X, 80)], "shin.L": [(X, -85)], "thigh.R": [(X, -8)], "shin.R": [(X, -95)]}
    keys = []
    for i, f in enumerate(range(0, 25, 4)):
        saw = 1 if i % 2 == 0 else -1
        keys.append((f, k({"spine": [(X, -38)], "head": [(X, 22)],
                            "upper_arm.R": [(X, 42 + 10 * saw), (Y, 12)], "forearm.R": [(X, 35 - 15 * saw)],
                            "upper_arm.L": [(X, 38), (Y, -14)], "forearm.L": [(X, 42)], "cape": [(X, -40)]}, kneel), -0.4))
    _loop_keys(arm, "skin", keys)
    # Pêcheur : la canne tendue, petites secousses
    _loop_keys(arm, "fish", [
        (f, k({"spine": [(X, 4)], "head": [(X, 8)],
               "upper_arm.R": [(X, 40 + 4 * math.sin(f / 30 * math.tau)), (Y, 6)], "forearm.R": [(X, 30)],
               "upper_arm.L": [(X, 35), (Y, -25)], "forearm.L": [(X, 70)], "cape": [(X, -8)]}), -0.01)
        for f in range(0, 31, 5)
    ])


def anim_select(arm):
    """Pose héroïque jouée quand on choisit le héros sur l'écran de sélection."""
    new_action(arm, "select")
    keys = [(0, 0, 0, 0), (10, 150, 40, -10), (22, 165, 25, -12), (40, 165, 25, -12), (55, 0, 0, 0)]
    for f, up, elbow, lean in keys:
        pose(arm, f, {
            "spine": [(X, lean * 0.4)],
            "head": [(X, -lean * 0.6)],
            "upper_arm.R": [(X, up), (Y, 12 if up else 7)],
            "forearm.R": [(X, elbow + 14)],
            "upper_arm.L": [(Y, -7 - up * 0.1)],
            "forearm.L": [(X, 14 + up * 0.15)],
            "cape": [(X, -7 - up * 0.12)],
        })


def anim_roll(arm):
    """Roulade avant : le corps se met en boule et tourne d'un tour complet (0,6 s)."""
    new_action(arm, "roll")
    n = 18
    for f in range(0, n + 1):
        t = f / n
        tuck = math.sin(t * math.pi)  # 0 -> 1 -> 0
        spin = -360.0 * min(1.0, max(0.0, (t - 0.08) / 0.84))
        pose(arm, f, {
            "hips": [(X, spin)],
            "spine": [(X, -45 * tuck)],
            "head": [(X, -35 * tuck)],
            "thigh.L": [(X, 110 * tuck)],
            "thigh.R": [(X, 100 * tuck)],
            "shin.L": [(X, -130 * tuck)],
            "shin.R": [(X, -125 * tuck)],
            "upper_arm.L": [(X, 70 * tuck), (Y, -10)],
            "upper_arm.R": [(X, 70 * tuck), (Y, 10)],
            "forearm.L": [(X, 20 + 90 * tuck)],
            "forearm.R": [(X, 20 + 90 * tuck)],
            "cape": [(X, -20 - 40 * tuck)],
        }, hips_z=-0.42 * tuck)


def anim_ride(arm):
    """Assis sur une monture : cuisses vers l'avant et écartées, mollets le long des flancs, léger balancement."""
    new_action(arm, "ride")
    n = 24
    for f in range(0, n + 1, 3):
        b = math.sin(f / n * math.tau)
        pose(arm, f, {
            "spine": [(X, 4 + 2 * b)],
            "head": [(X, -3 - 2 * b)],
            "thigh.L": [(X, 78), (Z, -30)],
            "thigh.R": [(X, 78), (Z, 30)],
            "shin.L": [(X, -82)],
            "shin.R": [(X, -82)],
            "upper_arm.L": [(X, 28), (Y, -6)],
            "upper_arm.R": [(X, 28), (Y, 6)],
            "forearm.L": [(X, 60 + 4 * b)],
            "forearm.R": [(X, 60 + 4 * b)],
            "cape": [(X, -25 - 4 * b)],
        }, hips_z=0.012 * b)


def _attack_keys(arm, name, keys, legs=True):
    new_action(arm, name)
    for f, rots, hz in keys:
        if legs:
            rots.setdefault("thigh.L", [(X, 22)])
            rots.setdefault("thigh.R", [(X, -14)])
            rots.setdefault("shin.L", [(X, -18)])
            rots.setdefault("shin.R", [(X, -6)])
        pose(arm, f, rots, hips_z=hz)


def anim_attacks(arm, style):
    """Deux attaques de base enchaînables (attack1, attack2), selon le style de la classe."""
    if style == "melee":  # coup diagonal puis coup horizontal
        _attack_keys(arm, "attack1", [
            (0, {"upper_arm.R": [(X, 20)], "forearm.R": [(X, 20)], "spine": [(Z, 0)]}, 0.0),
            (5, {"upper_arm.R": [(X, 170), (Y, 25)], "forearm.R": [(X, 35)], "spine": [(Z, 25), (X, 6)],
                 "upper_arm.L": [(X, 30)], "forearm.L": [(X, 40)], "cape": [(X, -10)]}, -0.02),
            (9, {"upper_arm.R": [(X, 40), (Y, -20)], "forearm.R": [(X, 10)], "spine": [(Z, -25), (X, -14)],
                 "upper_arm.L": [(X, -10)], "forearm.L": [(X, 30)], "cape": [(X, -25)]}, -0.07),
            (14, {"upper_arm.R": [(X, 30), (Y, -10)], "forearm.R": [(X, 20)], "spine": [(Z, -18), (X, -10)],
                  "cape": [(X, -18)]}, -0.06),
            (20, {"upper_arm.R": [(X, 20)], "forearm.R": [(X, 20)]}, 0.0),
        ])
        _attack_keys(arm, "attack2", [
            (0, {"upper_arm.R": [(X, 20)], "forearm.R": [(X, 20)]}, 0.0),
            (5, {"upper_arm.R": [(X, 95), (Z, -70)], "forearm.R": [(X, 30)], "spine": [(Z, -35)],
                 "upper_arm.L": [(X, 40)], "forearm.L": [(X, 50)]}, -0.03),
            (9, {"upper_arm.R": [(X, 95), (Z, 70)], "forearm.R": [(X, 5)], "spine": [(Z, 40), (X, -10)],
                 "upper_arm.L": [(X, -10)], "cape": [(X, -22)]}, -0.07),
            (14, {"upper_arm.R": [(X, 70), (Z, 50)], "forearm.R": [(X, 15)], "spine": [(Z, 28), (X, -8)]}, -0.05),
            (20, {"upper_arm.R": [(X, 20)], "forearm.R": [(X, 20)]}, 0.0),
        ])
    elif style == "dual":  # deux estocs rapides, une main puis l'autre
        for name, side, other in (("attack1", "R", "L"), ("attack2", "L", "R")):
            sgn = 1 if side == "R" else -1
            _attack_keys(arm, name, [
                (0, {f"upper_arm.{side}": [(X, 25)], f"forearm.{side}": [(X, 40)]}, 0.0),
                (4, {f"upper_arm.{side}": [(X, 40), (Y, 10 * sgn)], f"forearm.{side}": [(X, 110)],
                     "spine": [(Z, 20 * sgn)], f"upper_arm.{other}": [(X, 30)], f"forearm.{other}": [(X, 70)]}, -0.03),
                (7, {f"upper_arm.{side}": [(X, 100)], f"forearm.{side}": [(X, 0)], "spine": [(Z, -22 * sgn), (X, -16)],
                     f"upper_arm.{other}": [(X, -15)], f"forearm.{other}": [(X, 60)], "cape": [(X, -25)]}, -0.08),
                (11, {f"upper_arm.{side}": [(X, 80)], f"forearm.{side}": [(X, 10)], "spine": [(Z, -14 * sgn), (X, -10)]}, -0.06),
                (16, {f"upper_arm.{side}": [(X, 25)], f"forearm.{side}": [(X, 40)]}, 0.0),
            ])
    elif style == "bow":  # bras gauche tendu avec l'arc, main droite qui tire la corde
        for name, pull in (("attack1", 1.0), ("attack2", 1.15)):
            _attack_keys(arm, name, [
                (0, {"upper_arm.L": [(X, 10)], "forearm.L": [(X, 14)]}, 0.0),
                (5, {"upper_arm.L": [(X, 82), (Z, 12)], "forearm.L": [(X, -70)], "spine": [(Z, 30)], "head": [(Z, -25)],
                     "upper_arm.R": [(X, 85), (Z, -20)], "forearm.R": [(X, 60)]}, -0.02),
                (11, {"upper_arm.L": [(X, 84), (Z, 12)], "forearm.L": [(X, -72)], "spine": [(Z, 32), (X, 4)], "head": [(Z, -28)],
                      "upper_arm.R": [(X, 80), (Z, -55 * pull)], "forearm.R": [(X, 130)]}, -0.03),
                (13, {"upper_arm.L": [(X, 84), (Z, 12)], "forearm.L": [(X, -72)], "spine": [(Z, 30), (X, 8)], "head": [(Z, -26)],
                      "upper_arm.R": [(X, 70), (Z, -75)], "forearm.R": [(X, 40)], "cape": [(X, -14)]}, -0.02),
                (22, {"upper_arm.L": [(X, 10)], "forearm.L": [(X, 14)]}, 0.0),
            ])
    else:  # "cast" : bâton levé puis pointé vers la cible
        for name, lift in (("attack1", 1.0), ("attack2", 0.8)):
            _attack_keys(arm, name, [
                (0, {"upper_arm.R": [(Y, 4), (X, 12)], "forearm.R": [(X, 22)]}, 0.0),
                # Le bâton (incliné de STAFF_TILT dans la main) se lève bien droit, cristal en haut...
                (6, {"upper_arm.R": [(X, 40 * lift + 8), (Y, 18)], "forearm.R": [(X, 22)], "spine": [(X, 8), (Z, 12)],
                     "head": [(X, -8)], "upper_arm.L": [(X, 60)], "forearm.L": [(X, 70)], "cape": [(X, -6)]}, 0.03),
                # ... puis il est pointé vers la cible, cristal en avant
                (10, {"upper_arm.R": [(X, 95)], "forearm.R": [(X, 30)], "spine": [(X, -16), (Z, -10)],
                      "upper_arm.L": [(X, 85), (Z, 20)], "forearm.L": [(X, 10)], "cape": [(X, -26)]}, -0.06),
                (16, {"upper_arm.R": [(X, 80)], "forearm.R": [(X, 26)], "spine": [(X, -10)],
                      "upper_arm.L": [(X, 60), (Z, 15)], "forearm.L": [(X, 20)]}, -0.04),
                (24, {"upper_arm.R": [(Y, 4), (X, 12)], "forearm.R": [(X, 22)]}, 0.0),
            ])


ATTACK_STYLE = {"gardien": "melee", "berserker": "melee", "assassin": "dual", "archer": "bow",
                "mage": "cast", "pretre": "cast", "garde": "melee", "brigand": "melee"}


def build_class(name, bake=True, skin=""):
    out_dir = OUT_DIR
    builder = BUILDERS.get(name)
    if builder is None:
        builder = NPC_BUILDERS[name]
        out_dir = os.path.join(vlib.MODELS_DIR, "npcs")
    mat = vlib.setup()
    bpy.context.scene.render.fps = FPS
    arm = make_armature()
    body, weapon, offhand = Skinned(), Skinned(), Skinned()
    builder(body, weapon, offhand)
    if name in OFFHAND_GEAR:
        OFFHAND_GEAR[name](offhand)
    if skin:  # même arme et mêmes outils, mais la tenue du skin à la place du corps
        body.bm.free()
        body = Skinned()
        SKINS[skin](body)
    objs = [skinned_object("Body", body, mat, arm)]
    parts = [("Weapon", weapon), ("Offhand", offhand)]
    if name in BUILDERS:
        for tool_name, tool_builder in TOOLS.items():
            tool = Skinned()
            tool_builder(tool)
            parts.append(("Tool_" + tool_name, tool))
    for part_name, part in parts:
        if len(part.bm.verts):
            objs.append(skinned_object(part_name, part, mat, arm))
        else:
            part.bm.free()
    anim_idle(arm, staff_hold=name in ("pretre", "mage", "berserker", "garde", "pecheur"))
    anim_run(arm)
    anim_work(arm)
    anim_gather(arm)
    anim_select(arm)
    anim_roll(arm)
    anim_ride(arm)
    anim_attacks(arm, ATTACK_STYLE.get(name, "melee"))
    if bake:
        vlib.painted_bake(objs, f"hero_{name}{'_' + skin if skin else ''}", size=2048, height=2.0, rest_armature=arm)
    arm.animation_data.action = bpy.data.actions["idle"]
    os.makedirs(out_dir, exist_ok=True)
    vlib.select_only([arm] + objs)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(out_dir, name + ("_" + skin if skin else "") + ".glb"), export_format="GLB", use_selection=True,
        export_yup=True, export_apply=True, export_animations=True, export_animation_mode="ACTIONS",
        export_force_sampling=True, export_def_bones=True)
    print(f"[Vaelmyr] {name}.glb : " + ", ".join(f"{o.name} {len(o.data.polygons)} faces" for o in objs))
    return arm, objs


# --- Armes de classe (Arsenal) : un .glb par arme, sur le squelette des héros -------------------

WEAPON_DIR = os.path.join(vlib.MODELS_DIR, "weapons")


def _tilted(sk, first):
    """Incline les pièces d'un bâton comme staff() (pose « tenir le bâton »)."""
    bm = sk.bm
    bm.verts.ensure_lookup_table()
    bmesh.ops.rotate(bm, verts=list(bm.verts[first:]), cent=(-HAND_X, 0.03, HAND_Z),
                     matrix=Matrix.Rotation(math.radians(STAFF_TILT), 3, "X"))


def staff_of(sk, shaft, head, gem, accent="gold"):
    """Bâton de mage ou de prêtre : hampe, bague, et une tête selon l'élément."""
    bm = sk.bm
    hx, y = -HAND_X, 0.03
    first = len(bm.verts)
    b = "forearm.R"
    sk.bind(limb(bm, (hx, y, 0.06), (hx, y, 1.84), 0.025, 0.032, 6, shaft), b)
    sk.bind(cyl(bm, 0.038, 0.038, 0.12, 6, (hx, y, HAND_Z - 0.06), "leather"), b)
    sk.bind(cyl(bm, 0.042, 0.036, 0.06, 6, (hx, y, 1.78), accent), b)
    sk.bind(cyl(bm, 0.03, 0.0, 0.1, 5, (hx, y, 0.02), accent, rot=(math.pi, 0, 0)), b)
    if head == "flame":  # trois griffes de fer autour d'un cœur de magma, flammes au-dessus
        for k in range(3):
            a = k / 3 * math.tau
            tip = Vector((hx + math.cos(a) * 0.13, y + math.sin(a) * 0.13, 2.08))
            sk.bind(limb(bm, (hx, y, 1.8), tip, 0.03, 0.012, 5, "obsidian"), b)
        sk.bind(ico(bm, 0.1, (hx, y, 1.96), gem, 1), b)
        for k in range(3):
            a = k / 3 * math.tau + 0.5
            sk.bind(cyl(bm, 0.045, 0.0, 0.2, 5, (hx + math.cos(a) * 0.04, y + math.sin(a) * 0.04, 2.1), "ember"), b)
    elif head == "wind":  # anneau de plumes autour d'un cristal vert d'eau
        sk.bind(ico(bm, 0.085, (hx, y, 1.98), gem, 1), b)
        for k in range(8):
            a = k / 8 * math.tau
            p = (hx, y + math.cos(a) * 0.17, 1.98 + math.sin(a) * 0.17)
            sk.bind(box(bm, (0.02, 0.05, 0.16), p, "feather" if k % 2 else "cloud", rot=(-a, 0, 0)), b)
    elif head == "storm":  # fourche de métal, éclair entre les dents
        for s in (1, -1):
            sk.bind(limb(bm, (hx, y, 1.8), (hx, y + 0.14 * s, 1.98), 0.026, 0.022, 5, "metal_dark"), b)
            sk.bind(limb(bm, (hx, y + 0.14 * s, 1.98), (hx, y + 0.1 * s, 2.18), 0.022, 0.008, 5, "metal_dark"), b)
        for k, (dy, z) in enumerate(((0.04, 1.9), (-0.04, 1.98), (0.04, 2.06), (-0.02, 2.14))):
            sk.bind(box(bm, (0.03, 0.1, 0.03), (hx, y + dy * 0.5, z), gem, rot=(0.9 if k % 2 else -0.9, 0, 0)), b)
        sk.bind(ico(bm, 0.05, (hx, y, 2.0), "cloud", 1), b)
    elif head == "earth":  # gros rocher moussu sertie d'ambre
        sk.bind(rounded_box(bm, (0.2, 0.22, 0.24), (hx, y, 1.96), "rock_dark", roundness=0.4), b)
        sk.bind(rounded_box(bm, (0.12, 0.14, 0.08), (hx, y + 0.02, 2.08), "moss", roundness=0.5), b)
        sk.bind(ico(bm, 0.06, (hx - 0.1, y, 1.95), gem, 1), b)
        sk.bind(ico(bm, 0.04, (hx + 0.08, y + 0.08, 1.9), gem, 1), b)
    elif head == "astral":  # étoile dans un anneau d'or, petites étoiles autour
        for k in range(14):
            a = k / 14 * math.tau
            sk.bind(box(bm, (0.03, 0.05, 0.03), (hx, y + math.cos(a) * 0.16, 2.0 + math.sin(a) * 0.16), accent, rot=(-a, 0, 0)), b)
        sk.bind(ico(bm, 0.08, (hx, y, 2.0), gem, 1), b)
        for a in (0, math.pi / 2):
            sk.bind(box(bm, (0.02, 0.03, 0.26), (hx, y, 2.0), "star", rot=(a + math.pi / 4, 0, 0)), b)
        sk.bind(ico(bm, 0.03, (hx, y + 0.2, 2.18), "star", 1), b)
    elif head == "sun":  # soleil aux rayons d'or
        sk.bind(ico(bm, 0.09, (hx, y, 2.0), gem, 1), b)
        for k in range(12):
            a = k / 12 * math.tau
            r = 0.2 if k % 2 == 0 else 0.15
            sk.bind(box(bm, (0.025, 0.035, r), (hx, y + math.cos(a) * 0.1, 2.0 + math.sin(a) * 0.1), accent,
                        rot=(-a + math.pi / 2, 0, 0)), b)
    elif head == "wave":  # vague de corail enroulée sur une perle
        for k in range(9):
            t = k / 8
            a = t * math.tau * 0.85
            r = 0.17 - 0.09 * t
            sk.bind(ico(bm, 0.05 - 0.025 * t, (hx, y + math.cos(a) * r, 1.98 + math.sin(a) * r), "sea" if k % 2 else "foam", 1), b)
        sk.bind(ico(bm, 0.06, (hx, y, 1.98), gem, 1), b)
        sk.bind(cyl(bm, 0.05, 0.02, 0.12, 5, (hx, y - 0.06, 1.84), "coral", rot=(0.5, 0, 0)), b)
    elif head == "tree":  # branches feuillues et une fleur de lumière
        for k in range(4):
            a = k / 4 * math.tau + 0.3
            tip = Vector((hx + math.cos(a) * 0.12, y + math.sin(a) * 0.12, 2.06))
            sk.bind(limb(bm, (hx, y, 1.8), tip, 0.02, 0.01, 5, "bark"), b)
            sk.bind(ico(bm, 0.06, tip, "leaf_light" if k % 2 else "leaf", 1), b)
        sk.bind(ico(bm, 0.06, (hx, y, 2.02), gem, 1), b)
    elif head == "frostshard":  # éclats de givre serrés dans des griffes d'argent
        for k in range(4):
            a = k / 4 * math.tau + 0.4
            tip = Vector((hx + math.cos(a) * 0.1, y + math.sin(a) * 0.1, 2.06))
            sk.bind(limb(bm, (hx, y, 1.8), tip, 0.022, 0.01, 5, accent), b)
        sk.bind(cyl(bm, 0.07, 0.0, 0.34, 5, (hx, y, 1.86), gem), b)
        for k in range(3):
            a = k / 3 * math.tau
            p = Vector((hx + math.cos(a) * 0.06, y + math.sin(a) * 0.06, 1.9))
            sk.bind(cyl(bm, 0.035, 0.0, 0.18, 4, p, "foam", rot=(math.cos(a) * 0.4, math.sin(a) * 0.4, 0)), b)
    elif head == "hammer":  # tête de marteau dorée et braise
        sk.bind(box(bm, (0.12, 0.34, 0.16), (hx, y, 1.96), accent), b)
        for s in (1, -1):
            sk.bind(box(bm, (0.14, 0.05, 0.2), (hx, y + 0.18 * s, 1.96), "gold_dark"), b)
        sk.bind(ico(bm, 0.06, (hx + 0.07, y, 1.96), gem, 1), b)
        sk.bind(cyl(bm, 0.04, 0.0, 0.14, 5, (hx, y, 2.1), "ember"), b)
    elif head == "starcrown":  # couronne d'étoiles
        sk.bind(cyl(bm, 0.13, 0.13, 0.04, 10, (hx, y, 1.9), accent), b)
        for k in range(6):
            a = k / 6 * math.tau
            sk.bind(cyl(bm, 0.03, 0.0, 0.16, 4, (hx + math.cos(a) * 0.12, y + math.sin(a) * 0.12, 2.0), "star"), b)
        sk.bind(ico(bm, 0.08, (hx, y, 2.0), gem, 1), b)
    _tilted(sk, first)


def sword_of(sk, blade, guard, accent, length=0.66, width=0.075, wings=False, gem="gold", curved=False):
    bm = sk.bm
    hx, b = -HAND_X, "forearm.R"
    sk.bind(box(bm, (0.035, 0.16, 0.035), (hx, 0.01, HAND_Z), "leather"), b)
    sk.bind(ico(bm, 0.04, (hx, -0.1, HAND_Z), gem, 1), b)
    sk.bind(box(bm, (0.05, 0.045, 0.26 if wings else 0.22), (hx, 0.11, HAND_Z), guard), b)
    if wings:
        for s in (1, -1):
            sk.bind(box(bm, (0.04, 0.08, 0.06), (hx, 0.14, HAND_Z + 0.15 * s), guard, rot=(0.6 * s, 0, 0)), b)
    v, _ = box(bm, (0.02, length, width), (hx, 0.13 + length / 2, HAND_Z), blade)
    for vert in v:
        t = (vert.co.y - 0.13) / length
        if curved:
            vert.co.z += 0.08 * t * t
        if t > 0.82:
            vert.co.z = HAND_Z + (vert.co.z - HAND_Z) * 0.2 + (0.08 if curved else 0.0)
    sk.bind(v, b)
    sk.bind(box(bm, (0.026, length * 0.68, width * 0.28), (hx, 0.15 + length * 0.36, HAND_Z + (0.01 if curved else 0.0)), accent), b)


def axe_of(sk, haft, blade, blade_dark, accent, shape="double"):
    bm = sk.bm
    hx, y, b = -HAND_X, 0.03, "forearm.R"
    sk.bind(limb(bm, (hx, y, 0.3), (hx, y, 1.72), 0.03, 0.034, 6, haft), b)
    for z in (HAND_Z - 0.04, 1.05):
        sk.bind(cyl(bm, 0.042, 0.042, 0.08, 6, (hx, y, z), "leather"), b)
    if shape == "hammer":
        sk.bind(box(bm, (0.2, 0.42, 0.24), (hx, y, 1.58), blade), b)
        for s in (1, -1):
            sk.bind(box(bm, (0.22, 0.05, 0.26), (hx, y + 0.21 * s, 1.58), blade_dark), b)
            sk.bind(ico(bm, 0.05, (hx + 0.1, y + 0.12 * s, 1.58), accent, 1), b)
        sk.bind(box(bm, (0.03, 0.3, 0.05), (hx + 0.1, y, 1.58), accent), b)
        return
    wide = 1.25 if shape == "big" else 1.0
    blade_pts = [(0.04, 0.14), (0.3 * wide, 0.26 * wide), (0.37 * wide, 0.0), (0.3 * wide, -0.26 * wide), (0.04, -0.12)]
    sk.bind(slab(bm, blade_pts, 0.04, "YZ", (hx, y, 1.56), blade, blade_dark), b)
    if shape != "single":
        sk.bind(slab(bm, [(-u, v) for u, v in reversed(blade_pts)], 0.04, "YZ", (hx, y, 1.56), blade, blade_dark), b)
    else:
        sk.bind(cyl(bm, 0.04, 0.0, 0.18, 5, (hx, y - 0.1, 1.56), blade_dark, rot=(math.pi / 2, 0, 0)), b)
    sk.bind(box(bm, (0.07, 0.1, 0.3), (hx, y, 1.56), accent), b)
    sk.bind(box(bm, (0.046, 0.5 * wide, 0.04), (hx, y, 1.56), accent), b)
    sk.bind(cyl(bm, 0.035, 0.0, 0.12, 5, (hx, y, 1.72), blade_dark), b)


def dagger_of(sk, bone, s, blade, grip, accent, curved=False, length=0.32):
    bm = sk.bm
    hx = HAND_X * s
    sk.bind(box(bm, (0.035, 0.13, 0.035), (hx, 0.01, HAND_Z), grip), bone)
    sk.bind(box(bm, (0.04, 0.035, 0.17), (hx, 0.09, HAND_Z), accent), bone)
    sk.bind(ico(bm, 0.03, (hx, -0.07, HAND_Z), accent, 1), bone)
    v, _ = box(bm, (0.018, length, 0.06), (hx, 0.1 + length / 2, HAND_Z + 0.01), blade)
    for vert in v:
        t = (vert.co.y - 0.1) / length
        if curved:
            vert.co.z += 0.1 * t * t
        if t > 0.8:
            vert.co.z = HAND_Z + 0.04 + (0.1 * t * t if curved else 0.0)
    sk.bind(v, bone)


def bow_of(sk, limb_col, grip, accent, gem, tips="ball", string="cloth_white"):
    bm = sk.bm
    hx, hz, b = HAND_X, HAND_Z, "forearm.L"
    pts = []
    for k in range(9):
        t = -1 + k / 4
        pts.append(Vector((hx, 0.08 - 0.15 * t * t, hz + 0.64 * t)))
    for k in range(8):
        r = 0.034 if 2 <= k <= 5 else 0.022
        sk.bind(limb(bm, pts[k], pts[k + 1], r, r, 5, accent if k in (0, 7) else limb_col), b)
    sk.bind(box(bm, (0.05, 0.055, 0.16), (hx, 0.08, hz), grip), b)
    sk.bind(ico(bm, 0.04, (hx, 0.12, hz), gem, 1), b)
    for p in (pts[0], pts[8]):
        if tips == "ball":
            sk.bind(ico(bm, 0.035, p, gem, 1), b)
        elif tips == "leaf":
            sk.bind(box(bm, (0.015, 0.08, 0.14), p + Vector((0, -0.03, 0)), "leaf", rot=(0.4, 0, 0)), b)
        elif tips == "flame":
            sk.bind(cyl(bm, 0.03, 0.0, 0.12, 5, p, "ember"), b)
        elif tips == "feather":
            sk.bind(box(bm, (0.015, 0.05, 0.16), p, "feather"), b)
    sk.bind(limb(bm, pts[0], pts[8], 0.006, 0.006, 4, string), b)


WEAPON_BUILDERS = {
    # Gardien (le bouclier du héros reste dans l'autre main)
    "lame_aurore": lambda w, o: sword_of(w, "steel", "gold", "holy", wings=True, gem="holy"),
    "lame_givre": lambda w, o: sword_of(w, "crystal", "steel_blue", "foam", length=0.7, gem="crystal"),
    "lame_braise": lambda w, o: sword_of(w, "obsidian", "magma_dark", "lava", length=0.68, width=0.085, gem="ember"),
    "lame_tempete": lambda w, o: sword_of(w, "storm", "metal_dark", "astral", length=0.7, wings=True, gem="astral"),
    "lame_serment": lambda w, o: sword_of(w, "shadow_light", "blood", "nebula", length=0.74, width=0.09, gem="blood", curved=True),
    # Berserker
    "hache_sang": lambda w, o: axe_of(w, "bark_dark", "steel_dark", "blood", "blood", "single"),
    "hache_givre": lambda w, o: axe_of(w, "steel_blue", "crystal", "water_light", "foam", "double"),
    "hache_volcan": lambda w, o: axe_of(w, "basalt", "obsidian", "magma_dark", "lava", "big"),
    "marteau_tonnerre": lambda w, o: axe_of(w, "metal_dark", "storm", "storm_dark", "astral", "hammer"),
    "hache_titan": lambda w, o: axe_of(w, "bark", "rock", "rock_dark", "moss", "big"),
    # Assassin (une dague par main)
    "dagues_venin": lambda w, o: (dagger_of(w, "forearm.R", -1, "seaweed", "shadow", "leaf_light"),
                                  dagger_of(o, "forearm.L", 1, "seaweed", "shadow", "leaf_light")),
    "dagues_givre": lambda w, o: (dagger_of(w, "forearm.R", -1, "crystal", "steel_dark", "foam", length=0.36),
                                  dagger_of(o, "forearm.L", 1, "crystal", "steel_dark", "foam", length=0.36)),
    "dagues_braise": lambda w, o: (dagger_of(w, "forearm.R", -1, "obsidian", "magma_dark", "lava", curved=True),
                                   dagger_of(o, "forearm.L", 1, "obsidian", "magma_dark", "lava", curved=True)),
    "dagues_vent": lambda w, o: (dagger_of(w, "forearm.R", -1, "wind", "cloud", "feather", length=0.3),
                                 dagger_of(o, "forearm.L", 1, "wind", "cloud", "feather", length=0.3)),
    "dagues_lune": lambda w, o: (dagger_of(w, "forearm.R", -1, "bauble_silver", "void", "nebula_light", curved=True, length=0.36),
                                 dagger_of(o, "forearm.L", 1, "bauble_silver", "void", "nebula_light", curved=True, length=0.36)),
    # Archer
    "arc_braise": lambda w, o: bow_of(w, "magma_dark", "obsidian", "lava", "ember", "flame"),
    "arc_givre": lambda w, o: bow_of(w, "steel_blue", "steel_dark", "foam", "crystal", "ball", "foam"),
    "arc_vent": lambda w, o: bow_of(w, "cloud", "leather", "wind", "wind", "feather"),
    "arc_tonnerre": lambda w, o: bow_of(w, "storm_dark", "metal_dark", "astral", "astral", "ball", "astral"),
    "arc_sylvestre": lambda w, o: bow_of(w, "bark", "moss", "leaf", "leaf_light", "leaf", "pine_light"),
    # Mage
    "baton_feu": lambda w, o: staff_of(w, "basalt", "flame", "lava", "magma_dark"),
    "baton_vent": lambda w, o: staff_of(w, "wood_light", "wind", "wind", "cloud"),
    "baton_foudre": lambda w, o: staff_of(w, "storm_dark", "storm", "astral", "steel"),
    "baton_tellurique": lambda w, o: staff_of(w, "bark_dark", "earth", "ember", "moss"),
    "baton_astral": lambda w, o: staff_of(w, "void", "astral", "nebula_light", "gold"),
    # Prêtre
    "baton_aube": lambda w, o: staff_of(w, "robe_white", "sun", "holy", "gold"),
    "baton_marees": lambda w, o: staff_of(w, "sea", "wave", "foam", "coral"),
    "baton_vie": lambda w, o: staff_of(w, "bark", "tree", "holy", "leaf"),
    "baton_jugement": lambda w, o: staff_of(w, "wood_light", "hammer", "ember", "gold"),
    "baton_etoile": lambda w, o: staff_of(w, "nebula", "starcrown", "astral", "gold"),
}


def build_weapon(wid, bake=True):
    mat = vlib.setup()
    arm = make_armature()
    weapon, offhand = Skinned(), Skinned()
    WEAPON_BUILDERS[wid](weapon, offhand)
    objs = []
    for part_name, part in (("Weapon", weapon), ("Offhand", offhand)):
        if len(part.bm.verts):
            objs.append(skinned_object(part_name, part, mat, arm))
        else:
            part.bm.free()
    if bake:
        vlib.painted_bake(objs, f"weapon_{wid}", size=512, height=2.0, rest_armature=arm)
    os.makedirs(WEAPON_DIR, exist_ok=True)
    for o in [o for o in bpy.data.objects if o.type == "MESH" and o not in objs]:
        bpy.data.objects.remove(o, do_unlink=True)  # sphère d'éclairage laissée par la cuisson
    vlib.select_only([arm] + objs)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(WEAPON_DIR, wid + ".glb"), export_format="GLB", use_selection=True,
        export_yup=True, export_apply=True, export_animations=False, export_def_bones=True)
    print(f"[Vaelmyr] weapons/{wid}.glb : " + ", ".join(f"{o.name} {len(o.data.polygons)} faces" for o in objs))
    return arm, objs


def main():
    args = vlib.cli_args()
    if "--weapons" in args:
        which = args[args.index("--weapons") + 1] if args.index("--weapons") + 1 < len(args) else "all"
        ids = list(WEAPON_BUILDERS) if which == "all" else which.split(",")
        for wid in ids:
            arm, objs = build_weapon(wid, bake="--no-bake" not in args)
        if "--preview" in args:
            path = args[args.index("--preview") + 1]
            vlib.preview_setup(path, (2.2, 3.6, 2.0), (0, 0, 1.2), res=(700, 900), lens=50, ground=8, sun_z=160)
            bpy.ops.render.render(write_still=True)
        return
    which = args[args.index("--class") + 1] if "--class" in args else "all"
    names = CLASSES if which == "all" else list(NPC_BUILDERS) if which == "npcs" else [which]
    skin = args[args.index("--skin") + 1] if "--skin" in args else ""
    for name in names:
        arm, objs = build_class(name, bake="--no-bake" not in args, skin=skin)
    if "--preview" in args and len(names) == 1:
        path = args[args.index("--preview") + 1]
        posename = args[args.index("--pose") + 1] if "--pose" in args else "idle"
        frame = int(args[args.index("--frame") + 1]) if "--frame" in args else 0
        arm.animation_data.action = bpy.data.actions[posename]
        bpy.context.scene.frame_set(frame)
        shown_tool = args[args.index("--tool") + 1] if "--tool" in args else ""
        for o in objs:
            if o.name.startswith("Tool_"):
                o.hide_render = o.name != "Tool_" + shown_tool
            elif o.name in ("Weapon", "Offhand"):
                o.hide_render = shown_tool != ""
        vlib.preview_setup(path, (2.2, 3.6, 2.0), (0, 0, 1.0), res=(900, 1000), lens=50, ground=8, sun_z=160)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
