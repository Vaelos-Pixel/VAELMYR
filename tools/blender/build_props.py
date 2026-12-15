"""Génère les modèles low-poly de Vaelmyr (arbre, rocher, établi).

Approche « palette » : une seule petite texture partagée (assets/textures/palette.png),
chaque face est mappée (UV) au centre d'une case de couleur.

Usage (depuis la racine du projet) :
    blender --background --factory-startup --python tools/blender/build_props.py
Options après "--" :
    --preview chemin.png   rend une image d'aperçu des trois modèles
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, Matrix

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODELS_DIR = os.path.join(ROOT, "assets", "models")
TEX_DIR = os.path.join(ROOT, "assets", "textures")

# --- Palette -----------------------------------------------------------------
# Grille 4x4 de cases de 16 px -> image 64x64.
CELL = 16
GRID = 4
PALETTE = {
    "bark":        (0.42, 0.28, 0.17),
    "bark_dark":   (0.30, 0.19, 0.12),
    "leaf_dark":   (0.16, 0.38, 0.21),
    "leaf":        (0.24, 0.52, 0.26),
    "leaf_light":  (0.40, 0.66, 0.30),
    "rock_light":  (0.68, 0.66, 0.62),
    "rock":        (0.55, 0.54, 0.52),
    "rock_dark":   (0.41, 0.40, 0.40),
    "moss":        (0.35, 0.52, 0.24),
    "plank":       (0.70, 0.50, 0.30),
    "plank_dark":  (0.52, 0.35, 0.21),
    "metal_dark":  (0.22, 0.23, 0.27),
    "metal":       (0.42, 0.44, 0.49),
    "rope":        (0.80, 0.70, 0.48),
    "cloth":       (0.62, 0.20, 0.18),
    "grass":       (0.33, 0.58, 0.28),
}
NAMES = list(PALETTE.keys())


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def cell_uv(name):
    i = NAMES.index(name)
    col, row = i % GRID, i // GRID
    # Ligne 0 en haut de l'image ; en UV Blender, v=1 est en haut.
    u = (col + 0.5) / GRID
    v = 1.0 - (row + 0.5) / GRID
    return Vector((u, v))


def build_palette_image():
    size = CELL * GRID
    img = bpy.data.images.new("palette", size, size, alpha=False)
    px = [0.0] * (size * size * 4)
    for i, name in enumerate(NAMES):
        r, g, b = (srgb_to_linear(c) for c in PALETTE[name])
        col, row = i % GRID, i // GRID
        for y in range(CELL):
            for x in range(CELL):
                # Les pixels Blender partent du bas de l'image.
                py = size - 1 - (row * CELL + y)
                px_i = (py * size + col * CELL + x) * 4
                px[px_i:px_i + 4] = (r, g, b, 1.0)
    img.pixels[:] = px
    os.makedirs(TEX_DIR, exist_ok=True)
    img.filepath_raw = os.path.join(TEX_DIR, "palette.png")
    img.file_format = "PNG"
    img.save()
    return img


def build_material(img):
    mat = bpy.data.materials.new("Palette")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 1.0
    bsdf.inputs["Metallic"].default_value = 0.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


# --- Helpers bmesh ----------------------------------------------------------

def paint(bm, faces, name):
    """Mappe toutes les UV des faces sur le centre de la case `name`."""
    uv_layer = bm.loops.layers.uv.verify()
    uv = cell_uv(name)
    for f in faces:
        f.smooth = False
        for loop in f.loops:
            loop[uv_layer].uv = uv


def new_object(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    return obj


def jitter(verts, amount, rng):
    for v in verts:
        v.co += Vector((rng.uniform(-amount, amount),
                        rng.uniform(-amount, amount),
                        rng.uniform(-amount, amount)))


def add_box(bm, size, center, color, rot_z=0.0):
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    m = Matrix.Translation(Vector(center)) @ Matrix.Rotation(rot_z, 4, "Z") \
        @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
    bmesh.ops.transform(bm, matrix=m, verts=verts)
    faces = list({f for v in verts for f in v.link_faces})
    paint(bm, faces, color)
    return verts, faces


def shade_by_normal(bm, faces, top, mid, bottom, rng, up=0.45, down=-0.25):
    """Varie la teinte selon l'orientation : plus clair en haut, sombre dessous."""
    for f in faces:
        f.normal_update()
        nz = f.normal.z + rng.uniform(-0.15, 0.15)
        if nz > up:
            paint(bm, [f], top)
        elif nz < down:
            paint(bm, [f], bottom)
        else:
            paint(bm, [f], mid)


