"""Tour de l'Ombre : quatre donjons élémentaires (eau, air, feu, cosmos) et le hall de la tour.

Pour chaque élément :
  - monstres (assets/models/mobs/<el>_sprite|beast|brute|boss.glb), en pièces animées par code
    comme build_mobs.py (Body, Head, ArmL/ArmR, LegL..., Tail) ;
  - un kit de décor (assets/models/dungeons/<el>/floor|floor_rune|wall|wall_low|pillar|arch|prop_a|prop_b|prop_c.glb).
Le thème « shadow » ne sert qu'au décor du hall de la tour.

Repères : face avant des monstres vers +Y ; pour le décor, la face décorée d'un mur regarde vers +Y
(dans Godot : -Z, la salle). Un mur fait 4 m de large, 1 m d'épaisseur ; une dalle 4 x 4 m, dessus à z = 0.

Usage (depuis tools/blender) :
    blender --background --factory-startup --python build_tower.py -- [mobs] [kit] [--only water,fire] [--no-bake]
        [--preview chemin.png]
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
from vlib import box, cyl, limb, rounded_box  # noqa: E402
from build_mobs import Parts, ico, shade  # noqa: E402

THEMES = {
    "water": dict(main="sea", dark="abyss", light="foam", accent="coral", accent2="seaweed", glow="water_light",
                  stone="slate", stone_dark="slate_dark", stone_light="rock", metal="bauble_silver", gap="water_light"),
    "air": dict(main="sky", dark="storm", light="cloud", accent="feather", accent2="wind", glow="wind",
                stone="stone_light", stone_dark="storm", stone_light="cloud", metal="gold", gap="wind"),
    "fire": dict(main="basalt", dark="obsidian", light="ember", accent="lava", accent2="magma_dark", glow="lava",
                 stone="basalt", stone_dark="obsidian", stone_light="rock_dark", metal="metal_dark", gap="lava"),
    "cosmic": dict(main="nebula", dark="void", light="star", accent="cosmic_pink", accent2="astral", glow="astral",
                   stone="slate_dark", stone_dark="void", stone_light="purple_dark", metal="gold", gap="astral"),
    "shadow": dict(main="shadow_light", dark="shadow", light="nebula_light", accent="purple", accent2="nebula",
                   glow="nebula_light", stone="slate_dark", stone_dark="shadow", stone_light="slate", metal="gold_dark", gap="purple"),
}
ELEMENTS = ["water", "air", "fire", "cosmic"]


# =====================================================================================
# Monstres
# =====================================================================================

def spikes(bm, t, el, at, count, spread, length, rng, up=1.0):
    """Ornement élémentaire (corail, plumes, piques de lave, cristaux) planté autour de `at`."""
    at = Vector(at)
    for k in range(count):
        off = Vector((rng.uniform(-spread, spread), rng.uniform(-spread, spread) * 0.6, 0))
        base = at + off
        lean = Vector((off.x * 0.8, off.y * 0.8 - 0.25, up)).normalized()
        L = length * rng.uniform(0.7, 1.2)
        if el == "water":  # branche de corail avec deux rameaux
            tip = base + lean * L
            limb(bm, base, tip, 0.06, 0.035, 5, t["accent"])
            for s in (1, -1):
                limb(bm, base + lean * L * 0.5, base + lean * L * 0.5 + Vector((0.18 * s, 0, L * 0.4)), 0.035, 0.02, 4,
                     t["accent"])
            ico(bm, 0.05, tip, t["light"], 0)
        elif el == "air":  # plume
            tip = base + lean * L
            limb(bm, base, tip, 0.03, 0.01, 4, t["light"])
            box(bm, (0.04, L * 0.75, 0.18), tuple(base + lean * L * 0.55), t["accent"],
                rot=(math.atan2(lean.y, lean.z) * -1 + math.pi / 2, 0, 0))
        elif el == "fire":  # pique d'obsidienne à pointe de lave
            tip = base + lean * L
            limb(bm, base, base + lean * L * 0.65, 0.09, 0.05, 5, t["dark"])
            limb(bm, base + lean * L * 0.62, tip, 0.05, 0.0, 5, t["accent"])
        else:  # cristal
            tip = base + lean * L
            limb(bm, base, tip, 0.08, 0.0, 5, t["accent2"] if k % 2 else t["accent"])


def sprite(p, t, el):
    """Petit esprit flottant qui lance des sorts."""
    rng = random.Random(hash(el) % 1000)
    base = 0.6

    def body(bm):
        v = ico(bm, 0.36, (0, 0, base + 0.75), t["main"], 1, (1.0, 0.9, 1.15))
        shade(bm, v, t["light"], t["main"], t["dark"])
        ico(bm, 0.12, (0, 0.3, base + 0.78), t["glow"], 1)
        cyl(bm, 0.0, 0.3, 0.55, 7, (0, 0, base + 0.15), t["main"])  # traîne
        cyl(bm, 0.0, 0.14, 0.4, 6, (0, -0.05, base - 0.1), t["dark"])
        if el == "water":
            box(bm, (0.04, 0.4, 0.3), (0, -0.3, base + 0.95), t["accent"], rot=(0.5, 0, 0))
            for k in range(5):
                a = k * 1.3
                ico(bm, 0.05 + 0.02 * (k % 2), (math.cos(a) * 0.45, math.sin(a) * 0.35, base + 0.4 + k * 0.12), t["light"], 0)
        elif el == "air":
            for k in range(6):
                a = k / 6 * math.tau
                ico(bm, 0.17, (math.cos(a) * 0.36, math.sin(a) * 0.3, base + 0.45), t["light"], 1)
            cyl(bm, 0.55, 0.55, 0.04, 12, (0, 0, base + 0.75), t["accent2"], rot=(0.25, 0, 0))
        elif el == "fire":
            for s in (1, -1):
                limb(bm, (0.25 * s, -0.05, base + 0.95), (0.42 * s, -0.1, base + 1.35), 0.09, 0.0, 5, t["accent"])
                limb(bm, (0.18 * s, -0.15, base + 0.9), (0.28 * s, -0.25, base + 1.2), 0.06, 0.0, 5, t["light"])
        else:
            for k in range(6):
                a = k / 6 * math.tau
                d = Vector((math.cos(a), math.sin(a) * 0.4, math.sin(a) * 0.9))
                limb(bm, Vector((0, 0, base + 0.75)) + d * 0.3, Vector((0, 0, base + 0.75)) + d * 0.62, 0.07, 0.0, 4,
                     t["accent2"])
    p.add("Body", (0, 0, base), body)

    def head(bm):
        v = ico(bm, 0.26, (0, 0.03, base + 1.3), t["main"], 1, (1.0, 0.95, 0.95))
        shade(bm, v, t["light"], t["main"], t["dark"])
        for s in (1, -1):
            box(bm, (0.08, 0.04, 0.06), (0.09 * s, 0.25, base + 1.32), t["glow"])
        if el == "water":
            box(bm, (0.04, 0.38, 0.28), (0, -0.05, base + 1.55), t["accent"], rot=(0.3, 0, 0))
            for s in (1, -1):
                box(bm, (0.03, 0.2, 0.16), (0.25 * s, 0.0, base + 1.33), t["accent"], rot=(0, 0.4 * s, 0))
        elif el == "air":
            for k in range(3):
                limb(bm, (0.08 * (k - 1), -0.1, base + 1.48), (0.2 * (k - 1), -0.5, base + 1.75), 0.05, 0.01, 4, t["accent"])
        elif el == "fire":
            for s in (1, -1):
                limb(bm, (0.14 * s, 0.0, base + 1.48), (0.26 * s, -0.12, base + 1.75), 0.06, 0.0, 5, t["dark"])
        else:
            for k in range(5):
                a = k / 5 * math.tau
                ico(bm, 0.05, (math.cos(a) * 0.22, math.sin(a) * 0.22, base + 1.68), t["light"], 0)
            box(bm, (0.07, 0.04, 0.07), (0, 0.25, base + 1.43), t["accent"])
    p.add("Head", (0, 0, base + 1.1), head)
    for name, s in (("ArmL", 1), ("ArmR", -1)):
        sh = (0.34 * s, 0, base + 0.95)

        def arm(bm, s=s, sh=sh):
            limb(bm, sh, (0.5 * s, 0.22, base + 0.55), 0.08, 0.06, 6, t["main"])
            ico(bm, 0.11, (0.52 * s, 0.26, base + 0.5), t["glow"], 1)
        p.add(name, sh, arm)


def beast(p, t, el):
    """Bête à quatre pattes, rapide, crête élémentaire sur le dos."""
    rng = random.Random(7 + len(el))
    body_len, body_h, body_w, leg_len, leg_r = 1.25, 0.55, 0.55, 0.55, 0.085
    hip_z = leg_len
    hy = body_len * 0.36

    def body(bm):
        v = rounded_box(bm, (body_w, body_len, body_h), (0, 0, hip_z + body_h * 0.42), t["main"], roundness=0.45)[0]
        shade(bm, v, t["main"], t["main"], t["dark"])
        v2 = rounded_box(bm, (body_w * 1.14, body_len * 0.42, body_h * 1.14), (0, body_len * 0.24, hip_z + body_h * 0.5),
                         t["main"], roundness=0.5)[0]
        shade(bm, v2, t["light"], t["main"], t["dark"])
        spikes(bm, t, el, (0, 0.0, hip_z + body_h * 0.88), 6, 0.12, 0.42, rng)
        if el == "fire":
            for k in range(3):
                box(bm, (body_w * 1.02, 0.05, 0.05), (0, -0.3 + k * 0.25, hip_z + body_h * 0.3), t["accent"])
        if el == "cosmic":
            for k in range(4):
                ico(bm, 0.04, (body_w * 0.52 * (1 if k % 2 else -1), -0.3 + k * 0.2, hip_z + body_h * 0.5), t["light"], 0)
    p.add("Body", (0, 0, hip_z), body)
    for name, x, y in (("LegFL", 1, 1), ("LegFR", -1, 1), ("LegBL", 1, -1), ("LegBR", -1, -1)):
        px, py = x * body_w * 0.32, y * hy

        def leg(bm, px=px, py=py):
            limb(bm, (px, py, hip_z + 0.05), (px, py + 0.02, 0.08), leg_r, leg_r * 0.8, 6, t["dark"])
            box(bm, (leg_r * 2.4, leg_r * 3.0, 0.09), (px, py + 0.05, 0.045), t["dark"])
            for s in (-1, 0, 1):
                box(bm, (0.03, 0.06, 0.04), (px + s * 0.05, py + 0.17, 0.04), t["light"])
        p.add(name, (px, py, hip_z), leg)
    n = Vector((0, body_len * 0.46, hip_z + body_h * 0.6))

    def head(bm):
        v = rounded_box(bm, (0.44, 0.44, 0.4), (n.x, n.y + 0.18, n.z + 0.12), t["main"], roundness=0.45)[0]
        shade(bm, v, t["light"], t["main"], t["dark"])
        rounded_box(bm, (0.26, 0.36, 0.2), (n.x, n.y + 0.5, n.z + 0.03), t["dark"], roundness=0.35)
        box(bm, (0.22, 0.04, 0.03), (n.x, n.y + 0.62, n.z - 0.07), "cloth_white")
        for s in (1, -1):
            box(bm, (0.07, 0.03, 0.05), (n.x + 0.11 * s, n.y + 0.4, n.z + 0.2), t["glow"])
            if el == "water":
                box(bm, (0.03, 0.22, 0.2), (n.x + 0.22 * s, n.y + 0.1, n.z + 0.18), t["accent"], rot=(0, 0.3 * s, 0))
            elif el == "air":
                limb(bm, (n.x + 0.12 * s, n.y + 0.1, n.z + 0.3), (n.x + 0.25 * s, n.y - 0.25, n.z + 0.55), 0.05, 0.01, 4,
                     t["accent"])
            elif el == "fire":
                limb(bm, (n.x + 0.13 * s, n.y + 0.15, n.z + 0.3), (n.x + 0.3 * s, n.y - 0.05, n.z + 0.6), 0.06, 0.0, 5,
                     t["dark"])
        if el == "cosmic":
            limb(bm, (n.x, n.y + 0.32, n.z + 0.3), (n.x, n.y + 0.5, n.z + 0.72), 0.07, 0.0, 5, t["accent2"])
            box(bm, (0.07, 0.03, 0.07), (n.x, n.y + 0.4, n.z + 0.28), t["accent"])
    p.add("Head", tuple(n), head)
    root = Vector((0, -body_len * 0.5, hip_z + body_h * 0.7))

    def tail(bm):
        end = root + Vector((0, -0.55, -0.15))
        limb(bm, root, end, 0.1, 0.05, 6, t["main"])
        if el == "water":
            box(bm, (0.04, 0.3, 0.4), tuple(end + Vector((0, -0.1, 0))), t["accent"])
        elif el == "air":
            for s in (-1, 0, 1):
                limb(bm, end, end + Vector((0.12 * s, -0.4, 0.1)), 0.04, 0.01, 4, t["light"])
        elif el == "fire":
            limb(bm, end, end + Vector((0, -0.2, 0.35)), 0.1, 0.0, 5, t["accent"])
        else:
            ico(bm, 0.1, tuple(end + Vector((0, -0.05, 0))), t["light"], 1)
    p.add("Tail", tuple(root), tail)


def brute(p, t, el):
    """Colosse lent et massif (même squelette que le golem)."""
    rng = random.Random(11 + len(el))
    hip = 1.05

    def body(bm):
        v = ico(bm, 0.75, (0, 0, hip + 0.85), t["stone"], 1, (1.15, 0.85, 1.0), 0.08, rng)
        shade(bm, v, t["stone_light"], t["stone"], t["stone_dark"], up=0.55)
        ico(bm, 0.45, (0, 0, hip + 0.15), t["stone_dark"], 1, (1.0, 0.8, 0.8), 0.05, rng)
        spikes(bm, t, el, (0, -0.45, hip + 1.25), 5, 0.4, 0.75, rng)
        ico(bm, 0.18, (0, 0.62, hip + 0.9), t["glow"], 1)
        if el == "fire":
            for k in range(4):
                box(bm, (0.5, 0.06, 0.06), (rng.uniform(-0.3, 0.3), 0.66, hip + 0.5 + k * 0.25), t["accent"],
                    rot=(0, rng.uniform(-0.6, 0.6), 0))
        if el == "water":
            for k in range(4):
                limb(bm, (-0.5 + k * 0.33, 0.45, hip + 0.4), (-0.5 + k * 0.33, 0.55, hip - 0.25), 0.05, 0.02, 4,
                     t["accent2"])
    p.add("Body", (0, 0, hip), body)

    def head(bm):
        v = ico(bm, 0.32, (0, 0.18, hip + 1.65), t["stone_light"], 1, (1.1, 1.0, 0.85), 0.04, rng)
        shade(bm, v, t["light"] if el == "air" else t["stone_light"], t["stone_light"], t["stone"])
        for s in (1, -1):
            box(bm, (0.1, 0.05, 0.06), (0.11 * s, 0.45, hip + 1.68), t["glow"])
        if el == "fire":
            for s in (1, -1):
                limb(bm, (0.2 * s, 0.1, hip + 1.85), (0.45 * s, 0.0, hip + 2.25), 0.09, 0.0, 5, t["dark"])
        elif el == "cosmic":
            for k in range(3):
                limb(bm, ((k - 1) * 0.15, 0.1, hip + 1.9), ((k - 1) * 0.25, 0.05, hip + 2.35 - abs(k - 1) * 0.15), 0.07,
                     0.0, 5, t["accent2"])
    p.add("Head", (0, 0.1, hip + 1.45), head)
    for name, s in (("ArmL", 1), ("ArmR", -1)):
        sh = (0.85 * s, 0.05, hip + 1.15)

        def arm(bm, s=s, sh=sh):
            v = ico(bm, 0.32, sh, t["stone_dark"], 1, (1, 1, 1), 0.04, rng)
            shade(bm, v, t["stone"], t["stone_dark"], t["stone_dark"])
            if el == "air":
                for k in range(3):
                    ico(bm, 0.16, (sh[0] + (k - 1) * 0.15 * s, sh[1], sh[2] + 0.25), t["light"], 1)
            elif el == "water":
                limb(bm, (sh[0], sh[1], sh[2] + 0.2), (sh[0] + 0.1 * s, sh[1], sh[2] + 0.6), 0.06, 0.02, 5, t["accent"])
            limb(bm, sh, (0.95 * s, 0.15, hip + 0.45), 0.22, 0.2, 6, t["stone"])
            v = ico(bm, 0.34, (0.98 * s, 0.2, hip + 0.25), t["stone_light"], 1, (1, 1, 1), 0.05, rng)
            shade(bm, v, t["stone_light"], t["stone_light"], t["stone_dark"])
            ico(bm, 0.09, (0.98 * s, 0.5, hip + 0.3), t["glow"], 0)
        p.add(name, sh, arm)
    for name, s in (("LegL", 1), ("LegR", -1)):
        top = (0.35 * s, 0, hip)

        def leg(bm, s=s, top=top):
            limb(bm, top, (0.4 * s, 0.05, 0.2), 0.22, 0.24, 6, t["stone_dark"])
            v = ico(bm, 0.3, (0.4 * s, 0.1, 0.18), t["stone"], 1, (1, 1.2, 0.6), 0.03, rng)
            shade(bm, v, t["stone_light"], t["stone"], t["stone_dark"])
        p.add(name, top, leg)


def boss(p, t, el):
    """Seigneur du donjon : grand, flottant, couronné, une arme élémentaire à la main."""
    rng = random.Random(23 + len(el))
    base = 0.45

    def body(bm):
        v, _ = cyl(bm, 0.8, 0.4, 1.7, 10, (0, 0, base), t["main"])
        for vert in v:
            if vert.co.z < base + 0.01:
                vert.co.z -= rng.uniform(0.0, 0.35)
        shade(bm, v, t["main"], t["main"], t["dark"])
        for k in range(10):  # bordure de la robe
            a = k / 10 * math.tau
            box(bm, (0.32, 0.08, 0.14), (math.cos(a) * 0.74, math.sin(a) * 0.74, base + 0.12), t["metal"], rot=(0, 0, a + math.pi / 2))
        rounded_box(bm, (1.05, 0.66, 0.85), (0, 0, base + 2.0), t["dark"], roundness=0.4)
        box(bm, (0.9, 0.7, 0.14), (0, 0, base + 1.62), t["metal"])
        ico(bm, 0.16, (0, 0.36, base + 2.05), t["glow"], 1)
        box(bm, (0.9, 0.08, 1.6), (0, -0.4, base + 1.35), t["dark"], rot=(0.12, 0, 0))  # cape
        for s in (1, -1):
            v = ico(bm, 0.34, (0.64 * s, 0, base + 2.32), t["accent"], 1, (1.1, 1.0, 0.8))
            shade(bm, v, t["light"], t["accent"], t["dark"])
        if el == "water":
            spikes(bm, t, el, (0.64, 0, base + 2.5), 3, 0.15, 0.5, rng)
            spikes(bm, t, el, (-0.64, 0, base + 2.5), 3, 0.15, 0.5, rng)
            for k in range(6):
                a = -0.8 + k * 0.32
                limb(bm, (math.sin(a) * 0.6, math.cos(a) * 0.3, base + 0.6), (math.sin(a) * 0.9, math.cos(a) * 0.4, base - 0.3),
                     0.07, 0.02, 5, t["accent2"])
        elif el == "air":
            for s in (1, -1):
                for k in range(5):
                    a = 0.25 + k * 0.22
                    L = 1.6 - k * 0.18
                    root = Vector((0.25 * s, -0.35, base + 2.2))
                    tip = root + Vector((math.cos(a) * L * s, -0.3, math.sin(a) * L))
                    limb(bm, root, tip, 0.1, 0.03, 4, t["light"] if k % 2 else t["accent"])
        elif el == "fire":
            for s in (1, -1):
                for k in range(3):
                    limb(bm, (0.64 * s + (k - 1) * 0.12, 0, base + 2.5), (0.75 * s + (k - 1) * 0.2, -0.1, base + 3.0 - abs(k - 1) * 0.2),
                         0.08, 0.0, 5, t["accent"] if k != 1 else t["light"])
            for k in range(6):
                box(bm, (0.06, 0.05, 0.6), (math.cos(k) * 0.62, math.sin(k) * 0.62, base + 0.6), t["accent"],
                    rot=(0, 0, k))
        else:
            for k in range(14):
                a = k / 14 * math.tau
                r = 1.15
                ico(bm, 0.09 if k % 3 else 0.14, (math.cos(a) * r, math.sin(a) * r * 0.8, base + 1.5 + math.sin(a) * 0.45),
                    t["light"] if k % 3 else t["accent2"], 1)
    p.add("Body", (0, 0, base), body)

    def head(bm):
        v = ico(bm, 0.34, (0, 0.05, base + 2.68), t["dark"], 1, (1.0, 1.0, 1.1))
        shade(bm, v, t["main"], t["dark"], t["dark"])
        box(bm, (0.42, 0.08, 0.22), (0, 0.3, base + 2.66), t["light"])  # masque
        for s in (1, -1):
            box(bm, (0.1, 0.04, 0.06), (0.1 * s, 0.35, base + 2.7), t["glow"])
        cyl(bm, 0.3, 0.32, 0.12, 10, (0, 0.02, base + 2.92), t["metal"])
        if el == "water":
            for k in range(7):
                a = k / 7 * math.tau
                limb(bm, (math.cos(a) * 0.28, math.sin(a) * 0.28, base + 3.0),
                     (math.cos(a) * 0.36, math.sin(a) * 0.36, base + 3.35 + (k % 2) * 0.15), 0.05, 0.02, 4, t["accent"])
        elif el == "air":
            for k in range(5):
                limb(bm, ((k - 2) * 0.1, -0.05, base + 3.02), ((k - 2) * 0.22, -0.45, base + 3.45 - abs(k - 2) * 0.1),
                     0.05, 0.01, 4, t["light"])
            cyl(bm, 0.42, 0.42, 0.03, 14, (0, -0.15, base + 3.25), t["accent2"], rot=(0.4, 0, 0))
        elif el == "fire":
            for s in (1, -1):
                limb(bm, (0.24 * s, 0.0, base + 2.9), (0.55 * s, -0.1, base + 3.2), 0.1, 0.07, 5, t["dark"])
                limb(bm, (0.55 * s, -0.1, base + 3.2), (0.6 * s, -0.2, base + 3.65), 0.07, 0.0, 5, t["accent"])
        else:
            for k in range(5):
                limb(bm, ((k - 2) * 0.12, 0.05, base + 3.0), ((k - 2) * 0.16, 0.05, base + 3.5 - abs(k - 2) * 0.13),
                     0.05, 0.0, 4, t["accent2"])
            ico(bm, 0.08, (0, 0.38, base + 2.9), t["accent"], 1)
    p.add("Head", (0, 0, base + 2.4), head)
    for name, s in (("ArmL", 1), ("ArmR", -1)):
        sh = (0.7 * s, 0, base + 2.15)

        def arm(bm, s=s, sh=sh):
            hand = Vector((0.9 * s, 0.35, base + 1.3))
            limb(bm, sh, hand, 0.16, 0.12, 6, t["dark"])
            box(bm, (0.26, 0.26, 0.3), tuple(hand + Vector((0, -0.05, 0.25))), t["metal"])
            ico(bm, 0.14, tuple(hand), t["main"], 1)
            if s > 0:  # main gauche : orbe
                ico(bm, 0.2, tuple(hand + Vector((0, 0.18, 0.1))), t["glow"], 1)
                return
            low, high = hand + Vector((0, 0.05, -1.0)), hand + Vector((0, 0.05, 1.5))
            if el == "water":  # trident
                limb(bm, low, high, 0.05, 0.05, 6, t["metal"])
                for k in (-1, 0, 1):
                    limb(bm, high + Vector((k * 0.16, 0, -0.1)), high + Vector((k * 0.18, 0, 0.45 - abs(k) * 0.1)), 0.04, 0.0, 4,
                         t["accent"])
                box(bm, (0.42, 0.06, 0.06), tuple(high + Vector((0, 0, -0.08))), t["metal"])
            elif el == "air":  # lance ailée
                limb(bm, low, high, 0.05, 0.05, 6, t["metal"])
                limb(bm, high, high + Vector((0, 0, 0.5)), 0.1, 0.0, 4, t["light"])
                for k in (1, -1):
                    limb(bm, high, high + Vector((0.35 * k, -0.05, 0.25)), 0.06, 0.01, 4, t["accent"])
            elif el == "fire":  # épée de lave
                limb(bm, low + Vector((0, 0, 0.6)), hand + Vector((0, 0.05, 0.3)), 0.05, 0.05, 6, t["dark"])
                box(bm, (0.5, 0.1, 0.1), tuple(hand + Vector((0, 0.05, 0.35))), t["metal"])
                box(bm, (0.24, 0.07, 1.4), tuple(hand + Vector((0, 0.05, 1.1))), t["accent"])
                box(bm, (0.08, 0.08, 1.3), tuple(hand + Vector((0, 0.07, 1.1))), t["light"])
            else:  # bâton d'étoiles
                limb(bm, low, high, 0.05, 0.04, 6, t["metal"])
                ico(bm, 0.2, tuple(high + Vector((0, 0, 0.2))), t["light"], 1)
                for k in range(4):
                    a = k / 4 * math.tau
                    limb(bm, high + Vector((0, 0, 0.2)), high + Vector((math.cos(a) * 0.35, math.sin(a) * 0.35, 0.2)), 0.04, 0.0,
                         4, t["accent2"])
        p.add(name, sh, arm)


MOBS = {"sprite": sprite, "beast": beast, "brute": brute, "boss": boss}


# =====================================================================================
# Décor des donjons
# =====================================================================================

def _ornament(bm, t, el, at, rng, scale=1.0):
    """Petit ornement de sol au pied d'un mur ou d'un pilier."""
    at = Vector(at)
    if el == "water":
        spikes(bm, t, el, at, 2, 0.2 * scale, 0.6 * scale, rng)
        for k in range(3):
            limb(bm, at + Vector((0.3 * (k - 1), 0.1, 0)), at + Vector((0.35 * (k - 1), 0.15, 0.7 + k * 0.2)), 0.05, 0.02, 4,
                 t["accent2"])
    elif el == "air":
        for k in range(3):
            ico(bm, 0.22 * scale, tuple(at + Vector((0.3 * (k - 1), 0.05, 0.1))), t["light"], 1)
    elif el == "fire":
        spikes(bm, t, el, at, 3, 0.3 * scale, 0.7 * scale, rng)
    elif el == "cosmic":
        spikes(bm, t, el, at, 3, 0.25 * scale, 0.8 * scale, rng)
    else:
        for k in range(2):
            ico(bm, 0.18 * scale, tuple(at + Vector((0.3 * (k - 0.5), 0.05, 0.12))), t["stone_dark"], 1)


def kit_floor(t, el, rune=False):
    rng = random.Random(3 + len(el) + rune)
    bm = bmesh.new()
    box(bm, (4.0, 4.0, 0.2), (0, 0, -0.17), t["stone_dark"])
    # Rigoles lumineuses (eau, vent, lave, étoiles) entre les dalles
    box(bm, (4.0, 0.1, 0.2), (0, 0, -0.16), t["gap"])
    box(bm, (0.1, 4.0, 0.2), (0, 0, -0.16), t["gap"])
    for i in range(2):
        for j in range(2):
            c = (-1.0 + 2.0 * i, -1.0 + 2.0 * j, -0.06)
            col = rng.choice([t["stone"], t["stone"], t["stone_light"]])
            box(bm, (1.84 - rng.uniform(0, 0.08), 1.84 - rng.uniform(0, 0.08), 0.12 + rng.uniform(0, 0.03)), c, col,
                rot=(0, 0, rng.uniform(-0.02, 0.02)))
    for k in range(3):  # petits débris de l'élément
        p = (rng.uniform(-1.7, 1.7), rng.uniform(-1.7, 1.7), 0.03)
        ico(bm, rng.uniform(0.05, 0.1), p, rng.choice([t["accent"], t["light"], t["stone_dark"]]), 0, (1, 1, 0.5))
    if rune:
        cyl(bm, 1.3, 1.3, 0.02, 16, (0, 0, 0.0), t["glow"])
        cyl(bm, 1.15, 1.15, 0.03, 16, (0, 0, 0.0), t["stone"])
        for k in range(4):
            a = k / 4 * math.tau + math.pi / 4
            box(bm, (0.12, 0.7, 0.03), (math.cos(a) * 0.75, math.sin(a) * 0.75, 0.01), t["glow"], rot=(0, 0, a + math.pi / 2))
        ico(bm, 0.18, (0, 0, 0.05), t["glow"], 1, (1, 1, 0.3))
    return [vlib.new_object("Floor", bm, None)]


def _blocks(bm, t, rng, width, height, depth=1.0):
    rows = max(2, int(height / 1.1))
    rh = height / rows
    for r in range(rows):
        x = -width / 2
        while x < width / 2 - 0.05:
            w = min(rng.uniform(0.9, 1.6), width / 2 - x)
            col = rng.choice([t["stone"], t["stone"], t["stone_dark"], t["stone_light"]])
            box(bm, (w - 0.06, depth - rng.uniform(0, 0.08), rh - 0.06), (x + w / 2, rng.uniform(-0.03, 0.03), r * rh + rh / 2), col)
            x += w


def kit_wall(t, el, height=3.2):
    rng = random.Random(5 + len(el) + int(height))
    bm = bmesh.new()
    box(bm, (4.0, 0.8, height), (0, 0, height / 2), t["stone_dark"])
    _blocks(bm, t, rng, 4.0, height)
    box(bm, (4.1, 1.1, 0.22), (0, 0, height + 0.11), t["stone_light"])  # chaperon
    if height > 2.0:
        if el == "water":
            _ornament(bm, t, el, (-1.2, 0.6, 0), rng)
            for k in range(3):
                ico(bm, 0.12, (0.6 + k * 0.3, 0.55, 0.15 + k * 0.05), t["light"], 1, (1, 0.6, 0.5))
            box(bm, (0.9, 0.08, 0.5), (0.9, 0.48, height * 0.62), t["glow"])
        elif el == "air":
            for k in range(3):
                ico(bm, 0.3, (-1.4 + k * 1.4, 0.2, height + 0.3), t["light"], 1, (1.3, 1, 0.7))
            box(bm, (0.12, 0.08, 1.2), (0, 0.48, height * 0.55), t["glow"])
            box(bm, (0.8, 0.08, 0.12), (0, 0.48, height * 0.55), t["glow"])
        elif el == "fire":
            for k in range(3):
                box(bm, (0.08, 0.06, rng.uniform(0.7, 1.4)), (-1.3 + k * 1.2, 0.46, height * 0.45),
                    t["accent"], rot=(0, rng.uniform(-0.5, 0.5), 0))
            _ornament(bm, t, el, (1.3, 0.55, 0), rng, 0.8)
        elif el == "cosmic":
            _ornament(bm, t, el, (-1.1, 0.6, 0), rng)
            for k in range(6):
                ico(bm, 0.05, (rng.uniform(-1.8, 1.8), 0.46, rng.uniform(0.6, height - 0.3)), t["light"], 0)
        else:
            box(bm, (0.5, 0.08, 0.9), (0, 0.48, height * 0.55), t["accent"])
            box(bm, (0.12, 0.1, 0.5), (0, 0.5, height * 0.55), t["glow"])
    return [vlib.new_object("Wall", bm, None)]


def kit_pillar(t, el):
    rng = random.Random(9 + len(el))
    bm = bmesh.new()
    box(bm, (1.5, 1.5, 0.4), (0, 0, 0.2), t["stone_dark"])
    cyl(bm, 0.55, 0.5, 3.6, 8, (0, 0, 0.4), t["stone"])
    box(bm, (1.4, 1.4, 0.35), (0, 0, 4.15), t["stone_light"])
    for k in range(4):
        a = k / 4 * math.tau
        box(bm, (0.12, 0.12, 2.8), (math.cos(a) * 0.52, math.sin(a) * 0.52, 2.1), t["stone_dark"], rot=(0, 0, a))
    ico(bm, 0.25, (0, 0, 4.55), t["glow"], 1)
    _ornament(bm, t, el, (0.6, 0.6, 0.35), rng, 0.8)
    return [vlib.new_object("Pillar", bm, None)]


def kit_arch(t, el):
    """Porte entre deux salles : ouverture de 4 m, montants de 1 m (6 m au total)."""
    rng = random.Random(13 + len(el))
    bm = bmesh.new()
    for s in (1, -1):
        box(bm, (1.0, 1.2, 4.2), (2.5 * s, 0, 2.1), t["stone"])
        box(bm, (1.2, 1.4, 0.35), (2.5 * s, 0, 0.17), t["stone_dark"])
        box(bm, (0.14, 0.1, 2.6), (2.5 * s, 0.62, 2.0), t["glow"])
    box(bm, (6.0, 1.3, 0.8), (0, 0, 4.6), t["stone_light"])
    box(bm, (1.0, 1.4, 1.0), (0, 0, 4.8), t["stone_dark"])
    ico(bm, 0.28, (0, 0.6, 4.75), t["glow"], 1)
    _ornament(bm, t, el, (2.7, 0.8, 0.3), rng, 0.7)
    _ornament(bm, t, el, (-2.7, 0.8, 0.3), rng, 0.7)
    return [vlib.new_object("Arch", bm, None)]


def kit_props(t, el):
    """Trois décors propres à l'élément."""
    rng = random.Random(17 + len(el))
    out = []
    a, b, c = bmesh.new(), bmesh.new(), bmesh.new()
    if el == "water":
        # Grand corail
        cyl(a, 0.7, 0.5, 0.4, 7, (0, 0, 0), t["stone"])
        spikes(a, t, el, (0, 0, 0.35), 6, 0.35, 1.3, rng)
        # Bénitier et perle
        for s in (1, -1):
            v = ico(b, 0.8, (0, 0.1 * s, 0.35), t["light"], 1, (1.0, 0.6, 0.35))
        cyl(b, 0.85, 0.85, 0.12, 10, (0, 0, 0.3), t["accent"])
        ico(b, 0.3, (0, 0, 0.55), t["glow"], 2)
        # Algues et coquillages
        for k in range(7):
            x, y = rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7)
            h = rng.uniform(1.0, 2.2)
            limb(c, (x, y, 0), (x + rng.uniform(-0.3, 0.3), y + rng.uniform(-0.3, 0.3), h), 0.09, 0.02, 5, t["accent2"])
        for k in range(4):
            ico(c, 0.14, (rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8), 0.08), t["accent"], 1, (1, 0.8, 0.5))
    elif el == "air":
        # Rocher flottant
        v = ico(a, 0.9, (0, 0, 2.0), t["stone"], 1, (1.2, 1.0, 0.6), 0.1, rng)
        shade(a, v, "grass", t["stone"], t["stone_dark"])
        cyl(a, 0.0, 0.6, 0.9, 6, (0, 0, 0.9), t["stone_dark"])
        for k in range(3):
            ico(a, 0.25, (rng.uniform(-0.6, 0.6), rng.uniform(-0.5, 0.5), 2.5), "leaf", 1)
        # Totem du vent
        cyl(b, 0.35, 0.3, 2.4, 6, (0, 0, 0), t["stone"])
        for k in range(3):
            limb(b, (0, 0, 0.8 + k * 0.6), (0.7, -0.2, 1.0 + k * 0.6), 0.08, 0.02, 4, t["accent"])
            limb(b, (0, 0, 0.8 + k * 0.6), (-0.7, -0.2, 1.0 + k * 0.6), 0.08, 0.02, 4, t["accent"])
        ico(b, 0.25, (0, 0, 2.6), t["glow"], 1)
        # Statue brisée
        box(c, (1.0, 1.0, 0.5), (0, 0, 0.25), t["stone_dark"])
        rounded_box(c, (0.6, 0.45, 1.1), (0, 0, 1.05), t["stone_light"], roundness=0.3)
        for s in (1, -1):
            box(c, (0.12, 0.6, 0.9), (0.35 * s, -0.2, 1.3), t["light"], rot=(0.6, 0, 0.3 * s))
        ico(c, 0.25, (0.6, 0.4, 0.15), t["stone_light"], 1)
    elif el == "fire":
        # Bassin de lave
        cyl(a, 1.2, 1.1, 0.35, 10, (0, 0, 0), t["stone_dark"])
        cyl(a, 0.95, 0.95, 0.38, 10, (0, 0, 0), t["accent"])
        spikes(a, t, el, (0.8, 0.6, 0.2), 2, 0.2, 0.7, rng)
        # Enclume du forgeflamme
        box(b, (0.7, 0.5, 0.6), (0, 0, 0.3), t["stone_dark"])
        box(b, (1.2, 0.45, 0.3), (0, 0, 0.75), t["metal"])
        cyl(b, 0.2, 0.0, 0.4, 6, (0.6, 0, 0.75), t["metal"], rot=(0, math.pi / 2, 0))
        box(b, (0.3, 0.08, 0.06), (0, 0, 0.92), t["accent"])
        # Flèches d'obsidienne
        for k in range(5):
            x, y = rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6)
            limb(c, (x, y, 0), (x * 1.2, y * 1.2, rng.uniform(1.0, 2.2)), 0.25, 0.0, 5, t["dark"])
        for k in range(3):
            ico(c, 0.1, (rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), 0.1), t["accent"], 1)
    elif el == "cosmic":
        spikes(a, t, el, (0, 0, 0), 7, 0.35, 1.6, rng)
        cyl(a, 0.7, 0.5, 0.25, 7, (0, 0, 0), t["stone_dark"])
        # Orrerie : socle et anneaux d'étoiles
        cyl(b, 0.5, 0.35, 1.2, 8, (0, 0, 0), t["metal"])
        ico(b, 0.32, (0, 0, 1.55), t["light"], 1)
        for k in range(10):
            ang = k / 10 * math.tau
            ico(b, 0.08, (math.cos(ang) * 0.9, math.sin(ang) * 0.9, 1.55 + math.sin(ang) * 0.3), t["accent2"], 0)
        # Obélisque
        box(c, (0.9, 0.9, 0.3), (0, 0, 0.15), t["stone_dark"])
        cyl(c, 0.38, 0.22, 2.8, 4, (0, 0, 0.3), t["stone"], rot=(0, 0, math.pi / 4))
        cyl(c, 0.22, 0.0, 0.4, 4, (0, 0, 3.1), t["glow"], rot=(0, 0, math.pi / 4))
        for k in range(4):
            box(c, (0.06, 0.06, 0.3), (0.28, 0.0, 0.8 + k * 0.5), t["accent"])
    else:  # hall de la tour : brasier noir, banc, chaînes
        cyl(a, 0.45, 0.6, 0.9, 8, (0, 0, 0), t["stone_dark"])
        cyl(a, 0.7, 0.5, 0.35, 8, (0, 0, 0.9), t["metal"])
        ico(a, 0.35, (0, 0, 1.3), t["glow"], 1)
        box(b, (2.0, 0.6, 0.12), (0, 0, 0.5), t["stone_light"])
        for s in (1, -1):
            box(b, (0.2, 0.5, 0.5), (0.8 * s, 0, 0.25), t["stone_dark"])
        cyl(c, 0.6, 0.45, 2.0, 6, (0, 0, 0), t["stone"])
        rounded_box(c, (0.8, 0.6, 0.9), (0, 0, 2.4), t["stone_light"], roundness=0.35)
        box(c, (0.5, 0.06, 0.2), (0, 0.3, 2.5), t["glow"])
    for name, bmx in (("PropA", a), ("PropB", b), ("PropC", c)):
        out.append([vlib.new_object(name, bmx, None)])
    return out


