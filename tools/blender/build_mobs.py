"""Monstres de Vaelmyr (loup, sanglier, ours des glaces, golem de givre, spectre).

Chaque monstre est fait de pièces séparées (Body, Head, LegFL..., ArmL...) dont l'origine est
sur l'articulation : Godot les anime par code (pattes qui marchent, tête qui mord, bras qui frappent).
Face avant vers +Y (comme les héros).

Usage : blender --background --factory-startup --python tools/blender/build_mobs.py [-- --no-bake] [-- --preview out.png]
Sortie : assets/models/mobs/<id>.glb
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402
from vlib import box, cyl, faces_of, limb, paint, rounded_box  # noqa: E402

OUT = os.path.join(vlib.MODELS_DIR, "mobs")


class Parts:
    """Construit des pièces dont l'origine est un pivot (coordonnées données en absolu)."""

    def __init__(self, mat):
        self.mat = mat
        self.objs = []

    def add(self, name, pivot, build):
        bm = bmesh.new()
        build(bm)
        bmesh.ops.translate(bm, verts=bm.verts, vec=-Vector(pivot))
        obj = vlib.new_object(name, bm, self.mat)
        obj.location = pivot
        self.objs.append(obj)
        return obj


def ico(bm, r, loc, color, subdiv=1, scale=(1, 1, 1), jitter=0.0, rng=None):
    verts = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=r)["verts"]
    for v in verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
        if jitter and rng:
            v.co += Vector([rng.uniform(-jitter, jitter) for _ in range(3)])
    bmesh.ops.translate(bm, verts=verts, vec=loc)
    paint(bm, faces_of(verts), color)
    return verts


def shade(bm, verts, top, mid, bottom, up=0.4, down=-0.3):
    for f in faces_of(verts):
        f.normal_update()
        paint(bm, [f], top if f.normal.z > up else bottom if f.normal.z < down else mid)


# --- Quadrupèdes ---------------------------------------------------------------

def quadruped(p, fur, fur_dark, belly, body_len, body_h, body_w, leg_len, leg_r, head_build, tail=True,
              legs_color=None):
    hip_z = leg_len
    hy = body_len * 0.36  # avant / arrière des pattes

    def body(bm):
        v = rounded_box(bm, (body_w, body_len, body_h), (0, 0, hip_z + body_h * 0.42), fur, roundness=0.45)[0]
        shade(bm, v, fur, fur, fur_dark)
        v2 = rounded_box(bm, (body_w * 1.12, body_len * 0.42, body_h * 1.12), (0, body_len * 0.24, hip_z + body_h * 0.48),
                         fur, roundness=0.5)[0]
        shade(bm, v2, fur, fur, belly)
        rounded_box(bm, (body_w * 0.7, body_len * 0.7, 0.05), (0, 0, hip_z + body_h * 0.0), belly)
    p.add("Body", (0, 0, hip_z), body)

    for name, x, y in (("LegFL", 1, 1), ("LegFR", -1, 1), ("LegBL", 1, -1), ("LegBR", -1, -1)):
        px, py = x * body_w * 0.32, y * hy
        def leg(bm, px=px, py=py):
            limb(bm, (px, py, hip_z + 0.05), (px, py + 0.02, 0.08), leg_r, leg_r * 0.8, 6, legs_color or fur_dark)
            box(bm, (leg_r * 2.2, leg_r * 2.8, 0.08), (px, py + 0.05, 0.04), fur_dark)
        p.add(name, (px, py, hip_z), leg)

    neck = (0, body_len * 0.46, hip_z + body_h * 0.6)
    p.add("Head", neck, lambda bm: head_build(bm, Vector(neck)))
    if tail:
        root = (0, -body_len * 0.5, hip_z + body_h * 0.7)
        def tail_build(bm):
            limb(bm, root, (0, -body_len * 0.5 - 0.45, hip_z + body_h * 0.45), 0.09, 0.05, 6, fur)
            ico(bm, 0.08, (0, -body_len * 0.5 - 0.48, hip_z + body_h * 0.43), belly)
        p.add("Tail", root, tail_build)


def wolf_head(bm, n):
    rounded_box(bm, (0.42, 0.42, 0.38), (n.x, n.y + 0.18, n.z + 0.12), "rock", roundness=0.45)
    rounded_box(bm, (0.24, 0.34, 0.2), (n.x, n.y + 0.48, n.z + 0.03), "rock_light", roundness=0.35)
    box(bm, (0.1, 0.08, 0.08), (n.x, n.y + 0.66, n.z + 0.08), "shadow")
    for s in (1, -1):
        cyl(bm, 0.08, 0.0, 0.22, 4, (n.x + 0.12 * s, n.y + 0.12, n.z + 0.28), "rock_dark", rot=(-0.2, 0.25 * s, 0))
        box(bm, (0.06, 0.03, 0.05), (n.x + 0.1 * s, n.y + 0.4, n.z + 0.2), "gold")
    box(bm, (0.2, 0.04, 0.03), (n.x, n.y + 0.6, n.z - 0.06), "cloth_white")  # crocs
    rounded_box(bm, (0.46, 0.3, 0.3), (n.x, n.y, n.z - 0.04), "cloth_white", roundness=0.5)  # fourrure du cou


