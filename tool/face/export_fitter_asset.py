#!/usr/bin/env python3
"""Phase 3: the small GNM model the phone fitter uses, and a synthetic test
fixture for the Dart fitter.

Writes:
  assets/face/gnm_fit_v4.bin     663 face points of GNM Head v4 (average
                                 head + 170 head-shape and 60 expression
                                 components), float16. Apache 2.0.
  test/face/fixtures/gnm_fit_synthetic.json
                                 synthetic heads (random parameters, no
                                 real person) projected to 2D, with the
                                 true parameters, for test/face/gnm_fitter_test.dart

Run on the Mac in the GNM env:  python tool/face/export_fitter_asset.py
"""
import json
import os
import struct

import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
META = os.path.expanduser("~/HUX-gnm-out/glr_small/metadata.json")
FACE_POINTS = 663
N_ID = 170         # all head identity components (bench: 40 leaked shape into expression)
N_EYE = 10         # per eye region
N_LOWER = 40       # lower face (mouth, jaw, cheeks)


def blocks(names, keys):
    """Index ranges for name blocks, in order of first appearance."""
    out = {}
    for i, n in enumerate(names):
        n = n.lower()
        for k in keys:
            if k in n:
                out.setdefault(k, []).append(i)
                break
    return out


def main():
    from gnm.shape import gnm_numpy
    gnm = gnm_numpy.GNM.from_remote(version=gnm_numpy.GNMMajorVersion.V4, variant=gnm_numpy.GNMVariant.HEAD)
    d = gnm.to_numpy_data_dict()
    id_names = [str(x) for x in np.asarray(d["identity_names"]).ravel()]
    ex_names = [str(x) for x in np.asarray(d["expression_names"]).ravel()]
    print("identity names, first/last:", id_names[:3], id_names[-3:])
    print("expression names, first/last:", ex_names[:3], ex_names[-3:])

    idb = blocks(id_names, ["head", "eyeball", "teeth"])
    exb = blocks(ex_names, ["left_eye", "right_eye", "lower", "tongue", "iris"])
    print("identity blocks:", {k: (v[0], v[-1], len(v)) for k, v in idb.items()})
    print("expression blocks:", {k: (v[0], v[-1], len(v)) for k, v in exb.items()})
    # Fall back to the README order when names don't say.
    head = idb.get("head") or list(range(0, 170))
    left = exb.get("left_eye") or list(range(0, 100))
    right = exb.get("right_eye") or list(range(100, 200))
    lower = exb.get("lower") or list(range(200, 350))
    id_sel = head[:N_ID]
    ex_sel = left[:N_EYE] + right[:N_EYE] + lower[:N_LOWER]

    meta = json.load(open(META))
    idx = np.asarray(meta["signatures"][0]["tasks"][0]["landmarks"]["landmark_indices"], np.int64)[:FACE_POINTS]
    tv = np.asarray(d["template_vertex_positions"], np.float64)[idx]                   # (663, 3)
    ib = np.asarray(d["vertex_identity_basis"], np.float64)[id_sel][:, idx]            # (40, 663, 3)
    eb = np.asarray(d["expression_basis"], np.float64)[ex_sel][:, idx]                 # (60, 663, 3)

    # ---- asset ----
    out = os.path.join(REPO, "assets/face/gnm_fit_v4.bin")
    with open(out, "wb") as f:
        f.write(b"HUXG" + struct.pack("<IIIIII", 1, FACE_POINTS, len(id_sel), len(ex_sel), N_EYE, N_LOWER))
        f.write(tv.astype("<f4").tobytes())
        f.write(ib.astype("<f2").tobytes())
        f.write(eb.astype("<f2").tobytes())
    print(f"wrote {out}: {os.path.getsize(out)} bytes")
    json.dump({"identity": [id_names[i] for i in id_sel], "expression": [ex_names[i] for i in ex_sel]},
              open(os.path.join(REPO, "assets/face/gnm_fit_v4_names.json"), "w"), separators=(",", ":"))

    # ---- synthetic fixture: random heads, known pose, projected ----
    rng = np.random.default_rng(7)
    cases = []
    tv16, ib16, eb16 = tv.astype(np.float16).astype(np.float64), ib.astype(np.float16).astype(np.float64), eb.astype(np.float16).astype(np.float64)
    for case in range(6):
        a = rng.normal(0, 0.8, len(id_sel))
        e = np.zeros(len(ex_sel))
        if case >= 3:  # an expression on half the cases
            e[2 * N_EYE: 2 * N_EYE + 6] = rng.normal(0, 1.2, 6)
        yaw, pitch, roll = np.radians(rng.uniform(-12, 12)), np.radians(rng.uniform(-8, 8)), np.radians(rng.uniform(-6, 6))
        cy, sy, cp, sp, cr, sr = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch), np.cos(roll), np.sin(roll)
        Ry = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
        Rx = np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]])
        Rz = np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])
        R = Rz @ Rx @ Ry
        X = tv16 + np.tensordot(a, ib16, 1) + np.tensordot(e, eb16, 1)
        s = rng.uniform(2500, 4000)   # pixels per metre
        t = rng.uniform([200, 250], [400, 450])
        P = (X @ R.T)[:, :2] * s
        uv = np.stack([P[:, 0] + t[0], -P[:, 1] + t[1]], 1)  # image y points down
        uv += rng.normal(0, 0.5, uv.shape)                     # half-pixel noise
        cases.append({"points": np.round(uv, 3).ravel().tolist(), "scale": s, "yawDeg": float(np.degrees(yaw)),
                      "pitchDeg": float(np.degrees(pitch)), "rollDeg": float(np.degrees(roll)),
                      "identity": a.tolist(), "expression": e.tolist()})
    fx = os.path.join(REPO, "test/face/fixtures")
    os.makedirs(fx, exist_ok=True)
    json.dump({"note": "Synthetic GNM heads (random parameters), not a real person.", "cases": cases},
              open(os.path.join(fx, "gnm_fit_synthetic.json"), "w"), separators=(",", ":"))
    print("wrote test/face/fixtures/gnm_fit_synthetic.json")


if __name__ == "__main__":
    main()
