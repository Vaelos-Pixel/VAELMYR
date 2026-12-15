"""Personnage joueur low-poly stylisé, avec squelette et animations (idle, run, work).

Usage : blender --background --factory-startup --python tools/blender/build_character.py
        [-- --preview chemin.png [--pose idle|run|work] [--frame N]]

Le personnage regarde vers +Y dans Blender (soit -Z dans Godot).
Chaque partie du corps suit un seul os (skinning rigide) : simple et propre en low-poly.
Les objets « Weapon » et « Armor » sont séparés pour être affichés/cachés par le jeu.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Quaternion, Vector

sys.path.insert(0, os.path.dirname(__file__))
import vlib  # noqa: E402
from vlib import box, cyl, limb, rounded_box  # noqa: E402

FPS = 30

BONES = {
    # nom: (tête, queue, parent)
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


class Skinned:
    """bmesh + poids : chaque pièce ajoutée est liée à un os."""

    def __init__(self):
        self.bm = bmesh.new()
        self.dl = self.bm.verts.layers.deform.verify()

    def bind(self, result, bone):
        verts = result[0] if isinstance(result, tuple) else result
        gi = GROUPS.index(bone)
        for v in verts:
            v[self.dl][gi] = 1.0


def cape_mesh(bm):
    top_w, bot_w = 0.19, 0.27
    pts = [(-top_w, -0.15, 1.36), (top_w, -0.15, 1.36), (bot_w, -0.27, 0.68), (-bot_w, -0.27, 0.68)]
    t = 0.035
    outer = [bm.verts.new((x, y - t, z)) for x, y, z in pts]
    inner = [bm.verts.new(p) for p in pts]
    f_out = bm.faces.new((outer[0], outer[3], outer[2], outer[1]))
    f_in = bm.faces.new((inner[0], inner[1], inner[2], inner[3]))
    sides = [bm.faces.new((outer[i], outer[(i + 1) % 4], inner[(i + 1) % 4], inner[i])) for i in range(4)]
    vlib.paint(bm, [f_out], "cape")
    vlib.paint(bm, [f_in] + sides, "cape_dark")
    return outer + inner


def build_body(sk):
    bm = sk.bm
    for side, s in (("L", 1), ("R", -1)):
        x = 0.11 * s
        # Jambes
        sk.bind(box(bm, (0.15, 0.27, 0.13), (x, 0.04, 0.065), "boots"), f"shin.{side}")
        sk.bind(cyl(bm, 0.085, 0.09, 0.14, 6, (x, 0, 0.11), "boots"), f"shin.{side}")
        sk.bind(limb(bm, (x, 0, 0.22), (x, 0, 0.53), 0.07, 0.08, 6, "pants"), f"shin.{side}")
        sk.bind(limb(bm, (x, 0, 0.5), (x * 1.04, 0, 0.92), 0.085, 0.105, 6, "pants"), f"thigh.{side}")
        # Bras
        ax = 0.26 * s
        sk.bind(rounded_box(bm, (0.17, 0.17, 0.14), (0.25 * s, 0, 1.33), "tunic_dark"), "spine")
        sk.bind(limb(bm, (ax, 0, 1.31), (0.29 * s, 0, 1.05), 0.066, 0.06, 6, "tunic"), f"upper_arm.{side}")
        sk.bind(limb(bm, (0.29 * s, 0, 1.07), (0.31 * s, 0, 0.84), 0.055, 0.05, 6, "skin"), f"forearm.{side}")
        sk.bind(limb(bm, (0.293 * s, 0, 1.0), (0.31 * s, 0, 0.86), 0.066, 0.062, 6, "leather"), f"forearm.{side}")
        sk.bind(rounded_box(bm, (0.1, 0.11, 0.12), (0.315 * s, 0.01, 0.78), "skin"), f"forearm.{side}")
    # Bassin, ceinture, tunique
    sk.bind(rounded_box(bm, (0.36, 0.25, 0.2), (0, 0, 0.93), "pants"), "hips")
    sk.bind(cyl(bm, 0.215, 0.195, 0.17, 8, (0, 0, 0.86), "tunic_dark"), "hips")
    sk.bind(box(bm, (0.41, 0.28, 0.07), (0, 0, 1.0), "belt"), "hips")
    sk.bind(box(bm, (0.08, 0.03, 0.06), (0, 0.145, 1.0), "gold"), "hips")
    sk.bind(box(bm, (0.09, 0.06, 0.11), (0.17, 0.1, 0.93), "leather"), "hips")  # sacoche
    sk.bind(rounded_box(bm, (0.42, 0.28, 0.40), (0, 0, 1.19), "tunic"), "spine")
    sk.bind(box(bm, (0.06, 0.02, 0.3), (0, 0.142, 1.18), "tunic_dark"), "spine")  # lacet
    sk.bind(cyl(bm, 0.11, 0.1, 0.06, 8, (0, 0, 1.37), "tunic_dark"), "spine")
    # Tête
    sk.bind(cyl(bm, 0.06, 0.06, 0.1, 6, (0, 0, 1.37), "skin"), "head")
    sk.bind(rounded_box(bm, (0.34, 0.32, 0.34), (0, 0, 1.6), "skin"), "head")
    sk.bind(rounded_box(bm, (0.37, 0.35, 0.18), (0, -0.015, 1.725), "hair", roundness=0.5), "head")
    sk.bind(rounded_box(bm, (0.36, 0.13, 0.26), (0, -0.115, 1.6), "hair"), "head")
    sk.bind(box(bm, (0.31, 0.06, 0.07), (0, 0.15, 1.705), "hair_dark", rot=(0.25, 0, 0)), "head")
    for s in (1, -1):
        sk.bind(box(bm, (0.042, 0.02, 0.068), (0.075 * s, 0.163, 1.6), "eye"), "head")
        sk.bind(box(bm, (0.08, 0.02, 0.022), (0.078 * s, 0.163, 1.68), "hair_dark", rot=(0, 0.12 * s, 0)), "head")
        sk.bind(box(bm, (0.04, 0.07, 0.09), (0.175 * s, 0.0, 1.585), "skin_shade"), "head")
    sk.bind(box(bm, (0.05, 0.05, 0.07), (0, 0.172, 1.545), "skin_shade"), "head")
    # Cape
    sk.bind(cape_mesh(bm), "cape")


def build_armor(sk):
    bm = sk.bm
    sk.bind(rounded_box(bm, (0.47, 0.33, 0.34), (0, 0, 1.21), "steel"), "spine")
    sk.bind(box(bm, (0.44, 0.31, 0.05), (0, 0, 1.06), "steel_dark"), "spine")
    for side, s in (("L", 1), ("R", -1)):
        sk.bind(rounded_box(bm, (0.21, 0.22, 0.12), (0.27 * s, 0, 1.39), "steel_dark"), "spine")
        sk.bind(box(bm, (0.09, 0.03, 0.03), (0.27 * s, 0.11, 1.42), "gold"), "spine")


def build_weapon(sk):
    bm = sk.bm
    hx, hz = -0.315, 0.78  # main droite
    sk.bind(box(bm, (0.035, 0.16, 0.035), (hx, 0.01, hz), "leather"), "forearm.R")
    sk.bind(box(bm, (0.05, 0.05, 0.05), (hx, -0.09, hz), "gold"), "forearm.R")
    sk.bind(box(bm, (0.05, 0.04, 0.22), (hx, 0.11, hz), "gold_dark"), "forearm.R")
    blade = box(bm, (0.02, 0.62, 0.075), (hx, 0.44, hz), "steel")
    tip = [v for v in blade[0] if v.co.y > 0.5]
    for v in tip:
        v.co.z = hz + (v.co.z - hz) * 0.25
    sk.bind(blade, "forearm.R")


def make_armature():
    arm_data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    vlib.select_only([arm])
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    for name, (head, tail, parent) in BONES.items():
        b = arm_data.edit_bones.new(name)
        b.head, b.tail = head, tail
        b.roll = 0.0
        if parent:
            b.parent = eb[parent]
            b.use_connect = Vector(head) == Vector(BONES[parent][1])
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
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return obj


# --- Animation --------------------------------------------------------------

def world_rot(arm, bone, axis, deg):
    """Rotation autour d'un axe du monde (au repos), exprimée dans l'espace local de l'os."""
    m = arm.data.bones[bone].matrix_local.to_3x3().inverted()
    return Quaternion((m @ Vector(axis)).normalized(), math.radians(deg))


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def pose(arm, frame, rots, hips_z=0.0):
    """rots : {os: [(axe, degrés), ...]} ; les os absents reviennent au repos."""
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
    return act