def boar_head(bm, n):
    rounded_box(bm, (0.5, 0.5, 0.48), (n.x, n.y + 0.2, n.z - 0.02), "bark_dark", roundness=0.4)
    cyl(bm, 0.14, 0.16, 0.28, 8, (n.x, n.y + 0.44, n.z - 0.08), "skin_shade", rot=(-math.pi / 2, 0, 0))
    box(bm, (0.16, 0.03, 0.1), (n.x, n.y + 0.72, n.z - 0.08), "shadow")
    for s in (1, -1):
        limb(bm, (n.x + 0.12 * s, n.y + 0.5, n.z - 0.18), (n.x + 0.2 * s, n.y + 0.64, n.z + 0.08), 0.04, 0.01, 5, "horn")
        box(bm, (0.05, 0.03, 0.05), (n.x + 0.14 * s, n.y + 0.42, n.z + 0.1), "bauble_red")
        cyl(bm, 0.08, 0.0, 0.16, 4, (n.x + 0.18 * s, n.y + 0.04, n.z + 0.22), "bark_dark", rot=(0, 0.6 * s, 0))
    for k in range(5):  # crinière
        box(bm, (0.06, 0.14, 0.2), (n.x, n.y - 0.1 - k * 0.18, n.z + 0.28 - k * 0.02), "hair_black", rot=(-0.3, 0, 0))


def bear_head(bm, n):
    rounded_box(bm, (0.6, 0.6, 0.55), (n.x, n.y + 0.25, n.z + 0.1), "snow", roundness=0.5)
    rounded_box(bm, (0.32, 0.36, 0.26), (n.x, n.y + 0.6, n.z - 0.02), "snow_shade", roundness=0.4)
    box(bm, (0.14, 0.08, 0.1), (n.x, n.y + 0.8, n.z + 0.04), "shadow")
    for s in (1, -1):
        ico(bm, 0.1, (n.x + 0.24 * s, n.y + 0.18, n.z + 0.38), "snow_shade")
        box(bm, (0.06, 0.03, 0.06), (n.x + 0.14 * s, n.y + 0.55, n.z + 0.22), "shadow")
    box(bm, (0.22, 0.04, 0.04), (n.x, n.y + 0.72, n.z - 0.14), "cloth_white")
    box(bm, (0.36, 0.06, 0.05), (n.x, n.y + 0.5, n.z - 0.12), "shadow")


# --- Créatures -------------------------------------------------------------------

def build_wolf(p):
    quadruped(p, "rock", "rock_dark", "cloth_white", 1.15, 0.5, 0.5, 0.55, 0.075, wolf_head)


def build_boar(p):
    quadruped(p, "bark", "bark_dark", "fur", 1.05, 0.62, 0.62, 0.42, 0.085, boar_head, tail=True,
              legs_color="hair_black")


def build_bear(p):
    quadruped(p, "snow", "snow_shade", "snow_shade", 1.7, 0.95, 0.95, 0.75, 0.16, bear_head,
              tail=False, legs_color="snow")


