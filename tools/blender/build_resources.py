"""Ressources récoltables de Vaelmyr, du tier 1 au tier 12.

Cinq familles, douze modèles chacune, tous différents : arbres (bois), plantes (coton),
gisements (minerai), peaux roulées (peau) et poissons (pêche). Chaque tier a sa propre
couleur, et plus le tier monte, plus le modèle est riche : plus de détails, des reflets
métalliques, puis des cristaux et une lueur pour les tiers les plus hauts.

Tous les modèles sont générés par ce script (aucune ressource externe) : ce sont des
créations originales de Vaelmyr. © 2026 VAELOS (Vaelos-Pixel). Tous droits réservés.

Usage (depuis la racine du projet) :
    blender --background --factory-startup --python tools/blender/build_resources.py
Options après "--" :
    --family wood|fiber|ore|hide|fish   une seule famille (par défaut : toutes)
    --preview dossier                   une planche d'aperçu PNG par famille
    --no-export                         ne pas écrire les .glb
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "models", "resources")


# --- Données des tiers ---------------------------------------------------------

def rgb(h):
    """Couleur hexadécimale sRGB -> tuple 0..1."""
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


# Arbres : écorce, écorce sombre, feuillage, feuillage sombre, forme, extras.
WOOD = [
    dict(name="Bouleau", bark="#e9e4d8", bark2="#2b2622", leaf="#a9c94a", leaf2="#6f9630", style="birch"),
    dict(name="Pin", bark="#8a4b2c", bark2="#5a2f1b", leaf="#2f6b3f", leaf2="#1d4a2c", style="pine"),
    dict(name="Chêne", bark="#6b4a30", bark2="#4a3220", leaf="#4f9a35", leaf2="#2f6a24", style="oak"),
    dict(name="Châtaignier", bark="#7a6655", bark2="#54443a", leaf="#8aa12c", leaf2="#5d7420", style="oak",
         fruit="#c9d64a", fruit_kind="burr"),
    dict(name="Frêne", bark="#a4a29a", bark2="#77756f", leaf="#3fa57a", leaf2="#2a7656", style="ash"),
    dict(name="Cajou", bark="#9a5a3a", bark2="#6c3c26", leaf="#2e8a3c", leaf2="#1f6229", style="oak",
         fruit="#e2452f", fruit_kind="apple"),
    dict(name="Noyer", bark="#5a4030", bark2="#3c2a1f", leaf="#e08a2a", leaf2="#b05a1a", style="ash",
         fruit="#6b4a2a", fruit_kind="nut"),
    dict(name="Cèdre", bark="#8c4a32", bark2="#5e2f20", leaf="#3c7f8f", leaf2="#285a68", style="cedar"),
    dict(name="Ébène", bark="#1c1a1f", bark2="#0d0c10", leaf="#7a3fb0", leaf2="#4b2475", style="oak",
         glow="#b07aff", glow_power=0.6),
    dict(name="Bois de fer", bark="#8c929c", bark2="#5a5f68", leaf="#b8c7c0", leaf2="#82968e", style="twisted",
         metal=0.75),
    dict(name="Givrecœur", bark="#d6ecff", bark2="#8fb7d9", leaf="#7fdcff", leaf2="#3aa6e0", style="crystal",
         glow="#9ee8ff", glow_power=1.6),
    dict(name="Bois d'aurore", bark="#fff2d0", bark2="#d9b56a", leaf="#ffc93c", leaf2="#ff7fb0", style="aurora",
         glow="#ffd76a", glow_power=2.5, motes="#fff0a0"),
]

# Plantes à fibres : tige, feuille, tête (capsule ou fleur), forme de la tête.
FIBER = [
    dict(name="Coton", stem="#7a5a3a", leaf="#4e8f3a", head="#f4f1ea", head2="#d9d2c4", style="boll"),
    dict(name="Lin", stem="#5f8a3a", leaf="#6aa548", head="#5a7fe6", head2="#f4e46a", style="flower"),
    dict(name="Chanvre", stem="#557a2f", leaf="#3f8a2e", head="#b9d65a", head2="#7fa23a", style="spike"),
    dict(name="Jute", stem="#9a8a3a", leaf="#6f9a35", head="#f2c230", head2="#d98e1c", style="flower"),
    dict(name="Coton rose", stem="#7a4a3a", leaf="#4f8f4a", head="#f7a8c4", head2="#e07aa0", style="boll"),
    dict(name="Soie sauvage", stem="#5f4a6a", leaf="#4f7f5a", head="#b79cf2", head2="#8a6ad9", style="cocoon"),
    dict(name="Fleur de givre", stem="#4f7f8f", leaf="#5aa0a8", head="#8ff0ff", head2="#ffffff", style="flower",
         glow="#8ff0ff", glow_power=0.5),
    dict(name="Lin de braise", stem="#5a3a2a", leaf="#7a5a2a", head="#ff5a2a", head2="#ffd04a", style="flower",
         glow="#ff6a2a", glow_power=1.0),
    dict(name="Coton d'ombre", stem="#2a2235", leaf="#3a3555", head="#3a2a55", head2="#a05aff", style="boll",
         glow="#a05aff", glow_power=1.0),
    dict(name="Fibre lunaire", stem="#7a8aa0", leaf="#9ab0c0", head="#e8f0ff", head2="#a8c8ff", style="cocoon",
         glow="#c8dcff", glow_power=1.2),
    dict(name="Soie des neiges", stem="#a8c8d8", leaf="#c8e8f0", head="#c8faff", head2="#7ad8ff", style="crystal",
         glow="#9af0ff", glow_power=1.8),
    dict(name="Fil d'aurore", stem="#d9b56a", leaf="#f0d890", head="#ffd23c", head2="#ff8ad0", style="aurora",
         glow="#ffd76a", glow_power=2.5, motes="#fff0a0"),
]

# Gisements : roche, minerai, minerai 2, forme du minerai.
ORE = [
    dict(name="Cuivre", rock="#6a5a4e", ore="#c8703f", ore2="#3fa58a", style="patches", metal=0.6),
    dict(name="Étain", rock="#4a4644", ore="#c4c7cc", ore2="#9ea2a8", style="nuggets", metal=0.7),
    dict(name="Fer", rock="#4a4848", ore="#a8442a", ore2="#6a3020", style="patches", metal=0.4),
    dict(name="Plomb", rock="#55575e", ore="#6f7790", ore2="#4a5066", style="cubes", metal=0.6),
    dict(name="Argent", rock="#2a282e", ore="#eef1f5", ore2="#b8c0cc", style="veins", metal=0.9),
    dict(name="Or", rock="#cfc6b4", ore="#ffc23a", ore2="#d9901a", style="veins", metal=0.95),
    dict(name="Cobalt", rock="#45444c", ore="#3a52e8", ore2="#7a5af0", style="crystals", metal=0.1,
         glow="#4a6aff", glow_power=0.4),
    dict(name="Titane", rock="#4a4a52", ore="#9a8fb8", ore2="#6ad0c8", style="cubes", metal=0.9),
    dict(name="Platine", rock="#7a6e5e", ore="#f2f0ea", ore2="#d8d0c0", style="nuggets", metal=1.0),
    dict(name="Mithril", rock="#3a4250", ore="#a8f0ff", ore2="#e0fbff", style="crystals", metal=0.3,
         glow="#9ef0ff", glow_power=1.2),
    dict(name="Orichalque", rock="#3c2e2a", ore="#ff7a2a", ore2="#ffd04a", style="crystals", metal=0.5,
         glow="#ff7a2a", glow_power=1.8),
    dict(name="Astralite", rock="#221a35", ore="#c06aff", ore2="#ff8ae0", style="crystals", metal=0.2,
         glow="#c88aff", glow_power=2.6, motes="#ffe0ff"),
]

# Peaux roulées : fourrure, fourrure 2 (motif), cuir (dessous), motif, attache.
HIDE = [
    dict(name="Lapin", fur="#c9bba6", fur2="#efe8dc", skin="#c9a27a", pattern="tips", tie="twine"),
    dict(name="Mouton", fur="#efe8d2", fur2="#d8cfb4", skin="#c9a27a", pattern="wool", tie="twine"),
    dict(name="Chèvre", fur="#e6dcc8", fur2="#8a6a48", skin="#c09670", pattern="half", tie="twine"),
    dict(name="Renard", fur="#e0702a", fur2="#f6efe4", skin="#b8865a", pattern="fox", tie="twine"),
    dict(name="Cerf", fur="#b07a48", fur2="#f0e2c8", skin="#d0a070", pattern="dots", tie="strap"),
    dict(name="Sanglier", fur="#4a3426", fur2="#2a1d15", skin="#a07850", pattern="bristle", tie="strap"),
    dict(name="Loup", fur="#7d828c", fur2="#dfe2e8", skin="#a88660", pattern="tips", tie="strap"),
    dict(name="Lynx", fur="#d9ad62", fur2="#2a1f18", skin="#c09468", pattern="spots", tie="strap"),
    dict(name="Ours", fur="#5a3420", fur2="#3a2014", skin="#9a7048", pattern="thick", tie="silver"),
    dict(name="Bison", fur="#3e2a1e", fur2="#7a5a3a", skin="#8a6040", pattern="half", tie="silver"),
    dict(name="Griffon", fur="#f2d58a", fur2="#ffffff", skin="#c8a060", pattern="feathers", tie="gold",
         glow="#fff0b0", glow_power=0.4),
    dict(name="Dragon d'aurore", fur="#b0182a", fur2="#ffc23a", skin="#5a1018", pattern="scales", tie="gold",
         glow="#ff9a3a", glow_power=2.0, motes="#ffd890"),
]

# Poissons : dos, ventre, nageoires, motif, forme.
FISH = [
    dict(name="Perche", back="#5a7a2a", belly="#e8e0a0", fin="#e8602a", pattern="bands", shape="perch"),
    dict(name="Brème", back="#8a7440", belly="#e8d8a8", fin="#6a5a40", pattern="plain", shape="bream"),
    dict(name="Carpe", back="#8a6a2a", belly="#f0d070", fin="#b0702a", pattern="scales", shape="carp"),
    dict(name="Truite", back="#5a6a3a", belly="#f0e8d8", fin="#a8906a", pattern="trout", shape="trout",
         band="#e88a9a"),
    dict(name="Sandre", back="#5a6a62", belly="#e8eee8", fin="#7a8a80", pattern="bands", shape="perch"),
    dict(name="Brochet", back="#4a6a2a", belly="#e8e8b8", fin="#a87a3a", pattern="dots", shape="pike"),
    dict(name="Anguille", back="#3a3a22", belly="#c8b87a", fin="#4a4a2a", pattern="plain", shape="eel"),
    dict(name="Saumon", back="#4a5a72", belly="#f0f2f5", fin="#6a7a8a", pattern="trout", shape="trout",
         band="#ff8a6a"),
    dict(name="Silure", back="#3a3a3e", belly="#b8b0a0", fin="#2a2a2e", pattern="plain", shape="catfish"),
    dict(name="Esturgeon", back="#5a6470", belly="#e0dcd0", fin="#4a5260", pattern="scutes", shape="sturgeon"),
    dict(name="Poisson-lune des glaces", back="#5ab8e8", belly="#e8faff", fin="#a8e8ff", pattern="plain",
         shape="moon", glow="#9ef0ff", glow_power=1.4),
    dict(name="Carpe d'aurore", back="#ffb02a", belly="#fff6e8", fin="#ff7ab0", pattern="koi", shape="koi",
         glow="#ffd76a", glow_power=2.2, motes="#fff0a0"),
]

FAMILIES = {"wood": WOOD, "fiber": FIBER, "ore": ORE, "hide": HIDE, "fish": FISH}
FAMILY_TITLES = {"wood": "Bois", "fiber": "Coton", "ore": "Minerai", "hide": "Peau", "fish": "Pêche"}


# --- Matériaux -------------------------------------------------------------------

def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


_MATS = {}


def material(key, color, rough=0.85, metal=0.0, emit=0.0):
    """Matériau partagé (couleur unie). emit > 0 : le matériau brille (tiers élevés)."""
    name = "%s_%s" % (key, color.lstrip("#"))
    if emit:
        name += "_e%.1f" % emit
    if metal:
        name += "_m%.2f" % metal
    if name in _MATS:
        return _MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    lin = tuple(srgb_to_linear(c) for c in rgb(color))
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = max(0.25, rough - 0.5 * metal)
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*lin, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    _MATS[name] = m
    return m


class Model:
    """Un bmesh + la liste des matériaux de ses faces."""

    def __init__(self, seed):
        self.bm = bmesh.new()
        self.mats = []
        self.rng = random.Random(seed)

    def slot(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def paint(self, faces, mat):
        i = self.slot(mat)
        for f in faces:
            f.material_index = i

    def finish(self, name):
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(m)
        for p in me.polygons:
            p.use_smooth = False
        obj = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def faces_of(verts):
    vs = set(verts)
    return list({f for v in verts for f in v.link_faces if all(x in vs for x in f.verts)})


def xf(loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    return Matrix.LocRotScale(Vector(loc), Euler(rot), Vector(scale))


def _done(md, verts, mat, matrix, jitter=0.0):
    if matrix is not None:
        bmesh.ops.transform(md.bm, matrix=matrix, verts=verts)
    if jitter:
        for v in verts:
            v.co += Vector((md.rng.uniform(-jitter, jitter) for _ in range(3)))
    faces = faces_of(verts)
    if mat is not None:
        md.paint(faces, mat)
    return verts, faces


def ico(md, r, mat, matrix=None, subdiv=1, jitter=0.0):
    res = bmesh.ops.create_icosphere(md.bm, subdivisions=subdiv, radius=r)
    return _done(md, res["verts"], mat, matrix, jitter * r)


def cone(md, r1, r2, depth, mat, matrix=None, segs=7, jitter=0.0, cap=True):
    """Cône / cylindre de l'axe Z, base à z=0."""
    res = bmesh.ops.create_cone(md.bm, cap_ends=cap, cap_tris=False, segments=segs,
                                radius1=r1, radius2=max(r2, 0.0001), depth=depth,
                                matrix=Matrix.Translation((0, 0, depth / 2)))
    return _done(md, res["verts"], mat, matrix, jitter)


