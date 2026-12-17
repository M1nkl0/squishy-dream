"""
Squishy Dream – low-poly model generator for Blender (4.2+ / 5.x).

Builds every squishy shape and every crafting tool used in the game as soft,
smooth-shaded low-poly meshes, then saves a .blend and exports two FBX files
for Roblox Studio's Import 3D.

Run inside Blender (Scripting tab → Python console):
    SD_OUT = r"<path-to-repo>/models"
    exec(open(SD_OUT + r"/sd_models.py", encoding="utf-8").read())

Or from a shell (sets __file__ so SD_OUT is optional):
    blender --background --python sd_models.py

Conventions (Blender units = Roblox studs):
  * front of every model faces -Y (Blender "Front" view), +Z is up
  * squishies: origin at bottom centre, longest side 1.9
  * tools: authored at their in-game size, origin where the game expects it
  * object name = <model>__<Role>__<Key>__<RRGGBB>__<RobloxMaterial>
      Role  Body   → recoloured by the player's colour choice (squishies)
            Detail → keeps its own colour (eyes, blush, leaves …)
            Part   → tool part (Key is how the game finds it, e.g. "Band")
  * no textures: every colour region is its own small mesh
"""

import bpy
import bmesh
import math
import os
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

TAU = math.pi * 2

# ----------------------------------------------------------------------------
# palette
# ----------------------------------------------------------------------------
DARK = "3B2A30"
WHITE = "FFFFFF"
BLUSH = "FF9DB4"
CREAM = "FFF1E2"
EARPINK = "FFC4D2"
ORANGE = "FFB252"
GREEN = "7CC46A"
YELLOW = "FFE48A"
WOOD = "C99A6B"
METAL = "D6DAE3"
RED = "E8475E"
CARAMEL = "B8692F"
PINK = "FF9FBF"


def rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


# ----------------------------------------------------------------------------
# Piece: one colour region of a model (becomes one mesh object → one MeshPart)
# ----------------------------------------------------------------------------
class Piece:
    def __init__(self, role, key, color, material="SmoothPlastic"):
        self.role = role
        self.key = key
        self.color = color
        self.material = material
        self.bm = bmesh.new()

    # --- primitives (each returns its new verts) ----------------------------
    def sphere(self, c, r, seg=16, rings=10, rot=None):
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=rings, radius=1.0)
        verts = res["verts"]
        m = Matrix.Translation(Vector(c)) @ (rot if rot is not None else Matrix.Identity(4)) @ Matrix.Diagonal((r[0], r[1], r[2], 1.0))
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        return verts

    def lathe(self, prof, seg=16, c=(0, 0, 0), rot=None, phase=0.0):
        """Surface of revolution around local Z. prof = [(radius, z), ...]
        bottom → top. Radius 0 makes a pole. Outer surfaces go up, inner
        surfaces (hollow vessels) come back down."""
        bm = self.bm
        rings = []
        for (r, z) in prof:
            if r < 1e-6:
                rings.append([bm.verts.new((0.0, 0.0, z))])
            else:
                rings.append([bm.verts.new((r * math.cos(phase + TAU * i / seg), r * math.sin(phase + TAU * i / seg), z)) for i in range(seg)])
        for a, b in zip(rings, rings[1:]):
            if len(a) == 1 and len(b) == 1:
                continue
            for i in range(seg):
                j = (i + 1) % seg
                if len(a) == 1:
                    bm.faces.new((a[0], b[j], b[i]))
                elif len(b) == 1:
                    bm.faces.new((a[i], a[j], b[0]))
                else:
                    bm.faces.new((a[i], a[j], b[j], b[i]))
        verts = [v for ring in rings for v in ring]
        m = Matrix.Translation(Vector(c)) @ (rot if rot is not None else Matrix.Identity(4))
        bmesh.ops.transform(bm, matrix=m, verts=verts)
        return verts

    def tube(self, pts, radius, sides=6, caps=True):
        """Closed tube along a polyline (radius may be a number or per-point list)."""
        bm = self.bm
        pts = [Vector(p) for p in pts]
        n = len(pts)
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * n
        rings = []
        prev_side = None
        for i, p in enumerate(pts):
            if i == 0:
                t = pts[1] - pts[0]
            elif i == n - 1:
                t = pts[-1] - pts[-2]
            else:
                t = pts[i + 1] - pts[i - 1]
            t.normalize()
            if prev_side is None:
                ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
                side = t.cross(ref).normalized()
            else:
                side = (prev_side - t * prev_side.dot(t)).normalized()
            up = side.cross(t).normalized()
            prev_side = side
            rings.append([bm.verts.new(p + (side * math.cos(TAU * k / sides) + up * math.sin(TAU * k / sides)) * radii[i]) for k in range(sides)])
        faces = []
        for a, b in zip(rings, rings[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                faces.append(bm.faces.new((a[k], a[j], b[j], b[k])))
        if caps:
            c0 = bm.verts.new(pts[0])
            c1 = bm.verts.new(pts[-1])
            for k in range(sides):
                j = (k + 1) % sides
                faces.append(bm.faces.new((c0, rings[0][j], rings[0][k])))
                faces.append(bm.faces.new((c1, rings[-1][k], rings[-1][j])))
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        return [v for r in rings for v in r]

    def loop_tube(self, pts, radius, sides=8):
        """Closed ring tube following a closed polyline (no caps)."""
        bm = self.bm
        pts = [Vector(p) for p in pts]
        n = len(pts)
        rings = []
        for i in range(n):
            t = (pts[(i + 1) % n] - pts[i - 1]).normalized()
            ref = Vector((0, 1, 0)) if abs(t.y) < 0.9 else Vector((1, 0, 0))
            side = t.cross(ref).normalized()
            up = side.cross(t).normalized()
            rings.append([bm.verts.new(pts[i] + (side * math.cos(TAU * k / sides) + up * math.sin(TAU * k / sides)) * radius) for k in range(sides)])
        faces = []
        for i in range(n):
            a, b = rings[i], rings[(i + 1) % n]
            for k in range(sides):
                j = (k + 1) % sides
                faces.append(bm.faces.new((a[k], a[j], b[j], b[k])))
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        return [v for r in rings for v in r]

    def torus(self, c, R, r, useg=24, vseg=10, axis="Y", deform=None):
        """Closed torus. axis = ring axis. deform(u, v, p) -> new point."""
        bm = self.bm
        grid = []
        for i in range(useg):
            u = TAU * i / useg
            row = []
            for j in range(vseg):
                v = TAU * j / vseg
                d = Vector((math.cos(u), math.sin(u), 0))
                p = d * (R + r * math.cos(v)) + Vector((0, 0, r * math.sin(v)))
                if deform:
                    p = deform(u, v, p)
                row.append(p)
            grid.append(row)
        if axis == "Y":
            rot = Matrix.Rotation(math.pi / 2, 4, "X")
        elif axis == "X":
            rot = Matrix.Rotation(math.pi / 2, 4, "Y")
        else:
            rot = Matrix.Identity(4)
        m = Matrix.Translation(Vector(c)) @ rot
        vs = [[bm.verts.new(m @ p) for p in row] for row in grid]
        faces = []
        for i in range(useg):
            for j in range(vseg):
                a, b = vs[i][j], vs[(i + 1) % useg][j]
                cc, d = vs[(i + 1) % useg][(j + 1) % vseg], vs[i][(j + 1) % vseg]
                faces.append(bm.faces.new((a, b, cc, d)))
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        return [v for row in vs for v in row]

    def box(self, c, size, bevel=0.0, seg=1):
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation(Vector(c)) @ Matrix.Diagonal((size[0], size[1], size[2], 1.0)), verts=verts)
        if bevel > 0:
            edges = list({e for v in verts for e in v.link_edges})
            bmesh.ops.bevel(self.bm, geom=edges + verts, offset=bevel, segments=seg, affect="EDGES", profile=0.5)
        return verts

    def bvh(self):
        return BVHTree.FromBMesh(self.bm)

    def all_verts(self):
        return list(self.bm.verts)


def flatten_bottom(verts, zcut, k=0.12):
    """Squash everything below zcut so the squishy sits on a soft flat base."""
    for v in verts:
        if v.co.z < zcut:
            v.co.z = zcut - (zcut - v.co.z) * k


def merged_bvh(*pieces):
    bm = bmesh.new()
    for p in pieces:
        tmp = bpy.data.meshes.new("_tmp")
        p.bm.to_mesh(tmp)
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    t = BVHTree.FromBMesh(bm)
    bm.free()
    return t


def hit_front(bvh, x, z, y0=-20.0):
    loc, nor, _, _ = bvh.ray_cast(Vector((x, y0, z)), Vector((0, 1, 0)))
    return loc, nor


def hit_dir(bvh, origin, direction):
    loc, nor, _, _ = bvh.ray_cast(Vector(origin), Vector(direction).normalized())
    return loc, nor


def hit_top(bvh, x, y, z0=20.0):
    loc, nor, _, _ = bvh.ray_cast(Vector((x, y, z0)), Vector((0, 0, -1)))
    return loc, nor


def on_surface(piece, loc, nor, radii, lift=0.0, spin=0.0, seg=8, rings=5):
    """Flattened ellipsoid sitting on a surface. radii = (width, thickness, height);
    its thin axis (local Y) is aligned with the surface normal."""
    if loc is None:
        return []
    q = nor.to_track_quat("-Y", "Z")
    rot = q.to_matrix().to_4x4() @ Matrix.Rotation(spin, 4, "Y")
    return piece.sphere(loc + nor * lift, radii, seg=seg, rings=rings, rot=rot)


def surface_arc(bvh, piece, cx, cz, w, h, radius=0.022, n=7, lift=0.012, up=False):
    """Little mouth/brow curve drawn on the front surface (U shape; up=True → ∩)."""
    pts = []
    for i in range(n):
        t = i / (n - 1)
        x = cx + (t - 0.5) * w
        z = cz + (h * math.sin(math.pi * t) if up else -h * math.sin(math.pi * t))
        loc, nor = hit_front(bvh, x, z)
        if loc is not None:
            pts.append(loc + nor * lift)
    if len(pts) >= 2:
        piece.tube(pts, radius, sides=5)


def kawaii_face(bvh, dark, white, blush, cx, ez, dx, es, mouth="smile", mz=None, bdx=None, bz=None, highlight=True):
    """Eyes + highlights + blush + mouth on the front surface."""
    for sx in (-1, 1):
        loc, nor = hit_front(bvh, cx + sx * dx, ez)
        on_surface(dark, loc, nor, (es * 0.78, es * 0.42, es), lift=es * 0.12)
        if highlight and white is not None:
            l2, n2 = hit_front(bvh, cx + sx * dx + es * 0.28, ez + es * 0.38)
            on_surface(white, l2, n2, (es * 0.3, es * 0.2, es * 0.3), lift=es * 0.42, seg=8, rings=5)
    if blush is not None:
        bd = bdx if bdx is not None else dx * 1.75
        bzz = bz if bz is not None else ez - es * 1.25
        for sx in (-1, 1):
            loc, nor = hit_front(bvh, cx + sx * bd, bzz)
            on_surface(blush, loc, nor, (es * 1.25, es * 0.22, es * 0.7), lift=es * 0.04, seg=10, rings=5)
    mzz = mz if mz is not None else ez - es * 1.35
    if mouth == "smile":
        surface_arc(bvh, dark, cx, mzz, es * 1.3, es * 0.45, radius=es * 0.17)
    elif mouth == "w":
        surface_arc(bvh, dark, cx - es * 0.38, mzz, es * 0.76, es * 0.38, radius=es * 0.15, n=6)
        surface_arc(bvh, dark, cx + es * 0.38, mzz, es * 0.76, es * 0.38, radius=es * 0.15, n=6)
    elif mouth == "o":
        loc, nor = hit_front(bvh, cx, mzz)
        on_surface(dark, loc, nor, (es * 0.32, es * 0.25, es * 0.38), lift=es * 0.05, seg=8, rings=5)


# ----------------------------------------------------------------------------
# model registry
# ----------------------------------------------------------------------------
MODELS = {}


def model(name, kind, extent=None):
    def wrap(fn):
        MODELS[name] = (kind, extent, fn)
        return fn
    return wrap


# ============================================================================
# SQUISHIES (front = -Y). Cute faces are baked in as Detail parts (eyes, blush,
# mouth). Body pieces get the player's colour in game; the colour here is the
# default look (café display, plush shelf, shop previews).
# Each function returns (pieces, meta) where meta gives the face anchor:
#   eye_z  = height of the eye line, face_w = width of the face area,
#   no_mouth = beak in the way (birds) → smile skipped when baking the face
# ============================================================================
def blob_outline(body, outline_fn, depth, seg=40, rings=9, flat=0.0):
    """Puffy flat shape: a sphere whose front outline follows outline_fn(angle)
    (angle measured from straight up, clockwise as seen from the front)."""
    v = body.sphere((0, 0, 0), (1, 1, 1), seg=seg, rings=rings, rot=Matrix.Rotation(math.pi / 2, 4, "X"))
    for vv in v:
        x, y, z = vv.co
        a = math.atan2(x, z)
        planar = math.hypot(x, z)
        R = outline_fn(a)
        vv.co.x = math.sin(a) * R * planar
        vv.co.z = math.cos(a) * R * planar
        yy = y if flat <= 0 else math.copysign(abs(y) ** (1 - flat), y)
        vv.co.y = yy * depth * (0.55 + 0.45 * (1 - planar))
    return v


def polar_table(points, center):
    tbl = []
    for (x, z) in points:
        tbl.append((math.atan2(x - center[0], z - center[1]), math.hypot(x - center[0], z - center[1])))
    tbl.sort()
    return tbl


def lift_to_ground(pieces):
    zmin = min(v.co.z for p in pieces for v in p.bm.verts)
    for p in pieces:
        for v in p.bm.verts:
            v.co.z -= zmin
    return -zmin


def bake_face(pieces, meta):
    """Attach a soft kawaii face to Body pieces using meta eye anchors."""
    if not meta or meta.get("skip_face"):
        return pieces
    body = [p for p in pieces if p.role == "Body"]
    if not body:
        return pieces
    bvh = merged_bvh(*body)
    dark = Piece("Detail", "face", DARK)
    white = Piece("Detail", "highlight", WHITE)
    blush = None if meta.get("skip_blush") else Piece("Detail", "blush", BLUSH)
    ez = meta.get("eye_z", 0.8)
    fw = meta.get("face_w", 1.2)
    dx = min(0.38, max(0.18, fw * 0.22))
    es = min(0.15, max(0.09, fw * 0.095))
    mouth = "none" if meta.get("no_mouth") else meta.get("mouth", "smile")
    kawaii_face(bvh, dark, white, blush, 0.0, ez, dx, es, mouth=mouth)
    out = list(pieces)
    for p in (dark, white, blush):
        if len(p.bm.verts) > 0:
            out.append(p)
    return out


@model("bear", "squishy", 1.9)
def m_bear():
    body = Piece("Body", "body", "E59A62")
    v = body.sphere((0, 0, 0.82), (1.0, 0.86, 0.82), seg=18, rings=10)
    for sx in (-1, 1):
        v += body.sphere((sx * 0.66, 0.05, 1.45), (0.33, 0.27, 0.32), seg=10, rings=6)
    flatten_bottom(v, 0.1)
    inner = Piece("Detail", "innerear", "FFC2A8")
    bv = body.bvh()
    for sx in (-1, 1):
        loc, nor = hit_front(bv, sx * 0.66, 1.47)
        on_surface(inner, loc, nor, (0.17, 0.07, 0.16), lift=0.0)
    return [body, inner], {"eye_z": 0.92, "face_w": 1.5}


@model("mochi", "squishy", 1.9)
def m_mochi():
    # Soft rice-cake: squat, gently dimpled on top, slightly wider than tall.
    body = Piece("Body", "body", "FFB8D6")
    v = body.sphere((0, 0, 0.58), (1.02, 0.98, 0.58), seg=20, rings=12)
    for vv in v:
        # Soft top dimple (classic mochi) and a tiny side swell so it isn't a plain ellipsoid.
        t = max(0.0, (vv.co.z - 0.45) / 0.5)
        r2 = (vv.co.x * vv.co.x + vv.co.y * vv.co.y)
        vv.co.z -= 0.1 * t * t * math.exp(-r2 * 2.2)
        vv.co.x *= 1.0 + 0.04 * (1.0 - t)
        vv.co.y *= 1.0 + 0.04 * (1.0 - t)
    flatten_bottom(v, 0.14, 0.1)
    return [body], {"eye_z": 0.68, "face_w": 1.45}


@model("bean", "squishy", 1.9)
def m_bean():
    body = Piece("Body", "body", "FF6FA8")
    v = body.sphere((0, 0, 0.55), (1.0, 0.58, 0.52), seg=18, rings=10)
    for vv in v:
        x = vv.co.x
        vv.co.z += 0.22 * (x / 1.0) ** 2
        if vv.co.z > 0.85:
            vv.co.z -= 0.08 * math.exp(-(x / 0.35) ** 2)
    flatten_bottom(v, 0.1)
    return [body], {"eye_z": 0.62, "face_w": 1.2}


def _heart_radius_table(n=180):
    pts = []
    for i in range(n):
        t = TAU * i / n
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x, y))
    cy = sum(p[1] for p in pts) / n
    tbl = [(math.atan2(x, y - cy), math.hypot(x, y - cy)) for x, y in pts]
    tbl.sort()
    return tbl


