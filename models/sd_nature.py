"""Low-poly nature and craft tools for Squishy Dream.

Built to match the faceted reference images: flat faces, hard edges,
no textures. Run inside the open Blender (Scripting console):

    SD_OUT = r"<path-to-repo>/models"
    exec(open(SD_OUT + r"/sd_nature.py", encoding="utf-8").read())

Or: blender --background --python sd_nature.py
"""
import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix

# Prefer SD_OUT from the caller; otherwise the folder that contains this script.
OUT = globals().get("SD_OUT") or (
    os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else os.getcwd()
)


def rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)) + (1,)


def fresh(name):
    if name in bpy.data.collections:
        col = bpy.data.collections[name]
        for ob in list(col.objects):
            mesh = ob.data if ob.type == "MESH" else None
            bpy.data.objects.remove(ob, do_unlink=True)
            if mesh and mesh.users == 0:
                bpy.data.meshes.remove(mesh)
        return col
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def flat_mesh(name, bm, color, parent, col):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new(name + "_m")
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = False
    mat = bpy.data.materials.get(color) or bpy.data.materials.new(color)
    mat.diffuse_color = rgb(color)
    mesh.materials.append(mat)
    ob = bpy.data.objects.new(name, mesh)
    col.objects.link(ob)
    ob.parent = parent
    return ob


def ico(subdiv, scale, loc=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    sx, sy, sz = scale
    m = Matrix.Translation(Vector(loc)) @ Matrix.Diagonal((sx, sy, sz, 1))
    bmesh.ops.transform(bm, verts=bm.verts, matrix=m)
    return bm


def cyl(radius, depth, loc, rot=None, seg=8):
    bm = bmesh.new()
    res = bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=radius, radius2=radius, depth=depth)
    m = Matrix.Translation(Vector(loc))
    if rot is not None:
        m = m @ rot
    bmesh.ops.transform(bm, verts=res["verts"], matrix=m)
    return bm


def empty(name, col, loc):
    ob = bpy.data.objects.new(name, None)
    ob.empty_display_size = 0.4
    ob.location = loc
    col.objects.link(ob)
    return ob