def cube(md, size, mat, matrix=None, jitter=0.0):
    res = bmesh.ops.create_cube(md.bm, size=1.0, matrix=Matrix.Diagonal((*size, 1.0)))
    return _done(md, res["verts"], mat, matrix, jitter)


def limb(md, a, b, r1, r2, mat, segs=6, jitter=0.0):
    a, b = Vector(a), Vector(b)
    d = b - a
    rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    return cone(md, r1, r2, d.length, mat, Matrix.Translation(a) @ rot, segs=segs, jitter=jitter)


def crystal(md, r, h, mat, matrix, sides=6, tip=0.35):
    """Prisme pointu (cristal) de l'axe Z."""
    v1, f1 = cone(md, r, r * 0.92, h, mat, matrix, segs=sides)
    top = Vector((0, 0, h))
    v2, f2 = cone(md, r * 0.92, 0.0, h * tip, mat, matrix @ Matrix.Translation(top), segs=sides)
    return v1 + v2, f1 + f2


def shade_faces(md, faces, top_mat, side_mat, bottom_mat=None, up=0.35, down=-0.3, noise=0.2):
    for f in faces:
        f.normal_update()
        nz = f.normal.z + md.rng.uniform(-noise, noise)
        m = top_mat if nz > up else (bottom_mat or side_mat) if nz < down else side_mat
        md.paint([f], m)