_HEART = _heart_radius_table()


def _interp_polar(tbl, a):
    a = (a + math.pi) % TAU - math.pi
    for i in range(len(tbl)):
        a0, r0 = tbl[i - 1]
        a1, r1 = tbl[i]
        if i == 0:
            a0 -= TAU
        if a0 <= a <= a1:
            t = (a - a0) / max(1e-6, a1 - a0)
            return r0 + (r1 - r0) * t
    return tbl[0][1]


@model("heart", "squishy", 1.9)
def m_heart():
    body = Piece("Body", "body", "FF4F8B")
    rmax = max(r for _, r in _HEART)
    blob_outline(body, lambda a: _interp_polar(_HEART, a) / rmax, 0.48, seg=32)
    cz = lift_to_ground([body])
    return [body], {"eye_z": cz + 0.18, "face_w": 1.0}


@model("strawberry", "squishy", 1.9)
def m_strawberry():
    body = Piece("Body", "body", "FF3D5E")
    v = body.sphere((0, 0, 0.85), (0.82, 0.82, 0.86), seg=18, rings=10)
    for vv in v:
        t = (vv.co.z - 0.85) / 0.86
        s = 0.55 + 0.45 * (0.5 + 0.5 * math.sin(max(-1, min(1, t)) * math.pi / 2)) ** 0.7
        vv.co.x *= s
        vv.co.y *= s
    flatten_bottom(v, 0.08, 0.2)
    seeds = Piece("Detail", "seeds", "FFE066")
    leaves = Piece("Detail", "leaves", "5DBB4C")
    bv = body.bvh()
    for ring in range(5):
        z = 0.35 + ring * 0.26
        n = 7 if ring % 2 == 0 else 8
        for i in range(n):
            a = TAU * (i + (0.5 if ring % 2 else 0)) / n
            d = Vector((math.cos(a), math.sin(a), 0))
            if d.y < -0.55 and 0.5 < z < 1.2:
                continue
            loc, nor = hit_dir(bv, (d.x * 4, d.y * 4, z), (-d.x, -d.y, 0))
            on_surface(seeds, loc, nor, (0.045, 0.03, 0.07), lift=0.0, seg=4, rings=3)
    top = max(vv.co.z for vv in v)
    for i in range(6):
        a = TAU * i / 6
        c = Vector((math.cos(a) * 0.28, math.sin(a) * 0.28, top - 0.04))
        rot = Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(0.35, 4, "Y")
        leaves.sphere(c, (0.3, 0.13, 0.05), seg=10, rings=5, rot=rot)
    leaves.tube([(0, 0, top - 0.05), (0, 0.02, top + 0.16), (0.04, 0.05, top + 0.22)], 0.045, sides=6)
    return [body, seeds, leaves], {"eye_z": 0.95, "face_w": 1.1}


def _star_r(a, inner=0.52, outer=1.0, sharp=1.4):
    c = 0.5 + 0.5 * math.cos(5 * a)
    return inner + (outer - inner) * c ** sharp


@model("star", "squishy", 1.9)
def m_star():
    body = Piece("Body", "body", "FFC928")
    blob_outline(body, _star_r, 0.42, seg=40)
    cz = lift_to_ground([body])
    return [body], {"eye_z": cz + 0.12, "face_w": 0.75}


