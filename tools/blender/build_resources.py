"""Ressources récoltables de Vaelmyr, du tier 1 au tier 12.

Cinq familles, douze modèles chacune, tous différents : arbres (bois), plantes (coton),
gisements (minerai), peaux roulées (peau) et poissons (pêche). Plus les gemmes de la
joaillière : 4 éléments (marées, braise, vents, étoiles), en grande et petite taille, et leurs poussières. Chaque tier a sa propre
couleur, et plus le tier monte, plus le modèle est riche : plus de détails, des reflets
métalliques, puis des cristaux et une lueur pour les tiers les plus hauts.

Tous les modèles sont générés par ce script (aucune ressource externe) : ce sont des
créations originales de Vaelmyr. © 2026 VAELOS (Vaelos-Pixel). Tous droits réservés.

Usage (depuis la racine du projet) :
    blender --background --factory-startup --python tools/blender/build_resources.py
Options après "--" :
    --family gem|wood|fiber|ore|hide|fish   une seule famille (par défaut : toutes)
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


# --- Couleurs et dégradés ------------------------------------------------------------

def mix(c1, c2, t):
    a, b = rgb(c1), rgb(c2)
    return "#%02x%02x%02x" % tuple(int(max(0, min(1, x + (y - x) * t)) * 255) for x, y in zip(a, b))


def lighten(c, f):
    """f > 0 éclaircit vers le blanc, f < 0 assombrit vers le noir."""
    return mix(c, "#ffffff", f) if f > 0 else mix(c, "#000000", -f)


def ramp_mats(key, dark, light, n=5, rough=0.85, metal=0.0, emit=0.0, top_boost=0.22):
    """n teintes du sombre au clair (la dernière un peu plus lumineuse : reflet du soleil)."""
    out = []
    for i in range(n):
        t = i / (n - 1)
        c = mix(dark, light, t)
        if i == n - 1:
            c = lighten(c, top_boost)
        out.append(material("%s%d" % (key, i), c, rough, metal, emit * t))
    return out


def ramp_paint(md, faces, mats, zlo, zhi, hw=0.55, noise=0.12):
    """Dégradé « peint à la main » : plus clair en haut et sur les faces tournées vers le ciel."""
    n = len(mats)
    for f in faces:
        f.normal_update()
        c = f.calc_center_median()
        h = (c.z - zlo) / max(zhi - zlo, 1e-4)
        up = f.normal.z * 0.5 + 0.5
        v = hw * h + (1 - hw) * up + md.rng.uniform(-noise, noise)
        md.paint([f], mats[max(0, min(n - 1, int(v * n)))])


def puff(md, r, center, squash=0.85, flat=0.3, rough=0.16, subdiv=2):
    """Boule de feuillage stylisée : bosselée, au dessous aplati (look « nuage » des jeux 3/4)."""
    res = bmesh.ops.create_icosphere(md.bm, subdivisions=subdiv, radius=r)
    vs = res["verts"]
    c = Vector(center)
    for v in vs:
        d = v.co.normalized()
        bump = 1 + md.rng.uniform(-rough, rough) + 0.12 * math.sin(d.x * 7 + d.y * 5) * math.cos(d.z * 6)
        v.co = d * r * bump
        v.co.z *= squash
        if v.co.z < -r * flat:
            v.co.z = -r * flat + (v.co.z + r * flat) * 0.15
        v.co += c
    return vs, faces_of(vs)


def tufts(md, center, radius, mats, n=8, h=0.22):
    """Touffes d'herbe et cailloux autour d'un socle."""
    for i in range(n):
        a = md.rng.uniform(0, math.tau)
        rr = radius * md.rng.uniform(0.75, 1.05)
        p = Vector(center) + Vector((math.cos(a) * rr, math.sin(a) * rr, 0.03))
        for k in range(3):
            tilt = Euler((md.rng.uniform(-0.45, 0.45), md.rng.uniform(-0.45, 0.45), 0))
            cone(md, 0.035, 0.0, h * md.rng.uniform(0.6, 1.1), mats[k % len(mats)], Matrix.Translation(p) @ tilt.to_matrix().to_4x4(), segs=3)


def base_disc(md, r, grass_dark="#355f28", grass_light="#6a9e3c", soil="#5a3f28"):
    """Socle : motte de terre et herbe en dégradé, touffes et petits cailloux."""
    v, fs = cone(md, r * 1.05, r * 0.95, 0.08, None, segs=14, jitter=0.02)
    gm = ramp_mats("grass", grass_dark, grass_light, 4, top_boost=0.0)
    ramp_paint(md, fs, gm, 0.0, 0.08, hw=0.2)
    for f in fs:
        if f.normal.z < 0.5:
            md.paint([f], material("soil", soil, 0.95))
    tufts(md, (0, 0, 0.06), r * 0.85, gm[1:], n=7)
    stone = material("pebble", "#8a8680", 0.9)
    for i in range(3):
        a = md.rng.uniform(0, math.tau)
        ico(md, md.rng.uniform(0.06, 0.11), stone, xf((math.cos(a) * r * 0.8, math.sin(a) * r * 0.8, 0.07), scale=(1, 1, 0.6)), jitter=0.2)


# --- Arbres ------------------------------------------------------------------------

def make_tree(spec, tier):
    md = Model(100 + tier)
    rng = md.rng
    metal = spec.get("metal", 0.0)
    style = spec["style"]
    g = glow_of(spec)
    grow = 1.0 + 0.035 * (tier - 1)
    bark_m = ramp_mats("bark", spec["bark2"], spec["bark"], 4, 0.9, metal, top_boost=0.08)
    leaf_m = ramp_mats("leaf", lighten(spec["leaf2"], -0.25), spec["leaf"], 5, 0.8, 0.0,
                       g * (0.5 if style == "crystal" else 0.12))

    h = {"birch": 2.6, "pine": 2.0, "cedar": 1.6, "twisted": 2.1, "crystal": 2.2, "aurora": 2.3}.get(style, 1.9) * grow
    r0 = {"birch": 0.15, "pine": 0.19}.get(style, 0.23) * grow
    base_disc(md, max(0.9, r0 * 4.2))

    # Tronc : 5 segments, base évasée, légère torsion.
    segs = 5
    pts = [Vector((0, 0, 0.02))]
    twist = 0.24 if style == "twisted" else 0.07
    for i in range(1, segs + 1):
        pts.append(pts[-1] + Vector((rng.uniform(-twist, twist), rng.uniform(-twist, twist), h / segs)))
    trunk = []
    for i in range(segs):
        ra = r0 * (1 - 0.15 * i) * (1.45 if i == 0 else 1.0)
        rb = r0 * (1 - 0.15 * (i + 1))
        _, fs = limb(md, pts[i], pts[i + 1] + Vector((0, 0, 0.04)), ra, rb, None, segs=9, jitter=0.01)
        trunk += fs
    ramp_paint(md, trunk, bark_m, 0, h, hw=0.25, noise=0.25)
    if style == "birch":
        dark = material("birchmark", spec["bark2"], 0.9)
        for f in trunk:
            if rng.random() < 0.22:
                md.paint([f], dark)
    # Racines
    n_roots = 4 + tier // 3
    for i in range(n_roots):
        a = i / n_roots * math.tau + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0))
        _, fs = limb(md, d * r0 * 0.5 + Vector((0, 0, r0 * 1.1)), d * r0 * (2.4 + 0.1 * tier) + Vector((0, 0, 0.02)),
                     r0 * 0.5, r0 * 0.1, None, segs=5)
        ramp_paint(md, fs, bark_m, 0, h * 0.3, hw=0.3)
    top = pts[-1]

    canopy = []
    if style in ("oak", "ash", "twisted", "aurora", "birch"):
        n_br = 3 + tier // 4
        for i in range(n_br):
            a = i / n_br * math.tau + rng.uniform(-0.4, 0.4)
            base = pts[2].lerp(pts[4], rng.uniform(0.1, 0.9))
            tip = base + Vector((math.cos(a) * 0.75, math.sin(a) * 0.75, 0.55)) * grow
            _, fs = limb(md, base, tip, r0 * 0.42, r0 * 0.14, None, segs=6)
            ramp_paint(md, fs, bark_m, 0, h, hw=0.3)
        # Feuillage : une grosse masse centrale + des grappes autour, puis de petites touffes.
        spread = {"oak": 1.0, "ash": 1.1, "twisted": 1.15, "aurora": 1.05, "birch": 0.6}[style] * grow
        big = {"birch": 0.62}.get(style, 0.85) * grow
        _, fs = puff(md, big, top + Vector((0, 0, 0.45 * grow)), squash=0.85)
        canopy += fs
        n = {"oak": 6, "ash": 7, "twisted": 6, "aurora": 8, "birch": 5}[style] + tier // 3
        for i in range(n):
            a = i / n * math.tau + rng.uniform(-0.35, 0.35)
            rr = spread * rng.uniform(0.6, 0.95)
            z = top.z + rng.uniform(-0.2, 0.55) * grow
            if style == "birch":
                z = top.z + rng.uniform(-0.9, 0.6) * grow
            s = rng.uniform(0.42, 0.62) * grow
            _, fs = puff(md, s, (top.x + math.cos(a) * rr, top.y + math.sin(a) * rr, z),
                         squash=0.8 if style != "birch" else 1.15)
            canopy += fs
        for i in range(5 + tier // 2):
            a = rng.uniform(0, math.tau)
            rr = spread * rng.uniform(0.2, 0.7)
            _, fs = puff(md, rng.uniform(0.25, 0.35) * grow, (top.x + math.cos(a) * rr, top.y + math.sin(a) * rr,
                                                             top.z + rng.uniform(0.7, 1.0) * grow), squash=0.8, subdiv=1)
            canopy += fs
    elif style == "pine":
        layers = 5
        for i in range(layers):
            z = h * 0.28 + i * h * 0.19
            rr = (1.2 - i * 0.2) * grow
            res = bmesh.ops.create_cone(md.bm, cap_ends=True, cap_tris=False, segments=12, radius1=rr,
                                        radius2=0.0001, depth=h * 0.36, matrix=Matrix.Translation((0, 0, z + h * 0.18)))
            vs = res["verts"]
            for k, v in enumerate(vs):
                if v.co.z < z + 0.01:
                    # bord dentelé qui retombe
                    v.co.z -= 0.12 if k % 2 else 0.0
                    v.co.x *= 1.0 + (0.12 if k % 2 else -0.04)
                    v.co.y *= 1.0 + (0.12 if k % 2 else -0.04)
            canopy += faces_of(vs)
        pc = material("cone", "#7a4a2a")
        for i in range(6):
            a = rng.uniform(0, math.tau)
            ico(md, 0.07, pc, xf((math.cos(a) * 0.75, math.sin(a) * 0.75, h * 0.35 + rng.uniform(0, 0.6)), scale=(1, 1, 1.6)))
    elif style == "cedar":
        for i in range(5):
            z = h * 0.5 + i * 0.5 * grow
            rr = (1.5 - i * 0.24) * grow
            for k in range(3 if i < 4 else 1):
                a = k / 3 * math.tau + i
                off = Vector((math.cos(a), math.sin(a), 0)) * rr * 0.38 if i < 4 else Vector()
                _, fs = puff(md, rr * 0.62, off + Vector((0, 0, z)), squash=0.3, flat=0.2, subdiv=2)
                canopy += fs
        for i in range(4):
            a = i / 4 * math.tau
            limb(md, (0, 0, h * 0.5 + i * 0.4), (math.cos(a) * 1.0, math.sin(a) * 1.0, h * 0.6 + i * 0.4),
                 r0 * 0.35, r0 * 0.1, bark_m[1], segs=5)
    elif style == "crystal":
        for i in range(3):
            a = i / 3 * math.tau
            limb(md, pts[3], pts[3] + Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, 0.9)), r0 * 0.4, r0 * 0.12,
                 bark_m[2], segs=6)
        ice = ramp_mats("ice", spec["leaf2"], spec["leaf"], 3, 0.25, 0.0, g * 0.6)
        for i in range(20 + tier):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.0, 1.05) * grow
            z = h * rng.uniform(0.75, 1.3)
            tilt = Vector((math.cos(a) * rr, math.sin(a) * rr, 0.7)).normalized()
            crystal(md, rng.uniform(0.08, 0.15), rng.uniform(0.35, 0.75), ice[i % 3],
                    xf((math.cos(a) * rr * 0.6, math.sin(a) * rr * 0.6, z), tilt.to_track_quat("Z", "Y").to_euler()))
    if canopy:
        zs = [f.calc_center_median().z for f in canopy]
        ramp_paint(md, canopy, leaf_m, min(zs), max(zs))
    if style == "aurora":
        pink = ramp_mats("petal", lighten(spec["leaf2"], -0.2), spec["leaf2"], 3, 0.6, 0.0, 0.8)
        for f in canopy:
            if rng.random() < 0.22:
                md.paint([f], pink[min(2, int(f.normal.z + 1.2))])
    # Fruits
    if spec.get("fruit"):
        fm = material("fruit", spec["fruit"], 0.6)
        hi = material("fruithi", lighten(spec["fruit"], 0.35), 0.5)
        for i in range(12):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(1.0, 1.3) * grow
            z = top.z + rng.uniform(-0.1, 0.6)
            p = Vector((math.cos(a) * rr, math.sin(a) * rr, z))
            if spec["fruit_kind"] == "burr":
                ico(md, 0.12, fm, xf(p), jitter=0.45)
            elif spec["fruit_kind"] == "apple":
                ico(md, 0.13, fm, xf(p, scale=(1, 1, 1.3)))
                ico(md, 0.04, hi, xf(p + Vector((0.04, -0.06, 0.06))))
            else:
                ico(md, 0.11, fm, xf(p))
    if g >= 1.0:
        gm = material("glowleaf", spec["glow"], 0.5, 0.0, 3.0)
        for i in range(10 + tier):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.5, 1.3) * grow
            cube(md, (0.07, 0.07, 0.11), gm, xf((math.cos(a) * rr, math.sin(a) * rr, top.z + rng.uniform(-0.5, 1.0)),
                                                (0.5, 0.5, a)))
    elif g > 0:
        # Ébène : petites lucioles violettes
        gm = material("firefly", spec["glow"], 0.5, 0.0, 2.5)
        for i in range(8):
            a = rng.uniform(0, math.tau)
            ico(md, 0.035, gm, xf((math.cos(a) * 1.3, math.sin(a) * 1.3, top.z + rng.uniform(-0.6, 0.6))))
    motes(md, spec, 1.6 * grow, 0.3, h + 1.2, 14)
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
    base_disc(md, 0.6 * grow)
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
    rock_ramp = ramp_mats("rockr", lighten(spec["rock"], -0.45), lighten(spec["rock"], 0.15), 5, 0.95, top_boost=0.1)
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
        ramp_paint(md, fs, rock_ramp, 0.0, 1.3 * grow, hw=0.35, noise=0.1)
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
    # Gravier autour du gisement
    gravel = ramp_mats("gravel", lighten(spec["rock"], -0.6), lighten(spec["rock"], -0.25), 3, 0.95, top_boost=0.0)
    v, fs = cone(md, 1.15 * grow, 1.05 * grow, 0.04, None, segs=14, jitter=0.04)
    ramp_paint(md, fs, gravel, 0, 0.05, hw=0.1)
    for i in range(14):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(0.8, 1.15) * grow
        ico(md, rng.uniform(0.05, 0.12), gravel[i % 3], xf((math.cos(a) * rr, math.sin(a) * rr, 0.06), scale=(1, 1, 0.6)), jitter=0.2)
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
    res = bmesh.ops.create_cone(md.bm, cap_ends=True, cap_tris=False, segments=18, radius1=R, radius2=R,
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
    # Touffes de poils qui dépassent du rouleau (sauf écailles)
    if pattern not in ("scales",):
        fur_r = ramp_mats("furt", lighten(spec["fur"], -0.25), lighten(spec["fur"], 0.1), 3, 0.95)
        for i in range(34 + tier * 2):
            a = rng.uniform(-math.pi * 0.85, math.pi * 0.85)
            x = rng.uniform(-L / 2 + 0.04, L / 2 - 0.04)
            n = Vector((0, math.sin(a), math.cos(a)))
            pos = Vector((x, 0, R)) + n * R * 0.97
            rot = (n + Vector((rng.uniform(-0.5, 0.5), 0, 0))).normalized().to_track_quat("Z", "Y").to_euler()
            m = fur_r[i % 3] if pattern not in ("spots", "dots", "half", "fox") else (fur_r[i % 3] if rng.random() < 0.7 else fur2)
            ico(md, rng.uniform(0.06, 0.09), m, xf(pos, rot, (1.0, 1.0, 0.45)), jitter=0.2)
        # Bouts du rouleau : spirale de fourrure et de cuir.
        for sx in (-1, 1):
            for k, (rad, mm) in enumerate(((0.78, fur), (0.55, skin), (0.32, fur2 if pattern != "tips" else fur))):
                cone(md, R * rad, R * rad, 0.012 * (k + 1), mm,
                     Matrix.Translation((sx * L / 2, 0, R)) @ Euler((0, sx * math.pi / 2, 0)).to_matrix().to_4x4(), segs=14)
    # Tout le rouleau sur un petit présentoir en bois (planches).
    bmesh.ops.translate(md.bm, vec=(0, 0, 0.12), verts=list(md.bm.verts))
    wood = ramp_mats("pallet", "#5a3a22", "#a8784a", 3, 0.9)
    for k in range(4):
        _, fs = cube(md, (L * 1.2, 0.2, 0.06), None, xf((0, -0.36 + k * 0.24, 0.09), (0, 0, rng.uniform(-0.03, 0.03))), jitter=0.01)
        ramp_paint(md, fs, wood, 0.06, 0.12, hw=0.2)
    for sx in (-1, 1):
        cube(md, (0.14, 1.0, 0.07), wood[0], xf((sx * L * 0.48, 0, 0.035)))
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


# --- Gemmes et poussières (atelier de la joaillière) --------------------------------------

GEM_ELEMENTS = {
    "eau": dict(name="des marées", dark="#062a78", light="#3aa8f0", accent="#bff0ff", glow=0.45),
    "feu": dict(name="de braise", dark="#6a0c04", light="#ff6a1a", accent="#ffd04a", glow=0.9),
    "air": dict(name="des vents", dark="#1f7a8a", light="#9ff0e0", accent="#ffffff", glow=0.25),
    "cosmos": dict(name="d'étoiles", dark="#1a0640", light="#9a4ae8", accent="#ffe6a0", glow=0.7),
}
ELEMENT_HEX = {"eau": "#5ab8ff", "feu": "#ff6a2a", "air": "#9af0e0", "cosmos": "#c88aff"}
GEMS = ([dict(name="Grande gemme %s" % e["name"], element=k, kind="grande") for k, e in GEM_ELEMENTS.items()]
        + [dict(name="Gemme %s" % e["name"], element=k, kind="petite") for k, e in GEM_ELEMENTS.items()]
        + [dict(name="Poussière %s" % e["name"], element=k, kind="poussiere") for k, e in GEM_ELEMENTS.items()])


def ribbon(md, pts, r, mat, segs=5):
    """Ruban (tube fin) qui suit une liste de points."""
    for a, b in zip(pts, pts[1:]):
        limb(md, a, b + (b - a) * 0.08, r, r, mat, segs=segs)


def swirl(md, radius, z, tilt, mat, r=0.03, turns=0.85, phase=0.0, rise=0.0, n=28):
    m = Euler(tilt).to_matrix()
    pts = []
    for i in range(n + 1):
        t = i / n
        a = phase + t * turns * math.tau
        rr = radius * (0.85 + 0.15 * math.sin(t * math.pi))
        pts.append(m @ Vector((math.cos(a) * rr, math.sin(a) * rr, rise * t)) + Vector((0, 0, z)))
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        w = r * math.sin((i + 0.5) / n * math.pi) + 0.004
        limb(md, a, b + (b - a) * 0.1, w, w, mat, segs=5)


def star(md, size, pos, mat):
    """Étoile à 4 branches (deux losanges croisés)."""
    for rot in ((0, 0, 0), (0, 0, math.pi / 2)):
        ico(md, size, mat, xf(pos, rot, (1.0, 0.18, 0.18)), subdiv=1)
    ico(md, size * 0.35, mat, xf(pos))


def make_gem(spec, idx):
    md = Model(600 + idx)
    rng = md.rng
    el = GEM_ELEMENTS[spec["element"]]
    kind = spec["kind"]
    k = spec["element"]
    g = el["glow"]
    cr = ramp_mats("gem" + k, el["dark"], el["light"], 4, 0.15, 0.0, g * 0.5, top_boost=0.12)
    accent = material("acc" + k, el["accent"], 0.3, 0.0, 1.5)
    S = 1.0 if kind == "grande" else 0.62
    if kind == "poussiere":
        return make_dust(md, spec, el, cr, accent)
    gold = material("gold", "#f2c24a", 0.25, 1.0)
    gold_d = material("goldd", "#a8741e", 0.35, 1.0)

    def cluster(n, h0, spread, z0=0.35):
        for i in range(n):
            a = i / max(n - 1, 1) * math.tau + rng.uniform(-0.3, 0.3)
            rr = spread * (0 if i == 0 else rng.uniform(0.55, 1.0))
            hh = h0 * (1.0 if i == 0 else rng.uniform(0.45, 0.7))
            d = Vector((math.cos(a) * rr * 1.3, math.sin(a) * rr * 1.3, 1.0)).normalized()
            crystal(md, hh * 0.24, hh, cr[min(3, 1 + i % 3)] if i else cr[2],
                    xf((math.cos(a) * rr, math.sin(a) * rr, z0), d.to_track_quat("Z", "Y").to_euler()), sides=6, tip=0.45)
            # facette claire sur le cristal principal
        crystal(md, h0 * 0.12, h0 * 0.8, cr[3], xf((0.02, -h0 * 0.1, z0 + 0.02), (0.1, 0, 0.3)), sides=4, tip=0.5)

    if k == "eau":
        cluster(5 + (2 if kind == "grande" else 0), 1.25 * S, 0.32 * S)
        water = material("wave", "#2a8ad8", 0.1, 0.0, 0.3)
        foam = material("foam2", "#c8f0ff", 0.2, 0.0, 0.5)
        swirl(md, 0.75 * S, 0.55 * S, (0.35, 0.1, 0), water, r=0.055 * S, turns=0.9)
        swirl(md, 0.7 * S, 0.65 * S, (-0.3, -0.15, 1.2), water, r=0.05 * S, turns=0.8, phase=2.5)
        if kind == "grande":
            swirl(md, 0.82 * S, 0.45 * S, (0.15, -0.3, 2.4), foam, r=0.025, turns=0.6, phase=1.0)
        for i in range(10 if kind == "grande" else 5):
            a = rng.uniform(0, math.tau)
            ico(md, rng.uniform(0.03, 0.06) * S, foam, xf((math.cos(a) * 0.9 * S, math.sin(a) * 0.9 * S, rng.uniform(0.3, 1.2) * S)))
    elif k == "feu":
        # Couronne sombre à pointes, cristaux et flammes au centre.
        crown = ramp_mats("crown", "#1a0e0c", "#5a3020", 3, 0.5, 0.4)
        v, fs = cone(md, 0.62 * S, 0.5 * S, 0.22 * S, None, segs=10)
        ramp_paint(md, fs, crown, 0, 0.22 * S)
        n_sp = 10 if kind == "grande" else 7
        for i in range(n_sp):
            a = i / n_sp * math.tau
            d = Vector((math.cos(a), math.sin(a), 0))
            tip = d * 0.95 * S + Vector((0, 0, (0.45 if i % 2 else 0.25) * S))
            limb(md, d * 0.5 * S + Vector((0, 0, 0.12 * S)), tip, 0.1 * S, 0.01, crown[i % 3], segs=4)
        ico(md, 0.09 * S, accent, xf((0, -0.6 * S, 0.12 * S), scale=(0.8, 0.5, 1.3)))
        cluster(5 + (2 if kind == "grande" else 0), 1.15 * S, 0.3 * S, z0=0.2 * S)
        flame = ramp_mats("flame", "#d82a04", "#ffb21a", 3, 0.3, 0.0, 1.6)
        for i in range(9 if kind == "grande" else 5):
            a = i / 9 * math.tau + rng.uniform(-0.2, 0.2)
            rr = rng.uniform(0.3, 0.5) * S
            hh = rng.uniform(0.4, 0.75) * S
            tilt = Euler((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0))
            cone(md, 0.11 * S, 0.0, hh, flame[i % 3], Matrix.Translation((math.cos(a) * rr, math.sin(a) * rr, 0.25 * S)) @ tilt.to_matrix().to_4x4(), segs=5)
        for i in range(8 if kind == "grande" else 4):
            a = rng.uniform(0, math.tau)
            cube(md, (0.04, 0.04, 0.04), accent, xf((math.cos(a) * 0.8 * S, math.sin(a) * 0.8 * S, rng.uniform(0.5, 1.6) * S), (0.6, 0.6, a)))
    elif k == "air":
        # Un grand cristal, deux ailes en éventail et une spirale argentée.
        crystal(md, 0.28 * S, 1.15 * S, cr[2], xf((0, 0, 0.35 * S)), sides=6, tip=0.4)
        crystal(md, 0.28 * S, 0.3 * S, cr[1], xf((0, 0, 0.36 * S), (math.pi, 0, 0)), sides=6, tip=0.01)
        crystal(md, 0.1 * S, 0.9 * S, cr[3], xf((0.05, -0.18 * S, 0.45 * S), (0.05, 0, 0.3)), sides=4, tip=0.4)
        feather = ramp_mats("feath", "#8ab8c4", "#f4fbff", 3, 0.7, 0.0, 0.0)
        n_f = 7 if kind == "grande" else 5
        for side in (-1, 1):
            for i in range(n_f):
                t = i / (n_f - 1)
                ang = 0.25 + t * 1.05
                length = (1.1 - 0.45 * t) * S
                base = Vector((side * 0.22 * S, 0.05 * S, (0.95 - 0.25 * t) * S))
                d = Vector((side * math.cos(ang), 0.0, math.sin(ang) * 0.55 + 0.15))
                center = base + d.normalized() * length * 0.5
                rot = Euler((0, -math.atan2(d.z, d.x) if side > 0 else math.pi - math.atan2(d.z, -d.x) * -1, 0))
                ico(md, length * 0.55, feather[i % 3], Matrix.Translation(center) @ d.normalized().to_track_quat("X", "Z").to_matrix().to_4x4()
                    @ Matrix.Diagonal((1.0, 0.06, 0.3, 1.0)))
        silver = material("silver", "#c8d4e0", 0.25, 1.0)
        swirl(md, 0.32 * S, 0.3 * S, (0, 0, 0), silver, r=0.04 * S, turns=1.6, rise=0.9 * S, n=36)
        wind = material("wind", "#e8fffb", 0.2, 0.0, 0.6)
        swirl(md, 0.9 * S, 0.5 * S, (0.4, 0, 0.6), wind, r=0.02, turns=0.5)
    else:
        # Orbe cosmique dans un cadre doré, anneau d'orbite et étoiles.
        res = bmesh.ops.create_icosphere(md.bm, subdivisions=3, radius=0.48 * S)
        orb = res["verts"]
        bmesh.ops.transform(md.bm, matrix=Matrix.Translation((0, 0, 0.85 * S)) @ Matrix.Diagonal((0.85, 0.7, 1.05, 1.0)), verts=orb)
        nebula = ramp_mats("neb", "#12052a", "#6a2ac0", 4, 0.1, 0.0, 0.5)
        ramp_paint(md, faces_of(orb), nebula, 0.4 * S, 1.35 * S, hw=0.3, noise=0.35)
        core = material("core", "#ffb8f8", 0.2, 0.0, 3.0)
        ico(md, 0.1 * S, core, xf((0, -0.3 * S, 0.85 * S)), subdiv=2)
        for i in range(10):
            a = rng.uniform(0, math.tau)
            ico(md, 0.022 * S, material("speck", "#ffffff", 0.2, 0.0, 5.0), xf((math.cos(a) * 0.3 * S, -0.33 * S, 0.85 * S + math.sin(a) * 0.35 * S)))
        # Cadre : anneau ovale doré (tube) + pointes en losange
        pts = [Vector((math.cos(a) * 0.46 * S, -0.02, 0.85 * S + math.sin(a) * 0.58 * S)) for a in [i / 24 * math.tau for i in range(25)]]
        ribbon(md, pts, 0.055 * S, gold, segs=6)
        for zz, sgn in ((0.85 * S + 0.62 * S, 1), (0.85 * S - 0.62 * S, -1)):
            crystal(md, 0.08 * S, 0.12 * S, gold_d, xf((0, -0.02, zz), (0 if sgn > 0 else math.pi, 0, 0)), sides=4, tip=1.2)
            ico(md, 0.07 * S, cr[3], xf((0, -0.1 * S, zz + sgn * 0.12 * S), scale=(0.7, 0.5, 1.4)))
        if kind == "grande":
            for side in (-1, 1):
                swirl(md, 0.12 * S, 0.85 * S, (0, 0, 0), gold, r=0.03, turns=0.7, phase=side * 1.5)
        ring = material("orbit", "#c8a8ff", 0.2, 0.0, 0.6)
        swirl(md, 0.85 * S, 0.85 * S, (1.25, 0.25, 0), ring, r=0.022, turns=1.0, n=40)
        sm = material("star", el["accent"], 0.2, 0.0, 4.0)
        for i in range(6 if kind == "grande" else 3):
            a = rng.uniform(0, math.tau)
            star(md, rng.uniform(0.08, 0.14) * S, (math.cos(a) * 0.85 * S, math.sin(a) * 0.4 * S, rng.uniform(0.4, 1.5) * S), sm)
        # Socle doré
        _, fs = cone(md, 0.32 * S, 0.22 * S, 0.22 * S, None, segs=8)
        md.paint(fs, gold_d)
    return md


def make_dust(md, spec, el, cr, accent):
    """Petit tas de poussière scintillante, aux couleurs de l'élément."""
    rng = md.rng
    k = spec["element"]
    res = bmesh.ops.create_cone(md.bm, cap_ends=True, cap_tris=False, segments=16, radius1=0.85, radius2=0.0001,
                                depth=0.65, matrix=Matrix.Translation((0, 0, 0.325)))
    vs = res["verts"]
    bmesh.ops.subdivide_edges(md.bm, edges=faces_of_edges(vs, md.bm), cuts=2, use_grid_fill=True)
    vs = [v for v in md.bm.verts]
    for v in vs:
        if v.co.z > 0.01:
            v.co += Vector((rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), rng.uniform(-0.03, 0.04)))
            v.co.z *= 1.0 + 0.25 * math.sin(v.co.x * 4) * math.cos(v.co.y * 5)
    fs = faces_of(vs)
    ramp_paint(md, fs, cr, 0, 0.65, hw=0.75, noise=0.08)
    for i in range(110):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(0.05, 1.05)
        z = max(0.02, 0.65 * (1 - rr / 0.85)) if rr < 0.85 else 0.02
        m = cr[rng.randrange(4)] if rng.random() < 0.75 else accent
        ico(md, rng.uniform(0.02, 0.05), m, xf((math.cos(a) * rr, math.sin(a) * rr, z + 0.02)), subdiv=1)
    if k == "eau":
        drop = material("drop2", "#bff0ff", 0.05, 0.0, 1.0)
        for i in range(6):
            a = rng.uniform(0, math.tau)
            ico(md, 0.06, drop, xf((math.cos(a) * 1.0, math.sin(a) * 1.0, 0.05), scale=(1, 1, 0.6)))
        swirl(md, 0.55, 0.35, (0.2, 0.1, 0), material("wave2", "#7ad0ff", 0.1, 0.0, 0.8), r=0.025, turns=0.7)
    elif k == "feu":
        flame = ramp_mats("flame", "#d82a04", "#ffb21a", 3, 0.3, 0.0, 1.6)
        for i in range(5):
            a = rng.uniform(0, math.tau)
            rr = rng.uniform(0.15, 0.5)
            cone(md, 0.07, 0.0, rng.uniform(0.2, 0.35), flame[i % 3], xf((math.cos(a) * rr, math.sin(a) * rr, 0.55 * (1 - rr / 0.85))), segs=5)
        for i in range(6):
            a = rng.uniform(0, math.tau)
            cube(md, (0.035, 0.035, 0.035), accent, xf((math.cos(a) * 0.5, math.sin(a) * 0.5, rng.uniform(0.6, 1.0)), (0.6, 0.6, a)))
    elif k == "air":
        wind = material("wind", "#f4fffd", 0.2, 0.0, 0.6)
        swirl(md, 0.7, 0.3, (0.3, 0, 0), wind, r=0.03, turns=1.2, rise=0.3)
        feather = material("feath1", "#ffffff", 0.7)
        for i in range(2):
            a = rng.uniform(0, math.tau)
            ico(md, 0.18, feather, xf((math.cos(a) * 0.9, math.sin(a) * 0.9, 0.06), (0, 0, a), (1, 0.3, 0.05)))
    else:
        sm = material("star", "#ffe6a0", 0.2, 0.0, 4.0)
        for i in range(4):
            a = rng.uniform(0, math.tau)
            star(md, rng.uniform(0.08, 0.12), (math.cos(a) * 0.8, math.sin(a) * 0.5, rng.uniform(0.4, 0.9)), sm)
        swirl(md, 0.95, 0.25, (1.3, 0.2, 0), material("orbit", "#e8d8ff", 0.2, 0.0, 1.5), r=0.018, turns=1.0, n=40)
    return md