def kit(el):
    t = THEMES[el]
    pieces = [("floor", kit_floor(t, el), 512, 0.3), ("floor_rune", kit_floor(t, el, True), 512, 0.3),
              ("wall", kit_wall(t, el), 1024, 3.4), ("wall_low", kit_wall(t, el, 1.0), 512, 1.2),
              ("pillar", kit_pillar(t, el), 512, 4.6), ("arch", kit_arch(t, el), 1024, 5.0)]
    for name, objs in zip(("prop_a", "prop_b", "prop_c"), kit_props(t, el)):
        pieces.append((name, objs, 512, 2.5))
    return pieces


# =====================================================================================

def bake_and_export(name, objs, mat, size, height, rel_path, bake=True):
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(mat)
    if bake:
        for other in bpy.context.scene.objects:
            other.hide_render = other not in objs
        vlib.painted_bake(objs, name + "_paint", size=size, height=height, ao_dist=0.4, samples=12)
    vlib.select_only(objs)
    path = os.path.join(vlib.MODELS_DIR, rel_path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_apply=True)
    print("[Vaelmyr] %s" % rel_path)


def main():
    args = vlib.cli_args()
    if "--preview-only" in args:
        preview(args[args.index("--preview-only") + 1], ELEMENTS, "kit" in args)
        return
    do_mobs = "mobs" in args or "kit" not in args
    do_kit = "kit" in args or "mobs" not in args
    only = args[args.index("--only") + 1].split(",") if "--only" in args else None
    bake = "--no-bake" not in args
    if do_mobs:
        for el in ELEMENTS:
            if only and el not in only:
                continue
            for kind, fn in MOBS.items():
                mat = vlib.setup()
                p = Parts(mat)
                fn(p, THEMES[el], el)
                bake_and_export("%s_%s" % (el, kind), p.objs, mat, 1024, 3.2 if kind == "boss" else 2.0,
                                "mobs/%s_%s.glb" % (el, kind), bake)
    if do_kit:
        for el in ELEMENTS + ["shadow"]:
            if only and el not in only:
                continue
            mat = vlib.setup()
            for name, objs, size, height in kit(el):
                bake_and_export("%s_%s" % (el, name), objs, mat, size, height, "dungeons/%s/%s.glb" % (el, name), bake)
                for o in objs:
                    bpy.data.objects.remove(o)
    if "--preview" in args:
        preview(args[args.index("--preview") + 1], only or ELEMENTS)


def preview(path, elements, with_kit=False):
    mat = vlib.setup()
    i = 0
    if with_kit:
        for j, el in enumerate(elements + ["shadow"]):
            for k, (name, objs, size, height) in enumerate(kit(el)):
                for o in objs:
                    o.data.materials.clear()
                    o.data.materials.append(mat)
                    o.location.x += k * 5.0 - 20
                    o.location.y += j * 7.0
        vlib.preview_setup(path, (0, -26, 22), (0, 12, 0), res=(1800, 1100), lens=28, ground=120)
        bpy.ops.render.render(write_still=True)
        return
    for el in elements:
        for kind, fn in MOBS.items():
            p = Parts(mat)
            fn(p, THEMES[el], el)
            for o in p.objs:
                o.data.materials.clear()
                o.data.materials.append(mat)
                o.location.x += (i % 4) * 3.2 - 4.8
                o.location.y += (i // 4) * 4.0
                o.rotation_euler.z = math.radians(160)
            i += 1
    vlib.preview_setup(path, (0, -16, 9), (0, 4, 1.2), res=(1600, 1000), lens=30, ground=60)
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