@model("birdie", "squishy", 1.9)
def m_birdie():
    body = Piece("Body", "body", "6EC3FF")
    v = body.sphere((0, 0, 0.82), (0.86, 0.8, 0.8), seg=18, rings=10)
    v += body.sphere((0, 0.72, 1.0), (0.24, 0.36, 0.12), seg=10, rings=6, rot=Matrix.Rotation(-0.5, 4, "X"))
    for sx in (-1, 1):
        v += body.sphere((sx * 0.8, 0.08, 0.78), (0.12, 0.4, 0.28), seg=10, rings=6, rot=Matrix.Rotation(sx * 0.25, 4, "Y"))
    flatten_bottom(v, 0.1)
    beak = Piece("Detail", "beak", ORANGE)
    bv = body.bvh()
    loc, nor = hit_front(bv, 0, 0.82)
    beak.lathe([(0.11, 0), (0.07, 0.08), (0, 0.17)], seg=8, c=loc - nor * 0.02, rot=nor.to_track_quat("Z", "Y").to_matrix().to_4x4())
    return [body, beak], {"eye_z": 0.98, "face_w": 1.25, "no_mouth": True}


@model("bunny", "squishy", 1.9)
def m_bunny():
    body = Piece("Body", "body", "FFA8D2")
    v = body.sphere((0, 0, 0.72), (0.92, 0.8, 0.72), seg=18, rings=10)
    ears = []
    for sx in (-1, 1):
        rot = Matrix.Rotation(sx * -0.2, 4, "Y")
        ears.append((sx * 0.34, 1.62))
        v += body.sphere((sx * 0.34, 0.06, 1.62), (0.22, 0.14, 0.58), seg=12, rings=8, rot=rot)
    flatten_bottom(v, 0.1)
    inner = Piece("Detail", "innerear", "FFE3F0")
    bv = body.bvh()
    for (x, z) in ears:
        loc, nor = hit_front(bv, x, z + 0.05)
        on_surface(inner, loc, nor, (0.1, 0.05, 0.38), lift=-0.01, spin=-x * 0.5)
    return [body, inner], {"eye_z": 0.82, "face_w": 1.3}


@model("cat", "squishy", 1.9)
def m_cat():
    body = Piece("Body", "body", "A98BFF")
    v = body.sphere((0, 0, 0.72), (0.98, 0.8, 0.72), seg=18, rings=10)
    for sx in (-1, 1):
        rot = Matrix.Rotation(sx * -0.32, 4, "Y")
        v += body.lathe([(0.3, 0), (0.2, 0.25), (0.06, 0.48), (0, 0.52)], seg=10, c=(sx * 0.58, 0.02, 1.08), rot=rot)
    flatten_bottom(v, 0.1)
    inner = Piece("Detail", "innerear", "FFC4D8")
    bv = body.bvh()
    for sx in (-1, 1):
        loc, nor = hit_front(bv, sx * 0.64, 1.3)
        on_surface(inner, loc, nor, (0.1, 0.05, 0.16), lift=-0.005, spin=sx * 0.3)
    return [body, inner], {"eye_z": 0.84, "face_w": 1.4}


@model("donut", "squishy", 1.9)
def m_donut():
    dough = Piece("Detail", "dough", "E3A15E")
    R, r, cz = 0.6, 0.36, 0.97
    dough.torus((0, 0, cz), R, r, useg=20, vseg=8, axis="Y")
    icing = Piece("Body", "icing", "FF6FAE")

    def wavy(u, v, p):
        cover = math.sin(v) + 0.25 + 0.18 * math.sin(6 * u)
        rr = r + 0.045 if cover > 0 else r - 0.04
        d = Vector((math.cos(u), math.sin(u), 0))
        return d * (R + rr * math.cos(v)) + Vector((0, 0, rr * math.sin(v)))

    icing.torus((0, 0, cz), R, r, useg=22, vseg=10, axis="Y", deform=wavy)
    sprA, sprB, sprC = Piece("Detail", "sprinkles1", "FFFFFF"), Piece("Detail", "sprinkles2", "4FC3FF"), Piece("Detail", "sprinkles3", "FFE14D")
    bv = icing.bvh()
    import random
    rng = random.Random(4)
    for i in range(24):
        u = TAU * i / 24 + rng.uniform(-0.1, 0.1)
        if math.sin(u) < -0.5:
            continue                       # lower front stays clear for a face
        rad = R + rng.uniform(-0.18, 0.18)
        x, z = math.cos(u) * rad, cz + math.sin(u) * rad
        loc, nor = hit_front(bv, x, z)
        if loc is None:
            continue
        a = rng.uniform(0, math.pi)
        side = nor.cross(Vector((0, 0, 1))).normalized() if abs(nor.z) < 0.9 else Vector((1, 0, 0))
        up = nor.cross(side).normalized()
        dvec = side * math.cos(a) + up * math.sin(a)
        p = loc + nor * 0.02
        (sprA, sprB, sprC)[i % 3].tube([p - dvec * 0.06, p + dvec * 0.06], 0.022, sides=5)
    return [dough, icing, sprA, sprB, sprC], {"eye_z": cz - R + 0.04, "face_w": 0.85}


@model("cloud", "squishy", 1.9)
def m_cloud():
    body = Piece("Body", "body", "8FCFFF")
    v = []
    for (c, r) in [((0, 0, 0.72), 0.64), ((-0.66, 0.02, 0.55), 0.48), ((0.66, 0.02, 0.55), 0.48), ((-0.3, 0.05, 1.12), 0.44), ((0.34, 0.05, 1.06), 0.46)]:
        v += body.sphere(c, (r, r * 0.78, r), seg=14, rings=8)
    flatten_bottom(v, 0.14)
    return [body], {"eye_z": 0.8, "face_w": 1.1}


@model("chick", "squishy", 1.9)
def m_chick():
    body = Piece("Body", "body", "FFD23F")
    v = body.sphere((0, 0, 0.8), (0.84, 0.8, 0.8), seg=18, rings=10)
    for (dx, tilt) in [(-0.1, 0.35), (0.0, 0.0), (0.1, -0.35)]:
        v += body.sphere((dx, 0.0, 1.62), (0.06, 0.06, 0.16), seg=8, rings=5, rot=Matrix.Rotation(tilt, 4, "Y"))
    for sx in (-1, 1):
        v += body.sphere((sx * 0.8, 0.1, 0.72), (0.1, 0.32, 0.24), seg=10, rings=6, rot=Matrix.Rotation(sx * 0.35, 4, "Y"))
    flatten_bottom(v, 0.1)
    orange = Piece("Detail", "beak", "FF9A3C")
    bv = body.bvh()
    loc, nor = hit_front(bv, 0, 0.8)
    orange.lathe([(0.1, 0), (0.07, 0.06), (0, 0.13)], seg=8, c=loc - nor * 0.02, rot=nor.to_track_quat("Z", "Y").to_matrix().to_4x4())
    for sx in (-1, 1):
        orange.sphere((sx * 0.26, -0.55, 0.07), (0.13, 0.17, 0.07), seg=10, rings=5)
    return [body, orange], {"eye_z": 0.98, "face_w": 1.2, "no_mouth": True}


@model("seal", "squishy", 1.9)
def m_seal():
    body = Piece("Body", "body", "9FD6F2")
    v = body.sphere((0, 0.15, 0.5), (0.66, 0.72, 0.5), seg=18, rings=10)
    v += body.sphere((0, -0.42, 0.82), (0.56, 0.52, 0.52), seg=16, rings=10)
    for sx in (-1, 1):
        v += body.sphere((sx * 0.62, -0.15, 0.22), (0.3, 0.16, 0.08), seg=10, rings=5, rot=Matrix.Rotation(sx * 0.5, 4, "Z"))
        v += body.sphere((sx * 0.2, 0.86, 0.12), (0.22, 0.26, 0.07), seg=10, rings=5, rot=Matrix.Rotation(sx * -0.4, 4, "Z"))
    flatten_bottom(v, 0.08)
    return [body], {"eye_z": 0.92, "face_w": 0.85}


@model("dango", "squishy", 1.9)
def m_dango():
    top, mid, bot = Piece("Body", "ball1", "FF8FB3"), Piece("Body", "ball2", "FFF4E6"), Piece("Body", "ball3", "8FD16A")
    for p, z in ((bot, 0.42), (mid, 1.16), (top, 1.9)):
        p.sphere((0, 0, z), (0.44, 0.44, 0.41), seg=16, rings=10)
    flatten_bottom(bot.all_verts(), 0.08)
    stick = Piece("Detail", "stick", "E2C397", "Wood")
    stick.lathe([(0, 0.6), (0.055, 0.6), (0.055, 2.55), (0.04, 2.6), (0, 2.61)], seg=8)
    return [top, mid, bot, stick], {"eye_z": 1.2, "face_w": 0.75}


@model("paw", "squishy", 1.9)
def m_paw():
    body = Piece("Body", "body", "FFB98C")
    v = body.sphere((0, 0, 0.6), (1.0, 0.86, 0.66), seg=18, rings=10)
    flatten_bottom(v, 0.12)
    pads = Piece("Detail", "pads", "FF7AA2")
    bv = body.bvh()
    loc, nor = hit_top(bv, 0, 0.12)
    on_surface(pads, loc, nor, (0.34, 0.07, 0.28), lift=0.0, seg=10, rings=5)
    for (x, y) in [(-0.48, -0.32), (-0.18, -0.52), (0.18, -0.52), (0.48, -0.32)]:
        loc, nor = hit_top(bv, x, y)
        on_surface(pads, loc, nor, (0.13, 0.06, 0.14), lift=0.0, seg=10, rings=5)
    return [body, pads], {"eye_z": 0.58, "face_w": 1.3}


@model("sakura", "squishy", 1.9)
def m_sakura():
    body = Piece("Body", "body", "FF8FBE")

    def petal_r(a):
        k = ((a + math.pi / 5) * 5 / TAU) % 1.0
        lobe = math.sin(math.pi * k) ** 0.55
        notch = 0.16 * math.exp(-((k - 0.5) / 0.07) ** 2)
        return 0.42 + 0.58 * lobe - notch

    blob_outline(body, petal_r, 0.34, seg=50)
    cz = lift_to_ground([body])
    stamen = Piece("Detail", "stamens", "E0457A")
    bv = body.bvh()
    for i in range(10):
        a = TAU * i / 10
        loc, nor = hit_front(bv, math.sin(a) * 0.5, cz + math.cos(a) * 0.5)
        on_surface(stamen, loc, nor, (0.045, 0.04, 0.045), lift=0.01, seg=6, rings=4)
    return [body, stamen], {"eye_z": cz + 0.08, "face_w": 0.8}


