"""Outils communs aux scripts Blender de Vaelmyr : palette partagée et géométrie low-poly.

Approche « palette » : une seule petite texture (assets/textures/palette.png) découpée
en cases de couleur ; chaque face d'un modèle est mappée (UV) au centre d'une case.
"""

import math
import os

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODELS_DIR = os.path.join(ROOT, "assets", "models")
TEX_DIR = os.path.join(ROOT, "assets", "textures")

# Grille 16x16 de cases de 16 px -> image 256x256. L'ordre compte : ajouter à la fin.
CELL = 16
GRID = 16
PALETTE = {
    # Nature
    "bark": (0.42, 0.28, 0.17), "bark_dark": (0.30, 0.19, 0.12),
    "leaf_dark": (0.16, 0.38, 0.21), "leaf": (0.24, 0.52, 0.26), "leaf_light": (0.40, 0.66, 0.30),
    "rock_light": (0.68, 0.66, 0.62), "rock": (0.55, 0.54, 0.52), "rock_dark": (0.41, 0.40, 0.40),
    "moss": (0.35, 0.52, 0.24), "grass": (0.33, 0.58, 0.28),
    # Bois, métal, tissus
    "plank": (0.70, 0.50, 0.30), "plank_dark": (0.52, 0.35, 0.21),
    "metal_dark": (0.22, 0.23, 0.27), "metal": (0.42, 0.44, 0.49),
    "rope": (0.80, 0.70, 0.48), "cloth": (0.62, 0.20, 0.18),
    "cloth_blue": (0.22, 0.36, 0.62), "cloth_yellow": (0.86, 0.68, 0.26),
    "cloth_white": (0.90, 0.87, 0.80), "cloth_green": (0.26, 0.50, 0.36),
    # Bâtiments
    "plaster": (0.90, 0.84, 0.72), "plaster_shade": (0.78, 0.71, 0.60),
    "timber": (0.33, 0.22, 0.15),
    "roof_red": (0.66, 0.27, 0.20), "roof_red_dark": (0.50, 0.19, 0.15),
    "roof_blue": (0.28, 0.38, 0.55), "roof_blue_dark": (0.20, 0.28, 0.42),
    "slate": (0.36, 0.38, 0.44), "slate_dark": (0.26, 0.28, 0.33),
    "stone_light": (0.78, 0.75, 0.68), "stone": (0.64, 0.61, 0.55), "stone_dark": (0.50, 0.47, 0.43),
    "sand": (0.86, 0.78, 0.58), "sand_wet": (0.68, 0.62, 0.48), "soil": (0.36, 0.25, 0.16), "soil_dark": (0.26, 0.18, 0.11),
    "path": (0.62, 0.52, 0.38), "window": (0.20, 0.25, 0.32), "door": (0.40, 0.26, 0.16),
    "gold": (0.97, 0.80, 0.36), "gold_dark": (0.72, 0.52, 0.16),
    "water": (0.25, 0.52, 0.70), "water_light": (0.45, 0.72, 0.85),
    "apple": (0.80, 0.22, 0.18), "bread": (0.85, 0.62, 0.32), "lamp_glow": (1.0, 0.88, 0.55),
    # Personnage
    "skin": (0.95, 0.76, 0.60), "skin_shade": (0.82, 0.60, 0.46),
    "hair": (0.48, 0.30, 0.17), "hair_dark": (0.34, 0.21, 0.12), "eye": (0.12, 0.10, 0.10),
    "leather_dark": (0.24, 0.15, 0.09), "lips": (0.62, 0.36, 0.32), "eye_white": (0.95, 0.93, 0.9), "mana_core": (0.35, 0.55, 1.0),
    "tunic": (0.20, 0.46, 0.52), "tunic_dark": (0.14, 0.34, 0.40),
    "pants": (0.42, 0.33, 0.25), "boots": (0.26, 0.18, 0.13), "belt": (0.36, 0.23, 0.14),
    "cape": (0.58, 0.16, 0.18), "cape_dark": (0.42, 0.11, 0.13),
    "leather": (0.55, 0.37, 0.22), "steel": (0.72, 0.74, 0.78), "steel_dark": (0.48, 0.50, 0.56),
    # Classes
    "robe_white": (0.93, 0.90, 0.83), "robe_shade": (0.78, 0.74, 0.66),
    "purple": (0.44, 0.25, 0.62), "purple_dark": (0.29, 0.15, 0.42),
    "forest": (0.30, 0.46, 0.24), "forest_dark": (0.19, 0.31, 0.16),
    "fur": (0.66, 0.55, 0.42), "fur_dark": (0.45, 0.35, 0.26), "horn": (0.90, 0.84, 0.70),
    "crystal": (0.45, 0.88, 0.98), "shadow": (0.15, 0.15, 0.19), "shadow_light": (0.27, 0.27, 0.33),
    "blood": (0.58, 0.10, 0.12), "steel_blue": (0.52, 0.60, 0.74), "beard": (0.70, 0.36, 0.16),
    "skin_tan": (0.80, 0.57, 0.42), "holy": (1.0, 0.93, 0.62), "warpaint": (0.20, 0.30, 0.62),
    "royal": (0.20, 0.30, 0.62), "royal_dark": (0.13, 0.20, 0.44), "hair_blond": (0.88, 0.74, 0.44),
    "hair_white": (0.86, 0.86, 0.88), "hair_black": (0.16, 0.13, 0.12), "wood_light": (0.80, 0.62, 0.40),
    # Noël
    "snow": (0.95, 0.97, 1.0), "snow_shade": (0.80, 0.86, 0.95), "pine": (0.13, 0.38, 0.25),
    "pine_light": (0.22, 0.50, 0.32), "pine_dark": (0.08, 0.26, 0.17), "bauble_red": (0.85, 0.12, 0.14),
    "bauble_blue": (0.18, 0.40, 0.85), "bauble_silver": (0.85, 0.87, 0.92), "ribbon": (0.90, 0.18, 0.22),
    "gift_green": (0.20, 0.58, 0.36), "gift_purple": (0.55, 0.30, 0.70), "light_warm": (1.0, 0.86, 0.45),
    # Tour de l'Ombre (eau, air, feu, cosmos)
    "abyss": (0.07, 0.20, 0.36), "sea": (0.15, 0.42, 0.62), "coral": (0.95, 0.46, 0.42), "coral_dark": (0.70, 0.25, 0.30),
    "foam": (0.82, 0.96, 1.0), "seaweed": (0.15, 0.50, 0.40),
    "sky": (0.68, 0.84, 0.98), "cloud": (0.95, 0.97, 1.0), "storm": (0.40, 0.48, 0.60), "storm_dark": (0.26, 0.31, 0.42),
    "wind": (0.55, 0.95, 0.85), "feather": (0.98, 0.92, 0.70),
    "lava": (1.0, 0.42, 0.06), "ember": (1.0, 0.75, 0.22), "obsidian": (0.11, 0.08, 0.09), "basalt": (0.26, 0.21, 0.20),
    "magma_dark": (0.55, 0.12, 0.04),
    "void": (0.07, 0.04, 0.15), "nebula": (0.42, 0.20, 0.72), "nebula_light": (0.65, 0.45, 0.95), "star": (1.0, 0.96, 0.78),
    "cosmic_pink": (0.95, 0.45, 0.85), "astral": (0.35, 0.85, 0.95),
}
NAMES = list(PALETTE.keys())
assert len(NAMES) <= GRID * GRID


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def cell_uv(name):
    i = NAMES.index(name)
    col, row = i % GRID, i // GRID
    return Vector(((col + 0.5) / GRID, 1.0 - (row + 0.5) / GRID))