FAMILIES = {"gem": GEMS, "wood": WOOD, "fiber": FIBER, "ore": ORE, "hide": HIDE, "fish": FISH}
FAMILY_TITLES = {"gem": "Gemmes", "wood": "Bois", "fiber": "Coton", "ore": "Minerai", "hide": "Peau", "fish": "Pêche"}
BUILDERS = {"gem": make_gem, "wood": make_tree, "fiber": make_fiber, "ore": make_ore, "hide": make_hide, "fish": make_fish}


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
            name = "%s_t%02d" % (fam, tier) if fam != "gem" else "%s_%s" % (spec["kind"], spec["element"])
            obj = md.finish(name)
            objs.append(obj)
            if export:
                export_glb(obj, os.path.join(OUT_DIR, fam, name + ".glb"))
        print("%s : %d modèles" % (fam, len(objs)))
        if preview_dir:
            os.makedirs(preview_dir, exist_ok=True)
            tiles = preview(objs, fam, os.path.join(preview_dir, "%s.png" % fam))
            if fam == "gem":
                names = [spec["name"] for spec in GEMS]
                colors = [ELEMENT_HEX[spec["element"]] for spec in GEMS]
            else:
                names = ["T%d · %s" % (i + 1, spec["name"]) for i, spec in enumerate(FAMILIES[fam])]
                colors = TIER_HEX
            with open(os.path.join(preview_dir, "%s_tiles.txt" % fam), "w", encoding="utf-8") as fh:
                fh.write("\n".join("%s\t%s\t%s" % (t, n, colors[i]) for i, (t, n) in enumerate(zip(tiles, names))))


if __name__ == "__main__":
    main()