@model("pudding", "squishy", 1.9)
def m_pudding():
    body = Piece("Body", "custard", "FFD45C")
    body.lathe([(0, 0), (0.82, 0), (0.88, 0.05), (0.86, 0.14), (0.78, 0.5), (0.7, 0.86), (0.66, 1.0), (0.6, 1.07), (0.4, 1.1), (0, 1.11)], seg=20)
    caramel = Piece("Detail", "caramel", "A45424")
    caramel.lathe([(0, 1.06), (0.66, 1.06), (0.7, 1.1), (0.66, 1.16), (0.45, 1.19), (0, 1.2)], seg=20)

    def wall_r(z):
        prof = [(0.5, 0.78), (0.86, 0.7), (1.0, 0.66), (1.07, 0.6)]
        for (z0, r0), (z1, r1) in zip(prof, prof[1:]):
            if z0 <= z <= z1:
                return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        return 0.78 if z < 0.5 else 0.6

    for i in range(8):
        a = TAU * i / 8 + 0.2
        d = Vector((math.cos(a), math.sin(a), 0))
        if d.y < -0.7:
            continue
        ln = 0.28 + 0.22 * ((i * 37) % 5) / 4
        pts, rads = [], []
        for k in range(5):
            z = 1.1 - ln * k / 4
            pts.append(d * (wall_r(z) + 0.025) + Vector((0, 0, z)))
            rads.append(0.06 - 0.025 * k / 4)
        caramel.tube(pts, rads, sides=6)
        caramel.sphere(pts[-1], (0.04, 0.04, 0.05), seg=8, rings=5)
    cherry = Piece("Detail", "cherry", "E8273F")
    cherry.sphere((0, 0, 1.33), (0.16, 0.16, 0.15), seg=12, rings=8)
    stem = Piece("Detail", "stem", "5E9E3A")
    stem.tube([(0, 0, 1.44), (0.03, 0.02, 1.56), (0.09, 0.05, 1.63)], 0.022, sides=5)
    return [body, caramel, cherry, stem], {"eye_z": 0.62, "face_w": 1.15}


@model("teddy", "squishy", 1.9)
def m_teddy():
    body = Piece("Body", "body", "C27A45")
    v = body.sphere((0, 0, 0.62), (0.62, 0.52, 0.6), seg=14, rings=8)
    v += body.sphere((0, -0.04, 1.42), (0.6, 0.52, 0.54), seg=16, rings=10)
    for sx in (-1, 1):
        v += body.sphere((sx * 0.46, 0.02, 1.86), (0.19, 0.15, 0.18), seg=8, rings=5)
        v += body.sphere((sx * 0.5, -0.2, 0.78), (0.16, 0.16, 0.34), seg=10, rings=6, rot=Matrix.Rotation(sx * 0.7, 4, "Y") @ Matrix.Rotation(-0.6, 4, "X"))
        v += body.sphere((sx * 0.32, -0.36, 0.2), (0.22, 0.34, 0.2), seg=8, rings=6)
    flatten_bottom(v, 0.06)
    cream = Piece("Detail", "cream", "FFE3C4")
    bv = body.bvh()
    loc, nor = hit_front(bv, 0, 0.62)
    on_surface(cream, loc, nor, (0.26, 0.05, 0.24), lift=-0.01, seg=10, rings=5)
    for sx in (-1, 1):
        loc, nor = hit_front(bv, sx * 0.32, 0.2)
        on_surface(cream, loc, nor, (0.13, 0.05, 0.12), lift=0.0, seg=10, rings=5)
        loc, nor = hit_front(bv, sx * 0.46, 1.87)
        on_surface(cream, loc, nor, (0.1, 0.05, 0.09), lift=-0.01, seg=8, rings=5)
    return [body, cream], {"eye_z": 1.5, "face_w": 0.9}


# --- real-world favourites --------------------------------------------------
def superellipsoid(piece, c, r, p=3.0, seg=20, rings=12):
    """Rounded box (p=2 → ellipsoid, higher p → boxier)."""
    v = piece.sphere((0, 0, 0), (1, 1, 1), seg=seg, rings=rings)
    e = 2.0 / p
    for vv in v:
        x, y, z = vv.co
        vv.co = Vector((math.copysign(abs(x) ** e, x) * r[0] + c[0], math.copysign(abs(y) ** e, y) * r[1] + c[1], math.copysign(abs(z) ** e, z) * r[2] + c[2]))
    return v


@model("butter", "squishy", 1.9)
def m_butter():
    body = Piece("Body", "butter", "FFDD55")
    v = superellipsoid(body, (0, 0, 0.42), (0.95, 0.5, 0.42), p=3.2, seg=22, rings=12)
    flatten_bottom(v, 0.05, 0.3)
    pat = Piece("Detail", "pat", "FFF1A8")
    superellipsoid(pat, (0.38, 0.05, 0.86), (0.24, 0.18, 0.06), p=2.6, seg=12, rings=6)
    return [body, pat], {"eye_z": 0.46, "face_w": 1.3}


@model("gooball", "squishy", 1.9)
def m_gooball():
    # Squashy droplet: wider base, soft peak, faint surface ripple (still one Body mesh).
    body = Piece("Body", "ball", "FF4FA3")
    v = body.sphere((0, 0, 0.82), (0.98, 0.96, 0.88), seg=22, rings=14)
    for vv in v:
        h = max(0.0, min(1.0, vv.co.z / 1.7))
        # Settle into a goo puddle silhouette while keeping a round readable face zone.
        widen = 1.08 - 0.18 * h
        vv.co.x *= widen
        vv.co.y *= widen
        vv.co.z *= 0.92 + 0.14 * (1.0 - h)
        a = math.atan2(vv.co.y, vv.co.x)
        vv.co += Vector((math.cos(a), math.sin(a), 0)) * (0.03 * math.sin(3 * a + h * 4) * (1.0 - h))
    flatten_bottom(v, 0.1, 0.12)
    return [body], {"eye_z": 0.95, "face_w": 1.3}


@model("banana", "squishy", 1.9)
def m_banana():
    body = Piece("Body", "banana", "FFDC2E")
    pts, rads = [], []
    n = 13
    for i in range(n):
        t = i / (n - 1)
        x = -0.95 + 1.9 * t
        z = 0.36 + 0.42 * (x / 0.95) ** 2
        pts.append((x, 0, z))
        rads.append(0.14 + 0.22 * math.sin(math.pi * t) ** 0.7)
    body.tube(pts, rads, sides=10)
    ends = Piece("Detail", "ends", "6B4A2B")
    ends.tube([(0.93, 0, 0.76), (1.0, 0, 0.86), (1.03, 0, 0.98)], [0.09, 0.075, 0.07], sides=7)
    ends.sphere((-0.97, 0, 0.8), (0.06, 0.06, 0.06), seg=8, rings=5)
    return [body, ends], {"eye_z": 0.44, "face_w": 0.95}


@model("chocolate", "squishy", 1.9)
def m_chocolate():
    wrap = Piece("Body", "wrapper", "FF5E8E")
    v = superellipsoid(wrap, (0, 0, 0.58), (0.62, 0.24, 0.58), p=4.0, seg=20, rings=12)
    flatten_bottom(v, 0.04, 0.3)
    foil = Piece("Detail", "foil", "D9DDE6", "Foil")
    for i in range(10):
        x = -0.56 + i * 0.124
        foil.sphere((x, 0, 1.16), (0.075, 0.25, 0.07 + 0.03 * (i % 2)), seg=8, rings=5)
    choc = Piece("Detail", "chocolate", "6B3A22")
    superellipsoid(choc, (0, 0, 1.36), (0.56, 0.2, 0.26), p=4.0, seg=16, rings=8)
    for col in range(3):
        for row in range(2):
            if col == 2 and row == 1:
                continue                   # a bite taken out ♡
            superellipsoid(choc, (-0.37 + col * 0.37, -0.07, 1.27 + row * 0.27), (0.15, 0.17, 0.11), p=3.0, seg=10, rings=6)
    return [wrap, foil, choc], {"eye_z": 0.62, "face_w": 1.0}


_TOAST_OUTLINE = [(0.0, 0.0), (0.6, 0.0), (0.74, 0.06), (0.78, 0.2), (0.78, 0.95), (0.86, 1.08), (0.98, 1.28), (0.98, 1.5), (0.86, 1.7), (0.6, 1.84), (0.3, 1.9), (0.0, 1.92)]


def _mirror(points):
    right = list(points)
    left = [(-x, z) for (x, z) in reversed(points) if x > 0]
    return right + left


_TOAST = polar_table(_mirror(_TOAST_OUTLINE), (0.0, 0.98))


@model("toast", "squishy", 1.9)
def m_toast():
    body = Piece("Body", "crumb", "FFE2A6")
    rmax = max(r for _, r in _TOAST)
    blob_outline(body, lambda a: _interp_polar(_TOAST, a) / rmax * 0.97, 0.3, seg=44, rings=9, flat=0.5)
    crust = Piece("Detail", "crust", "C9772F")
    pts = []
    for i in range(44):
        a = TAU * i / 44
        R = _interp_polar(_TOAST, a) / rmax * 1.0
        pts.append((math.sin(a) * R, 0, math.cos(a) * R))
    crust.loop_tube(pts, 0.17, sides=8)
    cz = lift_to_ground([body, crust])
    return [body, crust], {"eye_z": cz + 0.1, "face_w": 1.1}


