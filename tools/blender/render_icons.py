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


def fiber(bm):
    rng = random.Random(3)
    for k in range(7):
        x = (k - 3) * 0.1
        limb(bm, (x * 0.5, 0, -0.7), (x * 1.6, rng.uniform(-0.1, 0.1), 0.35), 0.03, 0.02, 5, "forest")
        ico(bm, 0.16, (x * 1.6, 0, 0.45), "cloth_white", 1, 0.03, rng)
    cyl(bm, 0.14, 0.14, 0.12, 8, (0, 0, -0.35), "rope")


def block(bm):
    rng = random.Random(6)
    for k, (x, y, z) in enumerate(((-0.33, 0, -0.25), (0.33, 0, -0.25), (0, 0.05, 0.22))):
        v, _ = box(bm, (0.6, 0.6, 0.45), (x, y, z), "rock", rot=(0, 0, rng.uniform(-0.1, 0.1)))
        for f in vlib.faces_of(v):
            f.normal_update()
            paint(bm, [f], "rock_light" if f.normal.z > 0.5 else "rock" if abs(f.normal.x) > 0.5 else "rock_dark")


def cloth(bm):
    cyl(bm, 0.36, 0.36, 1.1, 12, (-0.55, 0, 0.05), "cloth_white", rot=(0, math.pi / 2, 0))
    box(bm, (0.9, 0.7, 0.04), (0.2, -0.35, -0.3), "cloth_white", rot=(0.2, 0, 0))
    for x in (-0.3, 0.3):
        cyl(bm, 0.37, 0.37, 0.07, 12, (x, 0, 0.05), "rope", rot=(0, math.pi / 2, 0))


def fish(bm):
    v = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=0.5)["verts"]
    for vert in v:
        vert.co = Vector((vert.co.x * 1.5, vert.co.y * 0.35, vert.co.z * 0.75))
    for f in vlib.faces_of(v):
        f.normal_update()
        paint(bm, [f], "bauble_silver" if f.calc_center_median().z > -0.1 else "cloth_white")
    tail = [bm.verts.new(p) for p in ((-0.7, 0, 0), (-1.1, 0, 0.35), (-1.1, 0, -0.35))]
    paint(bm, [bm.faces.new(tail)], "steel_dark")
    box(bm, (0.5, 0.05, 0.08), (0, 0, 0.36), "steel_dark", rot=(0, 0.2, 0))
    for s in (1, -1):
        box(bm, (0.08, 0.05, 0.08), (0.55, 0.17 * s, 0.1), "eye")


def grilled_fish(bm):
    fish(bm)
    for f in bm.faces:
        paint(bm, [f], "bread")
    box(bm, (2.0, 0.06, 0.06), (0.1, 0, -0.05), "plank_dark")
    for x in (-0.3, 0.1, 0.45):
        box(bm, (0.04, 0.2, 0.5), (x, 0, 0.0), "bark_dark", rot=(0, 0.3, 0))


def fish_stew(bm):
    v = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=6, radius=0.65)["verts"]
    for vert in v:
        vert.co.z = min(vert.co.z, 0.05)
    paint(bm, vlib.faces_of(v), "plank")
    cyl(bm, 0.6, 0.6, 0.04, 12, (0, 0, 0.0), "bread")
    for k in range(4):
        a = k / 4 * math.tau
        box(bm, (0.2, 0.12, 0.08), (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.05), "skin_shade")
    box(bm, (0.08, 0.08, 1.0), (0.35, 0.2, 0.3), "wood_light", rot=(0.3, -0.4, 0))


def _handle(bm, length=1.5):
    limb(bm, (0, 0, -0.75), (0, 0, -0.75 + length), 0.06, 0.055, 6, "plank_dark")
    cyl(bm, 0.07, 0.07, 0.25, 6, (0, 0, -0.7), "leather")


def hatchet(bm):
    _handle(bm)
    v, _ = box(bm, (0.16, 0.62, 0.5), (0, 0.3, 0.5), "steel")
    for vert in v:
        if vert.co.y > 0.5:
            vert.co.z = 0.5 + (vert.co.z - 0.5) * 1.9
    box(bm, (0.2, 0.26, 0.3), (0, -0.02, 0.52), "steel_dark")
    box(bm, (0.17, 0.06, 0.9), (0, 0.62, 0.5), "steel_dark")


