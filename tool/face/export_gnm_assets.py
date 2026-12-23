#!/usr/bin/env python3
"""Phase 0: export the small GNM assets HUX may use on the phone.

Writes to OUT_DIR (default ~/HUX-gnm-out):
  report.json            units, shapes, sizes, pinned commit - paste this back
  template_skin.bin/.json  average head, skin only, decimated (Phase 1 map)
  landmark_bases.npz     729 landmark rows of template / identity / expression
                         bases, float16 (Phase 3 on-phone fitter)
  glr_small/model.tflite, metadata.json   small landmark model (Phase 2)

Uses only the AVERAGE template head and model bases: no real person's
face is read or written.
"""
import glob
import json
import os
import shutil
import sys

import numpy as np

OUT = os.path.expanduser(sys.argv[1] if len(sys.argv) > 1 else "~/HUX-gnm-out")
TARGET_TRIANGLES = 6000


def info(name, a):
    a = np.asarray(a)
    return {"name": name, "shape": list(a.shape), "dtype": str(a.dtype)}


def axis_of(arr, size):
    """Index of the axis with this size (first match), else None."""
    for i, s in enumerate(arr.shape):
        if s == size:
            return i
    return None


def main():
    from gnm.shape import gnm_numpy
    from gnm.prediction.models import catalog
    from gnm.prediction.predictors import landmarks

    os.makedirs(OUT, exist_ok=True)
    report = {}
    pinned = os.path.expanduser("~/HUX-gnm/PINNED_COMMIT")
    if os.path.exists(pinned):
        report["gnm_commit"] = open(pinned).read().strip()

    # ---- GNM Head (average head + bases) ----
    gnm = gnm_numpy.GNM.from_remote(version=gnm_numpy.GNMMajorVersion.V4, variant=gnm_numpy.GNMVariant.HEAD)
    data = gnm.to_numpy_data_dict()
    tv = np.asarray(data["template_vertex_positions"], dtype=np.float64)
    tris = np.asarray(data["triangles"], dtype=np.int64)
    report["template"] = info("template_vertex_positions", tv)
    report["triangles"] = info("triangles", tris)
    span = tv.max(0) - tv.min(0)
    report["template_span_xyz"] = [round(float(v), 4) for v in span]
    report["units_guess"] = "metres" if span.max() < 1.0 else ("centimetres" if span.max() < 100 else "millimetres")
    for k in ("vertex_identity_basis", "expression_basis", "skinning_weights", "joint_names",
              "mesh_component_names", "vertex_group_names", "identity_names", "expression_names"):
        if k in data and data[k] is not None:
            a = np.asarray(data[k], dtype=object if k.endswith("names") else None)
            report[k] = info(k, a)
    for k in ("joint_names", "mesh_component_names", "vertex_group_names"):
        if k in data:
            report[k + "_values"] = [str(x) for x in np.asarray(data[k]).ravel().tolist()][:80]

    # ---- skin-only template, decimated, with face-zone labels ----
    names = [str(n) for n in np.asarray(data.get("vertex_group_names", [])).ravel()]
    raw_groups = data.get("vertex_groups")

    def mask_of(name):
        """Boolean vertex mask for a named group, whatever the storage."""
        if raw_groups is None or name not in names:
            return None
        g = raw_groups[name] if isinstance(raw_groups, dict) else raw_groups[names.index(name)]
        g = np.asarray(g)
        if g.ndim == 1 and g.shape[0] == len(tv) and set(np.unique(g).tolist()) <= {0, 1, True, False}:
            return g.astype(bool)
        m = np.zeros(len(tv), bool)
        m[g.astype(np.int64).ravel()] = True
        return m

    report["vertex_groups_storage"] = type(raw_groups).__name__ + (
        f" shape={np.asarray(raw_groups).shape}" if raw_groups is not None and not isinstance(raw_groups, dict) else "")
    keep = mask_of("skin_exterior")
    if keep is None or keep.sum() == 0:
        keep = mask_of("skin")
    if keep is None or keep.sum() == 0:
        keep = np.ones(len(tv), bool)
    # Face map only needs the head: drop the neck and shoulders (below the
    # chin with a 2 cm margin) so the triangle budget goes to the face.
    chin = mask_of("chin_region")
    if chin is not None and chin.any():
        keep &= tv[:, 1] >= tv[chin][:, 1].min() - 0.02
    report["skin_mask_vertices"] = int(keep.sum())
    tri_keep = keep[tris].all(1)
    import trimesh
    mesh = trimesh.Trimesh(tv, tris[tri_keep], process=True)
    report["skin_full"] = {"vertices": int(len(mesh.vertices)), "triangles": int(len(mesh.faces))}
    try:
        small = mesh.simplify_quadric_decimation(face_count=min(TARGET_TRIANGLES, len(mesh.faces) - 1))
    except Exception as e:  # fast-simplification missing: keep full skin
        report["decimation_error"] = str(e)
        small = mesh
    v = np.asarray(small.vertices, np.float32)
    f = np.asarray(small.faces, np.uint16 if len(v) < 65536 else np.uint32)

    # Zone per decimated vertex (HUX FaceZone order; 0 = none), from GNM's
    # named regions via the nearest original vertex.
    # HUX zones: 1/2 temples, 3/4 upper cheeks, 5/6 lower cheeks,
    # 7/8 jaw (lower cheek and parotid below the top of the chin region,
    # matching Face check's "just above the jaw line"), 9 chin.
    def m_(name):
        m = mask_of(name)
        return m if m is not None else np.zeros(len(tv), bool)

    chin_top = tv[m_("chin_region")][:, 1].max() if m_("chin_region").any() else -1e9
    low = tv[:, 1] < chin_top
    zone_masks = {
        1: m_("left_temple_region"), 2: m_("right_temple_region"),
        3: m_("left_zygomatic_region") | m_("left_infraorbital_region"),
        4: m_("right_zygomatic_region") | m_("right_infraorbital_region"),
        5: m_("left_cheek_region") & ~low, 6: m_("right_cheek_region") & ~low,
        7: (m_("left_cheek_region") | m_("left_parotid_region")) & low,
        8: (m_("right_cheek_region") | m_("right_parotid_region")) & low,
        9: m_("chin_region"),
    }
    zone_of_vertex = np.zeros(len(tv), np.uint8)
    for z, m in zone_masks.items():
        zone_of_vertex[m & (zone_of_vertex == 0)] = z
    from scipy.spatial import cKDTree
    _, nearest = cKDTree(tv).query(v)
    zones = zone_of_vertex[nearest].astype(np.uint8)
    report["zone_vertex_counts"] = {str(z): int((zones == z).sum()) for z in range(0, 10)}

    with open(os.path.join(OUT, "template_skin.bin"), "wb") as fh:
        fh.write(v.tobytes())
        fh.write(f.tobytes())
        fh.write(zones.tobytes())
    json.dump({"vertices": int(len(v)), "triangles": int(len(f)), "vertex_dtype": "float32x3",
               "index_dtype": str(f.dtype), "zone_dtype": "uint8 per vertex (HUX FaceZone order, 0 = none)",
               "layout": "vertices, then triangle indices, then zones",
               "units": report["units_guess"], "bounds_min": v.min(0).tolist(), "bounds_max": v.max(0).tolist(),
               "source": "GNM Head v4 average template (Apache 2.0)"},
              open(os.path.join(OUT, "template_skin.json"), "w"), indent=1)
    report["skin_small"] = {"vertices": int(len(v)), "triangles": int(len(f)),
                            "bytes": os.path.getsize(os.path.join(OUT, "template_skin.bin"))}
    report["axes_hint"] = {"x_min_max": [float(v[:, 0].min()), float(v[:, 0].max())],
                           "y_min_max": [float(v[:, 1].min()), float(v[:, 1].max())],
                           "z_min_max": [float(v[:, 2].min()), float(v[:, 2].max())],
                           "left_temple_mean_x": float(tv[mask_of("left_temple_region")][:, 0].mean())
                           if mask_of("left_temple_region") is not None else None}

    # ---- small landmark model + its metadata ----
    lm = landmarks.LandmarkModel.from_remote(version=gnm_numpy.GNMMajorVersion.V4, variant=gnm_numpy.GNMVariant.HEAD,
                                             preset=catalog.LandmarkModelPreset.EDGE_XXS)
    del lm
    cache_roots = [os.environ.get("GNM_PREDICTION_CACHE_DIR"), os.environ.get("GNM_CACHE_DIR"),
                   os.path.expanduser("~/.cache/gnm")]
    found = []
    for root in filter(None, cache_roots):
        found += glob.glob(os.path.join(root, "**", "model.tflite"), recursive=True)
    small_model = [p for p in found if os.path.getsize(p) < 200e6]
    report["tflite_found"] = [{"path": p.replace(os.path.expanduser("~"), "~"), "mb": round(os.path.getsize(p) / 1e6, 1)} for p in found]
    lm_index = None
    if small_model:
        src = os.path.dirname(small_model[0])
        dst = os.path.join(OUT, "glr_small")
        os.makedirs(dst, exist_ok=True)
        shutil.copy2(small_model[0], os.path.join(dst, "model.tflite"))
        meta_path = os.path.join(src, "metadata.json")
        if os.path.exists(meta_path):
            shutil.copy2(meta_path, os.path.join(dst, "metadata.json"))
            meta = json.load(open(meta_path))
            report["glr_metadata_keys"] = list(meta.keys()) if isinstance(meta, dict) else str(type(meta))

            def walk(o, path=""):
                nonlocal lm_index
                if isinstance(o, dict):
                    for k, x in o.items():
                        walk(x, f"{path}.{k}")
                elif isinstance(o, list):
                    if len(o) == 729 and all(isinstance(x, int) for x in o) and lm_index is None:
                        lm_index = (path, o)
                    else:
                        for i, x in enumerate(o[:3]):
                            walk(x, f"{path}[{i}]")
            walk(meta)

    # ---- landmark rows of the bases (phone fitter) ----
    if lm_index is not None:
        path, idx = lm_index
        idx = np.asarray(idx, np.int64)
        report["landmark_vertex_indices_key"] = path
        out = {"vertex_indices": idx.astype(np.int32), "template": tv[idx].astype(np.float32)}
        for key, dim in (("vertex_identity_basis", 253), ("expression_basis", 383)):
            b = np.asarray(data[key])
            va = axis_of(b, len(tv))
            if va is None:
                report[f"{key}_note"] = "no vertex axis found"
                continue
            rows = np.take(b, idx, axis=va).astype(np.float16)
            out[key] = rows
            report[f"{key}_landmark_rows"] = info(key, rows)
        np.savez_compressed(os.path.join(OUT, "landmark_bases.npz"), **out)

        # ---- roles of the 729 points for HUX measures (indices into 0..728) ----
        lm3 = tv[idx]                      # template positions of the points
        face = np.arange(729) < 663        # 663 face points, then 66 tongue
        mid = face & (np.abs(lm3[:, 0]) < 0.003)

        def pick(mask, key):
            cand = np.where(mask)[0]
            return int(cand[np.argmax(key(lm3[cand]))]) if len(cand) else None

        def in_group(name):
            m = mask_of(name)
            return m[idx] if m is not None else np.zeros(729, bool)

        roles = {
            "noseTip": pick(face, lambda p: p[:, 2]),
            "chin": pick(mid, lambda p: -p[:, 1]),
            "forehead": pick(mid, lambda p: p[:, 1]),
        }
        lo, li = in_group("left_orbital_region") & face, in_group("right_orbital_region") & face
        roles["leftEyeOuter"] = pick(lo, lambda p: p[:, 0])
        roles["leftEyeInner"] = pick(lo, lambda p: -p[:, 0])
        roles["rightEyeOuter"] = pick(li, lambda p: -p[:, 0])
        roles["rightEyeInner"] = pick(li, lambda p: p[:, 0])
        eye_y = np.mean([lm3[roles[k]][1] for k in ("leftEyeOuter", "leftEyeInner", "rightEyeOuter", "rightEyeInner")
                         if roles[k] is not None])
        roles["noseBridge"] = pick(mid, lambda p: -np.abs(p[:, 1] - eye_y))
        tip_y = lm3[roles["noseTip"]][1]
        band = face & (np.abs(lm3[:, 1] - tip_y) < 0.01)
        roles["leftFaceEdge"] = pick(band, lambda p: p[:, 0])
        roles["rightFaceEdge"] = pick(band, lambda p: -p[:, 0])

        # Mirror pairs among the face points: (person's right, person's left).
        pairs = []
        mirror = np.asarray(data.get("mirror_indices")) if data.get("mirror_indices") is not None else None
        if mirror is not None and mirror.shape[0] == len(tv):
            pos = {int(v): i for i, v in enumerate(idx)}
            for i in range(663):
                j = pos.get(int(mirror[idx[i]]))
                if j is not None and j < 663 and lm3[i, 0] < -0.01 and lm3[j, 0] > 0.01:
                    pairs.append([i, j])
        roles["mirrorPairs"] = pairs
        json.dump(roles, open(os.path.join(OUT, "landmark_roles.json"), "w"), indent=1)
        report["landmark_roles"] = {k: v for k, v in roles.items() if k != "mirrorPairs"}
        report["mirror_pairs"] = len(pairs)
        report["landmark_bases_bytes"] = os.path.getsize(os.path.join(OUT, "landmark_bases.npz"))
    else:
        report["landmark_vertex_indices_key"] = "not found in metadata.json - send report.json"

    json.dump(report, open(os.path.join(OUT, "report.json"), "w"), indent=1)
    print(json.dumps(report, indent=1)[:6000])
    print(f"\nWrote {OUT}")


if __name__ == "__main__":
    main()