@model("peach", "squishy", 1.9)
def m_peach():
    body = Piece("Body", "peach", "FF9A7A")
    v = body.sphere((0, 0, 0.86), (0.9, 0.86, 0.86), seg=20, rings=12)
    for vv in v:
        x, y, z = vv.co
        a = math.atan2(y, x)                        # crease on the right side
        vv.co -= Vector((math.cos(a), math.sin(a), 0)) * 0.07 * math.exp(-((a - 0.0) / 0.22) ** 2) * max(0.0, 1 - abs(z - 0.86) / 0.9)
        if z > 1.55:
            vv.co.z -= 0.08 * math.exp(-(math.hypot(x, y) / 0.25) ** 2)
    flatten_bottom(v, 0.12)
    leaf = Piece("Detail", "leaf", "62B84A")
    top = max(vv.co.z for vv in v)
    leaf.sphere((0.22, 0.05, top + 0.02), (0.28, 0.12, 0.04), seg=10, rings=5, rot=Matrix.Rotation(0.4, 4, "Y"))
    stem = Piece("Detail", "stem", "7A5230")
    stem.tube([(0, 0, top - 0.08), (0.02, 0, top + 0.08)], 0.045, sides=6)
    return [body, leaf, stem], {"eye_z": 0.92, "face_w": 1.25}


_AVO_OUTLINE = [(0.0, 0.0), (0.45, 0.04), (0.74, 0.22), (0.86, 0.5), (0.84, 0.82), (0.72, 1.08), (0.6, 1.32), (0.52, 1.55), (0.38, 1.76), (0.18, 1.88), (0.0, 1.9)]
_AVO = polar_table(_mirror(_AVO_OUTLINE), (0.0, 0.85))


def _boolean_sphere_holes(piece, holes):
    """Punch real crater holes into a Piece via Blender boolean difference.
    holes = [(x, y, z, radius), ...] in the piece's local space."""
    mesh = bpy.data.meshes.new("_sd_bool_body")
    piece.bm.to_mesh(mesh)
    piece.bm.clear()
    ob = bpy.data.objects.new("_sd_bool_body", mesh)
    # Prefer an active scene; fall back to any scene.
    scene = bpy.context.scene
    if scene is None and bpy.data.scenes:
        scene = bpy.data.scenes[0]
    col = scene.collection if scene is not None else bpy.data.collections[0]
    col.objects.link(ob)
    cutters = []
    for i, (x, y, z, r) in enumerate(holes):
        cmesh = bpy.data.meshes.new("_sd_cut_%d" % i)
        cbm = bmesh.new()
        bmesh.ops.create_uvsphere(cbm, u_segments=14, v_segments=8, radius=r)
        cbm.to_mesh(cmesh)
        cbm.free()
        cut = bpy.data.objects.new("_sd_cut_%d" % i, cmesh)
        col.objects.link(cut)
        cut.location = (x, y, z)
        cutters.append(cut)
        mod = ob.modifiers.new("Bool%d" % i, "BOOLEAN")
        mod.operation = "DIFFERENCE"
        try:
            mod.solver = "EXACT"
        except Exception:
            pass
        mod.object = cut
        view = bpy.context.view_layer
        if view is not None:
            view.objects.active = ob
        try:
            bpy.ops.object.modifier_apply(modifier=mod.name)
        except Exception:
            # Fallback: leave modifier stack and convert evaluated mesh.
            pass
    # If any modifiers remain, evaluate them.
    if ob.modifiers:
        deps = bpy.context.evaluated_depsgraph_get()
        eval_ob = ob.evaluated_get(deps)
        mesh = bpy.data.meshes.new_from_object(eval_ob)
        old = ob.data
        ob.data = mesh
        bpy.data.meshes.remove(old)
        ob.modifiers.clear()
    piece.bm.from_mesh(ob.data)
    # Cleanup
    for cut in cutters:
        m = cut.data
        bpy.data.objects.remove(cut, do_unlink=True)
        if m and m.users == 0:
            bpy.data.meshes.remove(m)
    m = ob.data
    bpy.data.objects.remove(ob, do_unlink=True)
    if m and m.users == 0:
        bpy.data.meshes.remove(m)
    return list(piece.bm.verts)


@model("dumpling", "squishy", 1.9)
def m_dumpling():
    # Rainbow dumpling squishy ref: squat steamed bao + clear radial crown pleats.
    body = Piece("Body", "body", "FFF6E8")
    v = body.sphere((0, 0, 0.52), (1.05, 1.02, 0.58), seg=32, rings=18)
    n_pleats = 10
    for vv in v:
        x, y, z = vv.co.x, vv.co.y, vv.co.z
        r = math.hypot(x, y)
        a = math.atan2(y, x)
        # Deep radial dough ridges on the top half (the baozi read).
        if z > 0.48 and r > 0.04:
            fold = 0.5 + 0.5 * math.cos(n_pleats * a)
            h = max(0.0, min(1.0, (z - 0.48) / 0.6))
            if r > 1e-4:
                vv.co.x += (x / r) * (0.1 * (fold - 0.5) * h)
                vv.co.y += (y / r) * (0.1 * (fold - 0.5) * h)
            vv.co.z += 0.07 * fold * h
            gather = 0.32 * h * h
            if r > 1e-4:
                vv.co.x *= 1.0 - gather * 0.55
                vv.co.y *= 1.0 - gather * 0.55
            vv.co.z += gather * 0.12
        if y < 0 and z < 0.65:
            vv.co.y *= 0.92
    # Explicit soft ridge tubes so pleats read even at play size.
    for i in range(n_pleats):
        a = TAU * i / n_pleats
        pts, rads = [], []
        for t in (0.0, 0.35, 0.7, 1.0):
            rr = 0.72 * (1.0 - 0.75 * t)
            pts.append((math.sin(a) * rr, -math.cos(a) * rr * 0.95, 0.55 + 0.55 * t))
            rads.append(0.095 - 0.04 * t)
        v += body.tube(pts, rads, sides=7)
    v += body.sphere((0, 0, 1.18), (0.2, 0.2, 0.13), seg=10, rings=6)
    flatten_bottom(v, 0.1, 0.08)
    return [body], {"eye_z": 0.45, "face_w": 1.25, "mouth": "smile"}


@model("hamster", "squishy", 1.9)
def m_hamster():
    # Handmade mochi hamster ref: upright pear body, huge side cheeks, clasped paws.
    body = Piece("Body", "body", "FFF4EA")
    # Bottom-heavy pear (widest near base, tapers to head).
    v = body.sphere((0, 0.05, 0.62), (0.72, 0.7, 0.78), seg=24, rings=14)
    for vv in v:
        h = max(0.0, min(1.0, vv.co.z / 1.35))
        # Pear: fat bottom, narrower crown.
        vv.co.x *= 1.18 - 0.32 * h
        vv.co.y *= 1.12 - 0.22 * h
        vv.co.z *= 0.95 + 0.08 * h
    for sx in (-1, 1):
        # Massive side cheeks on the lower face (THE hamster read).
        v += body.sphere((sx * 0.62, -0.35, 0.72), (0.48, 0.42, 0.46), seg=16, rings=10)
        # Tiny round ears on top corners.
        v += body.sphere((sx * 0.28, 0.02, 1.38), (0.16, 0.12, 0.16), seg=10, rings=6)
        # Tiny feet nubs at the base.
        v += body.sphere((sx * 0.28, -0.35, 0.12), (0.16, 0.18, 0.1), seg=8, rings=5)
    # Clasped begging paws at chest center.
    v += body.sphere((-0.16, -0.55, 0.48), (0.14, 0.16, 0.12), seg=8, rings=5)
    v += body.sphere((0.16, -0.55, 0.48), (0.14, 0.16, 0.12), seg=8, rings=5)
    flatten_bottom(v, 0.08)
    # Tiny pink nose between the cheeks.
    nose = Piece("Detail", "nose", "FF8AA8")
    bv = body.bvh()
    loc, nor = hit_front(bv, 0, 0.78)
    on_surface(nose, loc, nor, (0.06, 0.045, 0.05), lift=0.02, seg=8, rings=5)
    # Wide face_w so baked blush lands on the cheek bulges (skip extra blush).
    return [body, nose], {"eye_z": 0.95, "face_w": 1.35, "mouth": "w"}


@model("axolotl", "squishy", 1.9)
def m_axolotl():
    # Blue axolotl squishy ref: upright bean + petal gill fans + stubby limbs + curved tail.
    body = Piece("Body", "body", "A8D8F0")
    # Upright cylinder/bean torso, slightly tapered toward base.
    v = body.sphere((0, 0, 0.7), (0.62, 0.58, 0.78), seg=22, rings=14)
    for vv in v:
        h = max(0.0, min(1.0, vv.co.z / 1.4))
        vv.co.x *= 0.92 + 0.18 * h  # wider head, narrower base
        vv.co.y *= 0.92 + 0.14 * h
    # Bulbous head overlay.
    v += body.sphere((0, -0.08, 1.05), (0.68, 0.58, 0.48), seg=18, rings=11)
    # Stubby front arms (inward-pointing nubs on chest).
    for sx in (-1, 1):
        v += body.sphere((sx * 0.28, -0.48, 0.55), (0.16, 0.2, 0.14), seg=8, rings=5)
        # Tiny feet at base.
        v += body.sphere((sx * 0.28, -0.32, 0.12), (0.18, 0.2, 0.1), seg=8, rings=5)
    # Curved stubby tail wrapping to the side.
    v += body.sphere((0.35, 0.45, 0.35), (0.22, 0.38, 0.2), seg=12, rings=7)
    flatten_bottom(v, 0.06)
    # Petal/fan gills: flat scalloped lobes (thin in depth) like the blue squishy ref.
    gills = Piece("Detail", "gills", "5AA8D8")
    for sx in (-1, 1):
        petals = [
            (sx * 0.82, -0.02, 1.38, 0.26, 0.07, 0.32, 0.65),  # upper
            (sx * 1.02, 0.08, 1.12, 0.34, 0.07, 0.26, 0.2),   # mid (longest out)
            (sx * 0.82, 0.02, 0.86, 0.26, 0.07, 0.24, -0.5),  # lower
        ]
        for (x, y, z, rx, ry, rz, tilt) in petals:
            rot = Matrix.Rotation(sx * tilt, 4, "Y") @ Matrix.Rotation(sx * 0.4, 4, "Z")
            gills.sphere((x, y, z), (rx, ry, rz), seg=12, rings=7, rot=rot)
            # Three soft scallops along the outer edge of each petal.
            for k, (dz, dr) in enumerate(((-0.12, 0.85), (0.0, 1.0), (0.12, 0.85))):
                gills.sphere(
                    (x + sx * rx * dr, y * 0.6, z + dz),
                    (0.11, 0.06, 0.11),
                    seg=8,
                    rings=5,
                )
    gills.sphere((0.45, 0.58, 0.5), (0.07, 0.3, 0.14), seg=10, rings=5)
    return [body, gills], {"eye_z": 1.05, "face_w": 1.1, "mouth": "w"}