def pickaxe(bm):
    _handle(bm)
    v, _ = box(bm, (1.6, 0.2, 0.24), (0, 0, 0.62), "steel")
    for vert in v:
        if abs(vert.co.x) > 0.7:
            vert.co.z -= 0.22
            vert.co.y *= 0.3
            vert.co.z = 0.4 + (vert.co.z - 0.4) * 0.4
    box(bm, (0.26, 0.3, 0.34), (0, 0, 0.62), "steel_dark")


def sickle(bm):
    limb(bm, (0, 0, -0.75), (0, 0, -0.05), 0.06, 0.055, 6, "plank_dark")
    cyl(bm, 0.07, 0.07, 0.15, 6, (0, 0, -0.1), "steel_dark")
    prev = None
    for k in range(9):
        a = math.radians(-20 + k * 24)
        p = Vector((0, 0.45 - math.cos(a) * 0.45, 0.0 + math.sin(a) * 0.55 + 0.05))
        if prev is not None:
            limb(bm, prev, p, 0.11 - k * 0.01, 0.1 - k * 0.01, 4, "steel")
        prev = p


def rod(bm):
    limb(bm, (0, -0.4, -0.8), (0, 0.5, 0.85), 0.05, 0.015, 6, "plank_dark")
    cyl(bm, 0.11, 0.11, 0.12, 8, (0, -0.25, -0.52), "steel", rot=(0.5, 0, 0))
    limb(bm, (0, 0.5, 0.85), (0, 0.65, -0.1), 0.008, 0.008, 3, "cloth_white")
    ico(bm, 0.07, (0, 0.65, -0.15), "bauble_red", 1)
    cyl(bm, 0.07, 0.07, 0.25, 6, (0, -0.42, -0.85), "leather", rot=(0.5, 0, 0))


def bear_claw(bm):
    for k in range(3):
        x = (k - 1) * 0.32
        v, _ = cyl(bm, 0.12, 0.01, 0.95, 6, (x, 0, -0.35), "shadow")
        for vert in v:
            t = (vert.co.z + 0.35) / 0.95
            vert.co.y += 0.35 * t * t
    rounded_box(bm, (1.1, 0.45, 0.4), (0, -0.05, -0.5), "snow")


def frost_core(bm):
    rng = random.Random(8)
    ico(bm, 0.45, (0, 0, 0), "crystal", 1, 0.06, rng)
    for k in range(6):
        a = k / 6 * math.tau
        cyl(bm, 0.12, 0.0, 0.5, 5, (math.cos(a) * 0.3, math.sin(a) * 0.3, 0), "bauble_blue",
            rot=(math.cos(a) * 1.2, math.sin(a) * 1.2, 0))


ITEMS = {
    "fiber": fiber, "block": block, "cloth": cloth, "fish": fish, "grilled_fish": grilled_fish,
    "fish_stew": fish_stew, "bear_claw": bear_claw, "frost_core": frost_core,
    "wolf_fang": wolf_fang,
    "wood": wood, "stone": stone, "hide": hide, "berries": berries, "plank": plank, "leather": leather,
    "stone_sword": stone_sword, "leather_armor": leather_armor, "leather_cap": leather_cap,
    "leather_boots": leather_boots, "wooden_shield": wooden_shield,
    "potion_health": lambda bm: potion(bm, "bauble_red"), "potion_mana": lambda bm: potion(bm, "bauble_blue"),
}


def dust(bm, base, light, glow):
    """Poussière élémentaire : un petit tas scintillant et un éclat de cristal."""
    rng = random.Random(len(base) * 7)
    cyl(bm, 0.85, 0.3, 0.3, 10, (0, 0, -0.5), base)
    cyl(bm, 0.32, 0.0, 0.35, 10, (0, 0, -0.2), light)
    for k, (x, y, rx, ry) in enumerate(((-0.35, 0.1, 0.3, -0.5), (0.3, -0.2, -0.3, 0.45), (0.05, 0.35, 0.5, 0.1))):
        cyl(bm, 0.14, 0.0, 0.55 - k * 0.1, 5, (x, y, -0.35), glow, rot=(rx, ry, 0))
    for k in range(9):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.2, 0.8)
        ico(bm, rng.uniform(0.04, 0.08), (math.cos(a) * r, math.sin(a) * r, rng.uniform(-0.3, 0.5)), glow, 0)


def gem(bm, crown, pavilion, glow):
    """Gemme taillée : table, couronne et culasse."""
    cyl(bm, 0.62, 0.38, 0.28, 8, (0, 0, 0.0), crown)
    cyl(bm, 0.0, 0.62, 0.62, 8, (0, 0, -0.62), pavilion)
    cyl(bm, 0.3, 0.3, 0.02, 8, (0, 0, 0.28), glow)


