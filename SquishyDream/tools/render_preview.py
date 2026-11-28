"""
Offline preview renderer for the generated map (sanity check only – not
part of the game). Ray-casts the primitive parts dumped by
`lune run tools/build_map.luau -- --dump` and writes PNG previews.

usage: python3 tools/render_preview.py build/map_parts.json out_dir
"""
import json, sys, math, os
import numpy as np
from PIL import Image

parts = json.load(open(sys.argv[1]))
out_dir = sys.argv[2]
os.makedirs(out_dir, exist_ok=True)

SUN = np.array([-0.45, 0.8, 0.35]); SUN /= np.linalg.norm(SUN)


def render(name, eye, target, fov=55, W=640, H=400, extra=()):
    eye = np.array(eye, float); target = np.array(target, float)
    fwd = target - eye; fwd /= np.linalg.norm(fwd)
    right = np.cross(fwd, [0, 1, 0]); right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    th = math.tan(math.radians(fov) / 2); aspect = W / H
    ys, xs = np.mgrid[0:H, 0:W]
    u = (2 * (xs + 0.5) / W - 1) * th * aspect
    v = (1 - 2 * (ys + 0.5) / H) * th
    dirs = fwd[None, None, :] + u[..., None] * right + v[..., None] * up
    dirs /= np.linalg.norm(dirs, axis=-1, keepdims=True)
    D = dirs.reshape(-1, 3)
    N = D.shape[0]
    depth = np.full(N, np.inf)
    color = np.zeros((N, 3))
    # sky gradient
    sky_t = np.clip(D[:, 1] * 0.5 + 0.5, 0, 1)[:, None]
    color[:] = (1 - sky_t) * np.array([1.0, 0.93, 0.85]) + sky_t * np.array([0.97, 0.72, 0.82])
    allparts = list(parts) + list(extra)
    for prt in allparts:
        if prt['t'] >= 0.85:
            continue
        P = np.array(prt['p']); R = np.array(prt['r']).reshape(3, 3).T  # columns = axes
        S = np.array(prt['s']) / 2
        # cull with bounding sphere projected
        rad = np.linalg.norm(S)
        rel = P - eye
        dist = np.dot(rel, fwd)
        if dist < -rad:
            continue
        # angular radius test per ray (cheap): dot(D, rel) vs
        proj = D @ rel
        closest2 = np.dot(rel, rel) - proj ** 2
        mask = (closest2 <= rad * rad) & (proj > -rad)
        idx = np.nonzero(mask)[0]
        if idx.size == 0:
            continue
        d = D[idx] @ R  # local dirs
        o = (eye - P) @ R  # local origin
        sh = prt['sh']
        tnear = np.full(idx.size, -np.inf); tfar = np.full(idx.size, np.inf)
        nrm_local = np.zeros((idx.size, 3))
        if sh in ('Block', 'Wedge', 'CornerWedge'):
            for a in range(3):
                da = d[:, a]
                with np.errstate(divide='ignore', invalid='ignore'):
                    t1 = (-S[a] - o[a]) / da; t2 = (S[a] - o[a]) / da
                tmin = np.minimum(t1, t2); tmax = np.maximum(t1, t2)
                par = np.abs(da) < 1e-12
                inside = (o[a] >= -S[a]) & (o[a] <= S[a])
                tmin = np.where(par, np.where(inside, -np.inf, np.inf), tmin)
                tmax = np.where(par, np.where(inside, np.inf, -np.inf), tmax)
                upd = tmin > tnear
                n = np.zeros((idx.size, 3)); n[:, a] = np.where(t1 < t2, -1, 1)
                nrm_local = np.where(upd[:, None], n, nrm_local)
                tnear = np.maximum(tnear, tmin); tfar = np.minimum(tfar, tmax)
            if sh == 'Wedge':
                # solid where y*Sz - z*Sy <= 0  (slope from top-back to bottom-front)
                nplane = np.array([0, S[2], -S[1]])
                denom = d @ nplane; num = -(o @ nplane)
                with np.errstate(divide='ignore', invalid='ignore'):
                    tp = num / denom
                entering = denom < 0
                o_in = (o @ nplane) <= 0
                tnear2 = np.where(entering, np.maximum(tnear, tp), tnear)
                tfar2 = np.where(~entering & (np.abs(denom) > 1e-12), np.minimum(tfar, tp), tfar)
                para = np.abs(denom) < 1e-12
                tnear2 = np.where(para & ~o_in, np.inf, tnear2)
                upd = entering & (tp > tnear)
                nn = nplane / np.linalg.norm(nplane)
                nrm_local = np.where(upd[:, None], nn[None, :], nrm_local)
                tnear, tfar = tnear2, tfar2
            hit = (tnear <= tfar) & (tfar > 0)
            t = np.where(tnear > 0, tnear, tfar)
        elif sh == 'Ball':
            sc = S.copy()
            if prt.get('uniform_ball'):
                sc[:] = S.min()
            od = o / sc; dd = d / sc
            a = np.sum(dd * dd, 1); b = 2 * (dd @ od); c = od @ od - 1
            disc = b * b - 4 * a * c
            hit = disc >= 0
            sq = np.sqrt(np.maximum(disc, 0))
            t = (-b - sq) / (2 * a)
            hit &= t > 0
            pl = o + d * t[:, None]
            nrm_local = pl / (sc * sc)
        elif sh == 'Cylinder':
            r = min(S[1], S[2])
            a = d[:, 1] ** 2 + d[:, 2] ** 2
            b = 2 * (o[1] * d[:, 1] + o[2] * d[:, 2])
            c = o[1] ** 2 + o[2] ** 2 - r * r
            disc = b * b - 4 * a * c
            sq = np.sqrt(np.maximum(disc, 0))
            with np.errstate(divide='ignore', invalid='ignore'):
                t0 = (-b - sq) / (2 * a); t1 = (-b + sq) / (2 * a)
                tx1 = (-S[0] - o[0]) / d[:, 0]; tx2 = (S[0] - o[0]) / d[:, 0]
            txn = np.minimum(tx1, tx2); txf = np.maximum(tx1, tx2)
            tn = np.maximum(t0, txn); tf = np.minimum(t1, txf)
            hit = (disc >= 0) & (tn <= tf) & (tf > 0)
            t = np.where(tn > 0, tn, tf)
            pl = o + d * t[:, None]
            side = t0 >= txn
            nrm_local = np.where(side[:, None], np.stack([np.zeros_like(t), pl[:, 1], pl[:, 2]], 1), np.stack([np.sign(pl[:, 0]), np.zeros_like(t), np.zeros_like(t)], 1))
        else:
            continue
        hit &= np.isfinite(t)
        closer = hit & (t < depth[idx])
        if not closer.any():
            continue
        sel = idx[closer]
        nl = nrm_local[closer]
        nw = nl @ R.T
        nw /= (np.linalg.norm(nw, axis=1, keepdims=True) + 1e-9)
        # face the camera
        flip = np.sum(nw * D[sel], 1) > 0
        nw[flip] *= -1
        lam = np.clip(nw @ SUN, 0, 1)
        base = np.array(prt['c'])
        shade = 0.55 + 0.5 * lam
        col = base[None, :] * shade[:, None]
        if prt['m'] == 'Neon':
            col = np.minimum(1, base[None, :] * 1.25)
        tr = prt['t']
        if tr > 0.05:
            col = col * (1 - tr) + color[sel] * tr
        depth[sel] = t[closer] if tr < 0.3 else depth[sel]
        color[sel] = col
    # fog
    fogd = np.where(np.isfinite(depth), depth, 1e9)
    f = np.clip((fogd - 120) / 600, 0, 0.6)[:, None]
    color = color * (1 - f) + np.array([1.0, 0.86, 0.9]) * f
    img = (np.clip(color, 0, 1).reshape(H, W, 3) * 255).astype(np.uint8)
    Image.fromarray(img).save(os.path.join(out_dir, name + '.png'))
    print('wrote', name)


if __name__ == '__main__':
    views = {
        'overview': ((0, 210, 250), (0, 0, -15), 50),
        'top': ((0.1, 520, 0.2), (0, 0, 0), 36),
        'mainshop_front': ((0, 22, -30), (0, 10, -88), 60),
        'interior': ((0, 13, -70), (0, 7, -108), 70),
        'workbench_view': ((-16, 10.2, -101.6), (-16, 7.9, -106.0), 55),
        'pc_view': ((16, 10.1, -102.2), (16, 9.6, -107.7), 60),
        'plaza': ((30, 14, 60), (0, 5, 0), 60),
    }
    which = sys.argv[3:] or list(views)
    for k in which:
        e, tg, fov = views[k]
        render(k, e, tg, fov)