@model("cheese", "squishy", 1.9)
def m_cheese():
    # Cheese cube squishy ref: rounded yellow cube + real crater holes of mixed sizes.
    body = Piece("Body", "body", "FFCC33")
    body.box((0, 0, 0.7), (1.55, 1.55, 1.55), bevel=0.28, seg=3)
    # Punch hemispherical craters on every face (pixel-perfect Swiss cube).
    half = 0.78
    holes = [
        # front (-Y)
        (-0.35, -half, 0.95, 0.28), (0.4, -half, 0.55, 0.22), (0.05, -half, 1.15, 0.16),
        (-0.15, -half, 0.4, 0.14), (0.45, -half, 1.05, 0.12),
        # back (+Y)
        (-0.3, half, 0.8, 0.24), (0.35, half, 1.1, 0.2), (0.0, half, 0.45, 0.16),
        # left (-X)
        (-half, -0.25, 0.9, 0.26), (-half, 0.3, 0.5, 0.18), (-half, 0.1, 1.2, 0.14),
        # right (+X)
        (half, 0.2, 0.7, 0.24), (half, -0.3, 1.15, 0.18), (half, 0.35, 0.4, 0.14),
        # top (+Z)
        (-0.3, -0.25, 1.45, 0.26), (0.35, 0.2, 1.45, 0.22), (0.05, -0.35, 1.45, 0.16),
        (0.4, -0.35, 1.45, 0.12), (-0.4, 0.35, 1.45, 0.14),
        # bottom-ish (shallow, keep sit-flat)
        (-0.25, 0.2, 0.05, 0.14), (0.3, -0.2, 0.05, 0.12),
    ]
    v = _boolean_sphere_holes(body, holes)
    flatten_bottom(v, 0.04, 0.05)
    return [body], {"eye_z": 0.85, "face_w": 1.0, "mouth": "smile"}


@model("capybara", "squishy", 1.9)
def m_capybara():
    # Capybara stress-ball ref: upright egg body + dark oval snout + dark ears/paws.
    body = Piece("Body", "body", "D4924A")
    # Vertical egg / bean (narrower crown, wider base).
    v = body.sphere((0, 0, 0.78), (0.72, 0.68, 0.9), seg=24, rings=14)
    for vv in v:
        h = max(0.0, min(1.0, vv.co.z / 1.55))
        vv.co.x *= 1.12 - 0.22 * h
        vv.co.y *= 1.08 - 0.16 * h
        if vv.co.y < 0:
            vv.co.y *= 0.9
    flatten_bottom(v, 0.08)
    # Dark chocolate accents (ears, snout, paws) — the capybara read.
    accent = Piece("Detail", "accent", "4A2814")
    for sx in (-1, 1):
        accent.sphere((sx * 0.32, 0.05, 1.55), (0.14, 0.12, 0.12), seg=8, rings=5)
        accent.sphere((sx * 0.22, -0.55, 0.7), (0.14, 0.16, 0.12), seg=8, rings=5)
        accent.sphere((sx * 0.28, -0.4, 0.14), (0.16, 0.18, 0.1), seg=8, rings=5)
    # Large dark oval snout patch (raised).
    accent.sphere((0, -0.62, 0.95), (0.4, 0.24, 0.34), seg=14, rings=8)
    # Tiny Y nose/mouth on the snout.
    nose = Piece("Detail", "nose", DARK)
    nose.sphere((0, -0.84, 1.0), (0.05, 0.04, 0.09), seg=6, rings=4)
    nose.sphere((-0.08, -0.84, 1.1), (0.05, 0.035, 0.045), seg=6, rings=4)
    nose.sphere((0.08, -0.84, 1.1), (0.05, 0.035, 0.045), seg=6, rings=4)
    return [body, accent, nose], {"eye_z": 1.22, "face_w": 0.95, "mouth": "none"}


@model("avocado", "squishy", 1.9)
def m_avocado():
    flesh = Piece("Body", "flesh", "B9E36C")
    rmax = max(r for _, r in _AVO)
    blob_outline(flesh, lambda a: _interp_polar(_AVO, a) / rmax * 0.93, 0.36, seg=44, rings=9)
    skin = Piece("Detail", "skin", "3F7A33")
    v = blob_outline(skin, lambda a: _interp_polar(_AVO, a) / rmax, 0.42, seg=44, rings=9)
    for vv in v:                                    # skin only behind / around the flesh
        if vv.co.y < 0:
            vv.co.y *= 0.25
        vv.co.y += 0.06
    pit = Piece("Detail", "pit", "8A4B22")
    cz = lift_to_ground([flesh, skin])
    pit.sphere((0, -0.2, cz - 0.28), (0.3, 0.18, 0.32), seg=14, rings=8)
    return [flesh, skin, pit], {"eye_z": cz + 0.3, "face_w": 0.9}


# ============================================================================
# TOOLS (in-game size; Key names are what the game code looks up)
# ============================================================================
@model("beaker", "tool")
def t_beaker():
    cup = Piece("Part", "Cup", "FBFBFD")
    out_r, in_r, h = 0.63, 0.56, 1.44
    cup.lathe([(0, 0), (out_r - 0.03, 0), (out_r, 0.03), (out_r, h - 0.04), (out_r + 0.02, h), (in_r, h), (in_r, 0.1), (0, 0.08)], seg=20)
    # pouring spout on +X
    for vv in cup.all_verts():
        if vv.co.z > h - 0.05 and vv.co.x > 0:
            a = math.atan2(vv.co.y, vv.co.x)
            k = math.exp(-(a / 0.35) ** 2)
            vv.co.x += 0.12 * k
            vv.co.z += 0.04 * k
    # handle on -X
    cup.tube([(-out_r + 0.02, 0, 1.15), (-out_r - 0.22, 0, 1.1), (-out_r - 0.26, 0, 0.7), (-out_r - 0.2, 0, 0.42), (-out_r + 0.02, 0, 0.38)], 0.06, sides=6)
    marks = Piece("Part", "Marks", PINK)
    for z in (0.45, 0.75, 1.05):
        pts = [(math.cos(a) * (out_r + 0.008), math.sin(a) * (out_r + 0.008), z) for a in [(-math.pi / 2) + (i - 2) * 0.13 for i in range(5)]]
        marks.tube(pts, 0.016, sides=4)
    return [cup, marks]


@model("bowl", "tool")
def t_bowl():
    outer = Piece("Part", "Outer", "F7B8CB")
    inner = Piece("Part", "Inner", "FFF6EE")
    outer.lathe([(0, 0.02), (0.5, 0.02), (0.55, 0), (0.62, 0.0), (0.66, 0.08), (0.92, 0.32), (1.1, 0.68), (1.16, 0.98), (1.13, 1.02)], seg=24)
    inner.lathe([(1.13, 1.02), (1.08, 1.03), (1.05, 0.95), (0.98, 0.58), (0.86, 0.26), (0.8, 0.2), (0, 0.19)], seg=24)
    return [outer, inner]


@model("spoon", "tool")
def t_spoon():
    wood = Piece("Part", "Spoon", "D2A576", "Wood")
    v = wood.sphere((0, 0, 0.34), (0.22, 0.12, 0.32), seg=12, rings=8)
    for vv in v:                         # cup the bowl
        if vv.co.y < 0:
            vv.co.y *= 0.35
    wood.lathe([(0.06, 0.6), (0.07, 0.62), (0.08, 1.4), (0.1, 2.0), (0.09, 2.12), (0, 2.16)], seg=8)
    wood.tube([(0, 0, 0.55), (0, 0.01, 0.66)], [0.075, 0.065], sides=8)
    return [wood]


@model("whisk", "tool")
def t_whisk():
    handle = Piece("Part", "Handle", "F7A8C4")
    handle.lathe([(0, 1.0), (0.1, 1.0), (0.12, 1.1), (0.12, 1.9), (0.1, 2.06), (0, 2.1)], seg=10)
    wire = Piece("Part", "Wires", METAL, "Metal")
    for k in range(4):
        a = math.pi * k / 4
        d = Vector((math.cos(a), math.sin(a), 0))
        # simpler explicit teardrop: two halves mirrored through the axis
        pts = []
        for i in range(9):
            t = i / 8
            r = 0.32 * math.sin(math.pi * t) ** 0.8
            z = 1.02 - 0.97 * t
            pts.append(d * max(r, 0.06 if t < 0.05 else r) + Vector((0, 0, z)))
        back = []
        for i in range(1, 9):
            t = 1 - i / 8
            r = 0.32 * math.sin(math.pi * t) ** 0.8
            z = 1.02 - 0.97 * t
            back.append(-d * max(r, 0.06 if t < 0.05 else r) + Vector((0, 0, z)))
        wire.tube(pts + back, 0.018, sides=5)
    return [handle, wire]


@model("knife", "tool")
def t_knife():
    # points along +Y (→ +Z in Roblox), blade upright
    grip = Piece("Part", "Grip", "C9A7F0")
    grip.lathe([(0, -0.85), (0.08, -0.84), (0.1, -0.78), (0.1, -0.08), (0.08, 0), (0, 0.0)], seg=8, rot=Matrix.Rotation(-math.pi / 2, 4, "X"))
    metal = Piece("Part", "Blade", METAL, "Metal")
    metal.lathe([(0, -0.02), (0.11, -0.02), (0.11, 0.1), (0, 0.1)], seg=8, rot=Matrix.Rotation(-math.pi / 2, 4, "X"))
    bm = metal.bm
    prof = [(0.1, -0.05), (0.95, -0.05), (0.62, 0.12), (0.1, 0.12)]   # (y, z) of the blade outline
    vs_f = [bm.verts.new((-0.018, y, z)) for (y, z) in prof]
    vs_b = [bm.verts.new((0.018, y, z)) for (y, z) in prof]
    faces = [bm.faces.new(vs_f), bm.faces.new(list(reversed(vs_b)))]
    for i in range(len(prof)):
        j = (i + 1) % len(prof)
        faces.append(bm.faces.new((vs_f[i], vs_b[i], vs_b[j], vs_f[j])))
    bmesh.ops.recalc_face_normals(bm, faces=faces)
    flip = Matrix.Rotation(math.pi, 4, "Z")
    for pc in (grip, metal):
        bmesh.ops.transform(pc.bm, matrix=flip, verts=pc.bm.verts[:])
    return [grip, metal]