# --- Modèles ------------------------------------------------------------------

def make_tree(mat, seed=7):
    rng = random.Random(seed)
    bm = bmesh.new()

    # Tronc : cylindre à 6 côtés, évasé à la base, légèrement penché.
    segs, rings, height = 6, 4, 1.7
    trunk_faces = []
    prev = None
    rings_verts = []
    for r in range(rings + 1):
        t = r / rings
        radius = 0.26 - 0.12 * t + (0.08 if r == 0 else 0.0)
        offset = Vector((0.06 * math.sin(t * 2.2), 0.04 * t, t * height))
        ring = []
        for s in range(segs):
            a = s / segs * math.tau + (0.2 if r % 2 else 0.0)
            ring.append(bm.verts.new(offset + Vector((math.cos(a) * radius, math.sin(a) * radius, 0))))
        rings_verts.append(ring)
    for r in range(rings):
        a, b = rings_verts[r], rings_verts[r + 1]
        for s in range(segs):
            f = bm.faces.new((a[s], a[(s + 1) % segs], b[(s + 1) % segs], b[s]))
            trunk_faces.append(f)
    for i, f in enumerate(trunk_faces):
        paint(bm, [f], "bark_dark" if (i + i // segs) % 3 == 0 else "bark")

    # Feuillage : trois amas d'icosphères bosselées, du plus large au plus petit.
    clusters = [
        (Vector((0.05, 0.0, 2.15)), 1.15, 0.8),
        (Vector((0.55, 0.25, 2.45)), 0.7, 0.85),
        (Vector((-0.5, -0.2, 2.55)), 0.72, 0.85),
        (Vector((0.0, 0.05, 3.05)), 0.8, 0.9),
    ]
    for center, radius, squash in clusters:
        res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=radius)
        verts = res["verts"]
        jitter(verts, radius * 0.08, rng)
        for v in verts:
            v.co.z *= squash
            v.co += center
        faces = list({f for v in verts for f in v.link_faces})
        shade_by_normal(bm, faces, "leaf_light", "leaf", "leaf_dark", rng, up=0.55, down=-0.1)
    return new_object("Tree", bm, mat)


def make_rock(mat, seed=3):
    rng = random.Random(seed)
    bm = bmesh.new()
    pieces = [
        (Vector((0.0, 0.0, 0.5)), 0.8, (1.05, 0.95, 0.9)),
        (Vector((0.7, 0.35, 0.25)), 0.42, (1.0, 0.9, 0.85)),
        (Vector((-0.55, -0.45, 0.12)), 0.25, (1.0, 1.0, 0.7)),
    ]
    for center, radius, scale in pieces:
        res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=radius)
        verts = res["verts"]
        jitter(verts, radius * 0.2, rng)
        for v in verts:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
            v.co.z = max(v.co.z, -center.z)  # base à plat sur le sol
            v.co += center
        faces = list({f for v in verts for f in v.link_faces})
        for f in faces:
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
    return new_object("Rock", bm, mat)