def anim_idle(arm):
    new_action(arm, "idle")
    n = 60
    for f in range(0, n + 1, 5):
        t = f / n * math.tau
        b = math.sin(t)
        pose(arm, f, {
            "spine": [(X, -2 - 1.5 * b)],
            "head": [(X, 1.5 * b), (Z, 3 * math.sin(t * 0.5))],
            "upper_arm.L": [(Y, -7 - 2 * b), (X, 3)],
            "upper_arm.R": [(Y, 7 + 2 * b), (X, 3)],
            "forearm.L": [(X, 14 + 3 * b)],
            "forearm.R": [(X, 14 + 3 * b)],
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
    """Coup de haut en bas (récolte / attaque), en boucle."""
    new_action(arm, "work")
    keys = [  # (frame, bras droit vers l'avant, coude, torsion, buste)
        (0, 20, 30, 0, -4),
        (8, 165, 40, -18, 6),
        (11, 170, 30, -20, 8),
        (15, 25, 5, 14, -16),
        (18, 15, 15, 10, -12),
        (26, 20, 30, 0, -4),
    ]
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


def main():
    args = vlib.cli_args()
    mat = vlib.setup()
    bpy.context.scene.render.fps = FPS
    arm = make_armature()
    body, armor, weapon = Skinned(), Skinned(), Skinned()
    build_body(body)
    build_armor(armor)
    build_weapon(weapon)
    objs = [skinned_object("Body", body, mat, arm), skinned_object("Armor", armor, mat, arm),
            skinned_object("Weapon", weapon, mat, arm)]
    anim_idle(arm)
    anim_run(arm)
    anim_work(arm)
    arm.animation_data.action = bpy.data.actions["idle"]
    for o in objs:
        print(f"[Vaelmyr] {o.name}: {len(o.data.polygons)} faces")
    vlib.export_glb([arm] + objs, "character.glb", animations=True)

    if "--preview" in args:
        path = args[args.index("--preview") + 1]
        posename = args[args.index("--pose") + 1] if "--pose" in args else "idle"
        frame = int(args[args.index("--frame") + 1]) if "--frame" in args else 0
        arm.animation_data.action = bpy.data.actions[posename]
        bpy.context.scene.frame_set(frame)
        if "--rest" in args:
            for o in objs:
                o.modifiers["Armature"].show_render = False
        if "--no-gear" in args:
            objs[1].hide_render = True
        vlib.preview_setup(path, (2.2, 3.6, 2.0), (0, 0, 0.95), res=(900, 1000), lens=55, ground=8, sun_z=160)
        bpy.ops.render.render(write_still=True)


main()