@model("scissors", "tool")
def t_scissors():
    metal = Piece("Part", "Blades", METAL, "Metal")
    bm = metal.bm
    for sx in (-1, 1):
        prof = [(0.0, -0.06), (0.0, 0.06), (sx * 0.04, 1.0), (sx * 0.075, 0.9)]
        # thin blade: quad strip (x, y) with thickness in z
        f = [bm.verts.new((x, y, 0.02 * sx)) for (x, y) in [(sx * 0.02, -0.05), (sx * 0.09, 0.0), (sx * 0.02, 1.0), (-sx * 0.02, 0.95)]]
        b = [bm.verts.new((v.co.x, v.co.y, v.co.z - 0.03)) for v in f]
        faces = [bm.faces.new(f), bm.faces.new(list(reversed(b)))]
        for i in range(4):
            j = (i + 1) % 4
            faces.append(bm.faces.new((f[i], b[i], b[j], f[j])))
        bmesh.ops.recalc_face_normals(bm, faces=faces)
    metal.sphere((0, 0, 0.0), (0.04, 0.04, 0.04), seg=8, rings=5)
    rings = Piece("Part", "Rings", "F78CB4")
    for sx in (-1, 1):
        rings.torus((sx * 0.22, -0.42, 0), 0.15, 0.04, useg=14, vseg=6, axis="Z")
        rings.tube([(sx * 0.02, -0.05, 0), (sx * 0.15, -0.28, 0)], 0.04, sides=6)
    flip = Matrix.Rotation(math.pi, 4, "Z")
    for pc in (metal, rings):
        bmesh.ops.transform(pc.bm, matrix=flip, verts=pc.bm.verts[:])
    return [metal, rings]


def _bottle(scale_band=True):
    body = Piece("Part", "Body", "FCFAF8")
    body.lathe([(0, 0), (0.33, 0), (0.375, 0.04), (0.375, 1.3), (0.33, 1.45), (0.2, 1.53), (0.15, 1.56), (0, 1.57)], seg=16)
    band = Piece("Part", "Band", "E6E6EC")
    band.lathe([(0.37, 0.32), (0.386, 0.33), (0.386, 0.91), (0.37, 0.92)], seg=16)
    band.lathe([(0.37, 0.92), (0.30, 0.92), (0.3, 0.32), (0.37, 0.32)], seg=16)
    cap = Piece("Part", "Cap", "FF9FBF")
    cap.lathe([(0, 1.52), (0.17, 1.52), (0.17, 1.62), (0.1, 1.66), (0.05, 1.78), (0.035, 1.8), (0, 1.8)], seg=12)
    return [body, band, cap]


@model("squeezebottle", "tool")
def t_squeeze():
    return _bottle()


@model("scentbottle", "tool")
def t_scent():
    body = Piece("Part", "Body", "F0F0F5")
    body.sphere((0, 0, 0.32), (0.31, 0.31, 0.31), seg=14, rings=10)
    neck = Piece("Part", "Neck", "FFD678", "Metal")
    neck.lathe([(0, 0.56), (0.1, 0.56), (0.1, 0.76), (0.08, 0.78), (0, 0.78)], seg=10)
    bulb = Piece("Part", "Bulb", "FFA0BE")
    bulb.sphere((0, 0, 0.86), (0.14, 0.14, 0.14), seg=10, rings=7)
    return [body, neck, bulb]


@model("coatbottle", "tool")
def t_coat():
    # origin = middle of the body (the game holds it there); nozzle tip at +1.25
    body = Piece("Part", "Body", "FCFAF8")
    body.lathe([(0, -0.65), (0.36, -0.65), (0.4, -0.6), (0.4, 0.45), (0.3, 0.6), (0.2, 0.66), (0, 0.67)], seg=16)
    band = Piece("Part", "Band", "E6E6EC")
    band.lathe([(0.39, -0.38), (0.412, -0.37), (0.412, 0.08), (0.39, 0.09), (0.33, 0.09), (0.33, -0.38), (0.39, -0.38)], seg=16)
    cap = Piece("Part", "Cap", "F07AA5")
    cap.lathe([(0, 0.62), (0.3, 0.62), (0.3, 0.84), (0.12, 0.88), (0.08, 1.1), (0.05, 1.24), (0, 1.25)], seg=12)
    return [body, band, cap]


@model("cloth", "tool")
def t_cloth():
    # Soft folded polishing cloth: layered pads with gentle ripple, not a flat blob.
    pad = Piece("Part", "Pad", "FFC9DA")
    v = pad.sphere((0, 0, 0), (0.48, 0.38, 0.1), seg=14, rings=7)
    for vv in v:
        vv.co.z += 0.05 * math.sin(vv.co.x * 6.5) * math.cos(vv.co.y * 5.0) * (1 if vv.co.z > 0 else 0.35)
        vv.co.x *= 1.0 + 0.03 * math.sin(vv.co.y * 4)
    fold = Piece("Part", "Fold", "FFE0EA")
    fold.sphere((0.1, 0.04, 0.11), (0.32, 0.26, 0.07), seg=12, rings=6)
    tuck = Piece("Part", "Tuck", "FFB6D0")
    tuck.sphere((-0.12, -0.06, 0.06), (0.22, 0.18, 0.05), seg=10, rings=5)
    return [pad, fold, tuck]


@model("silkbuffer", "tool")
def t_silk():
    pad = Piece("Part", "Pad", "E2D2FF")
    pad.sphere((0, 0, 0), (0.45, 0.3, 0.17), seg=12, rings=6)
    grip = Piece("Part", "Grip", "FFD678")
    grip.lathe([(0, 0.12), (0.2, 0.12), (0.22, 0.2), (0.16, 0.34), (0, 0.38)], seg=12)
    return [pad, grip]


@model("mold", "tool")
def t_mold():
    tray = Piece("Part", "Tray", "FFDCE8")
    tray.box((0, 0, 0.12), (3.2, 3.2, 0.24), bevel=0.08, seg=2)
    parts = [tray]
    wallH = 1.0
    for key, c, s in [("WallL", (-1.3, 0, 0.24 + wallH / 2), (0.3, 2.9, wallH)), ("WallR", (1.3, 0, 0.24 + wallH / 2), (0.3, 2.9, wallH)),
                      ("WallB", (0, 1.3, 0.24 + wallH / 2), (2.3, 0.3, wallH)), ("WallF", (0, -1.3, 0.24 + wallH / 2), (2.3, 0.3, wallH))]:
        w = Piece("Part", key, "FFC4D6")
        w.box(c, s, bevel=0.07, seg=2)
        parts.append(w)
    return parts


def _press(spring):
    frame_col, mat = ("F7A8C4", "SmoothPlastic") if spring else ("D2A576", "Wood")
    frame = Piece("Part", "Frame", frame_col, mat)
    for x in (-1.9, 1.9):
        frame.box((x, 0.2, 2.0), (0.3, 0.3, 4.0), bevel=0.06, seg=2)
        frame.box((x, 0.2, 0.06), (0.6, 0.7, 0.12), bevel=0.04, seg=1)
    frame.box((0, 0.2, 4.05), (4.2, 0.5, 0.3), bevel=0.08, seg=2)
    plate = Piece("Part", "Plate", "FFF4EC")
    plate.box((0, 0, 3.0), (2.5, 2.5, 0.3), bevel=0.08, seg=2)
    handle = Piece("Part", "Handle", frame_col, mat)
    handle.lathe([(0, 3.15), (0.175, 3.15), (0.175, 4.05), (0, 4.05)], seg=12)
    knob = Piece("Part", "Knob", "FF96B9")
    knob.sphere((0, 0, 4.15), (0.3, 0.3, 0.3), seg=12, rings=8)
    parts = [frame, plate, handle, knob]
    if spring:
        for i in range(4):
            c = Piece("Part", "Coil%d" % i, "E6E6F0", "Metal")
            c.torus((0, 0, 3.3 + i * 0.12), 0.34, 0.035, useg=16, vseg=6, axis="Z")
            parts.append(c)
    return parts


@model("handpress", "tool")
def t_handpress():
    return _press(False)


@model("springpress", "tool")
def t_springpress():
    return _press(True)


@model("teacup", "tool")
def t_teacup():
    cup = Piece("Part", "Cup", "F6EFE4")
    cup.lathe([(0, 0.0), (0.2, 0.0), (0.22, 0.04), (0.26, 0.06), (0.36, 0.2), (0.4, 0.42), (0.4, 0.5), (0.36, 0.5), (0.35, 0.42), (0.3, 0.16), (0, 0.12)], seg=18)
    band = Piece("Part", "Band", "F49AB8")
    band.lathe([(0.392, 0.36), (0.407, 0.37), (0.407, 0.43), (0.392, 0.44), (0.37, 0.44), (0.37, 0.36), (0.392, 0.36)], seg=18)
    tea = Piece("Part", "Tea", "8DBE5C")
    tea.lathe([(0, 0.38), (0.355, 0.38), (0.36, 0.4), (0, 0.41)], seg=18)
    return [cup, band, tea]


@model("cafeset", "tool")
def t_cafeset():
    tray = Piece("Part", "Tray", "D9B48A", "Wood")
    tray.box((0, 0, 0.05), (2.2, 1.2, 0.1), bevel=0.04, seg=2)
    pot = Piece("Part", "Pot", "F9C2D3")
    pot.lathe([(0, 0.1), (0.3, 0.1), (0.44, 0.24), (0.48, 0.42), (0.42, 0.62), (0.3, 0.72), (0.26, 0.74), (0, 0.74)], seg=18, c=(-0.45, 0, 0))
    pot.tube([(-0.05, 0, 0.36), (0.12, 0, 0.5), (0.2, 0, 0.66)], [0.08, 0.06, 0.045], sides=7)
    pot.tube([(-0.9, 0, 0.6), (-1.06, 0, 0.55), (-1.06, 0, 0.32), (-0.9, 0, 0.26)], 0.04, sides=6)
    lid = Piece("Part", "Lid", "FFFFFF")
    lid.lathe([(0, 0.72), (0.28, 0.72), (0.2, 0.8), (0.07, 0.84), (0.08, 0.92), (0, 0.94)], seg=14, c=(-0.45, 0, 0))
    cups = Piece("Part", "Cups", "FFFFFF")
    tea = Piece("Part", "Tea", "8DBE5C")
    for (x, y) in ((0.45, -0.25), (0.75, 0.25)):
        cups.lathe([(0, 0.1), (0.12, 0.1), (0.17, 0.14), (0.2, 0.32), (0.17, 0.32), (0.15, 0.18), (0, 0.16)], seg=12, c=(x, y, 0))
        tea.lathe([(0, 0.27), (0.17, 0.27), (0, 0.28)], seg=12, c=(x, y, 0))
    return [tray, pot, lid, cups, tea]


