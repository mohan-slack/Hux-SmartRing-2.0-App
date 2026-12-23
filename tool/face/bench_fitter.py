#!/usr/bin/env python3
"""Phase 3 bench: the phone fitter's maths (same as lib/core/face/gnm_fitter.dart)
on real photos, to set the head-pose and relaxed-face limits before they
gate check-ins.

Usage: python tool/face/bench_fitter.py [~/HUX-bench-originals/face]
Reads every photo in that folder and its still/ subfolder. Prints, per
photo: fitted yaw / pitch / roll (degrees), lower-face activity, fit gap
(px, at a 448 px face crop), and the 2D turn used today. Numbers only.
"""
import glob
import json
import os
import struct
import sys

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ROOT = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/HUX-bench-originals/face")


def load_model():
    b = open(os.path.join(REPO, "assets/face/gnm_fit_v4.bin"), "rb").read()
    _, n, ni, ne, eye, low = struct.unpack("<6I", b[4:28])
    o = 28
    T = np.frombuffer(b[o:o + n * 12], "<f4").reshape(n, 3).astype(float); o += n * 12
    B = np.frombuffer(b[o:], "<f2").reshape(ni + ne, n, 3).astype(float)
    return T, B, n, ni, ni + 2 * eye


def rodrigues(w):
    th = np.linalg.norm(w)
    if th < 1e-12:
        return np.eye(3)
    k = w / th
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return np.eye(3) + np.sin(th) * K + (1 - np.cos(th)) * K @ K


def load_full(n_id):
    """Same model, built from the full 729-point export (~/HUX-gnm-out/landmark_bases.npz)
    with [n_id] head-shape components, to test bigger fitter models."""
    d = np.load(os.path.expanduser("~/HUX-gnm-out/landmark_bases.npz"))
    T = d["template"].astype(float)[:663]
    ib = d["vertex_identity_basis"].astype(float)[:n_id, :663]
    eb = d["expression_basis"].astype(float)
    ex = list(range(0, 10)) + list(range(100, 110)) + list(range(200, 240))
    return T, np.concatenate([ib, eb[ex, :663]]), n_id


def fit(uv, T, B, prior=4.0, iters=10, n_id=None, prior_expr=None):
    n = len(T)
    H = np.hstack([T, np.ones((n, 1))])
    A = np.linalg.lstsq(H, uv, rcond=None)[0]
    r1, r2, t = A[:3, 0], -A[:3, 1], A[3].copy()
    s = (np.linalg.norm(r1) + np.linalg.norm(r2)) / 2
    m, q = r1 / np.linalg.norm(r1), r2 / np.linalg.norm(r2)
    d, e = (m + q) / np.linalg.norm(m + q), (m - q) / np.linalg.norm(m - q)
    a1, a2 = (d + e) / np.sqrt(2), (d - e) / np.sqrt(2)
    R = np.stack([a1, a2, np.cross(a1, a2)])
    K = len(B)
    c = np.zeros(K)
    lam = np.full(K, prior)
    if n_id is not None and prior_expr is not None:
        lam[n_id:] = prior_expr

    def pred(s, R, t, c):
        Y = (T + np.tensordot(c, B, 1)) @ R.T
        return np.stack([s * Y[:, 0] + t[0], -s * Y[:, 1] + t[1]], 1), Y

    def cost(s, R, t, c):
        return ((pred(s, R, t, c)[0] - uv) ** 2).sum() + (lam * c * c).sum()

    cur, mu = cost(s, R, t, c), 1.0
    for _ in range(iters):
        P, Y = pred(s, R, t, c)
        r = uv - P
        Ju, Jv = np.zeros((n, 6 + K)), np.zeros((n, 6 + K))
        Ju[:, 0], Jv[:, 0] = Y[:, 0], -Y[:, 1]
        Ju[:, 2], Ju[:, 3] = s * Y[:, 2], -s * Y[:, 1]
        Jv[:, 1], Jv[:, 3] = s * Y[:, 2], -s * Y[:, 0]
        Ju[:, 4], Jv[:, 5] = 1, 1
        RB = np.einsum("ij,kpj->kpi", R, B)
        Ju[:, 6:], Jv[:, 6:] = s * RB[:, :, 0].T, -s * RB[:, :, 1].T
        J = np.vstack([Ju, Jv])
        Hm, g = J.T @ J, J.T @ np.r_[r[:, 0], r[:, 1]]
        Hm[6:, 6:] += np.diag(lam)
        g[6:] -= lam * c
        ok = False
        for _ in range(8):
            dlt = np.linalg.solve(Hm + mu * np.diag(np.diag(Hm) + 1e-9), g)
            s2, R2, t2, c2 = s + dlt[0], rodrigues(dlt[1:4]) @ R, t + dlt[4:6], c + dlt[6:]
            new = cost(s2, R2, t2, c2)
            if new < cur:
                s, R, t, c, cur, mu, ok = s2, R2, t2, c2, new, max(mu / 3, 1e-6), True
                break
            mu *= 4
        if not ok:
            break
    P, _ = pred(s, R, t, c)
    ang = np.degrees([np.arctan2(-R[2, 0], R[2, 2]), np.arcsin(np.clip(R[2, 1], -1, 1)), np.arctan2(-R[0, 1], R[1, 1])])
    return ang, c, np.sqrt(((P - uv) ** 2).sum(1).mean())