def build(col):
    pink = "F7A8C4"
    pink_lt = "FFD0E0"
    pink_deep = "EC8CB0"
    brown = "7A4E34"
    brown_lt = "946240"
    green = "7CBF4A"
    green_dk = "5E9A38"
    green_lt = "96D262"
    grey = "C8C2B8"
    wood = "C4A574"

    # sakura: flared trunk, side branch, clustered pink canopy
    root = empty("sakura_tree", col, (0, 0, 0))
    flat_mesh("sakura_tree__Part__TrunkBase__%s__Wood" % brown, cyl(0.46, 0.42, (0, 0, 0.2), seg=6), brown, root, col)
    flat_mesh("sakura_tree__Part__Trunk__%s__Wood" % brown, cyl(0.26, 2.05, (0, 0, 1.25), seg=6), brown, root, col)
    flat_mesh(
        "sakura_tree__Part__TrunkUpper__%s__Wood" % brown_lt,
        cyl(0.2, 0.85, (0.08, -0.05, 2.55), Matrix.Rotation(math.radians(8), 4, "Y"), seg=6),
        brown_lt, root, col,
    )
    flat_mesh(
        "sakura_tree__Part__Branch__%s__Wood" % brown_lt,
        cyl(0.11, 1.15, (-0.55, 0.2, 2.35), Matrix.Rotation(math.radians(55), 4, "Y") @ Matrix.Rotation(math.radians(20), 4, "Z"), seg=5),
        brown_lt, root, col,
    )
    blobs = [
        ((0.05, 0.0, 3.55), (1.42, 1.28, 1.08), pink),
        ((-1.05, 0.25, 2.95), (1.08, 0.98, 0.88), pink_deep),
        ((1.15, -0.2, 2.9), (1.12, 1.0, 0.85), pink_lt),
        ((0.2, 1.05, 3.05), (0.98, 0.88, 0.78), pink),
        ((-0.25, -1.05, 2.95), (0.92, 0.85, 0.72), pink_lt),
        ((0.75, 0.35, 4.2), (0.78, 0.7, 0.6), pink),
        ((-0.7, -0.35, 4.05), (0.68, 0.62, 0.52), pink_deep),
        ((-1.35, -0.55, 3.35), (0.7, 0.65, 0.58), pink),
    ]
    for i, (loc, sc, color) in enumerate(blobs):
        flat_mesh("sakura_tree__Part__Blob%d__%s__SmoothPlastic" % (i, color), ico(1, sc, loc), color, root, col)

    # bonsai: bent trunk, flat green pads
    root = empty("bonsai", col, (6, 0, 0))
    pts = [(0, 0, 0.15), (0.15, 0.05, 0.8), (0.45, 0, 1.6), (0.2, -0.1, 2.4), (-0.15, 0.05, 3.1)]
    for i, (a, b, r) in enumerate(zip(pts, pts[1:], (0.22, 0.18, 0.14, 0.1))):
        mid = tuple((a[k] + b[k]) * 0.5 for k in range(3))
        direction = Vector(b) - Vector(a)
        rot = direction.to_track_quat("Z", "Y").to_matrix().to_4x4()
        flat_mesh("bonsai__Part__Trunk%d__%s__Wood" % (i, brown), cyl(r, direction.length, mid, rot, seg=6), brown, root, col)
    pads = [
        ((0.15, 0.1, 1.7), (0.95, 0.85, 0.22)),
        ((0.7, -0.15, 2.15), (0.8, 0.7, 0.18)),
        ((-0.15, 0.2, 2.7), (1.05, 0.9, 0.2)),
        ((0.35, -0.05, 3.25), (0.85, 0.75, 0.16)),
        ((-0.35, -0.1, 3.55), (0.7, 0.6, 0.14)),
    ]
    for i, (loc, sc) in enumerate(pads):
        flat_mesh("bonsai__Part__Pad%d__%s__SmoothPlastic" % (i, green), ico(1, sc, loc), green, root, col)

    # bamboo clump
    root = empty("bamboo", col, (12, 0, 0))
    stalks = [(-0.35, 0, 0), (0.25, 0.15, 0), (0.05, -0.3, 0), (-0.1, 0.28, 0)]
    heights = [4.2, 3.6, 3.1, 2.4]
    for i, (x, y, z) in enumerate(stalks):
        h = heights[i]
        flat_mesh("bamboo__Part__Stalk%d__%s__SmoothPlastic" % (i, green), cyl(0.16, h, (x, y, h / 2), seg=6), green, root, col)
        for k in range(1, 4):
            band_z = h * k / 4
            flat_mesh("bamboo__Part__Band%d_%d__%s__SmoothPlastic" % (i, k, green_dk), cyl(0.175, 0.06, (x, y, band_z), seg=6), green_dk, root, col)
        for k in range(3):
            ang = (i + k) * 1.3
            leaf = cyl(0.02, 0.9, (x + math.cos(ang) * 0.45, y + math.sin(ang) * 0.45, h * 0.45 + k * 0.45),
                       Matrix.Rotation(math.radians(70), 4, "Y") @ Matrix.Rotation(ang, 4, "Z"), seg=3)
            flat_mesh("bamboo__Part__Leaf%d_%d__%s__SmoothPlastic" % (i, k, green), leaf, green, root, col)

    # bush: layered clumps instead of one ball
    root = empty("bush", col, (18, 0, 0))
    clumps = [
        ((0.0, 0.0, 0.72), (0.92, 0.88, 0.72), green),
        ((-0.7, 0.35, 0.55), (0.62, 0.6, 0.52), green_dk),
        ((0.75, -0.25, 0.58), (0.65, 0.62, 0.55), green_lt),
        ((0.15, 0.45, 1.15), (0.55, 0.52, 0.48), green),
        ((-0.25, -0.55, 1.05), (0.52, 0.5, 0.45), green_dk),
    ]
    for i, (loc, sc, color) in enumerate(clumps):
        flat_mesh("bush__Part__Clump%d__%s__SmoothPlastic" % (i, color), ico(1, sc, loc), color, root, col)

    # moss rocks: chunkier stone + tufted moss
    root = empty("rock", col, (22, 0, 0))
    flat_mesh("rock__Part__Stone__%s__Slate" % grey, ico(1, (1.22, 0.85, 0.52), (0, 0, 0.38)), grey, root, col)
    flat_mesh("rock__Part__StoneChunk__%s__Slate" % grey, ico(1, (0.68, 0.55, 0.35), (-0.55, 0.35, 0.55)), grey, root, col)
    flat_mesh("rock__Part__Moss__%s__Grass" % green, ico(1, (0.98, 0.62, 0.28), (0.1, 0.05, 0.78)), green, root, col)
    flat_mesh("rock__Part__MossTuft__%s__Grass" % green_lt, ico(1, (0.48, 0.4, 0.18), (-0.45, 0.25, 0.95)), green_lt, root, col)
    flat_mesh("rock__Part__StoneSmall__%s__Slate" % grey, ico(1, (0.52, 0.39, 0.26), (1.2, 0.4, 0.18)), grey, root, col)
    flat_mesh("rock__Part__MossSmall__%s__Grass" % green, ico(1, (0.38, 0.28, 0.14), (1.2, 0.4, 0.4)), green, root, col)

    # simple craft tools, same flat language
    root = empty("spoon", col, (0, 6, 0))
    flat_mesh("spoon__Part__Handle__%s__Wood" % wood, cyl(0.06, 1.3, (0, 0, 0.7), seg=6), wood, root, col)
    flat_mesh("spoon__Part__Bowl__%s__Wood" % wood, ico(1, (0.22, 0.16, 0.08), (0, 0, 1.4)), wood, root, col)

    root = empty("whisk", col, (3, 6, 0))
    flat_mesh("whisk__Part__Handle__%s__Metal" % "D6DAE3", cyl(0.05, 1.1, (0, 0, 0.6), seg=6), "D6DAE3", root, col)
    for i in range(5):
        ang = i / 5 * math.pi
        wire = cyl(0.015, 0.7, (math.cos(ang) * 0.08, math.sin(ang) * 0.08, 1.35), Matrix.Rotation(0.4, 4, "X"), seg=4)
        flat_mesh("whisk__Part__Wire%d__%s__Metal" % (i, "D6DAE3"), wire, "D6DAE3", root, col)

    root = empty("knife", col, (6, 6, 0))
    flat_mesh("knife__Part__Handle__%s__SmoothPlastic" % pink, cyl(0.05, 0.55, (0, 0, 0.3), seg=6), pink, root, col)
    flat_mesh("knife__Part__Blade__%s__Metal" % "E8E8EE", cyl(0.012, 0.7, (0, 0, 0.95), Matrix.Rotation(math.pi / 2, 4, "Y"), seg=3), "E8E8EE", root, col)

    root = empty("scissors", col, (9, 6, 0))
    flat_mesh("scissors__Part__Handle__%s__SmoothPlastic" % pink, cyl(0.08, 0.08, (0, 0, 0.2), seg=8), pink, root, col)
    flat_mesh("scissors__Part__BladeA__%s__Metal" % "E8E8EE", cyl(0.012, 0.55, (0.08, 0, 0.55), Matrix.Rotation(0.3, 4, "Y"), seg=3), "E8E8EE", root, col)
    flat_mesh("scissors__Part__BladeB__%s__Metal" % "E8E8EE", cyl(0.012, 0.55, (-0.08, 0, 0.55), Matrix.Rotation(-0.3, 4, "Y"), seg=3), "E8E8EE", root, col)

    root = empty("handpress", col, (12, 6, 0))
    flat_mesh("handpress__Part__Base__%s__Wood" % wood, cyl(0.35, 0.12, (0, 0, 0.1), seg=8), wood, root, col)
    flat_mesh("handpress__Part__Post__%s__Metal" % "D6DAE3", cyl(0.06, 0.9, (0, 0, 0.55), seg=6), "D6DAE3", root, col)
    flat_mesh("handpress__Part__Head__%s__SmoothPlastic" % pink, cyl(0.28, 0.16, (0, 0, 1.05), seg=8), pink, root, col)

    root = empty("cloth", col, (15, 6, 0))
    flat_mesh("cloth__Part__Fold__%s__Fabric" % "FFF6EC", ico(1, (0.35, 0.28, 0.08), (0, 0, 0.08)), "FFF6EC", root, col)


