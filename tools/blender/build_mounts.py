"""Montures de Vaelmyr : âne bâté (avec ses sacoches), cheval de trait, renne de Noël, loup des neiges.

Comme les monstres, chaque monture est faite de pièces séparées dont l'origine est sur l'articulation
(Body, Neck, Head, Tail, LegFL, LegFR, LegBL, LegBR) : Godot les anime par code (pas, trot, tête qui hoche).
Le cavalier s'assied sur un point « Saddle » (objet vide exporté) en haut du dos. Face avant vers +Y.

Usage : blender --background --factory-startup --python tools/blender/build_mounts.py [-- ane] [-- --preview out.png]
          [-- --lineup out.png]
Sortie : assets/models/mounts/<id>.glb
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

OUT = os.path.join(vlib.MODELS_DIR, "mounts")


class Parts:
    def __init__(self, mat):
        self.mat = mat
        self.objs = []
        self.saddle = None

    def add(self, name, pivot, build, parent=None):
        bm = bmesh.new()
        build(bm)
        bmesh.ops.translate(bm, verts=bm.verts, vec=-Vector(pivot))
        obj = vlib.new_object(name, bm, self.mat)
        obj.location = pivot
        if parent is not None:  # articulation emboîtée (genou dans la cuisse, sabot dans le canon...)
            bpy.context.view_layer.update()
            obj.parent = parent
            obj.matrix_parent_inverse = parent.matrix_world.inverted()
        self.objs.append(obj)
        return obj

    def find(self, name):
        for o in self.objs:
            if o.name == name:
                return o
        return None

    def mark_saddle(self, loc):
        empty = bpy.data.objects.new("Saddle", None)
        bpy.context.scene.collection.objects.link(empty)
        empty.location = loc
        self.saddle = empty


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


class Spec:
    """Proportions d'un équidé (ou d'un renne)."""

    def __init__(self, **kw):
        self.body_len = 1.5
        self.body_h = 0.72
        self.body_w = 0.62
        self.leg_len = 0.8
        self.leg_r = 0.085
        self.neck_len = 0.55
        self.neck_up = 0.75  # pente du cou (0 = horizontal, 1 = vertical)
        self.head_len = 0.62
        self.coat = "bark"
        self.coat_dark = "bark_dark"
        self.belly = "plaster"
        self.mane = "hair_black"
        self.hoof = "shadow"
        self.muzzle = "plaster_shade"
        self.ears = 0.16
        self.tail = "tuft"
        self.feathers = False  # poils au-dessus des sabots (cheval de trait)
        self.paws = False  # loup : pattes à coussinets au lieu de sabots
        self.__dict__.update(kw)


def equine(p, s, rng):
    """Équidé (ou renne, ou loup) en pièces articulées : Body, Neck, Head (+ EarL/EarR), Tail (+ TailTip),
    et pour chaque patte trois segments emboîtés : LegXX (épaule/hanche) > ShinXX (genou/jarret) > HoofXX (boulet).
    Godot plie ces articulations par code pour un pas, un trot et un galop réalistes."""
    hip = s.leg_len
    top = hip + s.body_h
    hy = s.body_len * 0.36

    def body(bm):
        # tronc : barillet arrondi, poitrail bombé, croupe ronde, ventre qui remonte vers les flancs
        v = rounded_box(bm, (s.body_w, s.body_len * 0.92, s.body_h * 0.92), (0, 0, hip + s.body_h * 0.52), s.coat,
                        roundness=0.55)[0]
        shade(bm, v, s.coat, s.coat, s.belly, up=0.6, down=-0.45)
        v = ico(bm, s.body_h * 0.58, (0, s.body_len * 0.36, hip + s.body_h * 0.55), s.coat, 2,
                (s.body_w / s.body_h * 0.92, 0.95, 1.0))
        shade(bm, v, s.coat, s.coat, s.belly, up=0.6, down=-0.45)
        v = ico(bm, s.body_h * 0.6, (0, -s.body_len * 0.33, hip + s.body_h * 0.6), s.coat, 2,
                (s.body_w / s.body_h * 0.98, 0.95, 0.95))
        shade(bm, v, s.coat, s.coat, s.coat_dark, up=0.6, down=-0.45)
        # garrot (bosse au-dessus des épaules) et muscles des épaules et des cuisses
        ico(bm, s.body_h * 0.3, (0, s.body_len * 0.38, top - 0.02), s.coat, 2, (s.body_w / s.body_h * 1.4, 1.2, 0.6))
        for side in (1, -1):
            ico(bm, s.body_h * 0.36, (side * s.body_w * 0.4, hy + 0.04, hip + s.body_h * 0.3), s.coat, 2, (0.55, 1.0, 1.4))
            v = ico(bm, s.body_h * 0.44, (side * s.body_w * 0.4, -hy, hip + s.body_h * 0.36), s.coat, 2, (0.6, 1.15, 1.3))
            shade(bm, v, s.coat, s.coat, s.coat_dark, up=0.7, down=-0.5)
    p.add("Body", (0, 0, hip), body)

    # Pattes : épaule ou hanche -> genou (jarret à l'arrière, plié vers l'arrière) -> boulet -> sabot
    for name, x, y in (("FL", 1, 1), ("FR", -1, 1), ("BL", 1, -1), ("BR", -1, -1)):
        back = y < 0
        px, py = x * s.body_w * 0.3, y * hy
        top_j = Vector((px, py, hip + 0.1))
        knee = Vector((px, py + (-0.1 if back else 0.03), hip * 0.5))
        fet = Vector((px, py + (0.0 if back else 0.02), hip * 0.13))

        def upper(bm, top_j=top_j, knee=knee, back=back):
            limb(bm, tuple(top_j), tuple(knee), s.leg_r * (1.9 if back else 1.6), s.leg_r * 1.05, 10, s.coat)
            ico(bm, s.leg_r * 1.15, tuple(knee), s.coat, 2)
        def lower(bm, knee=knee, fet=fet, back=back):
            limb(bm, tuple(knee), tuple(fet), s.leg_r * 0.95, s.leg_r * 0.78, 10, s.coat_dark if back else s.coat)
            ico(bm, s.leg_r * 0.95, tuple(fet), s.coat_dark, 2, (1.0, 1.1, 0.9))
        def foot(bm, fet=fet):
            low = Vector((fet.x, fet.y + 0.03, 0.06))
            limb(bm, tuple(fet), tuple(low), s.leg_r * 0.85, s.leg_r * 1.0, 10, s.coat_dark)
            if s.feathers:  # fanons du cheval de trait
                cyl(bm, s.leg_r * 2.0, s.leg_r * 1.35, 0.18, 12, (low.x, low.y, 0.07), s.belly)
            if s.paws:  # loup : patte ronde à coussinets
                rounded_box(bm, (s.leg_r * 2.4, s.leg_r * 2.8, 0.1), (low.x, low.y + 0.04, 0.05), s.coat_dark, roundness=0.6)
                for k in (-1, 0, 1):
                    ico(bm, s.leg_r * 0.4, (low.x + k * s.leg_r * 0.7, low.y + s.leg_r * 1.4, 0.04), s.belly, 1)
            else:
                v = cyl(bm, s.leg_r * 1.2, s.leg_r * 1.5, 0.12, 12, (low.x, low.y + 0.02, 0.0), s.hoof)[0]
                for vert in v:  # sabot un peu plus long devant
                    if vert.co.y > low.y + 0.02:
                        vert.co.y += 0.025
        leg = p.add("Leg" + name, tuple(top_j), upper)
        shin = p.add("Shin" + name, tuple(knee), lower, parent=leg)
        p.add("Hoof" + name, tuple(fet), foot, parent=shin)

    # Cou : du garrot vers l'avant et le haut, crinière en mèches
    root = Vector((0, s.body_len * 0.42, top - s.body_h * 0.22))
    neck_dir = Vector((0, 1.0 - s.neck_up, s.neck_up)).normalized()
    head_at = root + neck_dir * s.neck_len

    def neck(bm):
        limb(bm, tuple(root), tuple(head_at), s.body_w * 0.38, s.body_w * 0.25, 12, s.coat)
        v = ico(bm, s.body_w * 0.3, tuple(root.lerp(head_at, 0.3) + Vector((0, 0.05, -0.04))), s.coat, 2, (1.0, 1.2, 1.3))
        shade(bm, v, s.coat, s.coat, s.belly, up=0.5, down=-0.4)
        n = 11
        for k in range(n):
            t = k / (n - 1)
            at = root.lerp(head_at, t) + Vector((0, -0.07, 0.13))
            box(bm, (0.07, 0.12, 0.2 + 0.06 * math.sin(k * 1.7)), tuple(at), s.mane,
                rot=(-0.55 + 0.2 * rng.uniform(-1, 1), rng.uniform(-0.15, 0.15), 0))
    p.add("Neck", tuple(root), neck)

    def head(bm):
        h = head_at
        fwd = s.head_len
        rounded_box(bm, (s.body_w * 0.44, 0.34, 0.36), (h.x, h.y + 0.08, h.z + 0.04), s.coat, roundness=0.5)
        rounded_box(bm, (s.body_w * 0.36, fwd * 0.62, 0.26), (h.x, h.y + fwd * 0.52, h.z - 0.1), s.coat,
                    roundness=0.5, rot=(0.35, 0, 0))
        rounded_box(bm, (s.body_w * 0.38, 0.2, 0.2), (h.x, h.y + fwd * 0.9, h.z - 0.22), s.muzzle, roundness=0.55)
        for side in (1, -1):
            ico(bm, 0.028, (h.x + 0.065 * side, h.y + fwd * 1.0, h.z - 0.19), "shadow", 1, (1.0, 0.6, 1.3))  # naseaux
            ico(bm, 0.045, (h.x + s.body_w * 0.215 * side, h.y + 0.18, h.z + 0.1), "eye", 1)  # œil
            ico(bm, 0.015, (h.x + s.body_w * 0.235 * side, h.y + 0.21, h.z + 0.12), "cloth_white", 1)  # reflet
            ico(bm, 0.06, (h.x + s.body_w * 0.2 * side, h.y + 0.02, h.z - 0.06), s.coat, 1, (0.6, 1.0, 1.2))  # joue
        box(bm, (0.14, 0.1, 0.12), (h.x, h.y + 0.12, h.z + 0.24), s.mane, rot=(0.5, 0, 0))  # toupet
    p.add("Head", tuple(head_at), head, parent=p.find("Neck"))
    head_obj = p.objs[-1]
    for side, nm in ((1, "EarL"), (-1, "EarR")):
        base = Vector((head_at.x + 0.1 * side, head_at.y - 0.02, head_at.z + 0.2))
        def ear(bm, base=base, side=side):
            v = cyl(bm, 0.055, 0.0, s.ears, 6, tuple(base), s.coat_dark, rot=(-0.2, 0.3 * side, 0))[0]
            for vert in v:  # oreille aplatie, creusée devant
                vert.co.y = base.y + (vert.co.y - base.y) * 0.55
            cyl(bm, 0.03, 0.0, s.ears * 0.7, 5, tuple(base + Vector((0, 0.02, 0.02))), s.belly, rot=(-0.2, 0.3 * side, 0))
        p.add(nm, tuple(base), ear, parent=head_obj)

    troot = Vector((0, -s.body_len * 0.52, top - 0.12))
    if s.tail == "tuft":  # queue d'âne : fine avec un pompon
        mid = troot + Vector((0, -0.08, -0.3))
        p.add("Tail", tuple(troot), lambda bm: limb(bm, tuple(troot), tuple(mid), 0.045, 0.035, 8, s.coat_dark))
        tail_obj = p.objs[-1]
        def tip(bm):
            limb(bm, tuple(mid), tuple(mid + Vector((0, -0.04, -0.24))), 0.035, 0.03, 8, s.coat_dark)
            ico(bm, 0.09, tuple(mid + Vector((0, -0.05, -0.3))), s.mane, 2, (0.8, 0.8, 1.5))
        p.add("TailTip", tuple(mid), tip, parent=tail_obj)
    elif s.tail == "flow":  # queue de cheval ou de loup : longue et fournie, en deux segments
        mid = troot + Vector((0, -0.2, -0.3))
        def t1(bm):
            for k in range(5):
                a = (k - 2) * 0.05
                limb(bm, tuple(troot), tuple(mid + Vector((a, 0, 0))), 0.085, 0.07, 8, s.mane)
        p.add("Tail", tuple(troot), t1)
        tail_obj = p.objs[-1]
        def t2(bm):
            for k in range(5):
                a = (k - 2) * 0.09
                limb(bm, tuple(mid + Vector((a * 0.3, 0, 0))), tuple(mid + Vector((a, -0.1, -0.5 - 0.05 * abs(k - 2)))),
                     0.07, 0.03, 8, s.mane)
        p.add("TailTip", tuple(mid), t2, parent=tail_obj)
    else:  # renne : petite queue blanche relevée
        p.add("Tail", tuple(troot), lambda bm: ico(bm, 0.11, tuple(troot + Vector((0, -0.04, 0.02))), "cloth_white", 2,
                                                    (1, 0.8, 1.3)))
    return hip, top, root, head_at


def saddle(bm, y, top, w, color, trim):
    """Selle de cuir sur une couverture, sangle sous le ventre."""
    rounded_box(bm, (w * 1.02, 0.62, 0.06), (0, y, top + 0.01), trim, roundness=0.3)  # tapis
    rounded_box(bm, (w * 0.58, 0.5, 0.12), (0, y, top + 0.07), color, roundness=0.45)
    box(bm, (w * 0.4, 0.08, 0.14), (0, y + 0.24, top + 0.15), color)  # pommeau
    box(bm, (w * 0.5, 0.08, 0.12), (0, y - 0.24, top + 0.14), color)  # troussequin
    for side in (1, -1):  # étriers
        box(bm, (0.02, 0.03, 0.36), (side * w * 0.54, y, top - 0.2), "belt")
        box(bm, (0.08, 0.06, 0.02), (side * w * 0.55, y, top - 0.39), "metal")


def build_ane(p):
    """Âne bâté : pelage gris souris, ventre et museau clairs, grandes oreilles, sacoches de voyage."""
    rng = random.Random(3)
    s = Spec(body_len=1.2, body_h=0.6, body_w=0.56, leg_len=0.62, leg_r=0.072, neck_len=0.45, neck_up=0.62,
             head_len=0.6, coat="rock", coat_dark="rock_dark", belly="cloth_white", mane="hair_dark",
             muzzle="cloth_white", ears=0.36, tail="tuft")
    hip, top, _, head_at = equine(p, s, rng)

    def pack(bm):
        y = -0.02
        rounded_box(bm, (0.62, 0.7, 0.07), (0, y, top + 0.0), "cloth", roundness=0.3)  # couverture rouge
        for k in range(4):  # franges dorées
            box(bm, (0.64, 0.04, 0.02), (0, y - 0.3 + k * 0.2, top - 0.03), "gold_dark")
        rounded_box(bm, (0.42, 0.46, 0.14), (0, y, top + 0.1), "plank_dark", roundness=0.4)  # bât
        for side in (1, -1):
            # sacoches de cuir bombées avec rabat, boucle et sangle
            sx = side * 0.44
            v = rounded_box(bm, (0.24, 0.52, 0.4), (sx, y, top - 0.14), "leather", roundness=0.45)[0]
            shade(bm, v, "plank", "leather", "belt")
            rounded_box(bm, (0.26, 0.54, 0.12), (sx, y, top + 0.04), "belt", roundness=0.4)  # rabat
            box(bm, (0.04, 0.06, 0.08), (side * 0.57, y, top - 0.04), "gold")  # boucle
            box(bm, (0.03, 0.04, 0.34), (side * 0.56, y, top - 0.12), "belt")
            # petite gourde et rouleau de couverture
            cyl(bm, 0.07, 0.07, 0.16, 7, (side * 0.6, y + 0.18, top - 0.2), "bark_dark")
        cyl(bm, 0.11, 0.11, 0.62, 8, (0, y - 0.32, top + 0.2), "cloth_blue", rot=(0, math.pi / 2, 0))  # couverture roulée
        for k in (-1, 1):
            cyl(bm, 0.115, 0.115, 0.04, 8, (k * 0.2, y - 0.32, top + 0.2), "belt", rot=(0, math.pi / 2, 0))
        box(bm, (0.6, 0.05, 0.05), (0, y + 0.1, hip + 0.02), "belt")  # sangle sous le ventre
    p.add("Pack", (0, 0, top), pack)
    # licol (petit harnais de tête) sur la tête : on l'ajoute à l'objet Head en reconstruisant un objet dédié
    def halter(bm):
        h = head_at
        box(bm, (0.32, 0.03, 0.04), (h.x, h.y + 0.44, h.z - 0.08), "cloth")
        box(bm, (0.3, 0.03, 0.04), (h.x, h.y + 0.06, h.z + 0.18), "cloth")
        for side in (1, -1):
            box(bm, (0.03, 0.4, 0.04), (h.x + 0.15 * side, h.y + 0.25, h.z + 0.04), "cloth", rot=(0.35, 0, 0))
        cyl(bm, 0.035, 0.035, 0.04, 6, (h.x, h.y + 0.56, h.z - 0.14), "gold")
        box(bm, (0.04, 0.04, 0.04), (h.x, h.y + 0.5, h.z - 0.3), "gold")  # clochette
    p.add("Halter", tuple(head_at), halter, parent=p.find("Head"))
    p.mark_saddle((0, -0.02, top + 0.2))


def build_cheval(p):
    """Cheval de trait : robe baie, crins noirs, balzanes, selle de cuir et tapis bleu."""
    rng = random.Random(5)
    s = Spec(body_len=1.6, body_h=0.78, body_w=0.66, leg_len=0.86, leg_r=0.095, neck_len=0.7, neck_up=0.7,
             head_len=0.7, coat="leather", coat_dark="bark", belly="plank_dark", mane="hair_black",
             muzzle="bark_dark", ears=0.16, tail="flow", feathers=True)
    hip, top, _, head_at = equine(p, s, rng)

    def tack(bm):
        saddle(bm, 0.05, top, s.body_w, "belt", "cloth_blue")
        box(bm, (s.body_w * 1.02, 0.06, 0.06), (0, 0.05, hip + 0.02), "belt")
    p.add("Tack", (0, 0, top), tack)

    def bridle(bm):
        h = head_at
        box(bm, (0.32, 0.03, 0.04), (h.x, h.y + 0.5, h.z - 0.1), "belt")
        box(bm, (0.32, 0.03, 0.04), (h.x, h.y + 0.08, h.z + 0.2), "belt")
        box(bm, (0.05, 0.08, 0.05), (h.x, h.y + 0.24, h.z + 0.26), "gold")
        for side in (1, -1):
            box(bm, (0.03, 0.46, 0.04), (h.x + 0.16 * side, h.y + 0.28, h.z + 0.04), "belt", rot=(0.35, 0, 0))
            cyl(bm, 0.04, 0.04, 0.03, 6, (h.x + 0.17 * side, h.y + 0.62, h.z - 0.18), "metal", rot=(0, math.pi / 2, 0))
    p.add("Bridle", tuple(head_at), bridle, parent=p.find("Head"))
    p.mark_saddle((0, 0.05, top + 0.18))


def build_renne(p):
    """Renne de Noël : pelage brun chaud, collier blanc, bois ramifiés, collier de grelots."""
    rng = random.Random(7)
    s = Spec(body_len=1.35, body_h=0.66, body_w=0.56, leg_len=0.82, leg_r=0.07, neck_len=0.55, neck_up=0.78,
             head_len=0.55, coat="hair", coat_dark="hair_dark", belly="cloth_white", mane="cloth_white",
             muzzle="hair_dark", ears=0.14, tail="deer")
    hip, top, root, head_at = equine(p, s, rng)

    def antlers(bm):
        h = head_at
        for side in (1, -1):
            base = Vector((h.x + 0.1 * side, h.y + 0.02, h.z + 0.2))
            tip = base + Vector((0.28 * side, -0.14, 0.5))
            limb(bm, tuple(base), tuple(tip), 0.04, 0.025, 5, "horn")
            for k, t in enumerate((0.35, 0.6, 0.85)):
                at = base.lerp(tip, t)
                limb(bm, tuple(at), tuple(at + Vector((0.08 * side, 0.12 + 0.03 * k, 0.16))), 0.025, 0.012, 4, "horn")
            limb(bm, tuple(tip), tuple(tip + Vector((0.1 * side, -0.1, 0.1))), 0.022, 0.01, 4, "horn")
        box(bm, (0.08, 0.08, 0.08), (h.x, h.y + s.head_len * 0.95, h.z - 0.2), "bauble_red")  # nez rouge
    p.add("Antlers", tuple(head_at), antlers, parent=p.find("Head"))

    def tack(bm):
        saddle(bm, 0.0, top, s.body_w, "cloth", "cloth_green")
        for side in (1, -1):
            box(bm, (0.02, 0.5, 0.06), (side * s.body_w * 0.5, 0.0, top - 0.06), "gold_dark")
    p.add("Tack", (0, 0, top), tack)

    def collar(bm):
        at = Vector(root) + Vector((0, 0.08, 0.05))
        cyl(bm, s.body_w * 0.4, s.body_w * 0.4, 0.08, 10, tuple(at), "cloth", rot=(-0.7, 0, 0))
        for k in range(5):
            a = (k - 2) * 0.55
            ico(bm, 0.05, (math.sin(a) * s.body_w * 0.4, at.y + 0.1 + 0.04 * math.cos(a), at.z - math.cos(a) * 0.18),
                "gold", 1)
    p.add("Collar", tuple(root), collar)
    p.mark_saddle((0, 0.0, top + 0.18))


def build_loup(p):
    """Grand loup des neiges harnaché : fourrure blanche, dos gris, selle de cuir sombre."""
    rng = random.Random(11)
    s = Spec(body_len=1.5, body_h=0.68, body_w=0.62, leg_len=0.72, leg_r=0.1, neck_len=0.32, neck_up=0.35,
             head_len=0.6, coat="snow", coat_dark="snow_shade", belly="cloth_white", mane="rock_light",
             muzzle="rock_light", ears=0.24, tail="flow", paws=True)
    hip, top, _, head_at = equine(p, s, rng)

    def fur(bm):
        for k in range(9):  # touffes de fourrure grise sur le dos
            y = -0.6 + k * 0.15
            box(bm, (0.3, 0.12, 0.1), (0, y, top + 0.0), "rock_light", rot=(-0.4, 0, 0))
        saddle(bm, 0.05, top + 0.02, s.body_w, "belt", "cloth")
    p.add("Tack", (0, 0, top), fur)

    def fangs(bm):
        h = head_at
        for side in (1, -1):
            cyl(bm, 0.025, 0.0, 0.08, 4, (h.x + 0.08 * side, h.y + s.head_len * 0.85, h.z - 0.32), "cloth_white",
                rot=(math.pi, 0, 0))
            box(bm, (0.06, 0.03, 0.04), (h.x + 0.12 * side, h.y + 0.2, h.z + 0.12), "crystal")
    p.add("Fangs", tuple(head_at), fangs, parent=p.find("Head"))
    p.mark_saddle((0, 0.05, top + 0.2))


MOUNTS = {"ane": build_ane, "cheval": build_cheval, "renne": build_renne, "loup": build_loup}


def lineup(path):
    mat = vlib.setup()
    for i, name in enumerate(MOUNTS):
        p = Parts(mat)
        MOUNTS[name](p)
        for o in [o for o in p.objs if o.parent is None] + [p.saddle]:
            o.location.rotate(Euler((0, 0, math.radians(125))))
            o.rotation_euler.z = math.radians(125)
            o.location.x += (i - 1.5) * 2.6
    vlib.preview_setup(path, (0, -11, 3.4), (0, 0, 0.9), res=(1800, 760), lens=30, ground=40)
    bpy.ops.render.render(write_still=True)


def main():
    args = vlib.cli_args()
    if "--lineup" in args:
        lineup(args[args.index("--lineup") + 1])
        return
    os.makedirs(OUT, exist_ok=True)
    wanted = [a for a in args if a in MOUNTS] or list(MOUNTS)
    for name in wanted:
        mat = vlib.setup()
        p = Parts(mat)
        MOUNTS[name](p)
        if "--no-bake" not in args:
            vlib.painted_bake(p.objs, f"mount_{name}", size=1024, height=2.2, ao_dist=0.3)
        vlib.select_only(p.objs + [p.saddle])
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                                  use_selection=True, export_yup=True, export_apply=True)
        print(f"[Vaelmyr] {name}.glb : {sum(len(o.data.polygons) for o in p.objs)} faces")
        if "--preview" in args and len(wanted) == 1:
            vlib.preview_setup(args[args.index("--preview") + 1], (2.8, 3.4, 2.0), (0, 0, 0.9), res=(900, 800),
                               lens=40, ground=10, sun_z=160)
            bpy.ops.render.render(write_still=True)


main()