def main():
    from PIL import Image, ImageOps
    from gnm.prediction.models import catalog
    from gnm.prediction.predictors import landmarks
    from gnm.prediction.predictors.detectors import iterative_detector
    from gnm.shape import gnm_numpy
    T, B, n, ni, lower = load_model()
    roles = json.load(open(os.path.join(REPO, "assets/face/glr_roles.json")))["roles"]
    glr = landmarks.LandmarkModel.from_remote(version=gnm_numpy.GNMMajorVersion.V4, variant=gnm_numpy.GNMVariant.HEAD,
                                              preset=catalog.LandmarkModelPreset.EDGE_XXS)
    det = iterative_detector.IterativeDetector(model=glr)
    exts = ("*.jpg", "*.jpeg", "*.png", "*.JPG", "*.PNG")
    files = sorted(sum((glob.glob(os.path.join(ROOT, sub, e)) for sub in ("", "still") for e in exts), []))
    # Model options to compare: (label, head-shape components, shape prior, expression prior)
    configs = [("A id40 e4", 40, 4.0, 4.0), ("B id170 e4", 170, 4.0, 4.0), ("C id170 e16", 170, 4.0, 16.0),
               ("D id170 e64", 170, 4.0, 64.0)]
    models = {lab: load_full(nid) for lab, nid, _, _ in configs}
    print(f"{'photo':18s} {'turn2D':>6s} {'yaw':>6s} {'pitch':>6s} {'roll':>6s} {'gap A':>6s} "
          + " ".join(f"{lab.split()[0]+' act':>7s}" for lab, *_ in configs) + "  (act = lower-face activity)")
    for p in files:
        with Image.open(p) as im:
            img = np.asarray(ImageOps.exif_transpose(im).convert("RGB"), dtype=np.uint8)
        boxes = det.predict_from_image(img)
        if not boxes:
            print(f"{os.path.basename(p)[:18]:18s} no face")
            continue
        lm = np.asarray(glr.predict_from_image(img, roi=glr.roi_from_box(boxes[0])).image_coordinates[0])
        span = lm[roles["leftFaceEdge"]][0] - lm[roles["rightFaceEdge"]][0]
        turn = (lm[roles["noseTip"]][0] - lm[roles["rightFaceEdge"]][0]) / span
        face = lm[:n]
        # Fit at a 448 px face scale so the gap reads like on the phone crop.
        w = face[:, 0].max() - face[:, 0].min()
        k = 448 / (w * 1.2)
        pts = (face - face.mean(0)) * k
        ang, c, gap = fit(pts, T, B)
        acts = []
        for lab, nid, pi, pe in configs:
            Tm, Bm, ni_ = models[lab]
            _, cm, _ = fit(pts, Tm, Bm, prior=pi, n_id=ni_, prior_expr=pe)
            acts.append(np.linalg.norm(cm[ni_ + 20:]))
        print(f"{os.path.basename(p)[:18]:18s} {turn:6.2f} {ang[0]:6.1f} {ang[1]:6.1f} {ang[2]:6.1f} {gap:6.2f} "
              + " ".join(f"{a:7.2f}" for a in acts))


if __name__ == "__main__":
    main()