def glow_of(spec):
    return spec.get("glow_power", 0.0)


def motes(md, spec, radius, z0, z1, count=10):
    """Petites étincelles flottantes autour des ressources légendaires."""
    if not spec.get("motes"):
        return
    m = material("mote", spec["motes"], emit=4.0)
    for i in range(count):
        a = md.rng.uniform(0, math.tau)
        rr = radius * md.rng.uniform(0.6, 1.1)
        z = md.rng.uniform(z0, z1)
        s = md.rng.uniform(0.03, 0.06)
        cube(md, (s, s, s), m, xf((math.cos(a) * rr, math.sin(a) * rr, z), (0.6, 0.6, a)))


# --- Arbres ------------------------------------------------------------------------

def make_tree(spec, tier):
    md = Model(100 + tier)
    rng = md.rng
    metal = spec.get("metal", 0.0)
    bark = material("bark", spec["bark"], 0.9, metal)
    bark2 = material("bark2", spec["bark2"], 0.9, metal)
    g = glow_of(spec)
    leaf = material("leaf", spec["leaf"], 0.8, 0.0, g * (0.6 if spec["style"] == "crystal" else 0.15))
    leaf2 = material("leaf2", spec["leaf2"], 0.8, 0.0, g * 0.1)
    style = spec["style"]
    grow = 1.0 + 0.035 * (tier - 1)

    # Tronc : segments légèrement tordus, plus épais à la base.
    h = {"birch": 2.6, "pine": 2.0, "cedar": 1.6, "twisted": 2.0, "crystal": 2.2, "aurora": 2.3}.get(style, 1.8) * grow
    r0 = {"birch": 0.16, "pine": 0.2}.get(style, 0.24) * grow
    segs = 4
    pts = [Vector((0, 0, 0))]
    twist = 0.22 if style == "twisted" else 0.08
    for i in range(1, segs + 1):
        p = pts[-1] + Vector((rng.uniform(-twist, twist), rng.uniform(-twist, twist), h / segs))
        pts.append(p)
    for i in range(segs):
        ra = r0 * (1 - 0.18 * i)
        rb = r0 * (1 - 0.18 * (i + 1))
        _, fs = limb(md, pts[i], pts[i + 1] + Vector((0, 0, 0.05)), ra, rb, bark, segs=7, jitter=0.012)
        if style == "birch":
            for f in fs:
                if rng.random() < 0.28:
                    md.paint([f], bark2)
        else:
            shade_faces(md, fs, bark, bark, bark2, up=0.9, down=-0.9, noise=0.0)
            for f in fs:
                if rng.random() < 0.2:
                    md.paint([f], bark2)
    # Racines (à partir du T3) : plus nombreuses aux tiers élevés.
    for i in range(0 if tier < 3 else 3 + tier // 3):
        a = i / (3 + tier // 3) * math.tau + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0))
        limb(md, d * r0 * 0.4 + Vector((0, 0, r0 * 0.9)), d * r0 * 2.6 + Vector((0, 0, -0.02)),
             r0 * 0.45, r0 * 0.12, bark, segs=5)
    top = pts[-1]

    # Branches (feuillus et formes spéciales)
    if style in ("oak", "ash", "twisted", "aurora", "crystal"):
        n_br = 3 + tier // 4
        for i in range(n_br):
            a = i / n_br * math.tau + rng.uniform(-0.4, 0.4)
            base = pts[2] + (pts[3] - pts[2]) * rng.uniform(0.2, 0.9)
            tip = base + Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.6)) * grow
            limb(md, base, tip, r0 * 0.45, r0 * 0.15, bark, segs=5)

    canopy = []
    if style == "pine":
        layers = 5
        for i in range(layers):
            z = h * 0.35 + i * h * 0.17
            rr = (1.15 - i * 0.2) * grow
            v, fs = cone(md, rr, 0.05, h * 0.32, None, xf((0, 0, z), (0, 0, rng.uniform(0, 1))), segs=8, jitter=0.04)
            canopy += fs
        shade_faces(md, canopy, leaf, leaf2, leaf2, up=0.55)
        # pommes de pin
        pc = material("cone", "#7a4a2a")
        for i in range(4):
            a = rng.uniform(0, math.tau)
            ico(md, 0.07, pc, xf((math.cos(a) * 0.7, math.sin(a) * 0.7, h * 0.45 + rng.uniform(0, 0.5)), scale=(1, 1, 1.6)))
    elif style == "cedar":
        # Étages plats et larges, typiques du cèdre.
        for i in range(5):
            z = h * 0.5 + i * 0.5 * grow
            rr = (1.5 - i * 0.24) * grow
            for k in range(3 if i < 4 else 1):
                a = k / 3 * math.tau + i
                off = Vector((math.cos(a), math.sin(a), 0)) * rr * 0.35 if i < 4 else Vector()
                v, fs = ico(md, rr * 0.6, None, xf(off + Vector((0, 0, z)), (0, 0, a), (1, 1, 0.22)), jitter=0.08)
                canopy += fs
        shade_faces(md, canopy, leaf, leaf2, leaf2, up=0.5)
    elif style == "birch":
        for i in range(7):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.1, 0.6)
            z = h * rng.uniform(0.6, 1.08)
            s = rng.uniform(0.42, 0.62)
            v, fs = ico(md, s, None, xf((math.cos(a) * rr, math.sin(a) * rr, z), scale=(1, 1, 1.25)), jitter=0.12)
            canopy += fs
        shade_faces(md, canopy, leaf, leaf2, leaf2)
    elif style == "crystal":
        # Feuillage de glace : grappes de cristaux.
        ice = leaf
        ice2 = leaf2
        for i in range(16 + tier):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.0, 1.0) * grow
            z = h * rng.uniform(0.75, 1.25)
            tilt = Vector((math.cos(a) * rr, math.sin(a) * rr, 0.7)).normalized()
            rot = tilt.to_track_quat("Z", "Y").to_euler()
            crystal(md, rng.uniform(0.09, 0.16), rng.uniform(0.35, 0.7),
                    ice if rng.random() < 0.6 else ice2, xf((math.cos(a) * rr * 0.6, math.sin(a) * rr * 0.6, z), rot))
    else:
        # Feuillus : grappes de boules facettées (plus nombreuses quand le tier monte).
        n = {"oak": 6, "ash": 8, "twisted": 6, "aurora": 9}[style] + tier // 2
        spread = {"oak": 0.95, "ash": 1.05, "twisted": 1.1, "aurora": 1.0}[style] * grow
        for i in range(n):
            a = i / n * math.tau + rng.uniform(-0.4, 0.4)
            rr = spread * rng.uniform(0.35, 0.85) if i else 0.0
            z = top.z + rng.uniform(-0.15, 0.55) * grow + (0.35 if i == 0 else 0)
            s = rng.uniform(0.55, 0.8) * grow * (0.8 if style == "ash" else 1.0)
            v, fs = ico(md, s, None, xf((top.x + math.cos(a) * rr, top.y + math.sin(a) * rr, z), scale=(1, 1, 0.82)),
                        jitter=0.1)
            canopy += fs
        shade_faces(md, canopy, leaf, leaf2, leaf2)
        if style == "aurora":
            # Feuilles roses accrochées et fleurs brillantes.
            pink = material("petal", spec["leaf2"], 0.6, 0.0, 0.6)
            for f in canopy:
                if rng.random() < 0.18:
                    md.paint([f], pink)
    # Fruits
    if spec.get("fruit"):
        fm = material("fruit", spec["fruit"], 0.6)
        for i in range(12):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.95, 1.25) * grow
            z = top.z + rng.uniform(-0.2, 0.5)
            if spec["fruit_kind"] == "burr":
                ico(md, 0.13, fm, xf((math.cos(a) * rr, math.sin(a) * rr, z)), jitter=0.45)
            elif spec["fruit_kind"] == "apple":
                ico(md, 0.14, fm, xf((math.cos(a) * rr, math.sin(a) * rr, z), scale=(1, 1, 1.3)))
            else:
                ico(md, 0.12, fm, xf((math.cos(a) * rr, math.sin(a) * rr, z)))
    # Lueurs
    if g >= 1.0:
        gm = material("glowleaf", spec["glow"], 0.5, 0.0, 3.0)
        for i in range(10 + tier):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.4, 1.2) * grow
            s = 0.07
            cube(md, (s, s, s * 1.6), gm, xf((math.cos(a) * rr, math.sin(a) * rr, top.z + rng.uniform(-0.5, 0.9)),
                                             (0.5, 0.5, a)))
    motes(md, spec, 1.6 * grow, 0.3, h + 1.2, 14)
    # Socle d'herbe
    grass = material("grass", "#4f8a3a")
    cone(md, r0 * 3.2, r0 * 2.6, 0.06, grass, segs=9, jitter=0.03)
    return md