# ============================================================================
# build / export
# ============================================================================
_MATS = {}


def material(hexc):
    if hexc in _MATS:
        return _MATS[hexc]
    m = bpy.data.materials.get("SD_" + hexc) or bpy.data.materials.new("SD_" + hexc)
    col = rgb(hexc) + (1.0,)
    m.diffuse_color = col
    try:
        if not m.use_nodes:
            m.use_nodes = True
    except Exception:
        pass
    try:
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = col
            bsdf.inputs["Roughness"].default_value = 0.45
    except Exception:
        pass
    _MATS[hexc] = m
    return m


def _bbox(pieces):
    allv = [v for p in pieces for v in p.bm.verts]
    mn = Vector((min(v.co.x for v in allv), min(v.co.y for v in allv), min(v.co.z for v in allv)))
    mx = Vector((max(v.co.x for v in allv), max(v.co.y for v in allv), max(v.co.z for v in allv)))
    return mn, mx


def normalise(pieces, extent):
    mn, mx = _bbox(pieces)
    size = mx - mn
    s = extent / max(size) if extent else 1.0
    off = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, mn.z))
    for p in pieces:
        for v in p.bm.verts:
            v.co = (v.co - off) * s
    return s, off


MAP_FRONT, MAP_TOP, MAP_BASE = 12, 10, 24


def surface_maps(pieces, meta, s, off):
    """Exact surface data for the game's face / topper / trim placement.
    All values are relative to the bounding box of the Body pieces.
    Roblox model space = (-x, z, y) of Blender (front -Y → -Z)."""
    body = [p for p in pieces if p.role == "Body"]
    mn, mx = _bbox(body)
    W, D, H = mx.x - mn.x, mx.y - mn.y, mx.z - mn.z
    bvh = merged_bvh(*body)
    inset = lambda i, n: 0.02 + 0.96 * i / (n - 1)
    front = []
    for j in range(MAP_FRONT):            # v: bottom → top
        for i in range(MAP_FRONT):        # u: Blender -x → +x  (Roblox +X → -X)
            x, z = mn.x + inset(i, MAP_FRONT) * W, mn.z + inset(j, MAP_FRONT) * H
            loc, _ = hit_front(bvh, x, z)
            front.append(round((loc.y - mn.y) / D, 3) if loc is not None else -1)
    top = []
    for j in range(MAP_TOP):              # w: front → back
        for i in range(MAP_TOP):
            x, y = mn.x + inset(i, MAP_TOP) * W, mn.y + inset(j, MAP_TOP) * D
            loc, _ = hit_top(bvh, x, y)
            top.append(round((loc.z - mn.z) / H, 3) if loc is not None else -1)
    base = []
    cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
    for k in range(MAP_BASE):             # Roblox angle a: dir (cos a, 0, sin a) = Blender (-cos a, sin a)
        a = TAU * k / MAP_BASE
        d = Vector((-math.cos(a), math.sin(a), 0))
        loc, _ = hit_dir(bvh, Vector((cx, cy, mn.z + 0.1)) + d * 6, -d)
        base.append(round(((loc - Vector((cx, cy, loc.z))).length) / W, 3) if loc is not None else -1)
    eye = ((meta.get("eye_z", 0) - off.z) * s - mn.z) / H if meta else 0.56
    fw = (meta.get("face_w", W) * s) / W if meta else 0.8
    return {"face": (round(eye, 3), round(fw, 3), bool(meta.get("no_mouth")) if meta else False),
            "front": front, "top": top, "base": base}


def write_maps_lua(maps, path):
    out = ["--!strict", "-- Generated by models/sd_models.py (Blender). Do not edit by hand.",
           "-- Exact surface data for each squishy, relative to the bounding box of its Body parts.",
           "-- front: %dx%d depth (0 = front of box), rows bottom→top, columns from model +X to -X" % (MAP_FRONT, MAP_FRONT),
           "-- top:   %dx%d height (0 = bottom), rows front→back, columns from model +X to -X" % (MAP_TOP, MAP_TOP),
           "-- base:  %d outline radii (÷ width) at 0.1 studs high; angle i/%d·2π, dir (cos, 0, sin)" % (MAP_BASE, MAP_BASE),
           "-- face:  eye line (÷ height), face width (÷ width), noMouth", "-- -1 = no surface there", "",
           "local Maps: { [string]: any } = {"]
    fmt = lambda xs: ", ".join(("%g" % x) for x in xs)
    for name, m in maps.items():
        fy, fw, nm = m["face"]
        out.append("	%s = {" % name)
        out.append("		face = { y = %g, w = %g, noMouth = %s }," % (fy, fw, "true" if nm else "false"))
        out.append("		front = { %s }," % fmt(m["front"]))
        out.append("		top = { %s }," % fmt(m["top"]))
        out.append("		base = { %s }," % fmt(m["base"]))
        out.append("	},")
    out += ["}", "", "return {", "	FRONT = %d," % MAP_FRONT, "	TOP = %d," % MAP_TOP, "	BASE = %d," % MAP_BASE, "	maps = Maps,", "}", ""]
    with open(path, "w") as f:
        f.write("\n".join(out))


MAPS = {}


def build_all(collection_name="SquishyDream_Models"):
    scene = bpy.data.scenes.get("SquishyDream") or bpy.data.scenes.new("SquishyDream")
    try:
        bpy.context.window.scene = scene
    except Exception:
        pass
    for o in list(scene.collection.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for c in list(scene.collection.children):
        scene.collection.children.unlink(c)
    groups = {}
    report = []
    col_idx = {"squishy": 0, "tool": 0}
    for name, (kind, extent, fn) in MODELS.items():
        cname = "Squishies" if kind == "squishy" else "Tools"
        if cname not in groups:
            coll = bpy.data.collections.get(cname) or bpy.data.collections.new(cname)
            for o in list(coll.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            scene.collection.children.link(coll)
            groups[cname] = coll
        coll = groups[cname]
        res = fn()
        meta = None
        if isinstance(res, tuple):
            res, meta = res
        pieces = [p for p in res if len(p.bm.verts) > 0]
        if kind == "squishy":
            pieces = bake_face(pieces, meta)
            sc, off = normalise(pieces, extent)
            MAPS[name] = surface_maps(pieces, meta, sc, off)
        root = bpy.data.objects.new(name, None)
        root.empty_display_size = 0.3
        coll.objects.link(root)
        i = col_idx[kind]
        col_idx[kind] += 1
        root.location = ((i % 6) * 3.0, (i // 6) * 3.0 + (0 if kind == "squishy" else 12), 0)
        tris = 0
        for p in pieces:
            bmesh.ops.triangulate(p.bm, faces=p.bm.faces[:])
            bmesh.ops.remove_doubles(p.bm, verts=p.bm.verts[:], dist=1e-5)
            mesh = bpy.data.meshes.new("%s__%s" % (name, p.key))
            p.bm.to_mesh(mesh)
            tris += len(mesh.polygons)
            p.bm.free()
            try:
                mesh.shade_smooth()
            except Exception:
                for poly in mesh.polygons:
                    poly.use_smooth = True
            mesh.materials.append(material(p.color))
            oname = "%s__%s__%s__%s__%s" % (name, p.role, p.key, p.color, p.material)
            ob = bpy.data.objects.new(oname, mesh)
            coll.objects.link(ob)
            ob.parent = root
        report.append((name, kind, len(pieces), tris))
    return report


def export(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    for cname, fname in (("Squishies", "SD_Squishies.fbx"), ("Tools", "SD_Tools.fbx")):
        coll = bpy.data.collections[cname]
        # export each model at the origin: temporarily zero the root offsets
        roots = [o for o in coll.objects if o.type == "EMPTY"]
        saved = {o: o.location.copy() for o in roots}
        for o in roots:
            o.location = (0, 0, 0)
        for o in bpy.context.scene.objects:
            o.select_set(o.name in coll.objects)
        # Roblox is Y-up. Tools face the player (+Z in game); squishies face -Z
        # (the game turns them around on the turntable), hence the two forwards.
        fwd = "Z" if cname == "Squishies" else "-Z"
        bpy.ops.export_scene.fbx(filepath=os.path.join(out_dir, fname), use_selection=True,
                                 object_types={"EMPTY", "MESH"}, apply_unit_scale=True,
                                 axis_forward=fwd, axis_up="Y", mesh_smooth_type="FACE",
                                 use_mesh_modifiers=False, add_leaf_bones=False, bake_anim=False)
        for o, loc in saved.items():
            o.location = loc


def run(out_dir):
    rep = build_all()
    total = sum(r[3] for r in rep)
    lines = ["%-14s %-8s parts=%d tris=%d" % r for r in rep]
    lines.append("TOTAL triangles: %d" % total)
    print("\n".join(lines))
    export(out_dir)
    maps_path = os.path.join(out_dir, "SquishyMaps.luau")
    write_maps_lua(MAPS, maps_path)
    # Keep the Rojo shared maps in sync when regenerating from repo root.
    shared = os.path.normpath(os.path.join(out_dir, "..", "SquishyDream", "src", "shared", "SquishyMaps.luau"))
    if os.path.isdir(os.path.dirname(shared)):
        import shutil
        shutil.copyfile(maps_path, shared)
    try:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out_dir, "SquishyDream_Models.blend"), copy=True)
    except Exception as e:
        print("save failed:", e)
    with open(os.path.join(out_dir, "model_report.txt"), "w") as f:
        f.write("\n".join(lines) + "\n")
    return rep


def _default_out_dir():
    # blender --python sets __file__; exec(open(...)) callers should set SD_OUT.
    if "__file__" in globals():
        return os.path.dirname(os.path.abspath(__file__))
    blend = getattr(bpy.data, "filepath", "") or ""
    if blend:
        return os.path.dirname(os.path.abspath(blend))
    return os.path.join(os.getcwd(), "models_out")


if __name__ == "__main__" or "SD_OUT" in globals():
    _out = globals().get("SD_OUT") or _default_out_dir()
    run(_out)