def gem_big(bm, crown, pavilion, glow):
    """Grosse gemme : taille brillant à 12 facettes sur deux étages, tenue par quatre griffes d'or."""
    cyl(bm, 0.8, 0.64, 0.16, 12, (0, 0, 0.0), pavilion)
    cyl(bm, 0.64, 0.4, 0.22, 12, (0, 0, 0.16), crown)
    cyl(bm, 0.0, 0.8, 0.8, 12, (0, 0, -0.8), pavilion)
    cyl(bm, 0.36, 0.36, 0.02, 12, (0, 0, 0.38), glow)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        box(bm, (0.08, 0.08, 0.26), (math.cos(a) * 0.74, math.sin(a) * 0.74, 0.08), "gold", rot=(0, 0, a))


_ELEMENT_COLORS = {"water": ("sea", "foam", "water_light"), "air": ("sky", "cloud", "wind"),
                   "fire": ("lava", "ember", "magma_dark"), "cosmic": ("nebula", "star", "astral")}
_GEM_COLORS = {"water": ("water_light", "sea", "foam"), "air": ("wind", "storm", "cloud"),
               "fire": ("lava", "magma_dark", "ember"), "cosmic": ("nebula_light", "nebula", "cosmic_pink")}
for _el, (_a, _b, _c) in _ELEMENT_COLORS.items():
    ITEMS["dust_" + _el] = (lambda a, b, c: lambda bm: dust(bm, a, b, c))(_a, _b, _c)
    ITEMS["gem_" + _el] = (lambda a, b, c: lambda bm: gem(bm, c, a, b))(*_GEM_COLORS[_el])
    ITEMS["gem_big_" + _el] = (lambda a, b, c: lambda bm: gem_big(bm, c, a, b))(*_GEM_COLORS[_el])


# Variantes par tier (couleurs de la palette échangées), façon Albion : bois de pin, chêne, cèdre...
TIER_SWAPS = {
    "wood": {2: {"bark": "bark_dark", "wood_light": "plank"}, 3: {"bark": "hair_dark", "bark_dark": "hair_black", "wood_light": "bread"},
             4: {"bark": "cape", "bark_dark": "cape_dark", "wood_light": "apple"}},
    "stone": {2: {"rock": "bread", "rock_light": "wood_light", "rock_dark": "plank_dark"},
              3: {"rock": "stone_dark", "rock_light": "skin_shade", "rock_dark": "metal_dark"},
              4: {"rock": "robe_white", "rock_light": "snow", "rock_dark": "bauble_silver"}},
    "fiber": {2: {"cloth_white": "bauble_blue"}, 3: {"cloth_white": "forest_dark", "forest": "leaf"}, 4: {"cloth_white": "crystal"}},
    "hide": {2: {"fur": "fur_dark", "fur_dark": "bark_dark"}, 3: {"fur": "rock", "fur_dark": "rock_dark"},
             4: {"fur": "snow", "fur_dark": "snow_shade"}},
    "fish": {2: {"bauble_silver": "forest", "cloth_white": "leaf_light"}, 3: {"bauble_silver": "skin_shade", "cloth_white": "apple"},
             4: {"bauble_silver": "crystal", "cloth_white": "bauble_blue"}},
    "plank": {2: {"plank": "plank_dark", "plank_dark": "bark_dark"}, 3: {"plank": "hair", "plank_dark": "hair_dark"},
              4: {"plank": "cape", "plank_dark": "cape_dark"}},
    "cloth": {2: {"cloth_white": "cloth_blue"}, 3: {"cloth_white": "cloth_green"}, 4: {"cloth_white": "purple"}},
    "leather": {2: {"leather": "fur_dark", "belt": "bark_dark"}, 3: {"leather": "hair_dark", "belt": "hair_black"},
                4: {"leather": "shadow_light", "belt": "shadow"}},
}
# T5 et T6 (rouge et or)
for _base, _five, _six in (
        ("wood", {"bark": "roof_red_dark", "bark_dark": "blood", "wood_light": "roof_red"},
         {"bark": "gold_dark", "bark_dark": "shadow", "wood_light": "gold"}),
        ("stone", {"rock": "slate", "rock_light": "slate", "rock_dark": "slate_dark"},
         {"rock": "crystal", "rock_light": "robe_white", "rock_dark": "steel_blue"}),
        ("fiber", {"cloth_white": "bauble_silver"}, {"cloth_white": "gold"}),
        ("hide", {"fur": "roof_red_dark", "fur_dark": "blood"}, {"fur": "gold", "fur_dark": "gold_dark"}),
        ("fish", {"bauble_silver": "purple", "cloth_white": "gift_purple"}, {"bauble_silver": "gold", "cloth_white": "lamp_glow"}),
        ("plank", {"plank": "roof_red", "plank_dark": "roof_red_dark"}, {"plank": "gold", "plank_dark": "gold_dark"}),
        ("cloth", {"cloth_white": "roof_red"}, {"cloth_white": "gold"}),
        ("leather", {"leather": "roof_red_dark", "belt": "blood"}, {"leather": "gold_dark", "belt": "shadow"})):
    TIER_SWAPS[_base][5] = _five
    TIER_SWAPS[_base][6] = _six