def build_golem(p):
    rng = random.Random(5)
    hip = 1.05

    def body(bm):
        v = ico(bm, 0.75, (0, 0, hip + 0.85), "rock", 1, (1.15, 0.85, 1.0), 0.08, rng)
        shade(bm, v, "snow", "rock", "rock_dark", up=0.55)
        ico(bm, 0.45, (0, 0, hip + 0.15), "rock_dark", 1, (1.0, 0.8, 0.8), 0.05, rng)
        for k in range(5):  # cristaux dans le dos
            a = -0.9 + k * 0.45
            cyl(bm, 0.14, 0.0, 0.7 + rng.uniform(0, 0.4), 5, (math.sin(a) * 0.5, -0.45, hip + 1.2 + math.cos(a) * 0.2),
                "crystal", rot=(-0.6, a * 0.6, 0))
        ico(bm, 0.18, (0, 0.62, hip + 0.9), "crystal", 1)  # cœur de givre
    p.add("Body", (0, 0, hip), body)

    def head(bm):
        v = ico(bm, 0.32, (0, 0.18, hip + 1.65), "rock_light", 1, (1.1, 1.0, 0.85), 0.04, rng)
        shade(bm, v, "snow", "rock_light", "rock")
        for s in (1, -1):
            box(bm, (0.1, 0.05, 0.06), (0.11 * s, 0.45, hip + 1.68), "crystal")
    p.add("Head", (0, 0.1, hip + 1.45), head)
    for name, s in (("ArmL", 1), ("ArmR", -1)):
        sh = (0.85 * s, 0.05, hip + 1.15)
        def arm(bm, s=s, sh=sh):
            ico(bm, 0.3, sh, "rock_dark", 1, (1, 1, 1), 0.04, rng)
            limb(bm, sh, (0.95 * s, 0.15, hip + 0.45), 0.22, 0.2, 6, "rock")
            v = ico(bm, 0.34, (0.98 * s, 0.2, hip + 0.25), "rock_light", 1, (1, 1, 1), 0.05, rng)
            shade(bm, v, "snow", "rock_light", "rock_dark")
        p.add(name, sh, arm)
    for name, s in (("LegL", 1), ("LegR", -1)):
        top = (0.35 * s, 0, hip)
        def leg(bm, s=s, top=top):
            limb(bm, top, (0.4 * s, 0.05, 0.2), 0.22, 0.24, 6, "rock_dark")
            v = ico(bm, 0.3, (0.4 * s, 0.1, 0.18), "rock", 1, (1, 1.2, 0.6), 0.03, rng)
            shade(bm, v, "rock_light", "rock", "rock_dark")
        p.add(name, top, leg)


def build_wraith(p):
    rng = random.Random(9)
    base = 0.55  # il flotte

    def body(bm):
        v, _ = cyl(bm, 0.42, 0.2, 1.2, 8, (0, 0, base), "purple_dark")
        for vert in v:  # bas de la robe déchiré
            if vert.co.z < base + 0.01:
                vert.co.z -= rng.uniform(0.0, 0.35)
        cyl(bm, 0.24, 0.3, 0.3, 8, (0, 0, base + 1.1), "shadow")
        rounded_box(bm, (0.5, 0.48, 0.55), (0, -0.04, base + 1.55), "purple_dark", roundness=0.45)
        box(bm, (0.32, 0.08, 0.3), (0, 0.2, base + 1.5), "shadow")
        for s in (1, -1):
            box(bm, (0.07, 0.04, 0.05), (0.07 * s, 0.24, base + 1.55), "crystal")
        ico(bm, 0.12, (0, 0.32, base + 0.95), "crystal", 1)
    p.add("Body", (0, 0, base), body)
    for name, s in (("ArmL", 1), ("ArmR", -1)):
        sh = (0.3 * s, 0, base + 1.25)
        def arm(bm, s=s, sh=sh):
            limb(bm, sh, (0.42 * s, 0.25, base + 0.8), 0.09, 0.16, 6, "purple_dark")
            for k in range(3):
                limb(bm, (0.44 * s, 0.28, base + 0.75), (0.44 * s + (k - 1) * 0.05, 0.4, base + 0.55), 0.02, 0.005, 4,
                     "shadow_light")
        p.add(name, sh, arm)


CREATURES = {"wolf": build_wolf, "boar": build_boar, "bear": build_bear, "golem": build_golem,
             "wraith": build_wraith}


def lineup(path):
    mat = vlib.setup()
    for i, name in enumerate(CREATURES):
        p = Parts(mat)
        CREATURES[name](p)
        for o in p.objs:
            o.location.rotate(Euler((0, 0, math.radians(145))))
            o.rotation_euler.z = math.radians(145)
            o.location.x += (i - 2) * 3.4
    vlib.preview_setup(path, (0, -15, 5), (0, 0, 1.0), res=(1800, 700), lens=26, ground=40)
    bpy.ops.render.render(write_still=True)


def main():
    args = vlib.cli_args()
    if "--lineup" in args:
        lineup(args[args.index("--lineup") + 1])
        return
    os.makedirs(OUT, exist_ok=True)
    wanted = [a for a in args if a in CREATURES] or list(CREATURES)
    for name in wanted:
        mat = vlib.setup()
        p = Parts(mat)
        CREATURES[name](p)
        if "--no-bake" not in args:
            vlib.painted_bake(p.objs, f"mob_{name}", size=1024, height=2.0, ao_dist=0.3)
        vlib.select_only(p.objs)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                                  use_selection=True, export_yup=True, export_apply=True)
        print(f"[Vaelmyr] {name}.glb : {sum(len(o.data.polygons) for o in p.objs)} faces")
        if "--preview" in args and len(wanted) == 1:
            vlib.preview_setup(args[args.index("--preview") + 1], (2.6, 3.4, 2.2), (0, 0, 0.8), res=(900, 800),
                               lens=40, ground=10, sun_z=160)
            bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