def build_palette_image():
    size = CELL * GRID
    img = bpy.data.images.new("palette", size, size, alpha=False)
    px = [0.0] * (size * size * 4)
    for i, name in enumerate(NAMES):
        r, g, b = (srgb_to_linear(c) for c in PALETTE[name])
        col, row = i % GRID, i // GRID
        for y in range(CELL):
            py = size - 1 - (row * CELL + y)
            for x in range(CELL):
                j = (py * size + col * CELL + x) * 4
                px[j:j + 4] = (r, g, b, 1.0)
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


def setup():
    """Scène vide + palette + matériau partagé."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return build_material(build_palette_image())


# --- Géométrie ---------------------------------------------------------------

def xf(loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    return Matrix.LocRotScale(Vector(loc), Euler(rot), Vector(scale))


def faces_of(verts):
    return list({f for v in verts for f in v.link_faces})


def paint(bm, faces, name):
    uv_layer = bm.loops.layers.uv.verify()
    uv = cell_uv(name)
    for f in faces:
        f.smooth = False
        for loop in f.loops:
            loop[uv_layer].uv = uv


def _finish(bm, verts, color, matrix):
    if matrix is not None:
        bmesh.ops.transform(bm, matrix=matrix, verts=verts)
    faces = faces_of(verts)
    if color:
        paint(bm, faces, color)
    return verts, faces


def box(bm, size, loc=(0, 0, 0), color=None, rot=(0, 0, 0), matrix=None):
    verts = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    m = xf(loc, rot, size)
    return _finish(bm, verts, color, m if matrix is None else matrix @ m)


def cyl(bm, r1, r2, depth, segs=8, loc=(0, 0, 0), color=None, rot=(0, 0, 0), matrix=None):
    """Cylindre (ou cône) de l'axe Z, base à z=0 avant transformation."""
    verts = bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1,
                                  radius2=r2, depth=depth)["verts"]
    bmesh.ops.translate(bm, verts=verts, vec=(0, 0, depth / 2))
    m = xf(loc, rot)
    return _finish(bm, verts, color, m if matrix is None else matrix @ m)


