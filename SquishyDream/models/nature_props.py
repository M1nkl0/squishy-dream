"""
Low-poly nature props for Squishy Dream.

Matches the reference images: faceted bonsai and sakura canopies, segmented
bamboo, a moss-capped rock, and a rounded bush. No textures. Colours are
separate meshes so Roblox can tint them.

Run inside Blender 4.2+ (Scripting tab):
    SD_OUT = r"C:\\Users\\Maksim\\Desktop\\roblox_game\\SquishyDream\\models"
    exec(open(SD_OUT + r"\\nature_props.py").read())

Or from a shell:
    blender --background --python nature_props.py
"""

import math
import os

import bpy
import bmesh
from mathutils import Matrix, Vector

OUT = globals().get("SD_OUT") or os.path.dirname(os.path.abspath(__file__))

LEAF = (0.45, 0.75, 0.32, 1)
LEAF_DARK = (0.28, 0.55, 0.28, 1)
PINK = (0.98, 0.62, 0.74, 1)
PINK_DEEP = (0.94, 0.45, 0.62, 1)
WOOD = (0.45, 0.28, 0.18, 1)
BAMBOO = (0.36, 0.69, 0.34, 1)
BAMBOO_DARK = (0.25, 0.51, 0.24, 1)
STONE = (0.66, 0.64, 0.61, 1)
MOSS = (0.55, 0.82, 0.38, 1)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mesh_object(name, bm, color):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    mat = bpy.data.materials.new(name + "_mat")
    mat.diffuse_color = color
    me.materials.append(mat)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def uv_sphere(segments, rings):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    return bm


def cylinder(segments):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments, radius1=1, radius2=1, depth=1)
    return bm


def place(bm, location, scale, rot=(0, 0, 0)):
    mat = Matrix.Translation(Vector(location))
    mat = mat @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
    mat = mat @ Matrix.Diagonal(Vector((scale[0], scale[1], scale[2], 1)))
    bmesh.ops.transform(bm, matrix=mat, verts=bm.verts)


def disc(name, location, diameter, thickness, color):
    bm = cylinder(8)
    place(bm, location, (diameter / 2, diameter / 2, thickness))
    # cone is along Z already in this bmesh build; squash to a flat canopy pad
    return mesh_object(name, bm, color)


def stalk(name, location, radius, height, color):
    bm = cylinder(6)
    place(bm, (location[0], location[1], location[2] + height / 2), (radius, radius, height))
    return mesh_object(name, bm, color)


def build():
    reset()
    # Bonsai: bent trunk of two cylinders and stacked green discs.
    stalk("BonsaiTrunk", (0, 0, 0), 0.35, 4.2, WOOD)
    stalk("BonsaiBend", (0.35, 0, 3.6), 0.22, 2.2, WOOD)
    disc("BonsaiPadA", (0.2, 0, 6.4), 4.6, 0.7, LEAF)
    disc("BonsaiPadB", (1.3, 0.4, 5.2), 3.2, 0.55, LEAF_DARK)
    disc("BonsaiPadC", (-1.1, -0.3, 5.0), 3.4, 0.55, LEAF)
    disc("BonsaiPadD", (0.4, -0.8, 7.1), 2.6, 0.45, LEAF_DARK)

    # Sakura: same construction, pink blossom pads.
    stalk("SakuraTrunk", (6, 0, 0), 0.4, 5.0, WOOD)
    disc("SakuraPadA", (6, 0, 6.2), 5.4, 0.9, PINK)
    disc("SakuraPadB", (7.2, 0.6, 5.2), 3.8, 0.7, PINK_DEEP)
    disc("SakuraPadC", (4.8, -0.5, 5.0), 4.0, 0.7, PINK)
    disc("SakuraPadD", (6.3, -0.8, 7.0), 3.2, 0.6, PINK_DEEP)

    # Bamboo cluster.
    for i in range(5):
        h = 7.5 + (i % 3) * 0.8
        x = 12 + (i - 2) * 0.45
        stalk(f"BambooStalk{i}", (x, (i % 2) * 0.35, 0), 0.22, h, BAMBOO)
        disc(f"BambooNode{i}", (x, (i % 2) * 0.35, h * 0.55), 0.55, 0.12, BAMBOO_DARK)

    # Moss rock: grey body, smaller stone, green cap.
    disc("RockBody", (16, 0, 0.7), 3.2, 1.2, STONE)
    disc("RockSmall", (17.2, 0.6, 0.4), 1.5, 0.6, STONE)
    disc("RockMoss", (16, 0, 1.3), 2.2, 0.28, MOSS)

    # Bush.
    disc("BushA", (20, 0, 0.8), 3.2, 1.5, LEAF)
    disc("BushB", (20.7, 0.3, 1.3), 2.2, 1.1, LEAF_DARK)

    blend = os.path.join(OUT, "NatureProps.blend")
    fbx = os.path.join(OUT, "SD_Nature.fbx")
    bpy.ops.wm.save_as_mainfile(filepath=blend)
    bpy.ops.export_scene.fbx(filepath=fbx, use_selection=False, apply_scale_options="FBX_SCALE_ALL", object_types={"MESH"})
    print("wrote", blend)
    print("wrote", fbx)


if __name__ == "__main__":
    build()