def export_fbx():
    col = bpy.data.collections["Nature"]
    os.makedirs(OUT, exist_ok=True)
    for ob in bpy.context.scene.objects:
        ob.select_set(False)
    for ob in col.objects:
        ob.select_set(True)
        for ch in ob.children_recursive:
            ch.select_set(True)
    path = os.path.join(OUT, "SD_Nature.fbx")
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"EMPTY", "MESH"},
        apply_unit_scale=True,
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="OFF",
        use_mesh_modifiers=False,
        add_leaf_bones=False,
        bake_anim=False,
    )
    print("exported", path)
    blend = os.path.join(OUT, "SquishyDream_Nature.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend, copy=True)
    print("saved", blend)


col = fresh("Nature")
build(col)
# Optional reference images from <repo>/reference (skipped when missing).
ref_dir = os.path.normpath(os.path.join(OUT, "..", "reference"))
for fname, _loc in (
    ("sacura_tree_ref.png", (-4, -3, 1)),
    ("bonsai_tree_ref.png", (2, -3, 1)),
    ("bamboo_ref.png", (8, -3, 1)),
    ("moss_rock_ref.png", (18, -3, 0.4)),
):
    img_path = os.path.join(ref_dir, fname)
    if os.path.exists(img_path):
        img = bpy.data.images.load(img_path, check_existing=True)
        print("reference", fname, img.size[:])
export_fbx()
print("nature objects", len(col.objects))