def limb(bm, a, b, r1, r2, segs=6, color=None):
    """Cylindre effilé entre deux points a -> b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    verts = bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1,
                                  radius2=r2, depth=d.length)["verts"]
    bmesh.ops.translate(bm, verts=verts, vec=(0, 0, d.length / 2))
    rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    return _finish(bm, verts, color, Matrix.Translation(a) @ rot)


def rounded_box(bm, size, loc=(0, 0, 0), color=None, roundness=0.35, rot=(0, 0, 0)):
    """Cube subdivisé puis arrondi vers une sphère : look low-poly « chanfreiné »."""
    grid = {}

    def vert(p):
        if p not in grid:
            co = Vector(p)
            grid[p] = bm.verts.new(co.lerp(co.normalized() * math.sqrt(3) * 0.82, roundness))
        return grid[p]

    # 6 faces de cube, chacune en 2x2 quads sur une grille -1/0/1.
    for axis in range(3):
        for sign in (-1, 1):
            a, b = [i for i in range(3) if i != axis]
            for i in (-1, 0):
                for j in (-1, 0):
                    quad = []
                    for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        p = [0, 0, 0]
                        p[axis], p[a], p[b] = sign, i + di, j + dj
                        quad.append(vert(tuple(p)))
                    if sign < 0:
                        quad.reverse()
                    bm.faces.new(quad)
    verts = list(grid.values())
    return _finish(bm, verts, color, xf(loc, rot, (size[0] / 2, size[1] / 2, size[2] / 2)))


def gable_roof(bm, length, width, height, overhang=0.25, loc=(0, 0, 0), color="roof_red",
               side_color="roof_red_dark", gable_color="plaster_shade", thickness=0.12, rot=(0, 0, 0)):
    """Toit à deux pans, faîtage selon X."""
    L, W = length / 2 + overhang, width / 2 + overhang
    h = height
    t = thickness
    pts = [(-L, -W, 0), (L, -W, 0), (L, 0, h), (-L, 0, h), (L, W, 0), (-L, W, 0)]
    up = [(x, y, z + t) for x, y, z in pts]
    v = [bm.verts.new(p) for p in pts] + [bm.verts.new(p) for p in up]
    lo, hi = v[:6], v[6:]
    faces = []
    slope_a = bm.faces.new((hi[0], hi[1], hi[2], hi[3]))
    slope_b = bm.faces.new((hi[3], hi[2], hi[4], hi[5]))
    under_a = bm.faces.new((lo[3], lo[2], lo[1], lo[0]))
    under_b = bm.faces.new((lo[5], lo[4], lo[2], lo[3]))
    edge_faces = [
        bm.faces.new((lo[0], lo[1], hi[1], hi[0])),
        bm.faces.new((lo[4], lo[5], hi[5], hi[4])),
        bm.faces.new((lo[1], lo[2], lo[4], hi[4], hi[2], hi[1])),
        bm.faces.new((lo[5], lo[3], lo[0], hi[0], hi[3], hi[5])),
    ]
    paint(bm, [slope_a, slope_b], color)
    paint(bm, [under_a, under_b] + edge_faces, side_color)
    # Pignons (triangles sous le toit)
    gl = length / 2
    # Volume du grenier : prisme fermé dont les extrémités forment les pignons.
    g = [bm.verts.new(p) for p in ((-gl, -width / 2, 0), (-gl, width / 2, 0), (-gl, 0, h - 0.05),
                                   (gl, -width / 2, 0), (gl, width / 2, 0), (gl, 0, h - 0.05))]
    gf = [bm.faces.new((g[0], g[1], g[2])), bm.faces.new((g[3], g[5], g[4])),
          bm.faces.new((g[0], g[3], g[4], g[1])), bm.faces.new((g[0], g[2], g[5], g[3])),
          bm.faces.new((g[1], g[4], g[5], g[2]))]
    paint(bm, gf, gable_color)
    allv = v + g
    bmesh.ops.transform(bm, matrix=xf(loc, rot), verts=allv)
    return allv


def new_object(name, bm, mat, collection=None):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    obj = bpy.data.objects.new(name, me)
    (collection or bpy.context.scene.collection).objects.link(obj)
    return obj


def select_only(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]


def export_glb(objs, filename, animations=False):
    select_only(objs)
    os.makedirs(MODELS_DIR, exist_ok=True)
    kwargs = dict(
        filepath=os.path.join(MODELS_DIR, filename),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_animations=animations,
    )
    if animations:
        kwargs.update(export_animation_mode="ACTIONS", export_force_sampling=True,
                      export_def_bones=True, export_optimize_animation_size=False)
    bpy.ops.export_scene.gltf(**kwargs)


def preview_setup(path, cam_loc, cam_target, res=(1600, 900), lens=50, ground=60, sun_z=-35):
    scene = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=ground, location=(0, 0, -0.005))
    g = bpy.context.active_object
    gm = bpy.data.materials.new("Ground")
    gm.use_nodes = True
    bsdf = gm.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*(srgb_to_linear(c) for c in PALETTE["grass"]), 1.0)
    bsdf.inputs["Roughness"].default_value = 1.0
    g.data.materials.append(gm)
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = lens
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = cam_loc
    cam.rotation_euler = (Vector(cam_target) - Vector(cam_loc)).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 3.5
    sun_data.angle = math.radians(8)
    sun = bpy.data.objects.new("Sun", sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(sun_z))
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.7, 0.9, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.world = world
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = path
    scene.view_settings.view_transform = "Standard"
    return cam


def painted_bake(objs, name, size=1024, height=1.9, light=(0.35, -0.55, 0.75), ao_dist=0.35,
                 rest_armature=None, samples=24):
    """Texture « peinte à la main » : couleur de palette x occlusion ambiante x lumière douce
    x dégradé vertical x léger bruit, cuite (Cycles) dans une image propre au modèle.

    Les objets reçoivent un nouveau dépliage UV ; l'ancien (palette) est supprimé ensuite.
    """
    scene = bpy.context.scene
    if rest_armature is not None:
        rest_armature.data.pose_position = "REST"
    bpy.context.view_layer.update()
    pal_uv = objs[0].data.uv_layers[0].name  # UV de la palette (créées par bmesh)
    img = bpy.data.images.new(name, size, size, alpha=False)

    # Matériau de cuisson (partagé)
    pal = bpy.data.images.get("palette")
    bake_mat = bpy.data.materials.new(name + "_bake")
    bake_mat.use_nodes = True
    nt = bake_mat.node_tree
    nt.nodes.clear()
    N, L = nt.nodes.new, nt.links.new
    uvn = N("ShaderNodeUVMap"); uvn.uv_map = pal_uv
    tex = N("ShaderNodeTexImage"); tex.image = pal; tex.interpolation = "Closest"
    L(uvn.outputs["UV"], tex.inputs["Vector"])
    ao = N("ShaderNodeAmbientOcclusion"); ao.samples = 16; ao.inputs["Distance"].default_value = ao_dist
    ao_map = N("ShaderNodeMapRange")
    ao_map.inputs["To Min"].default_value, ao_map.inputs["To Max"].default_value = 0.5, 1.0
    L(ao.outputs["AO"], ao_map.inputs["Value"])
    geo = N("ShaderNodeNewGeometry")
    dot = N("ShaderNodeVectorMath"); dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = Vector(light).normalized()
    L(geo.outputs["Normal"], dot.inputs[0])
    lam = N("ShaderNodeMapRange")
    lam.inputs["From Min"].default_value, lam.inputs["From Max"].default_value = -1.0, 1.0
    lam.inputs["To Min"].default_value, lam.inputs["To Max"].default_value = 0.72, 1.12
    L(dot.outputs["Value"], lam.inputs["Value"])
    sep = N("ShaderNodeSeparateXYZ")
    L(geo.outputs["Position"], sep.inputs["Vector"])
    grad = N("ShaderNodeMapRange")
    grad.inputs["From Min"].default_value, grad.inputs["From Max"].default_value = 0.0, height
    grad.inputs["To Min"].default_value, grad.inputs["To Max"].default_value = 0.82, 1.06
    L(sep.outputs["Z"], grad.inputs["Value"])
    noise = N("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 18.0
    noise.inputs["Detail"].default_value = 3.0
    L(geo.outputs["Position"], noise.inputs["Vector"])
    nmap = N("ShaderNodeMapRange")
    nmap.inputs["To Min"].default_value, nmap.inputs["To Max"].default_value = 0.92, 1.08
    L(noise.outputs["Fac"], nmap.inputs["Value"])
    color = tex.outputs["Color"]
    for factor in (ao_map, lam, grad, nmap):
        mix = N("ShaderNodeMix"); mix.data_type = "RGBA"; mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 1.0
        L(color, mix.inputs["A"])
        L(factor.outputs["Result"], mix.inputs["B"])
        color = mix.outputs["Result"]
    emit = N("ShaderNodeEmission")
    L(color, emit.inputs["Color"])
    out = N("ShaderNodeOutputMaterial")
    L(emit.outputs["Emission"], out.inputs["Surface"])
    target = N("ShaderNodeTexImage"); target.image = img
    nt.nodes.active = target

    # Nouveau dépliage commun à tous les objets
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(bake_mat)
        o.data.uv_layers.new(name="Bake")
        o.data.uv_layers.active = o.data.uv_layers["Bake"]
    select_only(objs)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.0)
    bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")

    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.device = "CPU"
    scene.render.bake.margin = 4
    select_only(objs)
    bpy.ops.object.bake(type="EMIT")
    img.pack()  # intégrée au .glb, pas de fichier à part

    # Matériau final : texture cuite, filtrage lisse
    final = bpy.data.materials.new(name)
    final.use_nodes = True
    fnt = final.node_tree
    bsdf = fnt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    ftex = fnt.nodes.new("ShaderNodeTexImage"); ftex.image = img
    fnt.links.new(ftex.outputs["Color"], bsdf.inputs["Base Color"])
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(final)
        o.data.uv_layers.remove(o.data.uv_layers[pal_uv])
    if rest_armature is not None:
        rest_armature.data.pose_position = "POSE"
    scene.render.engine = "BLENDER_EEVEE"
    return img


def cli_args():
    import sys
    return sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
