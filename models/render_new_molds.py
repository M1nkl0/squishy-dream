"""Build only the new viral molds and render each one as a PNG."""
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get("SD_RENDER_OUT", "/opt/cursor/artifacts")
NAMES = ("dumpling", "hamster", "axolotl", "cheese", "capybara")
os.makedirs(OUT, exist_ok=True)

NS = {"__name__": "sd_models_lib", "__file__": os.path.join(HERE, "sd_models.py")}
with open(os.path.join(HERE, "sd_models.py"), encoding="utf-8") as f:
    code = f.read()
code = code.replace('if __name__ == "__main__" or "SD_OUT" in globals():', "if False:")
exec(code, NS)

MODELS = NS["MODELS"]
bake_face = NS["bake_face"]
normalise = NS["normalise"]
material = NS["material"]
bmesh = NS["bmesh"]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.data.scenes.new("Preview")
try:
    bpy.context.window.scene = scene
except Exception:
    pass
for s in list(bpy.data.scenes):
    if s != scene:
        bpy.data.scenes.remove(s)

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.render.resolution_x = 800
scene.render.resolution_y = 800
scene.render.film_transparent = False
scene.render.image_settings.file_format = "PNG"

world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
nt = world.node_tree
nt.nodes.clear()
bg = nt.nodes.new("ShaderNodeBackground")
bg.inputs[0].default_value = (0.88, 0.90, 0.93, 1.0)
bg.inputs[1].default_value = 1.0
wo = nt.nodes.new("ShaderNodeOutputWorld")
nt.links.new(bg.outputs[0], wo.inputs[0])

cam_data = bpy.data.cameras.new("Cam")
cam_data.lens = 50
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def add_area(name, energy, size, loc):
    d = bpy.data.lights.new(name, type="AREA")
    d.energy = energy
    d.size = size
    o = bpy.data.objects.new(name, d)
    scene.collection.objects.link(o)
    o.location = loc
    return o


add_area("Key", 400, 5.0, (2.8, -3.2, 3.4))
add_area("Fill", 140, 6.0, (-2.4, -1.6, 2.0))
add_area("Rim", 80, 4.0, (-0.4, 2.8, 2.4))


def build_one(name):
    kind, extent, fn = MODELS[name]
    res = fn()
    meta = None
    if isinstance(res, tuple):
        res, meta = res
    pieces = [p for p in res if len(p.bm.verts) > 0]
    pieces = bake_face(pieces, meta)
    normalise(pieces, extent)
    objs = []
    for p in pieces:
        bmesh.ops.triangulate(p.bm, faces=p.bm.faces[:])
        bmesh.ops.remove_doubles(p.bm, verts=p.bm.verts[:], dist=1e-5)
        mesh = bpy.data.meshes.new("%s__%s" % (name, p.key))
        p.bm.to_mesh(mesh)
        p.bm.free()
        try:
            mesh.shade_smooth()
        except Exception:
            for poly in mesh.polygons:
                poly.use_smooth = True
        mesh.materials.append(material(p.color))
        ob = bpy.data.objects.new("%s__%s" % (name, p.key), mesh)
        scene.collection.objects.link(ob)
        objs.append(ob)
    return objs


def bounds(objs):
    coords = []
    for ob in objs:
        for corner in ob.bound_box:
            coords.append(ob.matrix_world @ Vector(corner))
    mn = Vector((min(v.x for v in coords), min(v.y for v in coords), min(v.z for v in coords)))
    mx = Vector((max(v.x for v in coords), max(v.y for v in coords), max(v.z for v in coords)))
    return mn, mx


paths = []
for name in NAMES:
    for ob in list(scene.objects):
        if ob.type == "MESH":
            mesh = ob.data
            bpy.data.objects.remove(ob, do_unlink=True)
            if mesh and mesh.users == 0:
                bpy.data.meshes.remove(mesh)

    objs = build_one(name)
    mn, mx = bounds(objs)
    center = (mn + mx) * 0.5
    size = (mx - mn).length
    dist = max(size * 1.85, 2.6)
    cam.location = (center.x + dist * 0.45, center.y - dist * 1.1, center.z + dist * 0.38)
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()

    path = os.path.join(OUT, "mold-%s.png" % name)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("WROTE", path, "parts=", len(objs), "size=%.2f" % size)
    paths.append(path)

print("DONE")
for p in paths:
    print(p)