def make_workbench(mat, seed=11):
    rng = random.Random(seed)
    bm = bmesh.new()
    # Plateau en trois planches.
    for i, y in enumerate((-0.3, 0.0, 0.3)):
        add_box(bm, (1.85, 0.29, 0.12), (rng.uniform(-0.03, 0.03), y, 0.88),
                "plank" if i != 1 else "plank_dark", rot_z=rng.uniform(-0.015, 0.015))
    # Pieds légèrement évasés + traverses.
    for x in (-0.75, 0.75):
        for y in (-0.33, 0.33):
            add_box(bm, (0.13, 0.13, 0.82), (x, y, 0.41), "plank_dark")
        add_box(bm, (0.09, 0.62, 0.09), (x, 0.0, 0.22), "plank")
    add_box(bm, (1.45, 0.08, 0.08), (0.0, 0.33, 0.22), "plank")
    # Enclume : base, corps, table et bigorne.
    add_box(bm, (0.36, 0.26, 0.08), (0.42, 0.0, 0.98), "metal_dark")
    add_box(bm, (0.22, 0.16, 0.14), (0.42, 0.0, 1.09), "metal_dark")
    add_box(bm, (0.44, 0.24, 0.09), (0.42, 0.0, 1.2), "metal")
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=4, radius1=0.09, radius2=0.0, depth=0.22)
    bmesh.ops.transform(bm, verts=res["verts"],
                        matrix=Matrix.Translation((0.75, 0.0, 1.2)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
                        @ Matrix.Rotation(math.pi / 4, 4, "Z"))
    paint(bm, list({f for v in res["verts"] for f in v.link_faces}), "metal")
    # Marteau posé sur l'établi.
    add_box(bm, (0.05, 0.42, 0.05), (-0.25, 0.08, 0.97), "plank", rot_z=0.5)
    add_box(bm, (0.16, 0.07, 0.07), (-0.36, 0.25, 0.99), "metal_dark", rot_z=0.5)
    # Rouleau de corde et tissu rouge.
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=0.12, radius2=0.12, depth=0.1)
    bmesh.ops.translate(bm, verts=res["verts"], vec=(-0.65, -0.22, 0.99))
    paint(bm, list({f for v in res["verts"] for f in v.link_faces}), "rope")
    add_box(bm, (0.4, 0.3, 0.02), (0.0, -0.2, 0.95), "cloth", rot_z=-0.2)
    return new_object("Workbench", bm, mat)


# --- Export & aperçu ----------------------------------------------------------

def export_glb(obj, filename):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    os.makedirs(MODELS_DIR, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(MODELS_DIR, filename),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
    )


def render_preview(objs, path):
    spacing = 3.2
    for i, obj in enumerate(objs):
        obj.location.x = (i - 1) * spacing
    scene = bpy.context.scene
    # Sol
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    ground = bpy.context.active_object
    gmat = bpy.data.materials.new("Ground")
    gmat.use_nodes = True
    gmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (
        *(srgb_to_linear(c) for c in PALETTE["grass"]), 1.0)
    gmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    ground.data.materials.append(gmat)
    # Caméra style vue de dessus inclinée (type Albion).
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = 50
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (0.0, -11.5, 8.0)
    direction = Vector((0.0, 0.0, 1.4)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    # Lumière
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 3.5
    sun_data.angle = math.radians(8)
    sun = bpy.data.objects.new("Sun", sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.7, 0.9, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.world = world
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 900
    scene.render.filepath = path
    scene.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview = argv[argv.index("--preview") + 1] if "--preview" in argv else None

    bpy.ops.wm.read_factory_settings(use_empty=True)
    img = build_palette_image()
    mat = build_material(img)
    objs = [make_tree(mat), make_rock(mat), make_workbench(mat)]
    for obj, fn in zip(objs, ("tree.glb", "rock.glb", "workbench.glb")):
        export_glb(obj, fn)
        print(f"[Vaelmyr] {fn}: {len(obj.data.polygons)} faces")
    if preview:
        render_preview(objs, preview)
        print(f"[Vaelmyr] aperçu : {preview}")


main()