TIER_SWAPS["block"] = TIER_SWAPS["stone"]
TOOL_SWAPS = {1: {"steel": "rock", "steel_dark": "rock_dark"}, 2: {"steel": "gold_dark", "steel_dark": "bark"},
              3: {}, 4: {"steel": "steel_blue", "steel_dark": "royal_dark", "plank_dark": "hair_black"},
              5: {"steel": "roof_red", "steel_dark": "blood", "plank_dark": "hair_black"},
              6: {"steel": "gold", "steel_dark": "gold_dark", "plank_dark": "shadow"}}
TOOLS = {"hatchet": hatchet, "pickaxe": pickaxe, "sickle": sickle, "rod": rod}
for _base, _tiers in TIER_SWAPS.items():
    for _t in _tiers:
        ITEMS[f"{_base}_{_t}"] = ITEMS[_base]
for _tool, _fn in TOOLS.items():
    for _t in range(1, 7):
        ITEMS[f"{_tool}_{_t}"] = _fn
# Équipement par tier (épée, bouclier, capuche, armure, bottes) : métal et cuir changent de couleur.
GEAR = {"sword": stone_sword, "shield": wooden_shield, "helm": leather_cap, "armor": leather_armor, "boots": leather_boots}
_GEAR_TIERS = {1: ("rock_light", "rock_dark", "leather", "belt"), 2: ("steel", "steel_dark", "fur_dark", "bark_dark"),
               3: ("steel_blue", "royal_dark", "hair_dark", "hair_black"), 4: ("purple", "purple_dark", "shadow_light", "shadow"),
               5: ("roof_red", "blood", "roof_red_dark", "blood"), 6: ("gold", "gold_dark", "gold_dark", "shadow")}
GEAR_SWAPS = {}
for _t, (_ml, _md, _ll, _ld) in _GEAR_TIERS.items():
    GEAR_SWAPS[_t] = {"rock_light": _ml, "steel": _ml, "metal": _ml, "rock_dark": _md, "steel_dark": _md, "metal_dark": _md,
                      "leather": _ll, "boots": _ll, "fur": _ll, "belt": _ld, "fur_dark": _ld}
for _g, _fn in GEAR.items():
    for _t in range(1, 7):
        ITEMS[f"{_g}_{_t}"] = _fn


def swaps_for(name):
    if "_" in name:
        base, _, tier = name.rpartition("_")
        if tier.isdigit():
            if base in TOOLS:
                return TOOL_SWAPS[int(tier)]
            if base in GEAR:
                return GEAR_SWAPS[int(tier)]
            return TIER_SWAPS.get(base, {}).get(int(tier), {})
    return {}


_SWAP = {}
_raw_paint = vlib.paint


def _swapped_paint(bm, faces, name):
    _raw_paint(bm, faces, _SWAP.get(name, name))


vlib.paint = _swapped_paint
paint = _swapped_paint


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
            _SWAP.clear()
            _SWAP.update(swaps_for(name))
            bm = bmesh.new()
            ITEMS[name](bm)
            _SWAP.clear()
        obj = vlib.new_object(name, bm, mat)
        if name in CLASS_WEAPONS:
            obj.rotation_euler = (0, math.radians(-40), math.radians(35 if name != "arc_chasseur" else -58))
        elif name == "stone_sword" or name.startswith("sword_"):
            obj.rotation_euler = (0, math.radians(-45), math.radians(20))
        elif name.split("_")[0] in TOOLS:
            obj.rotation_euler = (0, math.radians(-35), math.radians(25))
        elif name.startswith("gem_"):
            obj.rotation_euler = (math.radians(-55), 0, math.radians(20))
        elif name == "wooden_shield" or name.startswith("shield_"):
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