# --- Plantes à fibres ---------------------------------------------------------------

def make_fiber(spec, tier):
    md = Model(200 + tier)
    rng = md.rng
    g = glow_of(spec)
    stem = material("stem", spec["stem"], 0.9)
    leaf = material("fleaf", spec["leaf"], 0.85)
    head = material("head", spec["head"], 0.75, 0.0, g * 0.5)
    head2 = material("head2", spec["head2"], 0.7, 0.0, g)
    style = spec["style"]
    grow = 1.0 + 0.03 * (tier - 1)
    n = 6 + tier // 2
    soil = material("soil", "#5a3f28")
    cone(md, 0.55 * grow, 0.45 * grow, 0.1, soil, segs=9, jitter=0.03)
    for i in range(n):
        a = i / n * math.tau + rng.uniform(-0.3, 0.3)
        rr = 0.12 + rng.uniform(0, 0.3) * grow if i else 0.0
        base = Vector((math.cos(a) * rr, math.sin(a) * rr, 0.08))
        hh = rng.uniform(0.75, 1.15) * grow * (1.3 if style == "spike" else 1.0)
        lean = Vector((math.cos(a) * 0.25, math.sin(a) * 0.25, 0)) * (rr + 0.2)
        tip = base + Vector((0, 0, hh)) + lean
        limb(md, base, tip, 0.025, 0.015, stem, segs=4)
        # Feuilles le long de la tige
        for k in range(2):
            t = 0.3 + 0.3 * k
            p = base.lerp(tip, t)
            la = a + (1 if k else -1) * 1.4 + rng.uniform(-0.3, 0.3)
            ico(md, 0.13, leaf, xf(p + Vector((math.cos(la), math.sin(la), 0.1)) * 0.12, (0.5, 0.2, la),
                                    (1.0, 0.35, 0.12)))
        # Tête
        if style == "boll":
            for k in range(4):
                o = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0, 1))) * 0.06
                ico(md, 0.085, head if k else head2, xf(tip + o + Vector((0, 0, 0.05))), jitter=0.12)
            # calice
            cone(md, 0.06, 0.09, 0.05, leaf, xf(tip + Vector((0, 0, -0.04))), segs=5)
        elif style == "cocoon":
            ico(md, 0.09, head, xf(tip + Vector((0, 0, 0.08)), (0, 0, a), (1, 1, 1.7)), jitter=0.06)
            limb(md, tip, tip + Vector((0, 0, 0.18)), 0.01, 0.005, head2, segs=3)
        elif style == "spike":
            for k in range(5):
                ico(md, 0.06 - k * 0.007, head if k % 2 else head2, xf(tip + Vector((0, 0, k * 0.07))), jitter=0.1)
        elif style in ("flower", "crystal", "aurora"):
            petals = 5
            pr = 0.1 + 0.004 * tier
            for k in range(petals):
                pa = k / petals * math.tau + a
                pos = tip + Vector((math.cos(pa) * pr * 0.7, math.sin(pa) * pr * 0.7, 0.02))
                if style == "crystal":
                    rot = Vector((math.cos(pa), math.sin(pa), 1.0)).to_track_quat("Z", "Y").to_euler()
                    crystal(md, 0.025, 0.12, head, xf(pos, rot), sides=4)
                else:
                    ico(md, pr * 0.6, head, xf(pos, (0, 0, pa), (1.0, 0.55, 0.18)))
            ico(md, 0.035, head2, xf(tip + Vector((0, 0, 0.04))))
    if g >= 1.0:
        gm = material("fglow", spec["glow"], 0.5, 0.0, 3.0)
        for i in range(6 + tier // 2):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.2, 0.6)
            cube(md, (0.04, 0.04, 0.04), gm, xf((math.cos(a) * rr, math.sin(a) * rr, rng.uniform(0.6, 1.4)), (0.6, 0.6, a)))
    motes(md, spec, 0.8, 0.4, 1.8, 12)
    return md


# --- Gisements de minerai ------------------------------------------------------------

def make_ore(spec, tier):
    md = Model(300 + tier)
    rng = md.rng
    g = glow_of(spec)
    metal = spec.get("metal", 0.0)
    rock = material("rock", spec["rock"], 0.95)
    # Roche plus sombre et plus claire (dérivées de la couleur de base).
    r, gg, b = rgb(spec["rock"])
    dark = "#%02x%02x%02x" % tuple(int(c * 0.72 * 255) for c in (r, gg, b))
    light = "#%02x%02x%02x" % tuple(int(min(1, c * 1.22) * 255) for c in (r, gg, b))
    rock_d = material("rockd", dark, 0.95)
    rock_l = material("rockl", light, 0.95)
    ore = material("ore", spec["ore"], 0.5, metal, g * 0.6)
    ore2 = material("ore2", spec["ore2"], 0.5, metal * 0.8, g)
    style = spec["style"]
    grow = 1.0 + 0.03 * (tier - 1)

    # Blocs de roche (2 ou 3), assez subdivisés pour que les veines suivent la roche.
    blocks = [(Vector((0, 0, 0.45)), 0.85, (1.0, 0.85, 0.7)),
              (Vector((0.75, -0.35, 0.25)), 0.45, (1, 1, 0.8)),
              (Vector((-0.6, 0.45, 0.2)), 0.38, (1, 0.9, 0.8))]
    surface = []
    for i, (c, s, sc) in enumerate(blocks[:2 + (tier >= 4)]):
        v, fs = ico(md, s * grow, None, xf(c * grow, (0, 0, rng.uniform(0, 3)), sc), subdiv=2, jitter=0.07)
        # Facettes plus marquées : on aplatit quelques zones (taille de pierre).
        for k in range(5):
            n = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 1))).normalized()
            for vv in v:
                d = (vv.co - c * grow).dot(n)
                lim = s * grow * 0.62
                if d > lim:
                    vv.co -= n * (d - lim)
        shade_faces(md, fs, rock_l, rock, rock_d)
        surface += fs
    md.bm.normal_update()

    # Minerai sur la surface
    count = 5 + tier
    picks = rng.sample(surface, min(count * 2, len(surface)))
    if style in ("patches", "veins"):
        # Veines : on part de quelques faces et on s'étend aux voisines (taches irrégulières).
        surf_set = set(surface)
        upper = [f for f in surface if f.normal.z > 0.25]
        seeds = rng.sample(upper, min(7 + tier // 2, len(upper)))
        for sd in seeds:
            region = {sd}
            frontier = [sd]
            size = rng.randint(10, 18) if style == "patches" else rng.randint(7, 12)
            while frontier and len(region) < size:
                f = frontier.pop(rng.randrange(len(frontier)))
                for e in f.edges:
                    for nf in e.link_faces:
                        if nf not in region and nf in surf_set and rng.random() < (0.7 if style == "patches" else 0.5):
                            region.add(nf)
                            frontier.append(nf)
            mat = ore if rng.random() < 0.7 else ore2
            md.paint(list(region), mat)
            # Petites pépites en relief sur la veine
            for f in list(region)[:3]:
                c = f.calc_center_median()
                ico(md, rng.uniform(0.05, 0.09) * grow, mat, xf(c + f.normal * 0.02), jitter=0.15)
    elif style == "nuggets":
        nug = rng.sample(surface, min(count * 3, len(surface)))
        for f in nug:
            if f.normal.z < -0.1:
                continue
            c = f.calc_center_median()
            ico(md, rng.uniform(0.1, 0.19) * grow, ore if rng.random() < 0.65 else ore2,
                xf(c + f.normal * 0.04), jitter=0.2)
    elif style == "cubes":
        for f in picks[:count + 2]:
            if f.normal.z < -0.1:
                continue
            c = f.calc_center_median()
            s = rng.uniform(0.14, 0.26) * grow
            rot = f.normal.to_track_quat("Z", "Y").to_euler()
            cube(md, (s, s, s), ore if rng.random() < 0.6 else ore2, xf(c + f.normal * s * 0.2, rot))
    elif style == "crystals":
        # Grappe de cristaux qui sort du dessus du rocher ; plus grande aux tiers élevés.
        n = 6 + tier // 2
        for i in range(n):
            a = i / n * math.tau + rng.uniform(-0.3, 0.3)
            rr = rng.uniform(0.0, 0.45) * grow if i else 0.0
            pos = Vector((math.cos(a) * rr, math.sin(a) * rr, 0.75 * grow))
            dirv = Vector((math.cos(a) * rr * 1.4, math.sin(a) * rr * 1.4, 1.0)).normalized()
            hh = (rng.uniform(0.45, 0.85) if i else 1.15) * grow * (1 + 0.04 * (tier - 7))
            crystal(md, hh * 0.22, hh, ore if i % 3 else ore2, xf(pos, dirv.to_track_quat("Z", "Y").to_euler()))
        for f in picks[:count]:
            if f.normal.z < 0.0:
                continue
            c = f.calc_center_median()
            crystal(md, 0.05, 0.2, ore2, xf(c, f.normal.to_track_quat("Z", "Y").to_euler()), sides=5)
    # Éclats au sol
    for i in range(3 + tier // 3):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(1.0, 1.4) * grow
        ico(md, rng.uniform(0.06, 0.1), ore if style != "veins" else rock, xf((math.cos(a) * rr, math.sin(a) * rr, 0.04)),
            jitter=0.2)
    motes(md, spec, 1.3 * grow, 0.6, 2.2, 14)
    return md


# --- Peaux roulées ---------------------------------------------------------------------

def make_hide(spec, tier):
    md = Model(400 + tier)
    rng = md.rng
    g = glow_of(spec)
    fur = material("fur", spec["fur"], 0.95)
    fur2 = material("fur2", spec["fur2"], 0.95, 0.0, g * 0.3)
    skin = material("skin", spec["skin"], 0.8)
    pattern = spec["pattern"]
    L = 1.1 + 0.02 * tier
    R = 0.34 + 0.006 * tier
    fuzz = {"wool": 0.05, "thick": 0.045, "bristle": 0.04, "scales": 0.0, "feathers": 0.01}.get(pattern, 0.025)

    # Rouleau principal (axe X), finement subdivisé pour la fourrure.
    rot_x = Euler((0, math.pi / 2, 0)).to_matrix().to_4x4()
    res = bmesh.ops.create_cone(md.bm, cap_ends=True, cap_tris=False, segments=12, radius1=R, radius2=R,
                                depth=L, matrix=Matrix.Translation((0, 0, R)) @ rot_x)
    verts = res["verts"]
    rings = 4
    bmesh.ops.subdivide_edges(md.bm, edges=[e for e in faces_of_edges(verts, md.bm) if abs(e.verts[0].co.x - e.verts[1].co.x) > L * 0.5],
                              cuts=rings, use_grid_fill=True)
    roll_verts = [v for v in md.bm.verts if abs(v.co.x) <= L / 2 + 1e-4]
    for v in roll_verts:
        if abs(abs(v.co.x) - L / 2) > 1e-3:
            v.co.y += rng.uniform(-fuzz, fuzz)
            v.co.z += rng.uniform(-fuzz, fuzz)
    roll_faces = faces_of(roll_verts)
    md.paint(roll_faces, fur)
    # Bouts du rouleau : spirale de cuir visible.
    for f in roll_faces:
        f.normal_update()
        if abs(f.normal.x) > 0.8:
            md.paint([f], skin)
    # Motifs
    for f in roll_faces:
        if abs(f.normal.x) > 0.8:
            continue
        c = f.calc_center_median()
        p = rng.random()
        if pattern == "tips" and p < 0.3:
            md.paint([f], fur2)
        elif pattern == "half" and (c.y > 0.05 or p < 0.1):
            md.paint([f], fur2)
        elif pattern == "fox" and c.z < R * 0.7:
            md.paint([f], fur2)
        elif pattern == "dots" and p < 0.18:
            md.paint([f], fur2)
        elif pattern == "spots" and p < 0.3:
            md.paint([f], fur2)
        elif pattern in ("bristle", "thick") and p < 0.35:
            md.paint([f], fur2)
        elif pattern == "wool" and p < 0.4:
            md.paint([f], fur2)
        elif pattern == "feathers" and p < 0.45:
            md.paint([f], fur2)
    # Rabat déroulé sous le rouleau
    cube(md, (L * 0.95, 0.5, 0.04), skin, xf((0, R * 0.9, 0.02), (0, 0, 0.04)))
    v, fs = cube(md, (L * 0.92, 0.46, 0.05), fur, xf((0, R * 0.92, 0.05), (0, 0, 0.04)))
    # Détails par motif
    if pattern == "wool":
        for i in range(26):
            a = rng.uniform(-math.pi * 0.9, math.pi * 0.9)
            x = rng.uniform(-L / 2 + 0.08, L / 2 - 0.08)
            ico(md, 0.09, fur if i % 2 else fur2, xf((x, math.sin(a) * R, R + math.cos(a) * R)), jitter=0.15)
    if pattern == "spots":
        for i in range(18):
            a = rng.uniform(-math.pi * 0.85, math.pi * 0.85)
            x = rng.uniform(-L / 2 + 0.06, L / 2 - 0.06)
            pos = Vector((x, math.sin(a) * R * 1.02, R + math.cos(a) * R * 1.02))
            ico(md, 0.045, fur2, xf(pos, scale=(1, 1, 0.5)))
    if pattern == "fox":
        # Queue touffue posée à côté, bout blanc.
        limb(md, (L / 2 - 0.1, R * 1.3, 0.12), (L / 2 + 0.45, R * 2.2, 0.15), 0.13, 0.1, fur, segs=7, jitter=0.02)
        ico(md, 0.12, fur2, xf((L / 2 + 0.55, R * 2.35, 0.15), scale=(1.4, 1, 1)), jitter=0.1)
    if pattern == "half" and tier == 10:
        # Bison : petites cornes posées sur le rouleau.
        horn = material("horn", "#2a2420", 0.5)
        for s in (-1, 1):
            limb(md, (s * 0.2, -R * 0.2, R * 2 - 0.02), (s * 0.42, -R * 0.1, R * 2 + 0.22), 0.06, 0.01, horn, segs=6)
    if pattern == "feathers":
        # Plumes dorées en éventail.
        fe = material("feather", "#fff6dc", 0.7, 0.0, 0.3)
        tip = material("feathertip", "#c88a3a", 0.7)
        for i in range(7):
            a = -0.9 + i * 0.3
            base = Vector((-L / 2 + 0.1, -R * 0.4, R * 1.6))
            d = Vector((-math.cos(a) * 0.5, math.sin(a) * 0.5, 0.25))
            ico(md, 0.22, fe, xf(base + d * 0.6, (0, 0.3, -a + math.pi / 2), (1.2, 0.35, 0.06)))
            ico(md, 0.07, tip, xf(base + d * 1.05, (0, 0.3, -a + math.pi / 2), (1.0, 0.5, 0.08)))
    if pattern == "scales":
        # Écailles en pointe sur tout le rouleau + rangée de piques.
        sc = material("scale", spec["fur"], 0.35, 0.3, 0.0)
        rim = material("scalerim", spec["fur2"], 0.3, 0.8, g * 0.4)
        for i in range(11):
            for k in range(9):
                a = -math.pi * 0.8 + k / 8 * math.pi * 1.6 + (0.1 if i % 2 else 0)
                x = -L / 2 + 0.06 + i * (L - 0.12) / 10
                n = Vector((0, math.sin(a), math.cos(a)))
                pos = Vector((x, 0, R)) + n * R
                rot = n.to_track_quat("Z", "Y").to_euler()
                cone(md, 0.065, 0.0, 0.07, sc if (i + k) % 3 else rim, xf(pos, rot), segs=4)
        spike = material("spike", spec["fur2"], 0.3, 0.8, g)
        for i in range(6):
            x = -L / 2 + 0.12 + i * (L - 0.24) / 5
            cone(md, 0.07, 0.0, 0.22, spike, xf((x, -0.05, R * 2 - 0.02), (-0.35, 0, 0)), segs=4)
    # Attaches
    tie = spec["tie"]
    tie_mat = {"twine": material("twine", "#c9a46a", 0.9), "strap": material("strap", "#4a2c1a", 0.7),
               "silver": material("strap", "#3a2418", 0.7), "gold": material("strap", "#3a1a20", 0.6)}[tie]
    for s in (-1, 1):
        x = s * L * 0.28
        res = bmesh.ops.create_cone(md.bm, cap_ends=False, segments=12, radius1=R + 0.03, radius2=R + 0.03,
                                    depth=0.07 if tie != "twine" else 0.04,
                                    matrix=Matrix.Translation((x, 0, R)) @ rot_x)
        md.paint(faces_of(res["verts"]), tie_mat)
        if tie in ("silver", "gold"):
            metal_mat = material("buckle", "#d8dde6" if tie == "silver" else "#ffc23a", 0.3, 1.0)
            cube(md, (0.1, 0.05, 0.12), metal_mat, xf((x, -R - 0.03, R)))
            if tie == "gold":
                gem = material("gem", spec.get("glow", "#ff3a6a"), 0.2, 0.0, 2.0)
                ico(md, 0.04, gem, xf((x, -R - 0.06, R)))
    if tie == "twine":
        # Nœud
        ico(md, 0.05, tie_mat, xf((L * 0.28, -R - 0.02, R + 0.05)))
    motes(md, spec, 1.0, 0.2, 1.3, 12)
    return md


def faces_of_edges(verts, bm):
    vs = set(verts)
    return [e for e in bm.edges if e.verts[0] in vs and e.verts[1] in vs]


# --- Poissons ----------------------------------------------------------------------------

FISH_SHAPES = {
    # longueur, hauteur, largeur, bosse (position du point le plus haut 0..1), nageoire de queue
    "perch": (1.0, 0.36, 0.16, 0.35, 0.3),
    "bream": (0.95, 0.5, 0.12, 0.4, 0.28),
    "carp": (1.05, 0.4, 0.2, 0.38, 0.3),
    "trout": (1.1, 0.3, 0.16, 0.38, 0.3),
    "pike": (1.4, 0.22, 0.15, 0.5, 0.26),
    "eel": (1.7, 0.12, 0.1, 0.5, 0.12),
    "catfish": (1.4, 0.3, 0.26, 0.25, 0.26),
    "sturgeon": (1.6, 0.26, 0.22, 0.35, 0.36),
    "moon": (1.0, 0.8, 0.14, 0.45, 0.22),
    "koi": (1.35, 0.4, 0.24, 0.38, 0.5),
}


def make_fish(spec, tier):
    md = Model(500 + tier)
    rng = md.rng
    g = glow_of(spec)
    back = material("back", spec["back"], 0.45, 0.15)
    belly = material("belly", spec["belly"], 0.45, 0.1, g * 0.2)
    fin = material("fin", spec["fin"], 0.6, 0.0, g * 0.5)
    shape = spec["shape"]
    L, H, W, hump, tail = FISH_SHAPES[shape]
    grow = 1.0 + 0.025 * (tier - 1)
    L, H, W = L * grow, H * grow, W * grow
    rings, segs = 12, 10
    z0 = H * 0.6 + 0.1
    bend = 0.18 if shape == "eel" else 0.08

    def profile(t):
        # t=0 tête, t=1 queue
        if t <= hump:
            k = math.sin(t / hump * math.pi / 2) ** (0.55 if shape not in ("pike", "sturgeon") else 0.9)
        else:
            k = math.cos((t - hump) / (1 - hump) * math.pi / 2) ** 1.1
        return max(k, 0.12)

    ring_verts = []
    for i in range(rings + 1):
        t = i / rings
        x = L / 2 - t * L
        k = profile(t)
        y_off = math.sin(t * math.pi * (2 if shape == "eel" else 1)) * bend * (t if shape != "eel" else 1)
        rv = []
        for j in range(segs):
            a = j / segs * math.tau
            y = math.cos(a) * W / 2 * k + y_off
            z = math.sin(a) * H / 2 * k
            if shape == "catfish" and t < 0.3:
                z *= 0.8
            rv.append(md.bm.verts.new((x, y, z + z0)))
        ring_verts.append(rv)
    body_faces = []
    for i in range(rings):
        for j in range(segs):
            a, b = ring_verts[i][j], ring_verts[i][(j + 1) % segs]
            c, d = ring_verts[i + 1][(j + 1) % segs], ring_verts[i + 1][j]
            body_faces.append(md.bm.faces.new((a, b, c, d)))
    nose = md.bm.verts.new((L / 2 + (0.1 if shape in ("pike", "sturgeon") else 0.03) * grow, 0, z0 - H * 0.04))
    for j in range(segs):
        body_faces.append(md.bm.faces.new((ring_verts[0][(j + 1) % segs], ring_verts[0][j], nose)))
    end = md.bm.verts.new((-L / 2 - 0.02, ring_verts[-1][0].co.y - W * 0.1, z0))
    for j in range(segs):
        body_faces.append(md.bm.faces.new((ring_verts[-1][j], ring_verts[-1][(j + 1) % segs], end)))
    md.bm.normal_update()
    # Couleurs : dos / ventre, puis motif
    band = material("band", spec.get("band", spec["fin"]), 0.45, 0.1)
    for f in body_faces:
        c = f.calc_center_median()
        rel = (c.z - z0) / (H / 2 + 1e-6)
        t = (L / 2 - c.x) / L
        m = back if rel > -0.05 else belly
        p = spec["pattern"]
        if p == "bands" and rel > -0.4 and int(t * 9) % 2 == 0 and 0.15 < t < 0.85:
            m = material("bandd", "#2a3220", 0.5)
        elif p == "trout" and abs(rel) < 0.22:
            m = band
        elif p == "dots" and rel > -0.3 and rng.random() < 0.22:
            m = belly
        elif p == "scales" and rel > -0.3 and (int(t * 10) + int(rel * 4)) % 2 == 0:
            m = material("scaled", "#6a4a1a", 0.4, 0.2)
        elif p == "koi" and rel > -0.2 and rng.random() < 0.45:
            m = material("koiw", "#fff6e8", 0.4, 0.0, g * 0.3)
        md.paint([f], m)
    if spec["pattern"] == "trout":
        dot = material("tdot", "#1e1e22", 0.5)
        for i in range(14):
            t = rng.uniform(0.15, 0.85)
            k = profile(t)
            a = rng.uniform(0.35, 1.3)
            for s in (-1, 1):
                pos = Vector((L / 2 - t * L, s * math.cos(a) * W / 2 * k * 1.02, z0 + math.sin(a) * H / 2 * k))
                ico(md, 0.022, dot, xf(pos, scale=(1, 0.4, 1)))
    if spec["pattern"] == "scutes":
        plate = material("scute", "#d8d4c8", 0.5, 0.2)
        for i in range(10):
            t = 0.12 + i * 0.075
            k = profile(t)
            cone(md, 0.05, 0.0, 0.06, plate, xf((L / 2 - t * L, 0, z0 + H / 2 * k - 0.01)), segs=4)
            for s in (-1, 1):
                cone(md, 0.035, 0.0, 0.05, plate, xf((L / 2 - t * L, s * W / 2 * k, z0), (s * -1.57, 0, 0)), segs=4)
    # Nageoires (plaques fines)
    def fin_plate(points, mat):
        vs = [md.bm.verts.new(p) for p in points]
        vs2 = [md.bm.verts.new(Vector(p) + Vector((0, 0.012, 0))) for p in points]
        f1 = md.bm.faces.new(vs)
        f2 = md.bm.faces.new(list(reversed(vs2)))
        sides = []
        n = len(vs)
        for i in range(n):
            sides.append(md.bm.faces.new((vs[i], vs[(i + 1) % n], vs2[(i + 1) % n], vs2[i])))
        md.paint([f1, f2] + sides, mat)

    ty = ring_verts[-1][0].co.y - W * 0.1
    tx = -L / 2 + 0.02
    tl = tail * grow
    if shape == "moon":
        fin_plate([(tx, ty, z0 + H * 0.15), (tx - tl * 0.7, ty, z0 + H * 0.35), (tx - tl * 0.7, ty, z0 - H * 0.35),
                   (tx, ty, z0 - H * 0.15)], fin)
    elif shape == "eel":
        fin_plate([(L * 0.1, 0, z0 + H * 0.45), (-L / 2, ty, z0 + H * 0.35), (-L / 2, ty, z0 - H * 0.3),
                   (-L * 0.1, 0, z0 - H * 0.45)], fin)
    else:
        spread = 0.65 if shape != "koi" else 0.9
        fin_plate([(tx + 0.04, ty, z0 + H * 0.08), (tx - tl, ty + 0.02, z0 + tl * spread), (tx - tl * 0.7, ty, z0),
                   (tx - tl, ty - 0.02, z0 - tl * spread), (tx + 0.04, ty, z0 - H * 0.08)], fin)
    if shape not in ("eel",):
        # Dorsale (deux pour la perche / le sandre : la première épineuse)
        dh = H * (0.6 if shape in ("perch", "koi") else 0.4)
        x1 = L * (0.15 if shape != "pike" else -0.25)
        fin_plate([(x1, 0, z0 + H * 0.45), (x1 - L * 0.08, 0, z0 + H * 0.45 + dh),
                   (x1 - L * 0.3, 0, z0 + H * 0.4 + dh * 0.3), (x1 - L * 0.32, 0, z0 + H * 0.38)], fin)
        # Pectorales
        for s in (-1, 1):
            fin_plate([(L * 0.22, s * W * 0.45, z0 - H * 0.1), (L * 0.05, s * (W * 0.45 + 0.14 * grow), z0 - H * 0.3),
                       (L * 0.12, s * W * 0.45, z0 - H * 0.25)], fin)
        # Anale
        fin_plate([(-L * 0.18, 0, z0 - H * 0.42), (-L * 0.25, 0, z0 - H * 0.42 - H * 0.3),
                   (-L * 0.35, 0, z0 - H * 0.36)], fin)
    if shape == "koi":
        # Longues nageoires voilées
        fin_plate([(tx, ty, z0), (tx - tl * 1.3, ty + 0.15, z0 + 0.05), (tx - tl * 1.1, ty + 0.2, z0 - 0.2)], fin)
    # Yeux
    eye = material("eye", "#101014", 0.2)
    eye_w = material("eyew", "#f4f0e0", 0.3, 0.0, g * 0.3)
    ex = L / 2 - L * 0.1
    ek = profile(0.1)
    for s in (-1, 1):
        ico(md, 0.045 * grow, eye_w, xf((ex, s * W / 2 * ek * 0.95, z0 + H * 0.1), scale=(1, 0.5, 1)))
        ico(md, 0.026 * grow, eye, xf((ex + 0.005, s * (W / 2 * ek * 0.95 + 0.018), z0 + H * 0.1), scale=(1, 0.5, 1)))
    # Barbillons (silure, carpe, esturgeon, koi)
    if shape in ("catfish", "carp", "sturgeon", "koi"):
        n = 2 if shape != "catfish" else 4
        for k in range(n):
            s = 1 if k % 2 else -1
            ln = 0.45 if shape == "catfish" and k < 2 else 0.12
            limb(md, (L / 2, s * 0.05, z0 - H * 0.12), (L / 2 - ln * 0.4, s * (0.08 + ln * 0.5), z0 - H * 0.3 - ln * 0.3),
                 0.012, 0.004, fin, segs=3)
    # Petite flaque d'eau sous le poisson (il vient d'être sorti de l'eau).
    water = material("puddle", "#3d6a80", 0.15, 0.0)
    foam = material("foam", "#d8f0ff", 0.4)
    cone(md, L * 0.5, L * 0.48, 0.03, water, xf(scale=(1, 0.5, 1)), segs=12)
    for i in range(6):
        a = i / 6 * math.tau
        ico(md, 0.03, foam, xf((math.cos(a) * L * 0.48, math.sin(a) * L * 0.24, 0.03), scale=(1.4, 1, 0.5)))
    limb(md, (L * 0.2, 0, z0 - H * 0.4), (L * 0.1, 0, 0.02), 0.04 * grow, 0.06 * grow, water, segs=5)
    if g >= 1.0:
        drop = material("drop", spec["glow"], 0.2, 0.0, 3.0)
        for i in range(8):
            a = rng.uniform(0, math.tau)
            ico(md, 0.03, drop, xf((math.cos(a) * L * 0.6, math.sin(a) * 0.35, z0 + rng.uniform(-0.2, 0.5))))
    motes(md, spec, L * 0.55, 0.2, z0 + H * 0.8, 12)
    return md


BUILDERS = {"wood": make_tree, "fiber": make_fiber, "ore": make_ore, "hide": make_hide, "fish": make_fish}


# --- Export et aperçu -----------------------------------------------------------------

def export_glb(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True, export_animations=False)


TIER_HEX = ["#b8b8b8", "#7fd36a", "#5aa8ff", "#b77aff", "#ff8a4a", "#ffd24a",
            "#ff5a7a", "#4ae0d0", "#e05aff", "#c8d8ff", "#7af0ff", "#ffe08a"]


def preview(objs, family, path):
    """Une vignette par modèle (fond transparent, vue de 3/4 comme en jeu), puis une planche
    6 x 2 avec le tier et le nom (assemblée par compose_sheet)."""
    scene = bpy.context.scene
    for o in objs:
        o.hide_render = True
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 2.8
    sun_data.angle = math.radians(10)
    sun = bpy.data.objects.new("Sun", sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.42, 0.48, 0.6, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.world = world
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.cycles.device = "CPU"
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = 420
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    view = Vector((0.35, -1.0, 0.85)).normalized()
    tiles = []
    for o in objs:
        o.hide_render = False
        o.location = (0, 0, 0)
        o.rotation_euler = (0, 0, 0)
        if family in ("hide", "fish"):
            o.rotation_euler = (0, 0, math.radians(-20))
        bpy.context.view_layer.update()
        pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
        lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
        hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
        center = (lo + hi) / 2
        cam.location = center + view * 50
        cam.rotation_euler = (-view).to_track_quat("-Z", "Y").to_euler()
        cam_data.ortho_scale = max((hi - lo).length * 0.86, 0.5)
        tile = path.replace(".png", "_%s.png" % o.name)
        scene.render.filepath = tile
        bpy.ops.render.render(write_still=True)
        tiles.append(tile)
        o.hide_render = True
    return tiles


def cli_args():
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def main():
    args = cli_args()
    fams = list(FAMILIES)
    if "--family" in args:
        fams = [args[args.index("--family") + 1]]
    preview_dir = args[args.index("--preview") + 1] if "--preview" in args else None
    export = "--no-export" not in args
    for fam in fams:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        _MATS.clear()
        objs = []
        for i, spec in enumerate(FAMILIES[fam]):
            tier = i + 1
            md = BUILDERS[fam](spec, tier)
            obj = md.finish("%s_t%02d" % (fam, tier))
            objs.append(obj)
            if export:
                export_glb(obj, os.path.join(OUT_DIR, fam, "%s_t%02d.glb" % (fam, tier)))
        print("%s : %d modèles" % (fam, len(objs)))
        if preview_dir:
            os.makedirs(preview_dir, exist_ok=True)
            tiles = preview(objs, fam, os.path.join(preview_dir, "%s.png" % fam))
            names = ["T%d · %s" % (i + 1, spec["name"]) for i, spec in enumerate(FAMILIES[fam])]
            with open(os.path.join(preview_dir, "%s_tiles.txt" % fam), "w", encoding="utf-8") as fh:
                fh.write("\n".join("%s\t%s\t%s" % (t, n, TIER_HEX[i]) for i, (t, n) in enumerate(zip(tiles, names))))


if __name__ == "__main__":
    main()
